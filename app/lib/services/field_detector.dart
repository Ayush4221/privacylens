import 'dart:typed_data';

import '../models/detected_field.dart';

abstract interface class FieldDetector {
  Future<List<DetectedField>> detect(String path, Uint8List bytes);
}
