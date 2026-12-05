import 'dart:io';
import 'dart:typed_data';

import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart'
    as barcode;
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart'
    as face;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart'
    as ocr;

import '../models/detected_field.dart';
import 'field_classifier.dart';
import 'field_detector.dart';

FieldDetector createFieldDetector() => MlKitFieldDetector();

class MlKitFieldDetector implements FieldDetector {
  @override
  Future<List<DetectedField>> detect(String path, Uint8List bytes) async {
    final directory = await Directory.systemTemp.createTemp('privacylens-');
    try {
      final file = await File(
        [directory.path, 'document.png'].join(Platform.pathSeparator),
      ).writeAsBytes(bytes);
      final input = ocr.InputImage.fromFilePath(file.path);
      final results = await Future.wait([
        _attempt(() => _faces(input)),
        _attempt(() => _barcodes(input)),
        _attempt(() => _recognizeText(input)),
      ]);
      return limitFields(results.expand((fields) => fields));
    } finally {
      await directory.delete(recursive: true);
    }
  }

  Future<List<DetectedField>> _attempt(
    Future<List<DetectedField>> Function() detect,
  ) async {
    try {
      return await detect();
    } on Exception {
      return [];
    }
  }

  Future<List<DetectedField>> _recognizeText(ocr.InputImage input) async {
    final reader = ocr.TextRecognizer(script: ocr.TextRecognitionScript.latin);
    try {
      final recognized = await reader.processImage(input);
      return classifyLines([
        for (final block in recognized.blocks)
          for (final line in block.lines)
            TextLine(line.text, line.boundingBox, [
              for (final word in line.elements)
                TextWord(word.text, word.boundingBox),
            ]),
      ]);
    } finally {
      await reader.close();
    }
  }

  Future<List<DetectedField>> _faces(ocr.InputImage input) async {
    final detector = face.FaceDetector(options: face.FaceDetectorOptions());
    try {
      final faces = await detector.processImage(input);
      return [
        for (final match in faces)
          DetectedField(
            id: '',
            type: FieldType.photo,
            box: match.boundingBox.inflate(match.boundingBox.longestSide * .15),
          ),
      ];
    } finally {
      await detector.close();
    }
  }

  Future<List<DetectedField>> _barcodes(ocr.InputImage input) async {
    final scanner = barcode.BarcodeScanner();
    try {
      final barcodes = await scanner.processImage(input);
      return [
        for (final match in barcodes)
          DetectedField(id: '', type: FieldType.qrCode, box: match.boundingBox),
      ];
    } finally {
      await scanner.close();
    }
  }
}
