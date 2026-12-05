import 'dart:ui';

enum FieldType {
  name('name', 'Name'),
  dateOfBirth('date_of_birth', 'Date of birth'),
  gender('gender', 'Gender'),
  aadhaar('id_number_aadhaar', 'Aadhaar number'),
  pan('id_number_pan', 'PAN'),
  address('address', 'Address'),
  phone('phone', 'Phone'),
  email('email', 'Email'),
  accountNumber('account_number', 'Account number'),
  ifsc('ifsc', 'IFSC'),
  balance('balance_amount', 'Balance'),
  salary('salary_amount', 'Salary'),
  photo('photo', 'Photo'),
  qrCode('qr_code', 'QR code'),
  other('other_text', 'Other text');

  const FieldType(this.code, this.label);
  final String code;
  final String label;

  bool get requiresKeepConfirmation => switch (this) {
    FieldType.aadhaar ||
    FieldType.accountNumber ||
    FieldType.qrCode ||
    FieldType.other => true,
    _ => false,
  };
}

class DetectedField {
  const DetectedField({
    required this.id,
    required this.type,
    required this.box,
    this.value,
    this.valueBox,
    this.maskBox,
  });

  final String id;
  final FieldType type;
  final Rect box;
  final String? value;

  /// Just the value part of the line (label such as "Name:" excluded). Only
  /// this part is blurred when the field is removed. Local only.
  final Rect? valueBox;

  /// The part to blur when masking (everything except the last 4 characters).
  /// Null means it is estimated from [valueBox] and [value]. Local only.
  final Rect? maskBox;

  /// Unclassified text that cannot carry a number or e-mail (local only).
  bool get isPlainText {
    final text = value;
    return type == FieldType.other &&
        text != null &&
        !RegExp(r'\d{3}').hasMatch(text) &&
        !text.contains('@');
  }

  Map<String, String> toJson() => {'id': id, 'type': type.code};
}
