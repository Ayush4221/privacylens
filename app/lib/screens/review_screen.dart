import 'dart:async';

import 'package:flutter/foundation.dart';
// Use the SDK's bundled Material API for compatibility with older Flutter SDKs.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../models/decide_response.dart';
import '../models/decision.dart';
import '../models/detected_field.dart';
import '../models/purpose.dart';
import '../services/decision_api.dart';
import '../services/document_image.dart';
import '../services/recipient_requirements.dart';
import '../services/redactor.dart';
import '../widgets/document_canvas.dart';
import '../widgets/workspace.dart';
import 'result_screen.dart';

class ReviewScreen extends StatefulWidget {
  const ReviewScreen({
    required this.document,
    required this.initialFields,
    required this.purpose,
    super.key,
  });
  final DocumentImage document;
  final List<DetectedField> initialFields;
  final Purpose purpose;

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  late final _fields = [...widget.initialFields];
  late int _nextId = widget.initialFields.length + 1;
  final _overrides = <String, RedactionAction>{};
  final _invalidated = <String>{};
  DecideResponse? _response;
  String? _lastPayload;
  String? _error;
  bool _loading = false;
  bool _drawing = false;
  bool _editing = false;
  bool _exporting = false;
  bool _needsAdvice = true;
  int _page = 0;

  bool get _busy => _loading || _editing || _exporting;

  @override
  void initState() {
    super.initState();
    if (_fields.isNotEmpty) unawaited(_recommend());
  }

  Decision? _recommendation(String id) =>
      _invalidated.contains(id) ? null : _response?.decisions[id];

  RedactionAction _selected(DetectedField field) =>
      _overrides[field.id] ??
      safeRecommendation(
        field.type,
        _recommendation(field.id)?.action,
        plainText: field.isPlainText,
      );

  /// Trailing characters left visible when masking, as chosen by Gemini and
  /// capped by the safety rules (4 when there is no recommendation).
  int _visible(DetectedField field) =>
      _recommendation(field.id)?.visibleLast ?? 4;

  RedactionAction _effective(DetectedField field) {
    final action = _selected(field);
    return action == RedactionAction.mask &&
            maskSuffix(field, _visible(field)) == null
        ? RedactionAction.remove
        : action;
  }

