import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/foundation.dart' show compute;
import 'package:image/image.dart' as img;

import '../models/decision.dart';
import '../models/detected_field.dart';
import 'document_image.dart';

class RedactionTask {
  const RedactionTask(
    this.document,
    this.fields,
    this.actions,
    this.watermark, [
    this.visibleLast = const {},
  ]);
  final DocumentImage document;
  final List<DetectedField> fields;
  final Map<String, RedactionAction> actions;
  final String watermark;

  /// Per field id: trailing characters left visible when masking (default 4).
  final Map<String, int> visibleLast;
}

Future<Uint8List> redact(RedactionTask task) => compute(_render, task);

String? maskSuffix(DetectedField field, [int visible = 4]) {
  final value = field.value?.trim();
  if (value == null || visible <= 0 || value.length <= visible) return null;
  final suffix = value.substring(value.length - visible);
  return RegExp('^[A-Za-z0-9]{$visible}\$').hasMatch(suffix) ? suffix : null;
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
  img.fill(canvas, color: img.ColorRgb8(238, 242, 241));
  img.compositeImage(canvas, image, dstX: offset);

  final bounds = Rect.fromLTWH(
    offset.toDouble(),
    0,
    image.width.toDouble(),
    image.height.toDouble(),
  );
  Rect scaled(Rect box) => Rect.fromLTRB(
    box.left * image.width / task.document.width + offset,
    box.top * image.height / task.document.height,
    box.right * image.width / task.document.width + offset,
    box.bottom * image.height / task.document.height,
  );

  // Blur only the sensitive segment of each field, so the rest of the document
  // keeps its original pixels and does not look edited:
  //  - remove: the value only (a label such as "Name:" stays readable)
  //  - mask: everything except the last 4 characters
  for (final field in task.fields) {
    final action = task.actions[field.id] ?? RedactionAction.remove;
    if (action == RedactionAction.keep) continue;
    final value = field.valueBox ?? field.box;
    var target = value;
    final visible = task.visibleLast[field.id] ?? 4;
    if (action == RedactionAction.mask && maskSuffix(field, visible) != null) {
      target = field.maskBox != null && visible == 4
          ? field.maskBox!
          : _hiddenPart(value, field.value!.trim(), visible);
    }
    final box = scaled(target).inflate(2).intersect(bounds);
    if (!box.isEmpty) _blurRegion(canvas, box);
  }
  for (final (index, line) in lines.indexed) {
    img.drawString(
      canvas,
      line,
      font: font,
      x: 16,
      y: image.height + 10 + index * lineHeight,
      color: img.ColorRgb8(70, 84, 82),
    );
  }
  return img.encodePng(canvas);
}

/// Left part of [box] that covers all but the last 4 characters of [text],
/// estimated from the character count when OCR gave no word boxes.
Rect _hiddenPart(Rect box, String text, int visible) {
  final fraction = (text.length - visible) / text.length;
  return Rect.fromLTRB(
    box.left,
    box.top,
    box.left + box.width * fraction,
    box.bottom,
  );
}

// Strong pixelation first (blocks bigger than a letter), then a Gaussian blur
// for a soft look. Pixelation is what makes the text unrecoverable.
void _blurRegion(img.Image canvas, Rect box) {
  final x = box.left.floor();
  final y = box.top.floor();
  final w = math.min(box.right.ceil(), canvas.width) - x;
  final h = math.min(box.bottom.ceil(), canvas.height) - y;
  if (w < 2 || h < 2) return;
  var region = img.copyCrop(canvas, x: x, y: y, width: w, height: h);
  final block = math.max(8, math.min(w, h) ~/ 3);
  region = img.pixelate(region, size: block, mode: img.PixelateMode.average);
  region = img.gaussianBlur(region, radius: math.max(4, block ~/ 2));
  img.compositeImage(canvas, region, dstX: x, dstY: y);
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
