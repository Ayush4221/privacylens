import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/foundation.dart' show compute;
import 'package:image/image.dart' as img;

import '../models/decision.dart';
import '../models/detected_field.dart';
import 'document_image.dart';

class RedactionTask {
  const RedactionTask(this.document, this.fields, this.actions, this.watermark);
  final DocumentImage document;
  final List<DetectedField> fields;
  final Map<String, RedactionAction> actions;
  final String watermark;
}

Future<Uint8List> redact(RedactionTask task) => compute(_render, task);

String? maskSuffix(DetectedField field) {
  final value = field.value?.trim();
  if (value == null || value.length <= 4) return null;
  final suffix = value.substring(value.length - 4);
  return RegExp(r'^[A-Za-z0-9]{4}$').hasMatch(suffix) ? suffix : null;
}

Uint8List _render(RedactionTask task) {
  final source = img.decodePng(task.document.bytes);
  if (source == null)
    throw const FormatException('The document could not be read.');

  final factor = math.min(1.0, 1600 / math.max(source.width, source.height));
  final image = factor < 1
      ? img.copyResize(
          source,
          width: math.max(1, (source.width * factor).round()),
          height: math.max(1, (source.height * factor).round()),
        )
      : source;
  final width = math.max(image.width, 300);
  final offset = (width - image.width) ~/ 2;
  final font = width >= 660 ? img.arial24 : img.arial14;
  final lines = _wrap(task.watermark.replaceAll('—', '-'), font, width - 32);
  final lineHeight = font.lineHeight + 2;
  final canvas = img.Image(
    width: width,
    height: image.height + lines.length * lineHeight + 22,
  );
  img.fill(canvas, color: img.ColorRgb8(17, 52, 47));
  img.compositeImage(canvas, image, dstX: offset);

  final bounds = Rect.fromLTWH(
    offset.toDouble(),
    0,
    image.width.toDouble(),
    image.height.toDouble(),
  );
  final regions = <({Rect box, String? maskedText})>[];
  for (final field in task.fields) {
    final action = task.actions[field.id] ?? RedactionAction.remove;
    if (action == RedactionAction.keep) continue;
    final suffix = action == RedactionAction.mask ? maskSuffix(field) : null;
    final box = Rect.fromLTRB(
      field.box.left * image.width / task.document.width + offset,
      field.box.top * image.height / task.document.height,
      field.box.right * image.width / task.document.width + offset,
      field.box.bottom * image.height / task.document.height,
    ).inflate(4).intersect(bounds);
    if (!box.isEmpty) {
      regions.add((
        box: box,
        maskedText: suffix == null ? null : 'XXXX XXXX $suffix',
      ));
    }
  }

  // Draw removal regions last. They take precedence when boxes overlap.
  for (final region in regions.where((entry) => entry.maskedText != null)) {
    _fillRegion(canvas, region.box, img.ColorRgb8(46, 52, 51));
    if (regions.any(
      (other) => other.box != region.box && other.box.overlaps(region.box),
    )) {
      continue;
    }
    final label = region.maskedText!;
    final textFont =
        region.box.height >= img.arial24.lineHeight + 4 &&
            region.box.width >= _textWidth(label, img.arial24) + 8
        ? img.arial24
        : img.arial14;
    if (region.box.height < textFont.lineHeight + 2 ||
        region.box.width < _textWidth(label, textFont) + 8)
      continue;
    img.drawString(
      canvas,
      label,
      font: textFont,
      x: region.box.left.ceil() + 4,
      y: region.box.top.ceil() + 1,
      color: img.ColorRgb8(255, 255, 255),
    );
  }
  for (final region in regions.where((entry) => entry.maskedText == null)) {
    _fillRegion(canvas, region.box, img.ColorRgb8(0, 0, 0));
  }
  for (final (index, line) in lines.indexed) {
    img.drawString(
      canvas,
      line,
      font: font,
      x: 16,
      y: image.height + 10 + index * lineHeight,
      color: img.ColorRgb8(255, 255, 255),
    );
  }
  return img.encodePng(canvas);
}

void _fillRegion(img.Image canvas, Rect box, img.Color color) {
  img.fillRect(
    canvas,
    x1: box.left.floor(),
    y1: box.top.floor(),
    x2: box.right.ceil() - 1,
    y2: box.bottom.ceil() - 1,
    color: color,
  );
}

int _textWidth(String text, img.BitmapFont font) => text.codeUnits.fold(
  0,
  (width, code) => width + (font.characters[code]?.xAdvance ?? 0),
);

List<String> _wrap(String copy, img.BitmapFont font, int maxWidth) {
  final lines = <String>[];
  var line = '';
  for (final word in copy.split(' ')) {
    final candidate = line.isEmpty ? word : '$line $word';
    if (line.isNotEmpty && _textWidth(candidate, font) > maxWidth) {
      lines.add(line);
      line = word;
    } else {
      line = candidate;
    }
  }
  if (line.isNotEmpty) lines.add(line);
  return lines;
}
