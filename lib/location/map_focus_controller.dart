import 'package:bayhop/location/location_point.dart';
import 'package:flutter/widgets.dart';

/// A one-shot request to point the map camera somewhere specific.
///
/// The [id] acts as a nonce: re-focusing the same coordinate still animates,
/// because each request carries a fresh id.
@immutable
class MapFocusRequest {
  const MapFocusRequest({
    required this.id,
    required this.target,
    this.zoom = 15,
  });

  final int id;
  final LocationCoordinate target;
  final double zoom;
}

/// Lets any part of the app (itinerary sheet, recenter button) point the map
/// at a coordinate, without owning the map.
///
/// A non-null value takes priority over the map's passive camera targets
/// (route overlay, search results, user location) until a newer passive
/// target arrives.
class MapFocusController extends ValueNotifier<MapFocusRequest?> {
  MapFocusController() : super(null);

  int _nextId = 1;

  /// Points the camera at [target].
  void focus(LocationCoordinate target, {double zoom = 15}) {
    value = MapFocusRequest(id: _nextId++, target: target, zoom: zoom);
  }

  /// Clears any pending focus request.
  void clearFocus() {
    value = null;
  }
}

class MapFocusScope extends InheritedWidget {
  const MapFocusScope({
    required this.controller,
    required super.child,
    super.key,
  });

  final MapFocusController controller;

  static MapFocusController? maybeOf(BuildContext context) {
    return context.getInheritedWidgetOfExactType<MapFocusScope>()?.controller;
  }

  @override
  bool updateShouldNotify(MapFocusScope oldWidget) {
    return oldWidget.controller != controller;
  }
}
