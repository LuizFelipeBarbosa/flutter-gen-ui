import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/transit/google_routes_transit_client.dart';

enum SavedItineraryTransitPlanStatus { available, partial, unavailable }

typedef SavedItineraryModeOption = ({
  int minutes,
  int distanceMeters,
  String departClock,
  String arriveClock,
});

class SavedItineraryTransitPlan {
  const SavedItineraryTransitPlan(
    this.status,
    this.segments, [
    this.notes = const [],
  ]);
  final SavedItineraryTransitPlanStatus status;
  final List<SavedItineraryTransitSegment> segments;
  final List<String> notes;
  bool get available => status == SavedItineraryTransitPlanStatus.available;
  bool get hasAvailableSegments => segments.any((s) => s.available);
  bool get hasRenderableSegments => segments.any((s) => s.renderable);

  Map<String, Object?> toStructuredJson() => {
    'component': 'TransitItinerary',
    'segments': [
      for (final (i, s) in segments.indexed)
        s._toJson(i + 1, i == segments.indexWhere((x) => x.available)),
    ],
  };
  String toPromptContext() {
    final segs = [
      for (final (i, s) in segments.indexed) '${i + 1}. ${s._facts()}',
    ].join(' ');
    return [
      'Saved itinerary transit planner status: ${status.name}.',
      if (notes.isNotEmpty) 'Notes: ${notes.join(' ')}',
      if (segs.isNotEmpty) 'Segments: $segs',
    ].join(' ');
  }
}

class SavedItineraryTransitSegment {
  const SavedItineraryTransitSegment(
    this.fromName,
    this.toName,
    this.requestedDepartureTime,
    this.origin,
    this.destination, {
    this.journey,
    this.walkOption,
    this.driveOption,
    this.note,
  });
  final String fromName;
  final String toName;
  final DateTime? requestedDepartureTime;
  final GoogleRoutesTransitJourney? journey;
  final SavedItineraryModeOption? walkOption;
  final SavedItineraryModeOption? driveOption;
  final LocationCoordinate? origin;
  final LocationCoordinate? destination;
  final String? note;
  bool get available => journey != null;
  bool get hasModeOptions => walkOption != null || driveOption != null;
  bool get renderable => available || hasModeOptions;

  Map<String, Object?> _toJson(int index, bool rec) => {
    'index': index,
    'status': available
        ? 'available'
        : hasModeOptions
        ? 'alternatives'
        : 'unavailable',
    'from': fromName,
    'to': toName,
    'fromLat': _r(origin?.latitude),
    'fromLng': _r(origin?.longitude),
    'toLat': _r(destination?.latitude),
    'toLng': _r(destination?.longitude),
    if (requestedDepartureTime case final dt?)
      'requestedDeparture': '${dt.isUtc ? dt.toLocal() : dt}'.substring(0, 16),
    'journey': journey?.toTransitJourneyJson(recommended: rec, tag: ''),
    'walk': _modeJson(walkOption),
    'drive': _modeJson(driveOption),
    'note': note,
  }..removeWhere((_, v) => v == null || v == '');
  String _facts() {
    final l = '$fromName to $toName';
    if (journey case final j?) return j.toPromptFacts(label: l);
    if (!hasModeOptions) return '$l unavailable. ${note ?? ''}'.trim();
    return '$l: ${[
      if (walkOption case final w?) 'walk ${w.minutes} min',
      if (driveOption case final d?) 'drive ${d.minutes} min',
    ].join(' or ')}.';
  }
}

Map<String, Object?>? _modeJson(SavedItineraryModeOption? o) => o == null
    ? null
    : {
        'mins': o.minutes,
        if (o.distanceMeters > 0) 'distanceMeters': o.distanceMeters,
        'depart': o.departClock,
        'arrive': o.arriveClock,
      };
double? _r(double? v) => v == null ? null : double.parse(v.toStringAsFixed(5));
