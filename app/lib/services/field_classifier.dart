import 'dart:ui';

import '../models/detected_field.dart';

class TextLine {
  const TextLine(this.text, this.box);
  final String text;
  final Rect box;
}

final _aadhaar = RegExp(r'\b\d{4}\s?\d{4}\s?\d{4}\b');
final _pan = RegExp(r'\b[A-Z]{5}\d{4}[A-Z]\b', caseSensitive: false);
final _dob = RegExp(
  r'\b(?:DOB|Date of Birth|Birth Date)\b|जन्म\s*(?:तारीख|तिथि|दिनांक)',
  caseSensitive: false,
);
final _date = RegExp(r'\b\d{1,4}[/.-]\d{1,2}[/.-]\d{2,4}\b');
final _gender = RegExp(
  r'\b(?:Male|Female|Gender)\b|पुरुष|महिला|स्त्री',
  caseSensitive: false,
);
final _name = RegExp(
  r'^(?:(?:Account Holder|Employee)\s+)?Name\b[:\s]*|^(?:नाव|नाम)\s*[:：]?\s*',
  caseSensitive: false,
);
final _address = RegExp(
  r'^(?:Address\b|पत्ता|पता)\s*[:：]?\s*',
  caseSensitive: false,
);
final _pin = RegExp(r'\b\d{6}\b');
final _phone = RegExp(r'\b[6-9]\d{9}\b');
final _email = RegExp(r'[^\s@]+@[^\s@]+\.[^\s@]+');
final _account = RegExp(r'\bAccount\b|\bA\s*/\s*c\b', caseSensitive: false);
final _accountNumber = RegExp(r'\b\d{9,18}\b');
final _ifsc = RegExp(r'\b[A-Z]{4}0[A-Z0-9]{6}\b', caseSensitive: false);
final _balance = RegExp(r'\b(?:Closing\s+)?Balance\b', caseSensitive: false);
final _salary = RegExp(
  r'\b(?:Net\s+Pay|Gross(?:\s+Pay)?|Salary)\b',
  caseSensitive: false,
);
final _amount = RegExp(r'\d[\d,]*(?:\.\d{2})?');
final _idHeader = RegExp(
  r'GOVERNMENT OF INDIA|IDENTITY CARD|AADHAAR',
  caseSensitive: false,
);
final _candidateName = RegExp(
  r"^[A-Z][A-Za-z.'-]+(?:\s+[A-Z][A-Za-z.'-]+){1,4}$",
);

List<DetectedField> classifyLines(List<TextLine> rawLines) {
  final lines = rawLines.where((line) => line.text.trim().isNotEmpty).toList();
  final fields = <DetectedField>[];
  var belowIdHeader = false;
  var hasName = false;

  void add(FieldType type, Rect box, [String? value]) {
    fields.add(DetectedField(id: '', type: type, box: box, value: value));
  }

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final text = line.text.trim();
    final nameLabel = _name.firstMatch(text);
    final addressLabel = _address.firstMatch(text);

    if (addressLabel != null) {
      var box = line.box;
      var tail = text;
      for (var count = 0; count < 3 && i + 1 < lines.length; count++) {
        if (_pin.hasMatch(tail) ||
            !_addressContinuation(lines[i], lines[i + 1]))
          break;
        final next = lines[++i];
        tail = next.text.trim();
        box = box.expandToInclude(next.box);
      }
      add(FieldType.address, box);
    } else if (nameLabel != null) {
      var box = line.box;
      if (text.substring(nameLabel.end).trim().isEmpty &&
          i + 1 < lines.length &&
          _candidateName.hasMatch(lines[i + 1].text.trim())) {
        box = box.expandToInclude(lines[++i].box);
      }
      add(FieldType.name, box);
      hasName = true;
    } else if (_dob.hasMatch(text)) {
      var box = line.box;
      if (!_date.hasMatch(text) &&
          i + 1 < lines.length &&
          _date.hasMatch(lines[i + 1].text.trim())) {
        box = box.expandToInclude(lines[++i].box);
      }
      add(FieldType.dateOfBirth, box);
    } else {
      final data = _classifyValue(text);
      if (data != null) {
        add(data.$1, line.box, data.$2);
      } else if (_pin.hasMatch(text)) {
        add(FieldType.address, line.box);
      } else if (belowIdHeader && !hasName && _candidateName.hasMatch(text)) {
        add(FieldType.name, line.box);
        hasName = true;
      } else {
        add(FieldType.other, line.box, text);
      }
    }
    if (_idHeader.hasMatch(text)) belowIdHeader = true;
  }
  return fields;
}

bool _addressContinuation(TextLine previous, TextLine next) {
  final text = next.text.trim();
  final aligned = (next.box.left - previous.box.left).abs() < 100;
  final verticalGap = next.box.top - previous.box.bottom;
  return aligned &&
      verticalGap >= -4 &&
      verticalGap <= previous.box.height * 1.6 &&
      !_dob.hasMatch(text) &&
      !_gender.hasMatch(text) &&
      !_name.hasMatch(text) &&
      _classifyValue(text) == null;
}

(FieldType, String?)? _classifyValue(String text) {
  final account = _account.hasMatch(text)
      ? _accountNumber.firstMatch(text)
      : null;
  if (account != null) return (FieldType.accountNumber, account.group(0));
  final aadhaar = _aadhaar.firstMatch(text);
  if (aadhaar != null)
    return (FieldType.aadhaar, aadhaar.group(0)?.replaceAll(RegExp(r'\s'), ''));
  final pan = _pan.firstMatch(text);
  if (pan != null) return (FieldType.pan, pan.group(0));
  final ifsc = _ifsc.firstMatch(text);
  if (ifsc != null) return (FieldType.ifsc, ifsc.group(0));
  final email = _email.firstMatch(text);
  if (email != null) return (FieldType.email, email.group(0));
  final phone = _phone.firstMatch(text);
  if (phone != null) return (FieldType.phone, phone.group(0));
  if (_gender.hasMatch(text)) return (FieldType.gender, null);
  if (_balance.hasMatch(text) && _amount.hasMatch(text))
    return (FieldType.balance, null);
  if (_salary.hasMatch(text) && _amount.hasMatch(text))
    return (FieldType.salary, null);
  return null;
}

List<DetectedField> limitFields(Iterable<DetectedField> fields) {
  final all = fields.where((field) => !field.box.isEmpty);
  return [
    ...all.where((field) => field.type != FieldType.other),
    ...all.where((field) => field.type == FieldType.other),
  ].take(40).indexed.map((entry) {
    final (index, field) = entry;
    final number = index + 1;
    return DetectedField(
      id: 'f$number',
      type: field.type,
      box: field.box,
      value: field.value,
    );
  }).toList();
}

String guessDocumentType(List<DetectedField> fields) {
  final types = fields.map((field) => field.type).toSet();
  if (types.contains(FieldType.salary)) return 'payslip';
  if (types.contains(FieldType.ifsc) || types.contains(FieldType.balance)) {
    return 'bank_statement';
  }
  if (types.contains(FieldType.aadhaar) || types.contains(FieldType.pan))
    return 'id_card';
  return 'unknown';
}
