import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// UTF-8 response body with leading BOM stripped and whitespace trimmed.
String responseBody(http.Response response) => utf8
    .decode(response.bodyBytes, allowMalformed: true)
    .replaceFirst(RegExp(r'^\uFEFF'), '')
    .trim();

/// Resolves [path] against [baseUrl], tolerating a trailing slash.
Uri resolveApiPath(String baseUrl, String path) {
  final root = baseUrl.endsWith('/')
      ? baseUrl.substring(0, baseUrl.length - 1)
      : baseUrl;
  return Uri.parse('$root$path');
}

/// Sends [send], enforces [timeout], and decodes the JSON response body.
Future<Object?> fetchJson({
  required Future<http.Response> Function() send,
  required Duration timeout,
  required Exception Function(http.Response response) onErrorResponse,
  Exception Function()? onEmptyBody,
}) async {
  final response = await send().timeout(timeout);
  if (response.statusCode < 200 || response.statusCode >= 300) {
    throw onErrorResponse(response);
  }
  final body = responseBody(response);
  if (body.isEmpty && onEmptyBody != null) throw onEmptyBody();
  return jsonDecode(body);
}

/// Shared lifecycle and guarded JSON request helper for HTTP API clients.
abstract class JsonHttpClient<E extends Exception> {
  JsonHttpClient({
    required this.timeout,
    http.Client? httpClient,
  }) : httpClient = httpClient ?? http.Client(),
       _ownsClient = httpClient == null;

  final Duration timeout;
  final http.Client httpClient;
  final bool _ownsClient;

  E buildException(String message, {int? statusCode});

  E errorForResponse(http.Response response) => buildException(
    'Request failed with status ${response.statusCode}.',
    statusCode: response.statusCode,
  );

  Future<Object?> requestJson(
    Future<http.Response> Function() send, {
    required String timeoutMessage,
    required String formatMessage,
    required String networkPrefix,
    Exception Function()? onEmptyBody,
  }) async {
    try {
      return await fetchJson(
        send: send,
        timeout: timeout,
        onErrorResponse: errorForResponse,
        onEmptyBody: onEmptyBody,
      );
    } on E {
      rethrow;
    } on TimeoutException {
      throw buildException(timeoutMessage);
    } on FormatException {
      throw buildException(formatMessage);
    } on Object catch (error) {
      throw buildException('$networkPrefix: $error');
    }
  }

  void close() {
    if (_ownsClient) httpClient.close();
  }
}
