import 'dart:math' as math;

import 'package:flutter/gestures.dart';
// Use the SDK's bundled Material API for compatibility with older Flutter SDKs.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../models/decision.dart';
import '../models/detected_field.dart';
import '../services/document_image.dart';
import 'workspace.dart';

class DocumentCanvas extends StatefulWidget {
  const DocumentCanvas({
    required this.document,
    required this.fields,
    required this.actions,
    required this.drawing,
    required this.onDrawn,
    required this.onFieldTap,
    super.key,
  });

  final DocumentImage document;
  final List<DetectedField> fields;
  final Map<String, RedactionAction> actions;
  final bool drawing;
  final ValueChanged<Rect> onDrawn;
  final ValueChanged<DetectedField> onFieldTap;

  @override
  State<DocumentCanvas> createState() => _DocumentCanvasState();
}

class _DocumentCanvasState extends State<DocumentCanvas> {
  Offset? _start;
  Offset? _end;

  void _clear() => setState(() {
    _start = null;
    _end = null;
  });

  @override
  void didUpdateWidget(covariant DocumentCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.drawing) {
      _start = null;
      _end = null;
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final document = widget.document;
      final scale = math.min(
        constraints.maxWidth / document.width,
        530 / document.height,
      );
      final size = Size(document.width * scale, document.height * scale);
      final selected = _start != null && _end != null && widget.drawing
          ? Rect.fromPoints(_start!, _end!)
          : null;
      Offset bound(Offset point) => Offset(
        point.dx.clamp(0, size.width).toDouble(),
        point.dy.clamp(0, size.height).toDouble(),
      );

      return Center(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: MouseRegion(
            cursor: widget.drawing
                ? SystemMouseCursors.precise
                : SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              dragStartBehavior: DragStartBehavior.down,
              onTapUp: widget.drawing
                  ? null
                  : (event) {
                      final point = event.localPosition / scale;
                      DetectedField? hit;
                      for (final field in widget.fields.reversed) {
                        if (!field.box.contains(point)) continue;
                        final previous = hit;
                        if (previous == null ||
                            field.box.width * field.box.height <
                                previous.box.width * previous.box.height) {
                          hit = field;
                        }
                      }
                      if (hit != null) widget.onFieldTap(hit);
                    },
              onPanStart: widget.drawing
                  ? (event) => setState(() {
                      _start = bound(event.localPosition);
                      _end = _start;
                    })
                  : null,
              onPanUpdate: widget.drawing
                  ? (event) => setState(() => _end = bound(event.localPosition))
                  : null,
              onPanCancel: widget.drawing ? _clear : null,
              onPanEnd: widget.drawing
                  ? (_) {
                      final start = _start;
                      final end = _end;
                      _clear();
                      if (start == null || end == null) return;
                      final box = Rect.fromPoints(start, end);
                      if (box.width >= 6 && box.height >= 6) {
                        widget.onDrawn(
                          Rect.fromPoints(
                            box.topLeft / scale,
                            box.bottomRight / scale,
                          ),
                        );
                      }
                    }
                  : null,
              child: SizedBox.fromSize(
                size: size,
                child: CustomPaint(
                  foregroundPainter: _FieldsPainter(
                    fields: widget.fields,
                    actions: widget.actions,
                    scale: scale,
                    selection: selected,
                  ),
                  child: Image.memory(
                    document.bytes,
                    fit: BoxFit.fill,
                    semanticLabel: 'Document under review',
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _FieldsPainter extends CustomPainter {
  const _FieldsPainter({
    required this.fields,
    required this.actions,
    required this.scale,
    this.selection,
  });
  final List<DetectedField> fields;
  final Map<String, RedactionAction> actions;
  final double scale;
  final Rect? selection;

  @override
  void paint(Canvas canvas, Size size) {
    void outline(Rect box, Color color, {double opacity = .12}) {
      canvas.drawRect(box, Paint()..color = color.withValues(alpha: opacity));
      canvas.drawRect(
        box,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8
          ..color = color,
      );
    }

    for (final field in fields) {
      final action = actions[field.id] ?? RedactionAction.remove;
      final box = Rect.fromPoints(
        field.box.topLeft * scale,
        field.box.bottomRight * scale,
      );
      outline(box, actionColor(action));
    }
    if (selection case final draft?) {
      outline(draft, const Color(0xff007e73), opacity: .30);
    }
  }

  @override
  bool shouldRepaint(_FieldsPainter oldDelegate) =>
      oldDelegate.fields != fields ||
      oldDelegate.actions != actions ||
      oldDelegate.scale != scale ||
      oldDelegate.selection != selection;
}
