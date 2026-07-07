import 'package:bayhop/places/google_places_client.dart';
import 'package:flutter/widgets.dart';

/// Exposes the app's shared [GooglePlacesClient] to generated cards.
///
/// The shell owns one client for the whole app so Places lookups are cached
/// and de-duplicated across every card a model response renders. Cards must
/// tolerate a missing scope (widget tests pump them standalone): [maybeOf]
/// returns null and the card falls back to a client it owns itself.
class PlacesScope extends InheritedWidget {
  const PlacesScope({required this.client, required super.child, super.key});

  /// The shared client; never closed by consumers.
  final GooglePlacesClient client;

  static GooglePlacesClient? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PlacesScope>()?.client;

  @override
  bool updateShouldNotify(PlacesScope oldWidget) => client != oldWidget.client;
}

/// Resolves the [GooglePlacesClient] a card State should use, with the
/// precedence: widget-injected (tests) → [PlacesScope] (app) → self-created
/// (standalone pumps). A self-created client is owned by the State and
/// closed on dispose; injected and scope clients never are.
///
/// Resolution happens in [didChangeDependencies] because inherited lookups
/// are not legal in `initState`; implementers kick their initial fetches in
/// [onPlacesClientReady], which runs exactly once, before the first build.
mixin PlacesClientResolver<T extends StatefulWidget> on State<T> {
  GooglePlacesClient? _resolvedPlacesClient;
  bool _ownsPlacesClient = false;

  /// The widget-level client override, if any (test injection).
  GooglePlacesClient? get widgetPlacesClient;

  /// The resolved client; valid from [onPlacesClientReady] onwards.
  GooglePlacesClient get placesClient => _resolvedPlacesClient!;

  /// Hook for the one-time initial fetch kick-off.
  void onPlacesClientReady() {}

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_resolvedPlacesClient == null) {
      final injected = widgetPlacesClient ?? PlacesScope.maybeOf(context);
      _resolvedPlacesClient = injected ?? GooglePlacesClient();
      _ownsPlacesClient = injected == null;
      onPlacesClientReady();
    }
  }

  @override
  void dispose() {
    if (_ownsPlacesClient) _resolvedPlacesClient?.close();
    super.dispose();
  }
}
