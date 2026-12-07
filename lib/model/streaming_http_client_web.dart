import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:web/web.dart' as web;

/// Creates a Fetch-backed [http.Client] on Web so SSE streams yield chunks
/// incrementally instead of buffering the full body in `XMLHttpRequest`.
http.Client createStreamingHttpClient() => _FetchStreamingHttpClient();

class _FetchStreamingHttpClient extends http.BaseClient {
  final Set<web.AbortController> _inFlight = {};
  bool _closed = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (_closed) {
      throw http.ClientException(
        'HTTP request failed. Client is already closed.',
        request.url,
      );
    }
    final bytes = await request.finalize().toBytes();
    final headers = web.Headers();
    for (final entry in request.headers.entries) {
      headers.append(entry.key, entry.value);
    }

    final abort = web.AbortController();
    _inFlight.add(abort);

    final init = web.RequestInit(
      method: request.method,
      headers: headers,
      signal: abort.signal,
    );
    if (bytes.isNotEmpty) {
      init.body = bytes.toJS;
    }

    late final web.Response response;
    try {
      response = await web.window
          .fetch(request.url.toString().toJS, init)
          .toDart;
    } on Object catch (error) {
      _inFlight.remove(abort);
      throw http.ClientException('$error', request.url);
    }

    final responseHeaders = <String, String>{};
    response.headers.callMethod<JSAny?>(
      'forEach'.toJS,
      (String value, String key) {
        responseHeaders[key.toLowerCase()] = value;
      }.toJS,
    );

    final body = response.body;
    if (body == null) {
      _inFlight.remove(abort);
      return http.StreamedResponse(
        const Stream<List<int>>.empty(),
        response.status,
        request: request,
        headers: responseHeaders,
        reasonPhrase: response.statusText,
      );
    }

    final reader = body.getReader() as web.ReadableStreamDefaultReader;
    final controller = StreamController<List<int>>();
    var cancelled = false;

    controller
      ..onListen = () {
        unawaited(
          () async {
            try {
              while (!cancelled) {
                final chunk = await reader.read().toDart;
                if (chunk.done) break;
                final value = chunk.value;
                if (value != null && !cancelled) {
                  final list = (value as JSUint8Array).toDart;
                  if (list.isNotEmpty) controller.add(Uint8List.fromList(list));
                }
              }
            } on Object catch (error, stackTrace) {
              if (!cancelled && !controller.isClosed) {
                controller.addError(
                  http.ClientException('$error', request.url),
                  stackTrace,
                );
              }
            } finally {
              _inFlight.remove(abort);
              if (!controller.isClosed) await controller.close();
            }
          }(),
        );
      }
      ..onCancel = () {
        cancelled = true;
        _inFlight.remove(abort);
        try {
          abort.abort();
        } on Object {
          // Ignore abort errors on already-finished streams.
        }
        unawaited(reader.cancel().toDart.catchError((Object _) => null));
      };

    return http.StreamedResponse(
      controller.stream,
      response.status,
      request: request,
      headers: responseHeaders,
      reasonPhrase: response.statusText,
    );
  }

  @override
  void close() {
    _closed = true;
    for (final abort in _inFlight.toList()) {
      try {
        abort.abort();
      } on Object {
        // Ignore abort errors during shutdown.
      }
    }
    _inFlight.clear();
  }
}
