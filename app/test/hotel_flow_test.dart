import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:privacylens/models/decision.dart';
import 'package:privacylens/models/detected_field.dart';
import 'package:privacylens/models/purpose.dart';
import 'package:privacylens/services/document_image.dart';
import 'package:privacylens/services/field_classifier.dart';
import 'package:privacylens/services/recipient_requirements.dart';
import 'package:privacylens/services/redactor.dart';

TextLine _line(String text, double top) =>
    TextLine(text, Rect.fromLTWH(50, top, 400, 36));

void main() {
  // OCR lines in the order the synthetic sample ID card produces them.
  final lines = [
    _line('GOVERNMENT OF INDIA (SAMPLE)', 30),
    _line('Name: Priya Demo', 180),
    _line('Date of Birth: 11/02/1994', 235),
    _line('Gender: Female', 290),
    _line('Address: 8 Sample Lane', 360),
    _line('Demo Nagar, Pune 000001', 410),
    _line('Aadhaar number (sample)', 520),
    _line('0000 1111 2222', 558),
  ];

  test('sample ID is classified and Aadhaar keeps its last 4 digits', () {
    final fields = classifyLines(lines);
    final types = fields.map((f) => f.type).toList();
    expect(types, contains(FieldType.name));
    expect(types, contains(FieldType.address));
    final aadhaar = fields.firstWhere((f) => f.type == FieldType.aadhaar);
    expect(maskSuffix(aadhaar), '2222');
    final header = fields.first;
    expect(header.type, FieldType.other);
    expect(header.isPlainText, isTrue);
  });

  test(
    'hotel defaults satisfy the hotel check (Aadhaar last 4, photo, address)',
    () {
      final fields = [
        ...classifyLines(lines),
        const DetectedField(
          id: 'p',
          type: FieldType.photo,
          box: Rect.fromLTWH(780, 170, 200, 200),
        ),
      ];
      const hotel = {
        FieldType.name: RedactionAction.keep,
        FieldType.photo: RedactionAction.keep,
        FieldType.address: RedactionAction.keep,
        FieldType.aadhaar: RedactionAction.mask,
      };
      RedactionAction action(DetectedField f) =>
          hotel[f.type] ?? RedactionAction.remove;
      final results = checkRecipient(Recipient.hotel, fields, action);
      expect(results.every((r) => r.passes), isTrue);

      // Hiding the Aadhaar number entirely must be flagged for a hotel.
      final hidden = checkRecipient(
        Recipient.hotel,
        fields,
        (f) => f.type == FieldType.aadhaar ? RedactionAction.remove : action(f),
      );
      expect(hidden.where((r) => !r.passes).single.status, CheckStatus.hidden);
    },
  );

  test('Aadhaar label survives a touching neighbour line', () async {
    final source = img.Image(width: 600, height: 160);
    img.fill(source, color: img.ColorRgb8(255, 255, 255));
    final document = await DocumentImage.prepare(img.encodePng(source));
    // Caption line right above the number: padded boxes touch, cores do not.
    const caption = DetectedField(
      id: 'f1',
      type: FieldType.other,
      box: Rect.fromLTWH(20, 20, 300, 30),
    );
    const number = DetectedField(
      id: 'f2',
      type: FieldType.aadhaar,
      box: Rect.fromLTWH(20, 56, 320, 40),
      value: '000011112222',
    );
    final out = await redact(
      RedactionTask(
        document,
        const [caption, number],
        const {'f1': RedactionAction.remove, 'f2': RedactionAction.mask},
        'For hotel check-in only',
      ),
    );
    final png = img.decodePng(out)!;
    // The dark label plate sits at the left edge of the Aadhaar box.
    final p = png.getPixel(18, 76);
    expect(p.r, lessThan(80));
    expect(p.g, lessThan(80));
  });
}
