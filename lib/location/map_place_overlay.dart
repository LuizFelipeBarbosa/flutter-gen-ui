import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/places/places.dart';
import 'package:flutter/widgets.dart';

enum MapPlaceMarkerKind { searchResult, savedItinerary, modelAnnotation }

class MapPlaceMarker {
  const MapPlaceMarker({
    required this.id,
    required this.label,
    required this.coordinate,
    required this.kind,
    this.subtitle,
    this.sequence,
    this.googleMapsUri,
  });

  factory MapPlaceMarker.fromPlaceResult(PlaceResult place) {
    final lat = place.latitude;
    final lng = place.longitude;
    final coord = lat != null && lng != null
        ? LocationCoordinate(latitude: lat, longitude: lng)
        : null;
    if (coord == null || !coord.isValid) {
      throw ArgumentError.value(
        place.id,
        'place',
        'Place markers require valid latitude and longitude.',
      );
    }
    return MapPlaceMarker(
      id: place.id,
      label: place.displayName,
      subtitle: place.formattedAddress,
      coordinate: coord,
      kind: MapPlaceMarkerKind.searchResult,
      googleMapsUri: place.googleMapsUri,
    );
  }

  final String id;
  final String label;
  final LocationCoordinate coordinate;
  final MapPlaceMarkerKind kind;
  final String? subtitle;
  final int? sequence;
  final Uri? googleMapsUri;

  static List<MapPlaceMarker> searchResultsFromPlaces(
    Iterable<PlaceResult> places,
  ) => [
    for (final p in places)
      if (p.latitude != null &&
          p.longitude != null &&
          LocationCoordinate(
            latitude: p.latitude!,
            longitude: p.longitude!,
          ).isValid)
        MapPlaceMarker.fromPlaceResult(p),
  ];
}

class MapPlaceOverlayController extends ValueNotifier<List<MapPlaceMarker>> {
  MapPlaceOverlayController() : super(const []);

  List<MapPlaceMarker> _search = const [];
  List<MapPlaceMarker> _saved = const [];
  List<MapPlaceMarker> _annotations = const [];

  List<MapPlaceMarker> get searchResultMarkers => _search;
  List<MapPlaceMarker> get savedItineraryMarkers => _saved;
  List<MapPlaceMarker> get modelAnnotationMarkers => _annotations;

  void showSearchResults(Iterable<MapPlaceMarker> markers) {
    _search = List.unmodifiable(markers);
    _publish();
  }

  void clearSearchResults() {
    if (_search.isEmpty) return;
    _search = const [];
    _publish();
  }

  void showSavedItineraryMarkers(Iterable<MapPlaceMarker> markers) {
    _saved = List.unmodifiable(markers);
    _publish();
  }

  void clearSavedItineraryMarkers() {
    if (_saved.isEmpty) return;
    _saved = const [];
    _publish();
  }

  void showModelAnnotations(Iterable<MapPlaceMarker> markers) {
    _annotations = List.unmodifiable(markers);
    _publish();
  }

  void clearModelAnnotations() {
    if (_annotations.isEmpty) return;
    _annotations = const [];
    _publish();
  }

  void _publish() {
    value = List.unmodifiable([..._annotations, ..._saved, ..._search]);
  }
}

class MapPlaceOverlayScope extends InheritedWidget {
  const MapPlaceOverlayScope({
    required this.controller,
    required super.child,
    super.key,
  });

  final MapPlaceOverlayController controller;

  static MapPlaceOverlayController? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<MapPlaceOverlayScope>()
      ?.controller;

  @override
  bool updateShouldNotify(MapPlaceOverlayScope oldWidget) =>
      oldWidget.controller != controller;
}
