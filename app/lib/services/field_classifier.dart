import 'dart:ui';

import '../models/detected_field.dart';

class TextWord {
  const TextWord(this.text, this.box);
  final String text;
  final Rect box;
}

class TextLine {
  const TextLine(this.text, this.box, [this.words = const []]);
  final String text;
  final Rect box;
  final List<TextWord> words;
}

Rect? _union(Iterable<TextWord> words) {
  Rect? box;
  for (final word in words) {
    box = box == null ? word.box : box.expandToInclude(word.box);
  }
  return box;
}

/// Words after the first "label:" word, i.e. the value of a labelled line.
Rect? _afterLabel(TextLine line) {
  final index = line.words.indexWhere((word) => word.text.contains(':'));
  if (index < 0 || index >= line.words.length - 1) return null;
  return _union(line.words.skip(index + 1));
}

/// Boxes for a value found in a line. [hidden] covers all words but the last
/// one, so a spaced number such as "0000 1111 2222" keeps "2222" untouched.
({Rect value, Rect? hidden})? _valueBoxes(TextLine line, String? value) {
  if (value == null) return null;
  final target = value.replaceAll(RegExp(r'\s'), '');
  final words = line.words;
  for (var start = 0; start < words.length; start++) {
    var joined = '';
    for (var end = start; end < words.length; end++) {
      joined += words[end].text.replaceAll(RegExp(r'\s'), '');
      if (joined == target) {
        final all = _union(words.sublist(start, end + 1))!;
        final hidden = end > start && words[end].text.trim().length >= 4
            ? _union(words.sublist(start, end))
            : null;
        return (value: all, hidden: hidden);
      }
      if (joined.length >= target.length) break;
    }
  }
  return null;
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

  void add(
    FieldType type,
    Rect box, [
    String? value,
    Rect? valueBox,
    Rect? maskBox,
  ]) {
    fields.add(
      DetectedField(
        id: '',
        type: type,
        box: box,
        value: value,
        valueBox: valueBox,
        maskBox: maskBox,
      ),
    );
  }

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final text = line.text.trim();
    final nameLabel = _name.firstMatch(text);
    final addressLabel = _address.firstMatch(text);

    if (addressLabel != null) {
      var box = line.box;
      var valueBox = _afterLabel(line) ?? line.box;
      var tail = text;
      for (var count = 0; count < 3 && i + 1 < lines.length; count++) {
        if (_pin.hasMatch(tail) ||
            !_addressContinuation(lines[i], lines[i + 1]))
          break;
        final next = lines[++i];
        tail = next.text.trim();
        box = box.expandToInclude(next.box);
        valueBox = valueBox.expandToInclude(next.box);
      }
      add(FieldType.address, box, null, valueBox);
    } else if (nameLabel != null) {
      var box = line.box;
      var valueBox = _afterLabel(line);
      if (text.substring(nameLabel.end).trim().isEmpty &&
          i + 1 < lines.length &&
          _candidateName.hasMatch(lines[i + 1].text.trim())) {
        valueBox = lines[++i].box;
        box = box.expandToInclude(valueBox);
      }
      add(FieldType.name, box, null, valueBox);
      hasName = true;
    } else if (_dob.hasMatch(text)) {
      var box = line.box;
      var valueBox = _afterLabel(line);
      if (!_date.hasMatch(text) &&
          i + 1 < lines.length &&
          _date.hasMatch(lines[i + 1].text.trim())) {
        valueBox = lines[++i].box;
        box = box.expandToInclude(valueBox);
      }
      add(FieldType.dateOfBirth, box, null, valueBox);
    } else {
      final data = _classifyValue(text);
      if (data != null) {
        final boxes = _valueBoxes(line, data.$2);
        final labelled = data.$2 == null ? _afterLabel(line) : null;
        add(
          data.$1,
          line.box,
          data.$2,
          boxes?.value ?? labelled,
          boxes?.hidden,
        );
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
  if (aadhaar != null) return (FieldType.aadhaar, aadhaar.group(0));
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
      valueBox: field.valueBox,
      maskBox: field.maskBox,
    );
  }).toList();
}

final _panCardText = RegExp(
  r'INCOME\s*TAX\s*DEPARTMENT|PERMANENT\s*ACCOUNT\s*NUMBER',
  caseSensitive: false,
);
final _aadhaarCardText = RegExp(
  r'AADHAAR|UNIQUE\s*IDENTIFICATION|आधार',
  caseSensitive: false,
);

/// Guesses the document type on the device from headings and field types.
/// Only the resulting type name is sent to the server, never the text.
String guessDocumentType(List<DetectedField> fields) {
  final types = fields.map((field) => field.type).toSet();
  if (types.contains(FieldType.salary)) return 'payslip';
  if (types.contains(FieldType.ifsc) || types.contains(FieldType.balance)) {
    return 'bank_statement';
  }
  final text = fields
      .where((field) => field.type == FieldType.other)
      .map((field) => field.value ?? '')
      .join(' ');
  final hasAadhaar =
      types.contains(FieldType.aadhaar) || _aadhaarCardText.hasMatch(text);
  final hasPan = types.contains(FieldType.pan) || _panCardText.hasMatch(text);
  if (hasAadhaar && hasPan) return 'id_card';
  if (hasPan) return 'pan_card';
  if (hasAadhaar) return 'aadhaar_card';
  return 'unknown';
}
