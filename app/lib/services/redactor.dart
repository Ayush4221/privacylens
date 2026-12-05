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
  final regions = <({Rect box, Rect core, String? suffix})>[];
  for (final field in task.fields) {
    final action = task.actions[field.id] ?? RedactionAction.remove;
    if (action == RedactionAction.keep) continue;
    final suffix = action == RedactionAction.mask ? maskSuffix(field) : null;
    final core = Rect.fromLTRB(
      field.box.left * image.width / task.document.width + offset,
      field.box.top * image.height / task.document.height,
      field.box.right * image.width / task.document.width + offset,
      field.box.bottom * image.height / task.document.height,
    );
    final box = core.inflate(4).intersect(bounds);
    if (!box.isEmpty) {
      regions.add((box: box, core: core, suffix: suffix));
    }
  }

  // Pixelate then blur every redacted region so the original pixels are gone.
  for (final region in regions) {
    _blurRegion(canvas, region.box);
  }
  // Masked fields keep a readable last-4 label on a dark plate over the blur.
  for (final region in regions.where((entry) => entry.suffix != null)) {
    // Only skip the label when another redacted field truly overlaps this one.
    // Neighbouring lines that merely touch after padding must not hide the
    // last 4 digits.
    if (regions.any(
      (other) => other.core != region.core && other.core.overlaps(region.core),
    )) {
      continue;
    }
    final suffix = region.suffix!;
    String? label;
    img.BitmapFont? textFont;
    for (final candidate in ['XXXX XXXX $suffix', 'XXXX $suffix', suffix]) {
      for (final font in [img.arial24, img.arial14]) {
        if (region.box.height >= font.lineHeight + 2 &&
            region.box.width >= _textWidth(candidate, font) + 8) {
          label = candidate;
          textFont = font;
          break;
        }
      }
      if (label != null) break;
    }
    if (label == null || textFont == null) continue;
    _fillRegion(
      canvas,
      Rect.fromLTWH(
        region.box.left,
        region.box.top,
        (_textWidth(label, textFont) + 8).toDouble(),
        region.box.height,
      ),
      img.ColorRgb8(46, 52, 51),
    );
    img.drawString(
      canvas,
      label,
      font: textFont,
      x: region.box.left.ceil() + 4,
      y: region.box.top.ceil() + 1,
      color: img.ColorRgb8(255, 255, 255),
    );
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
