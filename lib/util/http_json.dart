import 'dart:convert';

import 'package:http/http.dart' as http;

/// The UTF-8 response body with any leading BOM stripped and surrounding
/// whitespace trimmed.
String responseBody(http.Response response) {
  return utf8
      .decode(response.bodyBytes)
      .replaceFirst(RegExp(r'^\uFEFF'), '')
      .trim();
}

/// Resolves [path] against [baseUrl], tolerating a trailing slash on the
/// base.
Uri resolveApiPath(String baseUrl, String path) {
  final root = baseUrl.endsWith('/')
      ? baseUrl.substring(0, baseUrl.length - 1)
      : baseUrl;
  return Uri.parse('$root$path');
}

/// Sends [send], enforces [timeout], and decodes the JSON response body
/// (via [responseBody]).
///
/// A non-2xx status throws the exception built by [onErrorResponse]; an
/// empty body throws [onEmptyBody]'s when provided (otherwise it surfaces
/// as the [FormatException] that `jsonDecode('')` raises). Timeouts, socket
/// errors, and invalid JSON propagate unchanged so each caller keeps its
/// own exception type and message wording.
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
