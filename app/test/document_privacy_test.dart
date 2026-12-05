import 'dart:math' as math;
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:privacylens/models/decision.dart';
import 'package:privacylens/models/detected_field.dart';
import 'package:privacylens/models/purpose.dart';
import 'package:privacylens/services/decision_api.dart';
import 'package:privacylens/services/document_image.dart';
import 'package:privacylens/services/purpose_privacy.dart';
import 'package:privacylens/services/redactor.dart';

void main() {
  test(
    'recommendations are conservative for protected and unclassified fields',
    () {
      expect(
        safeRecommendation(FieldType.other, RedactionAction.keep),
        RedactionAction.remove,
      );
      expect(
        safeRecommendation(FieldType.qrCode, RedactionAction.mask),
        RedactionAction.remove,
      );
      expect(
        safeRecommendation(FieldType.aadhaar, RedactionAction.keep),
        RedactionAction.mask,
      );
      expect(
        safeRecommendation(FieldType.accountNumber, RedactionAction.keep),
        RedactionAction.mask,
      );
      expect(
        safeRecommendation(FieldType.name, RedactionAction.keep),
        RedactionAction.keep,
      );
    },
  );

  test('purpose guard flags formatted and normalized synthetic values', () {
    for (final value in [
      '00 00 11 11 22 22',
      '000-000-123',
      '０００１１１２２２',
      'ｘ＠ｙ．ｔｅｓｔ',
    ]) {
      expect(purposeMayContainPersonalData(value), isTrue);
    }
    expect(
      purposeMayContainPersonalData('Community event badge, room 2'),
      isFalse,
    );
  });

  test('preset request excludes local values and extraneous custom text', () {
    const field = DetectedField(
      id: 'f1',
      type: FieldType.name,
      box: Rect.fromLTWH(0, 0, 20, 20),
      value: 'SYNTHETIC',
    );
    final payload =
        jsonDecode(
              DecisionApi.encode(
                const Purpose(
                  Recipient.hotel,
                  DecisionLanguage.english,
                  'LOCAL_ONLY',
                ),
                [field],
              ),
            )
            as Map<String, dynamic>;
    expect((payload['purpose'] as Map)['customText'], isNull);
    expect(payload['fields'], [
      {'id': 'f1', 'type': 'name'},
    ]);
  });

  test('unsupported input and excessive dimensions are rejected', () async {
    await expectLater(
      DocumentImage.prepare(Uint8List(0)),
      throwsFormatException,
    );
    final overwide = img.encodePng(img.Image(width: 12001, height: 8));
    await expectLater(DocumentImage.prepare(overwide), throwsFormatException);
  });

  test(
    'remove and no-value mask blur the region so text is unreadable',
    () async {
      final source = img.Image(width: 360, height: 120);
      img.fill(source, color: img.ColorRgb8(255, 255, 255));
      // High-contrast stripes stand in for text inside both boxes.
      for (var x = 10; x < 140; x++) {
        if (x % 4 < 2) {
          for (var y = 10; y < 50; y++) {
            source.setPixelRgb(x, y, 0, 0, 0);
          }
        }
      }
      final document = await DocumentImage.prepare(img.encodePng(source));
      const fields = [
        DetectedField(
          id: 'f1',
          type: FieldType.qrCode,
          box: Rect.fromLTWH(10, 10, 60, 40),
        ),
        DetectedField(
          id: 'f2',
          type: FieldType.other,
          box: Rect.fromLTWH(80, 10, 60, 40),
        ),
      ];
      final output = await redact(
        RedactionTask(document, fields, const {
          'f1': RedactionAction.remove,
          'f2': RedactionAction.mask,
        }, 'For custom use only'),
      );
      final png = img.decodePng(output)!;
      for (final x0 in [10, 80]) {
        final values = [
          for (var x = x0 + 5; x < x0 + 55; x++) png.getPixel(x, 30).r.toInt(),
        ];
        final spread = values.reduce(math.max) - values.reduce(math.min);
        expect(spread, lessThan(60), reason: 'stripes must be blurred away');
      }
      expect(png.getPixel(300, 20).r, 255);
      expect(png.height, greaterThan(source.height));
    },
  );
}
