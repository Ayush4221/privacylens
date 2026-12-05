import '../models/decision.dart';
import '../models/detected_field.dart';
import '../models/purpose.dart';

enum CheckStatus { ok, partial, hidden, missing }

class Requirement {
  const Requirement(this.label, this.types, {this.needsFull = false});

  /// Name shown to the user, e.g. "ID number (last 4 digits)".
  final String label;

  /// Any one of these field types satisfies the requirement.
  final List<FieldType> types;

  /// True when a masked value (last 4 only) is not enough.
  final bool needsFull;
}

class CheckResult {
  const CheckResult(this.requirement, this.status);
  final Requirement requirement;
  final CheckStatus status;

  bool get passes => status == CheckStatus.ok;

  String get detail => switch (status) {
    CheckStatus.ok => 'Visible',
    CheckStatus.partial =>
      'Only last 4 visible - this recipient needs it in full',
    CheckStatus.hidden => 'Found but hidden - recipient may reject the copy',
    CheckStatus.missing => 'Not detected in the document',
  };
}

const _idNumber = [FieldType.aadhaar, FieldType.pan];

/// What each recipient normally needs to accept an ID copy. Practical
/// defaults, not legal advice; the user can still override any field.
const requirementsFor = <Recipient, List<Requirement>>{
  Recipient.hotel: [
    Requirement('Name', [FieldType.name]),
    Requirement('Photo', [FieldType.photo]),
    Requirement('Address', [FieldType.address]),
    Requirement('ID number (last 4 digits is enough)', _idNumber),
  ],
  Recipient.rental: [
    Requirement('Name', [FieldType.name]),
    Requirement('Photo', [FieldType.photo]),
    Requirement('Address', [FieldType.address]),
    Requirement('ID number (last 4 digits is enough)', _idNumber),
  ],
  Recipient.loan: [
    Requirement('Name', [FieldType.name]),
    Requirement('Date of birth', [FieldType.dateOfBirth]),
    Requirement('Address', [FieldType.address]),
    Requirement('PAN (full)', [FieldType.pan], needsFull: true),
  ],
  Recipient.job: [
    Requirement('Name', [FieldType.name]),
    Requirement('Photo', [FieldType.photo]),
    Requirement('Date of birth', [FieldType.dateOfBirth]),
    Requirement('Address', [FieldType.address]),
    Requirement('PAN (full)', [FieldType.pan], needsFull: true),
  ],
  Recipient.custom: [],
};

/// Checks the final per-field actions against what the recipient needs.
List<CheckResult> checkRecipient(
  Recipient recipient,
  List<DetectedField> fields,
  RedactionAction Function(DetectedField) effectiveAction,
) {
  return [
    for (final need in requirementsFor[recipient] ?? const <Requirement>[])
      CheckResult(need, _status(need, fields, effectiveAction)),
  ];
}

CheckStatus _status(
  Requirement need,
  List<DetectedField> fields,
  RedactionAction Function(DetectedField) effectiveAction,
) {
  final matches = fields.where((f) => need.types.contains(f.type)).toList();
  if (matches.isEmpty) return CheckStatus.missing;
  final actions = matches.map(effectiveAction).toSet();
  if (actions.contains(RedactionAction.keep)) return CheckStatus.ok;
  if (actions.contains(RedactionAction.mask)) {
    return need.needsFull ? CheckStatus.partial : CheckStatus.ok;
  }
  return CheckStatus.hidden;
}
