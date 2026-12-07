import 'package:bayhop/places/google_places_client.dart';
import 'package:flutter/widgets.dart';

class PlacesScope extends InheritedWidget {
  const PlacesScope({required this.client, required super.child, super.key});

  final GooglePlacesClient client;

  static GooglePlacesClient? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PlacesScope>()?.client;

  @override
  bool updateShouldNotify(PlacesScope oldWidget) => client != oldWidget.client;
}

mixin PlacesClientResolver<T extends StatefulWidget> on State<T> {
  GooglePlacesClient? _resolvedPlacesClient;
  bool _ownsPlacesClient = false;
  bool _notifiedReady = false;

  GooglePlacesClient? get widgetPlacesClient;
  GooglePlacesClient get placesClient => _resolvedPlacesClient!;

  void onPlacesClientReady() {}

  void _syncClient() {
    final external = widgetPlacesClient ?? PlacesScope.maybeOf(context);
    if (external != null) {
      if (identical(external, _resolvedPlacesClient)) return;
      if (_ownsPlacesClient) _resolvedPlacesClient?.close();
      _resolvedPlacesClient = external;
      _ownsPlacesClient = false;
    } else if (_resolvedPlacesClient == null || !_ownsPlacesClient) {
      _resolvedPlacesClient = GooglePlacesClient();
      _ownsPlacesClient = true;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncClient();
    if (!_notifiedReady) {
      _notifiedReady = true;
      onPlacesClientReady();
    }
  }

  @override
  void didUpdateWidget(covariant T oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncClient();
  }

  @override
  void dispose() {
    if (_ownsPlacesClient) _resolvedPlacesClient?.close();
    super.dispose();
  }
}
