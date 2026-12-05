import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:http/http.dart' as http;

import '../config.dart';
import '../models/decide_response.dart';
import '../models/detected_field.dart';
import '../models/purpose.dart';
import 'field_classifier.dart';
import 'purpose_privacy.dart';

class DecisionApiException implements Exception {
  const DecisionApiException(this.message);
  final String message;
}

class DecisionApi {
  static String encode(Purpose purpose, List<DetectedField> fields) =>
      const JsonEncoder.withIndent('  ').convert({
        'documentType': guessDocumentType(fields),
        'purpose': {
          'preset': purpose.recipient.code,
          'customText': purpose.recipient == Recipient.custom
              ? purpose.customText
              : null,
        },
        'language': purpose.language.code,
        'fields': fields.map((field) => field.toJson()).toList(),
      });

  static Future<DecideResponse> decide(String body) async {
    final base = apiBase.trim().replaceFirst(RegExp(r'/+$'), '');
    final uri = base.isEmpty
        ? Uri.base.resolve('/api/decide')
        : Uri.parse('$base/api/decide');
    final loopback = {'localhost', '127.0.0.1', '10.0.2.2'}.contains(uri.host);
    final localHttp =
        uri.scheme == 'http' && loopback && (kDebugMode || kIsWeb);
    if (!uri.hasAuthority ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.scheme != 'https' && !localHttp)) {
      throw const DecisionApiException('Use an HTTPS decision service URL.');
    }
    final payload = jsonDecode(body) as Map<String, dynamic>;
    final purpose = payload['purpose'] as Map<String, dynamic>;
    final custom = purpose['customText'];
    if (custom is String && purposeMayContainPersonalData(custom)) {
      throw const DecisionApiException(
        'Use a general description of the recipient.',
      );
    }
    final client = http.Client();
    try {
      final response = await client
          .post(
            uri,
            headers: {'Content-Type': 'application/json; charset=utf-8'},
            body: body,
          )
          .timeout(const Duration(seconds: 14));
      if (response.statusCode == 422) {
        throw const DecisionApiException(
          'Describe the recipient without personal details, numbers, or email addresses.',
        );
      }
      if (response.statusCode != 200) {
        throw const DecisionApiException(
          'Recommendations are unavailable. You can retry or review manually.',
        );
      }
      return DecideResponse.fromJson(
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>,
      );
    } on TimeoutException {
      throw const DecisionApiException(
        'The decision request timed out. Try again or review manually.',
      );
    } on http.ClientException {
      throw const DecisionApiException(
        'Could not reach the decision service. Check your connection.',
      );
    } finally {
      client.close();
    }
  }
}
