import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/decide_response.dart';
import '../models/decision.dart';
import '../models/detected_field.dart';
import '../models/purpose.dart';
import '../services/decision_api.dart';
import '../services/document_image.dart';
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
      safeRecommendation(field.type, _recommendation(field.id)?.action);

  RedactionAction _effective(DetectedField field) {
    final action = _selected(field);
    return action == RedactionAction.mask && maskSuffix(field) == null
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
            onPressed: () => Navigator.pop(context, field),
            child: Text(field.label),
          ),
      ],
    ),
  );

  Future<void> _createCopy() async {
    setState(() => _exporting = true);
    final watermark =
        _response?.watermark ?? _localWatermark(widget.purpose.recipient);
    try {
      final reviewed = await _confirm(
        title: 'Check the entire document',
        message: 'Make sure every area that should stay private is covered. Confirm only after checking the preview.',
        action: 'I checked the document',
      );
      if (!mounted || !reviewed) return;
      final bytes = await redact(
        RedactionTask(
          widget.document,
          [..._fields],
          {for (final field in _fields) field.id: _effective(field)},
          watermark,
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
      appBar: Workspace.appBar(),
      body: Workspace(
        scrollable: !_drawing,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Review what will be shared',
              style: theme.textTheme.headlineMedium,
            ),
            const SizedBox(height: 7),
            Text(
              widget.purpose.recipient.label +
                  ' · ' +
                  widget.purpose.language.label,
            ),
            const SizedBox(height: 20),
            WorkspaceColumns(
              preview: Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        Text(
                          'Document preview',
                          style: theme.textTheme.titleMedium,
                        ),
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
                    DocumentCanvas(
                      document: widget.document,
                      fields: [..._fields],
                      actions: effective,
                      drawing: _drawing,
                      onDrawn: _addBox,
                      onFieldTap: _cycle,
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Field decisions', style: theme.textTheme.titleLarge),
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
                    for (final field in _fields)
                      _FieldRow(
                        key: ValueKey(field.id),
                        field: field,
                        action: _selected(field),
                        effective: _effective(field),
                        decision: _recommendation(field.id),
                        ruleNote: _recommendation(field.id) == null
                            ? null
                            : response?.ruleNotes[field.id],
                        onCycle: _busy || _drawing ? null : () => _cycle(field),
                        onEdit: _busy || _drawing
                            ? null
                            : () => _changeType(field),
                        onDelete: _busy || _drawing
                            ? null
                            : () => _deleteBox(field),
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
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _busy || _drawing || _fields.isEmpty
                          ? null
                          : _createCopy,
                      icon: const Icon(Icons.layers_outlined),
                      label: Text(
                        _exporting ? 'Creating copy…' : 'Create safe copy',
                      ),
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
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.circle, size: 9, color: color),
        const SizedBox(width: 5),
        Text(action.label + ' $count', style: TextStyle(color: color)),
      ],
    );
  }
}

class _FieldRow extends StatelessWidget {
  const _FieldRow({
    required this.field,
    required this.action,
    required this.effective,
    required this.decision,
    required this.ruleNote,
    required this.onCycle,
    required this.onEdit,
    required this.onDelete,
    super.key,
  });
  final DetectedField field;
  final RedactionAction action;
  final RedactionAction effective;
  final Decision? decision;
  final String? ruleNote;
  final VoidCallback? onCycle;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final suggested = decision;
    final note = ruleNote;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 22),
        Row(
          children: [
            Expanded(
              child: Text(
                field.type.label,
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            TextButton(
              onPressed: onCycle,
              style: TextButton.styleFrom(
                foregroundColor: actionColor(effective),
              ),
              child: Text(action.label),
            ),
            PopupMenuButton<bool>(
              tooltip: 'Edit ' + field.type.label + ' box',
              enabled: onEdit != null,
              onSelected: (edit) {
                if (edit) {
                  onEdit?.call();
                } else {
                  onDelete?.call();
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: true, child: Text('Change field type')),
                PopupMenuItem(value: false, child: Text('Delete box')),
              ],
            ),
          ],
        ),
        if (suggested != null) ...[
          Text(suggested.reasonLocal),
          if (suggested.reasonLocal != suggested.reason)
            Text(
              suggested.reason,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          if (action != suggested.action)
            Text(
              'Suggested action: ' + suggested.action.label,
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
        if (note != null)
          Tooltip(
            message: note,
            child: const Chip(
              avatar: Icon(Icons.shield_outlined, size: 16),
              label: Text('Adjusted by safety rule'),
            ),
          ),
        if (effective != action)
          const Text(
            'This box will be fully covered because there is no maskable value.',
          ),
      ],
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
