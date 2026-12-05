import 'dart:typed_data';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
// Use the SDK's bundled Material API for compatibility with older Flutter SDKs.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:image_picker/image_picker.dart';

import '../models/detected_field.dart';
import '../models/purpose.dart';
import '../services/document_image.dart';
import '../services/purpose_privacy.dart';
import '../services/mlkit_field_detector.dart'
    if (dart.library.js_interop) '../services/web_field_detector.dart';
import '../widgets/workspace.dart';
import 'review_screen.dart';

enum _Sample {
  id('Identity card', 'sample_id_card.png'),
  bank('Bank statement', 'sample_bank_statement.png'),
  payslip('Payslip', 'sample_payslip.png');

  const _Sample(this.label, this.filename);
  final String label;
  final String filename;
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _picker = ImagePicker();
  final _customText = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  Recipient _recipient = Recipient.hotel;
  DecisionLanguage _language = DecisionLanguage.english;
  DocumentImage? _document;
  List<DetectedField>? _detected;
  String? _filename;
  String? _busy;
  String? _error;

  @override
  void dispose() {
    _customText.dispose();
    super.dispose();
  }

  Future<void> _select(Future<(Uint8List, String)?> Function() open) async {
    setState(() {
      _busy = 'Opening document…';
      _error = null;
    });
    try {
      final picked = await open();
      if (picked == null) return;
      final (bytes, name) = picked;
      final document = await DocumentImage.prepare(bytes);
      if (!mounted) return;
      setState(() {
        _document = document;
        _filename = name;
        _detected = null;
      });
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted)
        setState(
          () => _error = 'Could not open that image. Try a PNG or JPEG.',
        );
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _pick(ImageSource source) => _select(() async {
    final image = await _picker.pickImage(
      source: source,
      requestFullMetadata: false,
    );
    if (image == null) return null;
    if (await image.length() > maxDocumentBytes) {
      throw const FormatException('Choose an image smaller than 20 MB.');
    }
    return (await image.readAsBytes(), image.name);
  });

  Future<void> _sample(_Sample sample) => _select(() async {
    final filename = sample.filename;
    final asset = await rootBundle.load('assets/samples/$filename');
    return (
      asset.buffer.asUint8List(asset.offsetInBytes, asset.lengthInBytes),
      sample.label + ' sample',
    );
  });

  String? _validateCustom(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Describe who will receive the document.';
    if (purposeMayContainPersonalData(text)) {
      return 'Use only a general description of the recipient.';
    }
    return null;
  }

  Future<void> _analyse({bool manual = false}) async {
    final document = _document;
    if (document == null || !_formKey.currentState!.validate()) return;
    final purpose = Purpose(
      _recipient,
      _language,
      _recipient == Recipient.custom ? _customText.text.trim() : null,
    );
    FocusScope.of(context).unfocus();
    List<DetectedField> fields = [];
    if (!manual) {
      setState(() => _busy = 'Detecting fields on your device…');
      try {
        fields =
            _detected ?? await createFieldDetector().detect('', document.bytes);
        if (fields.isNotEmpty) _detected = fields;
      } catch (_) {
        // A missing OCR engine still allows review with the manual box tool.
      } finally {
        if (mounted) setState(() => _busy = null);
      }
    }
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ReviewScreen(
          document: document,
          initialFields: fields,
          purpose: purpose,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final document = _document;
    final ready = _busy == null;
    final showCamera = switch (defaultTargetPlatform) {
      TargetPlatform.android || TargetPlatform.iOS => true,
      _ => false,
    };

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: Workspace.appBar(),
      body: Workspace(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const StepHeader(current: 0),
            const SizedBox(height: WorkspaceStyle.sectionGap),
            Text('Prepare a safe copy', style: theme.textTheme.headlineMedium),
            const SizedBox(height: 6),
            Text(
              'Choose a document and decide who needs to see it.',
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
                    Text('Document image', style: theme.textTheme.titleLarge),
                    const SizedBox(height: WorkspaceStyle.gap),
                    PreviewSurface(
                      child: document == null
                          ? Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 30,
                                horizontal: 10,
                              ),
                              child: Column(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(16),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: const Icon(
                                      Icons.document_scanner_outlined,
                                      size: 36,
                                      color: WorkspaceStyle.teal,
                                    ),
                                  ),
                                  const SizedBox(height: WorkspaceStyle.gap),
                                  Text(
                                    'Choose an image to begin',
                                    style: theme.textTheme.titleMedium,
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 4),
                                  const Text(
                                    'PNG or JPEG · up to 20 MB',
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                            )
                          : ConstrainedBox(
                              constraints: const BoxConstraints(maxHeight: 420),
                              child: Image.memory(
                                document.bytes,
                                fit: BoxFit.contain,
                                semanticLabel: 'Selected document',
                              ),
                            ),
                    ),
                    if (_filename case final filename?) ...[
                      const SizedBox(height: 8),
                      Text(filename, style: theme.textTheme.titleSmall),
                    ],
                    const SizedBox(height: WorkspaceStyle.gap),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (document == null)
                          FilledButton.icon(
                            onPressed: ready
                                ? () => _pick(ImageSource.gallery)
                                : null,
                            icon: const Icon(Icons.upload_outlined),
                            label: const Text('Choose image'),
                          )
                        else
                          OutlinedButton.icon(
                            onPressed: ready
                                ? () => _pick(ImageSource.gallery)
                                : null,
                            icon: const Icon(Icons.image_outlined),
                            label: const Text('Change image'),
                          ),
                        MenuAnchor(
                          menuChildren: [
                            for (final sample in _Sample.values)
                              MenuItemButton(
                                style: MenuItemButton.styleFrom(
                                  minimumSize: const Size(48, 48),
                                ),
                                onPressed: () => _sample(sample),
                                child: Text(sample.label),
                              ),
                          ],
                          builder: (context, controller, child) =>
                              OutlinedButton.icon(
                                onPressed: ready
                                    ? () => controller.isOpen
                                          ? controller.close()
                                          : controller.open()
                                    : null,
                                icon: const Icon(Icons.auto_awesome_outlined),
                                label: const Text('Try a sample'),
                              ),
                        ),
                        if (showCamera)
                          OutlinedButton.icon(
                            onPressed: ready
                                ? () => _pick(ImageSource.camera)
                                : null,
                            icon: const Icon(Icons.photo_camera_outlined),
                            label: const Text('Camera'),
                          ),
                      ],
                    ),
                    if (_error case final error?) ...[
                      const SizedBox(height: 12),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          error,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ),
                    ],
                    const SizedBox(height: WorkspaceStyle.gap),
                    const Row(
                      children: [
                        Icon(
                          Icons.lock_outline,
                          size: 18,
                          color: WorkspaceStyle.teal,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text('Your image stays on this device.'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              controls: Panel(
                frosted: true,
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Who will receive it?',
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 12),
                      RadioGroup<Recipient>(
                        groupValue: _recipient,
                        onChanged: (recipient) {
                          if (ready && recipient != null) {
                            setState(() => _recipient = recipient);
                          }
                        },
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final textScale =
                                MediaQuery.textScalerOf(context).scale(14) / 14;
                            final twoColumns =
                                constraints.maxWidth >= 350 * textScale;
                            final width = twoColumns
                                ? (constraints.maxWidth - 8) / 2
                                : constraints.maxWidth;
                            return Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final recipient in Recipient.values)
                                  SizedBox(
                                    width: width,
                                    child: Material(
                                      color: _recipient == recipient
                                          ? WorkspaceStyle.mint
                                          : Colors.white,
                                      shape: RoundedRectangleBorder(
                                        side: BorderSide(
                                          color: _recipient == recipient
                                              ? WorkspaceStyle.teal
                                              : WorkspaceStyle.line,
                                        ),
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: RadioListTile<Recipient>(
                                        value: recipient,
                                        enabled: ready,
                                        selected: _recipient == recipient,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                        ),
                                        contentPadding: const EdgeInsets.only(
                                          right: 12,
                                        ),
                                        title: Text(recipient.label),
                                      ),
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      ),
                      if (_recipient == Recipient.custom) ...[
                        const SizedBox(height: WorkspaceStyle.gap),
                        TextFormField(
                          controller: _customText,
                          enabled: ready,
                          validator: _validateCustom,
                          maxLength: 200,
                          minLines: 2,
                          maxLines: 4,
                          decoration: const InputDecoration(
                            labelText: 'Custom recipient',
                            alignLabelWithHint: true,
                            hintText:
                                'Describe the recipient without personal details',
                          ),
                        ),
                      ],
                      const SizedBox(height: WorkspaceStyle.sectionGap),
                      Text(
                        'Language for reasons',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          for (final language in DecisionLanguage.values)
                            ChoiceChip(
                              label: Text(language.label),
                              labelPadding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 7,
                              ),
                              backgroundColor: Colors.white,
                              selectedColor: WorkspaceStyle.mint,
                              selected: _language == language,
                              onSelected: ready
                                  ? (_) => setState(() => _language = language)
                                  : null,
                            ),
                        ],
                      ),
                      const SizedBox(height: WorkspaceStyle.sectionGap),
                      FilledButton.icon(
                        onPressed: document != null && ready ? _analyse : null,
                        icon: const Icon(Icons.manage_search),
                        label: const Text('Analyse document'),
                      ),
                      const SizedBox(height: 4),
                      TextButton.icon(
                        onPressed: document != null && ready
                            ? () => _analyse(manual: true)
                            : null,
                        icon: const Icon(Icons.crop_free),
                        label: const Text('Mark fields manually'),
                      ),
                      if (_busy case final status?) ...[
                        const SizedBox(height: 9),
                        const LinearProgressIndicator(),
                        const SizedBox(height: 7),
                        Semantics(
                          liveRegion: true,
                          child: Text(status, textAlign: TextAlign.center),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
