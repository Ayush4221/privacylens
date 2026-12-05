import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
// Use the SDK's bundled Material API for compatibility with older Flutter SDKs.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../services/android_export.dart'
    if (dart.library.js_interop) '../services/web_export.dart';
import '../widgets/workspace.dart';

class ResultScreen extends StatefulWidget {
  const ResultScreen({required this.bytes, required this.watermark, super.key});
  final Uint8List bytes;
  final String watermark;

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  late final _filename =
      'privacylens-' +
      DateTime.now().millisecondsSinceEpoch.toString() +
      '.png';
  late final _canShare = canSharePng();
  bool _exporting = false;

  Future<void> _export(
    BuildContext buttonContext, {
    required bool share,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final renderBox = buttonContext.findRenderObject() as RenderBox?;
    final origin = renderBox == null
        ? null
        : renderBox.localToGlobal(Offset.zero) & renderBox.size;
    setState(() => _exporting = true);
    try {
      if (share) {
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile.fromData(widget.bytes, mimeType: 'image/png')],
            fileNameOverrides: [_filename],
            sharePositionOrigin: origin,
          ),
        );
      } else {
        await savePng(widget.bytes, _filename);
        if (mounted) {
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                kIsWeb
                    ? 'PNG download started.'
                    : 'Safe copy saved to your gallery.',
              ),
            ),
          );
        }
      }
    } catch (_) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              share
                  ? 'Sharing is unavailable here. Try saving the PNG.'
                  : 'Could not save the PNG.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: Workspace.appBar(),
      body: Workspace(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const StepHeader(current: 2),
            const SizedBox(height: WorkspaceStyle.sectionGap),
            Text(
              'Your safe copy is ready',
              style: theme.textTheme.headlineMedium,
            ),
            const SizedBox(height: WorkspaceStyle.sectionGap),
            WorkspaceColumns(
              preview: Panel(
                frosted: true,
                child: PreviewSurface(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 520),
                    child: InteractiveViewer(
                      maxScale: 5,
                      child: Image.memory(
                        widget.bytes,
                        fit: BoxFit.contain,
                        semanticLabel: 'Watermarked safe copy',
                      ),
                    ),
                  ),
                ),
              ),
              controls: Panel(
                frosted: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Save or share', style: theme.textTheme.titleLarge),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: WorkspaceStyle.mint,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.water_drop_outlined,
                            size: 20,
                            color: WorkspaceStyle.teal,
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: Text(widget.watermark)),
                        ],
                      ),
                    ),
                    const SizedBox(height: WorkspaceStyle.sectionGap),
                    Builder(
                      builder: (context) => FilledButton.icon(
                        onPressed: _exporting
                            ? null
                            : () => _export(context, share: false),
                        icon: const Icon(Icons.download_outlined),
                        label: Text(
                          kIsWeb ? 'Download PNG' : 'Save to gallery',
                        ),
                      ),
                    ),
                    if (_canShare) ...[
                      const SizedBox(height: 8),
                      Builder(
                        builder: (context) => OutlinedButton.icon(
                          onPressed: _exporting
                              ? null
                              : () => _export(context, share: true),
                          icon: const Icon(Icons.share_outlined),
                          label: const Text('Share PNG'),
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _exporting
                          ? null
                          : () => Navigator.of(
                              context,
                            ).popUntil((route) => route.isFirst),
                      child: const Text('Try another recipient'),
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
