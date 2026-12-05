import 'detected_field.dart';

enum RedactionAction {
  keep('Keep'),
  mask('Mask'),
  remove('Remove');

  const RedactionAction(this.label);
  final String label;
}

class Decision {
  const Decision(this.id, this.action, this.reason, this.reasonLocal);

  factory Decision.fromJson(Map<String, dynamic> json) => Decision(
    json['id'] as String,
    RedactionAction.values.byName(json['action'] as String),
    json['reason'] as String,
    json['reasonLocal'] as String,
  );

  final String id;
  final RedactionAction action;
  final String reason;
  final String reasonLocal;
}

RedactionAction safeRecommendation(FieldType type, RedactionAction? action) {
  if (type == FieldType.qrCode || type == FieldType.other || action == null) {
    return RedactionAction.remove;
  }
  if (action == RedactionAction.keep && type.requiresKeepConfirmation) {
    return RedactionAction.mask;
  }
  return action;
}
