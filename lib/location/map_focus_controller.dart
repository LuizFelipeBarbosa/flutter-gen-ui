import 'package:bayhop/location/location_point.dart';
import 'package:flutter/widgets.dart';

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

class MapFocusController extends ValueNotifier<MapFocusRequest?> {
  MapFocusController() : super(null);
  int _nextId = 1;

  void focus(LocationCoordinate target, {double zoom = 15}) {
    value = MapFocusRequest(id: _nextId++, target: target, zoom: zoom);
  }

  void clearFocus() => value = null;
}

class MapFocusScope extends InheritedWidget {
  const MapFocusScope({
    required this.controller,
    required super.child,
    super.key,
  });

  final MapFocusController controller;

  static MapFocusController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MapFocusScope>()?.controller;

  @override
  bool updateShouldNotify(MapFocusScope oldWidget) =>
      oldWidget.controller != controller;
}
