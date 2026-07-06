import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/transit/google_routes_transit_client.dart';

enum SavedItineraryTransitPlanStatus { available, partial, unavailable }

class SavedItineraryTransitPlan {
  const SavedItineraryTransitPlan({
    required this.status,
    required this.segments,
    this.notes = const [],
  });

  final SavedItineraryTransitPlanStatus status;
  final List<SavedItineraryTransitSegment> segments;
  final List<String> notes;

  bool get available => status == SavedItineraryTransitPlanStatus.available;
  bool get hasAvailableSegments {
    return segments.any((segment) => segment.available);
  }

  /// Whether any hop gives the user a route to select — a transit journey or
  /// walk/drive options. Gates whether a TransitItinerary is rendered at all.
  bool get hasRenderableSegments {
    return segments.any((segment) => segment.renderable);
  }

  /// The ready-to-render TransitItinerary component payload: the model is
  /// instructed to copy this JSON verbatim as one component, so every
  /// stop-to-stop hop becomes one page of the itinerary pager card.
  Map<String, Object?> toStructuredJson() {
    return {
      'component': 'TransitItinerary',
      'segments': _structuredSegments(),
    };
  }

  String toPromptContext() {
    final buffer = StringBuffer(
      'Saved itinerary transit planner status: ${status.name}. ',
    );
    if (notes.isNotEmpty) buffer.write('Notes: ${notes.join(' ')} ');
    if (segments.isEmpty) return buffer.toString().trim();

    buffer.write('Segments: ');
    for (var index = 0; index < segments.length; index++) {
      if (index > 0) buffer.write(' ');
      buffer.write('${index + 1}. ${segments[index].toPromptFacts()}');
    }
    return buffer.toString().trim();
  }

  List<Map<String, Object?>> _structuredSegments() {
    final firstAvailableIndex = segments.indexWhere(
      (segment) => segment.available,
    );

    return [
      for (var index = 0; index < segments.length; index++)
        segments[index].toStructuredJson(
          index: index + 1,
          recommended: index == firstAvailableIndex,
        ),
    ];
  }
}

/// A data-backed walk or drive time for a hop with no usable transit route.
/// Clocks are computed from the hop's requested departure — the Routes API
/// does not accept a departure time for WALK or DRIVE.
class SavedItineraryModeOption {
  const SavedItineraryModeOption({
    required this.minutes,
    required this.distanceMeters,
    required this.departClock,
    required this.arriveClock,
  });

  final int minutes;
  final int distanceMeters;
  final String departClock;
  final String arriveClock;

  Map<String, Object?> toJson() {
    return {
      'mins': minutes,
      if (distanceMeters > 0) 'distanceMeters': distanceMeters,
      'depart': departClock,
      'arrive': arriveClock,
    };
  }

  String toPromptFacts(String modeLabel) {
    return '$modeLabel $minutes min (depart $departClock, '
        'arrive $arriveClock)';
  }
}

class SavedItineraryTransitSegment {
  const SavedItineraryTransitSegment.available({
    required this.fromName,
    required this.toName,
    required this.journey,
    this.requestedDepartureTime,
    this.origin,
    this.destination,
  }) : note = null,
       walkOption = null,
       driveOption = null;

  const SavedItineraryTransitSegment.unavailable({
    required this.fromName,
    required this.toName,
    required this.note,
    this.requestedDepartureTime,
    this.origin,
    this.destination,
  }) : journey = null,
       walkOption = null,
       driveOption = null;

  const SavedItineraryTransitSegment.alternatives({
    required this.fromName,
    required this.toName,
    required this.note,
    this.walkOption,
    this.driveOption,
    this.requestedDepartureTime,
    this.origin,
    this.destination,
  }) : journey = null;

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

  /// Whether this hop gives the user a route to select — a transit journey
  /// or at least one walk/drive option.
  bool get renderable => available || hasModeOptions;

  Map<String, Object?> toStructuredJson({
    required int index,
    required bool recommended,
  }) {
    final segment = {
      'index': index,
      'status': available
          ? 'available'
          : hasModeOptions
          ? 'alternatives'
          : 'unavailable',
      'from': fromName,
      'to': toName,
      'fromLat': _roundCoordinate(origin?.latitude),
      'fromLng': _roundCoordinate(origin?.longitude),
      'toLat': _roundCoordinate(destination?.latitude),
      'toLng': _roundCoordinate(destination?.longitude),
      'requestedDeparture': requestedDepartureTime == null
          ? null
          : _formatDateTime(requestedDepartureTime!),
    };

    final journey = this.journey;
    if (journey == null) {
      return {
        ...segment,
        'walk': walkOption?.toJson(),
        'drive': driveOption?.toJson(),
        'note': note,
      }..removeWhere((_, value) => value == null || value == '');
    }

    return {
      ...segment,
      'journey': journey.toTransitJourneyJson(
        recommended: recommended,
        tag: '',
      ),
    }..removeWhere((_, value) => value == null || value == '');
  }

  String toPromptFacts() {
    final routeLabel = '$fromName to $toName';
    final plannedAt = requestedDepartureTime == null
        ? ''
        : ' requested departure ${_formatDateTime(requestedDepartureTime!)}.';
    final journey = this.journey;
    if (journey == null) {
      if (hasModeOptions) {
        final options = [
          if (walkOption case final walk?) walk.toPromptFacts('walk'),
          if (driveOption case final drive?) drive.toPromptFacts('drive'),
        ].join(' or ');
        return '$routeLabel has no transit route; data-backed options: '
                '$options.$plannedAt'
            .trim();
      }
      return '$routeLabel unavailable.$plannedAt ${note ?? ''}'.trim();
    }

    return '${journey.toPromptFacts(label: routeLabel)}$plannedAt';
  }
}

/// 5 decimals ≈ 1 m — plenty for route endpoints, and keeps the
/// LLM-copied JSON compact.
double? _roundCoordinate(double? value) {
  if (value == null) return null;
  return double.parse(value.toStringAsFixed(5));
}

String _formatDateTime(DateTime value) {
  final local = value.isUtc ? value.toLocal() : value;
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '${local.year.toString().padLeft(4, '0')}-'
      '${local.month.toString().padLeft(2, '0')}-'
      '${local.day.toString().padLeft(2, '0')} $hour:$minute';
}
