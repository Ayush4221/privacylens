import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:privacylens/models/detected_field.dart';

void main() {
  test('field serialization excludes the OCR value and coordinates', () {
    const field = DetectedField(
      id: 'f7',
      type: FieldType.aadhaar,
      box: Rect.fromLTWH(1, 2, 100, 30),
      value: '0000 1111 2222',
    );
    expect(field.toJson(), {'id': 'f7', 'type': 'id_number_aadhaar'});
  });
}
