import 'decision.dart';

class DecideResponse {
  const DecideResponse({
    required this.source,
    required this.decisions,
    required this.ruleNotes,
    required this.watermark,
    required this.summary,
  });

  factory DecideResponse.fromJson(Map<String, dynamic> json) {
    final decisions = (json['decisions'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(Decision.fromJson);
    final notes = (json['ruleNotes'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    final source = json['source'] as String;
    if (source != 'gemini' && source != 'rules') {
      throw const FormatException('Unknown decision source');
    }
    return DecideResponse(
      source: source,
      decisions: {for (final decision in decisions) decision.id: decision},
      ruleNotes: {
        for (final note in notes) note['id'] as String: note['note'] as String,
      },
      watermark: json['watermark'] as String,
      summary: json['summary'] as String,
    );
  }

  final String source;
  final Map<String, Decision> decisions;
  final Map<String, String> ruleNotes;
  final String watermark;
  final String summary;
}
