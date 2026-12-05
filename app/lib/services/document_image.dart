import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:image/image.dart' as img;

const maxDocumentBytes = 20 * 1024 * 1024;
const _maxDocumentSide = 12000;
const _maxDocumentPixels = 32 * 1024 * 1024;

class DocumentImage {
  const DocumentImage(this.bytes, this.width, this.height);

  final Uint8List bytes;
  final int width;
  final int height;

  static Future<DocumentImage> prepare(Uint8List bytes) =>
      compute(_prepareDocument, bytes);
}

DocumentImage _prepareDocument(Uint8List bytes) {
  if (bytes.length > maxDocumentBytes) {
    throw const FormatException('Choose an image smaller than 20 MB.');
  }
  if (bytes.length < 8) {
    throw const FormatException('Choose a readable PNG or JPEG image.');
  }
  final png = img.PngDecoder();
  final img.Decoder decoder;
  if (png.isValidFile(bytes)) {
    decoder = png;
  } else if (bytes[0] == 0xff && bytes[1] == 0xd8) {
    decoder = img.JpegDecoder();
  } else {
    throw const FormatException('Choose a readable PNG or JPEG image.');
  }
  img.DecodeInfo? info;
  try {
    info = decoder.startDecode(bytes);
  } catch (_) {
    throw const FormatException('Choose a readable PNG or JPEG image.');
  }
  if (info == null ||
      info.width < 1 ||
      info.height < 1 ||
      info.numFrames != 1) {
    throw const FormatException('Choose a single-frame PNG or JPEG image.');
  }
  if (info.width > _maxDocumentSide ||
      info.height > _maxDocumentSide ||
      info.width * info.height > _maxDocumentPixels) {
    throw const FormatException(
      'This image is too large. Choose a smaller copy.',
    );
  }
  img.Image? decoded;
  try {
    decoded = decoder.decodeFrame(0);
  } catch (_) {
    throw const FormatException('Choose a readable PNG or JPEG image.');
  }
  if (decoded == null)
    throw const FormatException('Choose a readable PNG or JPEG image.');
  var image = img.bakeOrientation(decoded);
  if (image.width > 1600 || image.height > 1600) {
    image = img.copyResize(
      image,
      width: image.width >= image.height ? 1600 : null,
      height: image.height > image.width ? 1600 : null,
      interpolation: img.Interpolation.average,
    );
  }
  final canvas = img.Image(width: image.width, height: image.height);
  img.fill(canvas, color: img.ColorRgb8(255, 255, 255));
  img.compositeImage(canvas, image);
  return DocumentImage(img.encodePng(canvas), canvas.width, canvas.height);
}
