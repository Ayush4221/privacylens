import 'detected_field.dart';

enum RedactionAction {
  keep('Keep'),
  mask('Mask'),
  remove('Remove');

  const RedactionAction(this.label);
  final String label;
}

class Decision {
  const Decision(
    this.id,
    this.action,
    this.reason,
    this.reasonLocal, [
    this.visibleLast = 4,
  ]);

  factory Decision.fromJson(Map<String, dynamic> json) => Decision(
    json['id'] as String,
    RedactionAction.values.byName(json['action'] as String),
    json['reason'] as String,
    json['reasonLocal'] as String,
    ((json['visibleLast'] as num?)?.toInt() ?? 4).clamp(0, 4),
  );

  final String id;
  final RedactionAction action;
  final String reason;
  final String reasonLocal;

  /// For [RedactionAction.mask]: trailing characters that stay visible.
  final int visibleLast;
}

RedactionAction safeRecommendation(
  FieldType type,
  RedactionAction? action, {
  bool plainText = false,
}) {
  if (type == FieldType.qrCode || action == null) return RedactionAction.remove;
  if (type == FieldType.other) {
    // Unlabelled text (headings, captions) can only stay visible when it holds
    // no digits or e-mail and the recommendation says keep.
    return plainText && action == RedactionAction.keep
        ? RedactionAction.keep
        : RedactionAction.remove;
  }
  if (action == RedactionAction.keep && type.requiresKeepConfirmation) {
    return RedactionAction.mask;
  }
  return action;
}
