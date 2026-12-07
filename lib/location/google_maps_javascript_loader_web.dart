import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

const googleMapsJavaScriptSdkRequired = true;

Future<String?>? _loadFuture;

bool get isGoogleMapsJavaScriptSdkReady =>
    _mapsObject()?.getProperty<JSObject?>('Map'.toJS) != null;

Future<String?> ensureGoogleMapsJavaScriptSdkLoaded({required String apiKey}) {
  if (isGoogleMapsJavaScriptSdkReady) return Future.value();
  final trimmed = apiKey.trim();
  if (trimmed.isEmpty) {
    return Future.value('Add GOOGLE_MAPS_API_KEY to your local run config.');
  }
  return _loadFuture ??= _loadGoogleMapsJavaScript(trimmed)
      .then((error) {
        if (error != null) _loadFuture = null;
        return error;
      })
      .catchError((Object e) {
        _loadFuture = null;
        return 'Google Maps JavaScript failed to load: $e';
      });
}

Future<String?> _loadGoogleMapsJavaScript(String apiKey) async {
  if (_hasGoogleMapsScriptTag()) return _waitForGoogleMapsJavaScript();

  final completer = Completer<String?>();
  final script = web.HTMLScriptElement()
    ..async = true
    ..defer = true
    ..src = Uri.https('maps.googleapis.com', '/maps/api/js', {
      'key': apiKey,
      'loading': 'async',
    }).toString()
    ..setAttribute('data-bayhop-google-maps-sdk', 'true')
    ..addEventListener(
      'load',
      ((web.Event _) => unawaited(_completeMapsLoad(completer))).toJS,
    )
    ..addEventListener(
      'error',
      ((web.Event _) {
        if (!completer.isCompleted) {
          completer.complete(
            'Google Maps JavaScript failed to load. Check the Maps JavaScript '
            'API key and browser restrictions.',
          );
        }
      }).toJS,
    );

  (web.document.head ?? web.document.body ?? web.document.documentElement)
      ?.appendChild(script);

  final error = await completer.future.timeout(
    const Duration(seconds: 12),
    onTimeout: () => isGoogleMapsJavaScriptSdkReady
        ? null
        : 'Google Maps JavaScript did not finish loading.',
  );
  if (error != null) script.remove();
  return error;
}

Future<void> _completeMapsLoad(Completer<String?> completer) async {
  if (completer.isCompleted) return;
  final error = await _ensureMapsLibraryLoaded();
  if (!completer.isCompleted) completer.complete(error);
}

bool _hasGoogleMapsScriptTag() =>
    web.document.querySelector('script[data-bayhop-google-maps-sdk="true"]') !=
        null ||
    web.document.querySelector(
          'script[src*="maps.googleapis.com/maps/api/js"]',
        ) !=
        null;

Future<String?> _waitForGoogleMapsJavaScript() async {
  for (var i = 0; i < 120; i++) {
    if (isGoogleMapsJavaScriptSdkReady) return null;
    if (_mapsObject()?.getProperty<JSFunction?>('importLibrary'.toJS) != null) {
      return _ensureMapsLibraryLoaded();
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  return 'Google Maps JavaScript did not finish loading.';
}

Future<String?> _ensureMapsLibraryLoaded() async {
  if (isGoogleMapsJavaScriptSdkReady) return null;
  final maps = _mapsObject();
  final importLibrary = maps?.getProperty<JSFunction?>('importLibrary'.toJS);
  if (maps != null && importLibrary != null) {
    try {
      await maps
          .callMethod<JSPromise<JSAny?>>('importLibrary'.toJS, 'maps'.toJS)
          .toDart;
    } on Object {
      return 'Google Maps JavaScript loaded, but the Maps library failed to '
          'initialize.';
    }
  }
  for (var i = 0; i < 40; i++) {
    if (isGoogleMapsJavaScriptSdkReady) return null;
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  return 'Google Maps JavaScript loaded without Maps.';
}

JSObject? _mapsObject() => globalContext
    .getProperty<JSObject?>('google'.toJS)
    ?.getProperty<JSObject?>('maps'.toJS);
