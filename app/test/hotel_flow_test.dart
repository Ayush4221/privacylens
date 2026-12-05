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

  test('labels stay readable: only the value words become the redact box', () {
    TextWord word(String t, double l, double r) =>
        TextWord(t, Rect.fromLTRB(l, 100, r, 130));
    final fields = classifyLines([
      TextLine('Name: Priya Demo', const Rect.fromLTRB(50, 100, 400, 130), [
        word('Name:', 50, 140),
        word('Priya', 150, 250),
        word('Demo', 260, 350),
      ]),
      TextLine('0000 1111 2222', const Rect.fromLTRB(50, 200, 400, 230), [
        const TextWord('0000', Rect.fromLTRB(50, 200, 130, 230)),
        const TextWord('1111', Rect.fromLTRB(150, 200, 230, 230)),
        const TextWord('2222', Rect.fromLTRB(250, 200, 330, 230)),
      ]),
    ]);
    final name = fields.firstWhere((f) => f.type == FieldType.name);
    expect(name.valueBox!.left, 150);
    final aadhaar = fields.firstWhere((f) => f.type == FieldType.aadhaar);
    expect(aadhaar.maskBox!.right, 230);
    expect(aadhaar.valueBox!.right, 330);
  });

  test(
    'masked Aadhaar blurs the first groups and leaves the last 4 untouched',
    () async {
      final source = img.Image(width: 600, height: 160);
      img.fill(source, color: img.ColorRgb8(255, 255, 255));
      // Vertical stripes stand in for digits: x 20-225 hidden, x 240-340 last 4.
      for (var x = 20; x < 340; x++) {
        if (x % 4 < 2) {
          for (var y = 56; y < 96; y++) {
            source.setPixelRgb(x, y, 0, 0, 0);
          }
        }
      }
      final document = await DocumentImage.prepare(img.encodePng(source));
      const number = DetectedField(
        id: 'f1',
        type: FieldType.aadhaar,
        box: Rect.fromLTWH(20, 56, 320, 40),
        value: '0000 1111 2222',
        valueBox: Rect.fromLTWH(20, 56, 320, 40),
        maskBox: Rect.fromLTWH(20, 56, 205, 40),
      );
      final out = await redact(
        RedactionTask(
          document,
          const [number],
          const {'f1': RedactionAction.mask},
          'For hotel check-in only',
        ),
      );
      final png = img.decodePng(out)!;
      num spread(int from, int to) {
        final values = [
          for (var x = from; x < to; x++) png.getPixel(x, 76).r.toInt(),
        ];
        return values.reduce((a, b) => a > b ? a : b) -
            values.reduce((a, b) => a < b ? a : b);
      }

      expect(
        spread(40, 200),
        lessThan(60),
        reason: 'hidden groups are blurred',
      );
      expect(spread(250, 330), 255, reason: 'last 4 keep original pixels');
    },
  );

  test('estimates the hidden part when OCR gives no word boxes', () async {
    final source = img.Image(width: 600, height: 160);
    img.fill(source, color: img.ColorRgb8(255, 255, 255));
    for (var x = 20; x < 440; x++) {
      if (x % 4 < 2) {
        for (var y = 56; y < 96; y++) {
          source.setPixelRgb(x, y, 0, 0, 0);
        }
      }
    }
    final document = await DocumentImage.prepare(img.encodePng(source));
    const number = DetectedField(
      id: 'f1',
      type: FieldType.accountNumber,
      box: Rect.fromLTWH(20, 56, 420, 40),
      value: '123456789012',
    );
    final out = await redact(
      RedactionTask(
        document,
        const [number],
        const {'f1': RedactionAction.mask},
        'For hotel check-in only',
      ),
    );
    final png = img.decodePng(out)!;
    final tail = [
      for (var x = 400; x < 436; x++) png.getPixel(x, 76).r.toInt(),
    ];
    expect(tail.reduce((a, b) => a > b ? a : b), 255);
    expect(png.getPixel(60, 76).r, greaterThan(40));
  });

  test('document type is detected for a PAN card and an Aadhaar card', () {
    final pan = classifyLines([
      _line('INCOME TAX DEPARTMENT', 20),
      _line('Permanent Account Number', 80),
      _line('ABCDE1234F', 120),
      _line('Name: Priya Demo', 180),
    ]);
    expect(guessDocumentType(pan), 'pan_card');
    expect(guessDocumentType(classifyLines(lines)), 'aadhaar_card');
    expect(guessDocumentType(const []), 'unknown');
  });

  test('decision visibleLast is parsed, bounded and defaults to 4', () {
    Decision parse(Map<String, dynamic> extra) => Decision.fromJson({
      'id': 'f1',
      'action': 'mask',
      'reason': 'r',
      'reasonLocal': 'r',
      ...extra,
    });
    expect(parse({}).visibleLast, 4);
    expect(parse({'visibleLast': 2}).visibleLast, 2);
    expect(parse({'visibleLast': 9}).visibleLast, 4);
    const field = DetectedField(
      id: 'f1',
      type: FieldType.pan,
      box: Rect.fromLTWH(0, 0, 100, 20),
      value: 'ABCDE1234F',
    );
    expect(maskSuffix(field, 2), '4F');
    expect(maskSuffix(field, 0), isNull);
  });
}
