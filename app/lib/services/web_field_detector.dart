import 'dart:js_interop';
import 'dart:typed_data';
import 'dart:ui';

import '../models/detected_field.dart';
import 'field_classifier.dart';
import 'field_detector.dart';

@JS('privacyLensRecognize')
external JSPromise<JSArray<_OcrLine>> _recognize(JSUint8Array bytes);

extension type _OcrLine(JSObject _) implements JSObject {
  external String get text;
  external double get x0;
  external double get y0;
  external double get x1;
  external double get y1;
  external JSArray<_OcrWord>? get words;
}

extension type _OcrWord(JSObject _) implements JSObject {
  external String get text;
  external double get x0;
  external double get y0;
  external double get x1;
  external double get y1;
}

FieldDetector createFieldDetector() => WebFieldDetector();

class WebFieldDetector implements FieldDetector {
  @override
  Future<List<DetectedField>> detect(String path, Uint8List bytes) async {
    final recognized = await _recognize(
      bytes.toJS,
    ).toDart.timeout(const Duration(seconds: 22));
    return limitFields(
      classifyLines([
        for (final line in recognized.toDart)
          TextLine(
            line.text,
            Rect.fromLTRB(line.x0, line.y0, line.x1, line.y1),
            [
              for (final word in line.words?.toDart ?? const <_OcrWord>[])
                TextWord(
                  word.text,
                  Rect.fromLTRB(word.x0, word.y0, word.x1, word.y1),
                ),
            ],
          ),
      ]),
    );
  }
}
