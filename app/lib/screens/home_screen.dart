import 'dart:typed_data';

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
  int _step = 0;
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
    final colors = theme.colorScheme;
    final document = _document;
    final ready = _busy == null;

    return Scaffold(
      appBar: Workspace.appBar(),
      body: Workspace(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            StepHeader(current: _step),
            Text(
              'Share a purpose-limited copy',
              style: theme.textTheme.headlineMedium?.copyWith(
                color: const Color(0xff183531),
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _step == 0
                  ? 'Step 1: pick the document image. It stays on this device.'
                  : 'Step 2: say who will receive it. Only field types are analysed.',
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 24),
            if (_step == 0)
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _filename ?? 'Document image',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    Container(
                      constraints: const BoxConstraints(minHeight: 210),
                      decoration: BoxDecoration(
                        color: const Color(0xffe8f2ee),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: document == null
                          ? const Center(
                              child: Padding(
                                padding: EdgeInsets.all(24),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.document_scanner_outlined,
                                      size: 52,
                                      color: Color(0xff096357),
                                    ),
                                    SizedBox(height: 12),
                                    Text('Choose a PNG or JPEG up to 20 MB.'),
                                  ],
                                ),
                              ),
                            )
                          : ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxHeight: 430,
                                ),
                                child: Image.memory(
                                  document.bytes,
                                  fit: BoxFit.contain,
                                  semanticLabel: 'Selected document',
                                ),
                              ),
                            ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: ready
                              ? () => _pick(ImageSource.gallery)
                              : null,
                          icon: const Icon(Icons.image_outlined),
                          label: Text(
                            document == null ? 'Choose image' : 'Change image',
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: ready
                              ? () => _pick(ImageSource.camera)
                              : null,
                          icon: const Icon(Icons.photo_camera_outlined),
                          label: const Text('Camera'),
                        ),
                        PopupMenuButton<_Sample>(
                          enabled: ready,
                          tooltip: 'Choose a synthetic sample',
                          onSelected: _sample,
                          itemBuilder: (_) => [
                            for (final sample in _Sample.values)
                              PopupMenuItem(
                                value: sample,
                                child: Text(sample.label),
                              ),
                          ],
                          child: const Padding(
                            padding: EdgeInsets.symmetric(
                              vertical: 13,
                              horizontal: 9,
                            ),
                            child: Text('Try a sample'),
                          ),
                        ),
                      ],
                    ),
                    if (_error case final error?) ...[
                      const SizedBox(height: 12),
                      Text(error, style: TextStyle(color: colors.error)),
                    ],
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: document != null && ready
                          ? () => setState(() => _step = 1)
                          : null,
                      icon: const Icon(Icons.arrow_forward),
                      label: const Text("Next: choose recipient"),
                    ),
                  ],
                ),
              ),
            if (_step == 1)
              Panel(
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
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          for (final recipient in Recipient.values)
                            ChoiceChip(
                              label: Text(recipient.label),
                              selected: _recipient == recipient,
                              onSelected: ready
                                  ? (_) =>
                                        setState(() => _recipient = recipient)
                                  : null,
                            ),
                        ],
                      ),
                      if (_recipient == Recipient.custom) ...[
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _customText,
                          enabled: ready,
                          validator: _validateCustom,
                          maxLength: 200,
                          maxLines: 2,
                          decoration: const InputDecoration(
                            labelText: 'Custom recipient',
                            hintText:
                                'Describe the recipient - no personal details',
                          ),
                        ),
                      ],
                      const SizedBox(height: 24),
                      Text(
                        'Language for reasons',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 9),
                      SegmentedButton<DecisionLanguage>(
                        showSelectedIcon: false,
                        segments: [
                          for (final language in DecisionLanguage.values)
                            ButtonSegment(
                              value: language,
                              label: Text(language.label),
                            ),
                        ],
                        selected: {_language},
                        onSelectionChanged: ready
                            ? (language) =>
                                  setState(() => _language = language.single)
                            : null,
                      ),
                      const SizedBox(height: 25),
                      FilledButton.icon(
                        onPressed: document != null && ready ? _analyse : null,
                        icon: const Icon(Icons.manage_search),
                        label: const Text('Analyse document'),
                      ),
                      TextButton(
                        onPressed: document != null && ready
                            ? () => _analyse(manual: true)
                            : null,
                        child: const Text('Mark fields manually'),
                      ),
                      if (_step == 1)
                        TextButton.icon(
                          onPressed: ready
                              ? () => setState(() => _step = 0)
                              : null,
                          icon: const Icon(Icons.arrow_back),
                          label: const Text("Back to image"),
                        ),
                      if (_busy case final status?) ...[
                        const SizedBox(height: 9),
                        const LinearProgressIndicator(),
                        const SizedBox(height: 7),
                        Text(status, textAlign: TextAlign.center),
                      ],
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