  Future<void> _recommend() async {
    final body = DecisionApi.encode(widget.purpose, _fields);
    setState(() {
      _lastPayload = body;
      _loading = true;
      _error = null;
    });
    try {
      final response = await DecisionApi.decide(body);
      if (!mounted) return;
      setState(() {
        _response = response;
        _invalidated.clear();
        _needsAdvice = false;
      });
    } on DecisionApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted)
        setState(
          () => _error =
              'Could not read the recommendations. Retry or review manually.',
        );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _cycle(DetectedField field) async {
    if (_busy) return;
    final actions = switch (field.type) {
      FieldType.qrCode ||
      FieldType.other => [RedactionAction.remove, RedactionAction.keep],
      FieldType.aadhaar || FieldType.accountNumber => [
        RedactionAction.remove,
        RedactionAction.mask,
        RedactionAction.keep,
      ],
      _ => RedactionAction.values,
    };
    final next =
        actions[(actions.indexOf(_selected(field)) + 1) % actions.length];
    if (next == RedactionAction.keep && field.type.requiresKeepConfirmation) {
      setState(() => _editing = true);
      final confirmed = await _confirm(
        title: 'Keep the full field?',
        message:
            'Keeping this ' +
            field.type.label +
            ' box will expose all the information inside it.',
        action: 'Keep full field',
      );
      if (!mounted) return;
      setState(() => _editing = false);
      if (!confirmed) return;
    }
    setState(() => _overrides[field.id] = next);
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    required String action,
  }) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _addBox(Rect box) async {
    setState(() {
      _drawing = false;
      _editing = true;
    });
    final type = await _pickType();
    if (!mounted) return;
    setState(() {
      _editing = false;
      if (type == null) return;
      final number = _nextId++;
      final field = DetectedField(id: 'f$number', type: type, box: box);
      _fields.add(field);
      _overrides[field.id] = RedactionAction.remove;
      _needsAdvice = true;
    });
  }

  Future<void> _changeType(DetectedField field) async {
    setState(() => _editing = true);
    final type = await _pickType();
    if (!mounted) return;
    setState(() {
      _editing = false;
      if (type == null || type == field.type) return;
      final index = _fields.indexOf(field);
      _fields[index] = DetectedField(id: field.id, type: type, box: field.box);
      _overrides[field.id] = RedactionAction.remove;
      _invalidated.add(field.id);
      _needsAdvice = true;
    });
  }

  void _deleteBox(DetectedField field) {
    setState(() {
      _fields.remove(field);
      _overrides.remove(field.id);
      _invalidated.add(field.id);
      _needsAdvice = true;
    });
  }

  Future<FieldType?> _pickType() => showDialog<FieldType>(
    context: context,
    builder: (context) => SimpleDialog(
      title: const Text('What does this box contain?'),
      children: [
        for (final field in FieldType.values)
          SimpleDialogOption(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            onPressed: () => Navigator.pop(context, field),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(field.label),
              ),
            ),
          ),
      ],
    ),
  );

  /// Renders the safe copy exactly as it would be saved and shows it in a
  /// dialog, without leaving the review step.
  Future<void> _previewCopy() async {
    setState(() => _exporting = true);
    try {
      final bytes = await redact(
        RedactionTask(
          widget.document,
          [..._fields],
          {for (final field in _fields) field.id: _effective(field)},
          _response?.watermark ?? _localWatermark(widget.purpose.recipient),
          {for (final field in _fields) field.id: _visible(field)},
        ),
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => Dialog(
          insetPadding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 4, 0),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Safe copy preview',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(dialogContext),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: InteractiveViewer(
                  maxScale: 5,
                  child: Image.memory(
                    bytes,
                    fit: BoxFit.contain,
                    semanticLabel: 'Safe copy preview',
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.all(10),
                child: Text('Pinch or scroll to zoom. Nothing is saved yet.'),
              ),
            ],
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not build the preview.')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _createCopy() async {
    setState(() => _exporting = true);
    final watermark =
        _response?.watermark ?? _localWatermark(widget.purpose.recipient);
    try {
      final reviewed = await _confirm(
        title: 'Check the entire document',
        message:
            'Make sure every area that should stay private is covered. Confirm only after checking the preview.',
        action: 'I checked the document',
      );
      if (!mounted || !reviewed) return;
      final bytes = await redact(
        RedactionTask(
          widget.document,
          [..._fields],
          {for (final field in _fields) field.id: _effective(field)},
          watermark,
          {for (final field in _fields) field.id: _visible(field)},
        ),
      );
      if (!mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => ResultScreen(bytes: bytes, watermark: watermark),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not create the safe copy.')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final response = _response;
    final effective = {
      for (final field in _fields) field.id: _effective(field),
    };
    final payload = _lastPayload;
    final hasChanges =
        _overrides.isNotEmpty ||
        _needsAdvice ||
        _fields.any((field) => _selected(field) != effective[field.id]);

    return Scaffold(
      extendBodyBehindAppBar: true,
      extendBody: true,
      appBar: Workspace.appBar(),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 10),
        child: Align(
          heightFactor: 1,
          alignment: Alignment.center,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: GlassSurface(
              padding: const EdgeInsets.all(6),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _busy || _drawing || _fields.isEmpty
                      ? null
                      : _createCopy,
                  icon: const Icon(Icons.shield_outlined),
                  label: Text(_exporting ? 'Working…' : 'Create safe copy'),
                ),
              ),
            ),
          ),
        ),
      ),
      body: Workspace(
        scrollable: !_drawing,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const StepHeader(current: 1),
            const SizedBox(height: WorkspaceStyle.sectionGap),
            Text(
              'Review what will be shared',
              style: theme.textTheme.headlineMedium,
            ),
            const SizedBox(height: 7),
            Text(
              '${widget.purpose.recipient.label} · ${widget.purpose.language.label}',
              style: theme.textTheme.bodyLarge?.copyWith(
                color: WorkspaceStyle.muted,
              ),
            ),
            const SizedBox(height: WorkspaceStyle.sectionGap),
            WorkspaceColumns(
              preview: Panel(
                frosted: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Document preview', style: theme.textTheme.titleLarge),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed:
                              !_busy &&
                                  (_drawing ||
                                      _fields.length < 40 && _nextId <= 999)
                              ? () => setState(() => _drawing = !_drawing)
                              : null,
                          icon: Icon(_drawing ? Icons.close : Icons.crop_free),
                          label: Text(_drawing ? 'Cancel drawing' : 'Add box'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _busy || _drawing || _fields.isEmpty
                              ? null
                              : _previewCopy,
                          icon: const Icon(Icons.visibility_outlined),
                          label: const Text('Preview safe copy'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _drawing
                          ? 'Drag over the full field to draw a box.'
                          : kIsWeb
                          ? 'Draw boxes over the photo and QR code. Tap any box to change its action.'
                          : 'Tap a box to change its action. Add boxes for any missed fields.',
                    ),
                    const SizedBox(height: 14),
                    PreviewSurface(
                      child: DocumentCanvas(
                        document: widget.document,
                        fields: [..._fields],
                        actions: effective,
                        drawing: _drawing,
                        onDrawn: _addBox,
                        onFieldTap: _cycle,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 16,
                      runSpacing: 6,
                      children: [
                        for (final action in RedactionAction.values)
                          _ActionLabel(
                            action,
                            count: effective.values
                                .where((value) => value == action)
                                .length,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              controls: Panel(
                frosted: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Field decisions', style: theme.textTheme.titleLarge),
                    if (_fields.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      const Text('Select an action to change it.'),
                    ],
                    if (_loading) ...[
                      const SizedBox(height: 12),
                      const LinearProgressIndicator(),
                      const SizedBox(height: 7),
                      const Text('Getting recommendations…'),
                    ],
                    if (response?.source == 'rules')
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Chip(
                          avatar: Icon(Icons.rule_outlined, size: 17),
                          label: Text('Rules fallback'),
                        ),
                      ),
                    if (_fields.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        child: Text(
                          'No fields marked. Add a box to review or redact a field.',
                        ),
                      ),
                    if (_error case final error?)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          error,
                          style: TextStyle(color: colors.error),
                        ),
                      ),
                    if (_fields.isNotEmpty && (_needsAdvice || _error != null))
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: _busy || _drawing ? null : _recommend,
                          icon: const Icon(Icons.refresh),
                          label: Text(
                            _error == null
                                ? 'Get recommendations'
                                : 'Retry recommendations',
                          ),
                        ),
                      ),
                    if (_fields.isNotEmpty)
                      _FieldDecisions(
                        fields: _fields,
                        page: _page,
                        onPage: (page) => setState(() => _page = page),
                        selected: _selected,
                        visible: _visible,
                        effective: _effective,
                        decision: (f) => _recommendation(f.id),
                        ruleNote: (f) => _recommendation(f.id) == null
                            ? null
                            : response?.ruleNotes[f.id],
                        enabled: !(_busy || _drawing),
                        onCycle: _cycle,
                        onEdit: _changeType,
                        onDelete: _deleteBox,
                      ),
                    _RecipientCheck(
                      recipient: widget.purpose.recipient,
                      results: checkRecipient(
                        widget.purpose.recipient,
                        _fields,
                        _effective,
                      ),
                    ),
                    if (response != null && !hasChanges) ...[
                      const SizedBox(height: 10),
                      Text(response.summary),
                    ],
                    if (payload != null)
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: const Text('What Gemini sees'),
                        children: [
                          const Text(
                            'This JSON is sent to the decision endpoint. Image pixels, OCR values and box coordinates stay on your device.',
                          ),
                          const SizedBox(height: 8),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: colors.surfaceContainer,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: SelectableText(
                              payload,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionLabel extends StatelessWidget {
  const _ActionLabel(this.action, {required this.count});
  final RedactionAction action;
  final int count;

  @override
  Widget build(BuildContext context) {
    final color = actionColor(action);
    return Chip(
      backgroundColor: actionSurface(action),
      side: BorderSide.none,
      avatar: Icon(actionIcon(action), size: 17, color: color),
      label: Text('${action.label} $count', style: TextStyle(color: color)),
    );
  }
}

String _localWatermark(Recipient recipient) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final ist = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
  final day = ist.day.toString().padLeft(2, '0');
  final month = months[ist.month - 1];
  final label = recipient == Recipient.custom
      ? 'custom use'
      : recipient.label.toLowerCase();
  return 'For $label only — $day $month ' +
      ist.year.toString() +
      ' — Not valid for other use';
}

class _RecipientCheck extends StatelessWidget {
  const _RecipientCheck({required this.recipient, required this.results});
  final Recipient recipient;
  final List<CheckResult> results;

  @override
  Widget build(BuildContext context) {
    if (results.isEmpty) return const SizedBox.shrink();
    final failing = results.where((r) => !r.passes).toList();
    final good = failing.isEmpty;
    final action = good ? RedactionAction.keep : RedactionAction.remove;
    final color = actionColor(action);
    return Container(
      margin: const EdgeInsets.only(top: 12, bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: actionSurface(action),
        border: Border.all(color: color.withValues(alpha: 0.35)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                good ? Icons.verified_outlined : Icons.warning_amber_rounded,
                color: color,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  good
                      ? '${recipient.label}: has what it needs'
                      : '${recipient.label}: ${failing.length} needed item(s) will be missing',
                  style: TextStyle(color: color, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final r in results)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    r.passes ? Icons.check_circle : Icons.cancel,
                    size: 16,
                    color: actionColor(
                      r.passes ? RedactionAction.keep : RedactionAction.remove,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${r.requirement.label}: ${r.detail}',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

const _pageSize = 5;

/// Five decisions per page, with room for localized reasons.
class _FieldDecisions extends StatelessWidget {
  const _FieldDecisions({
    required this.fields,
    required this.page,
    required this.onPage,
    required this.selected,
    required this.visible,
    required this.effective,
    required this.decision,
    required this.ruleNote,
    required this.enabled,
    required this.onCycle,
    required this.onEdit,
    required this.onDelete,
  });
  final List<DetectedField> fields;
  final int page;
  final ValueChanged<int> onPage;
  final RedactionAction Function(DetectedField) selected;
  final int Function(DetectedField) visible;
  final RedactionAction Function(DetectedField) effective;
  final Decision? Function(DetectedField) decision;
  final String? Function(DetectedField) ruleNote;
  final bool enabled;
  final void Function(DetectedField) onCycle;
  final void Function(DetectedField) onEdit;
  final void Function(DetectedField) onDelete;

  @override
  Widget build(BuildContext context) {
    final pages = (fields.length / _pageSize).ceil();
    final current = page.clamp(0, pages - 1);
    final rows = fields.skip(current * _pageSize).take(_pageSize);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final field in rows)
            Container(
              key: ValueKey(field.id),
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.fromLTRB(12, 4, 4, 10),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: WorkspaceStyle.line),
                borderRadius: BorderRadius.circular(15),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          field.type.label,
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                      PopupMenuButton<bool>(
                        tooltip: 'Edit ${field.type.label} box',
                        enabled: enabled,
                        onSelected: (edit) =>
                            edit ? onEdit(field) : onDelete(field),
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: true,
                            child: Text('Change field type'),
                          ),
                          PopupMenuItem(
                            value: false,
                            child: Text('Delete box'),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _DecisionAction(
                          action: selected(field),
                          onPressed: enabled ? () => onCycle(field) : null,
                        ),
                        if (selected(field) == RedactionAction.mask)
                          Text(
                            effective(field) != RedactionAction.mask
                                ? 'Fully covered'
                                : 'Last ${visible(field)} characters visible',
                          ),
                        if (decision(field) case final recommendation?)
                          Padding(
                            padding: const EdgeInsets.only(top: 5),
                            child: Text(recommendation.reasonLocal),
                          ),
                        if (ruleNote(field) case final note?)
                          Padding(
                            padding: const EdgeInsets.only(top: 7),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.rule_outlined,
                                  size: 18,
                                  color: actionColor(RedactionAction.mask),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    note,
                                    style: TextStyle(
                                      color: actionColor(RedactionAction.mask),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          if (pages > 1)
            Row(
              children: [
                IconButton(
                  tooltip: 'Previous page',
                  onPressed: current > 0 ? () => onPage(current - 1) : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text(
                    'Page ${current + 1} of $pages · ${fields.length} fields',
                    textAlign: TextAlign.center,
                  ),
                ),
                IconButton(
                  tooltip: 'Next page',
                  onPressed: current < pages - 1
                      ? () => onPage(current + 1)
                      : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _DecisionAction extends StatelessWidget {
  const _DecisionAction({required this.action, required this.onPressed});

  final RedactionAction action;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      foregroundColor: actionColor(action),
      backgroundColor: actionSurface(action),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    ),
    icon: Icon(actionIcon(action), size: 18),
    label: Text(action.label),
  );
}
