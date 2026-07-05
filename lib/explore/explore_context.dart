import 'dart:async';

import 'package:bayhop/explore/explore_city.dart';
import 'package:bayhop/explore/explore_preferences.dart';
import 'package:bayhop/explore/game_progress.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/weather/weather.dart';
import 'package:flutter/foundation.dart';

/// Distance under which the user counts as local to the selected city.
const double _localDistanceKm = 30;

/// Distance beyond which the user counts as merely browsing the city.
const double _browsingDistanceKm = 150;

/// Composes everything the Explore model needs to know about "now" into one
/// prompt context: selected city, local time and weather there, the user's
/// origin, preferences, game progress, and the grounding reminder.
///
/// Weather is prefetched and cached (never awaited at prompt time) because
/// [toPromptContext] must stay synchronous — `GenUiSession` calls its context
/// provider while assembling a turn. Every field degrades to an explicit
/// "unknown"/"unavailable" string so the model is told what it does not know
/// instead of being tempted to invent it.
class ExploreContextController extends ChangeNotifier {
  /// Creates the controller and, when a city is already selected, starts a
  /// weather prefetch for it.
  ExploreContextController({
    required this.cityController,
    required this.preferencesController,
    this._locationListenable,
    OpenMeteoForecastClient? forecastClient,
    this._gameProgress,
    DateTime Function()? now,
    this.weatherTtl = const Duration(minutes: 15),
  }) : _forecastClient = forecastClient ?? OpenMeteoForecastClient(),
       _ownsForecastClient = forecastClient == null,
       _now = now ?? DateTime.now {
    _lastCityKey = _cityKey(cityController.value);
    cityController.addListener(_onCityChanged);
    preferencesController.addListener(notifyListeners);
    _gameProgress?.addListener(notifyListeners);
    if (cityController.value != null) unawaited(ensureFreshWeather());
  }

  /// The selected explore city; may hold null before any selection.
  final SelectedCityController cityController;

  /// The user's explore preferences.
  final ExplorePreferencesController preferencesController;

  /// How long a fetched weather snapshot stays fresh.
  final Duration weatherTtl;

  final ValueListenable<LocationSnapshot>? _locationListenable;
  final OpenMeteoForecastClient _forecastClient;
  final bool _ownsForecastClient;
  final GameProgressController? _gameProgress;
  final DateTime Function() _now;

  WeatherSnapshot? _weather;
  String? _weatherCityKey;
  String? _lastCityKey;
  String? _pendingCityChangeNote;
  bool _isDisposed = false;

  /// The selected city, if any.
  SelectedCity? get city => cityController.value;

  /// The current preferences.
  ExplorePreferences get preferences => preferencesController.value;

  /// The cached weather snapshot for the selected city, when fetched.
  WeatherSnapshot? get weather =>
      _weatherCityKey == _cityKey(cityController.value) ? _weather : null;

  /// The current local time in the selected city, when its UTC offset is
  /// known (learned from the weather fetch).
  DateTime? get cityLocalTime {
    final offset = weather?.utcOffsetSeconds;
    if (offset == null) return null;
    return _now().toUtc().add(Duration(seconds: offset));
  }

  /// How the app should treat the user for the selected city.
  ///
  /// An explicit preference override wins; otherwise inferred from the
  /// distance between the user's fix and the city: within
  /// [_localDistanceKm] km is local, beyond [_browsingDistanceKm] km (or with
  /// no fix at all) is browsing, and in between is visiting.
  ExploreUserMode get userMode {
    final override = preferencesController.value.userModeOverride;
    if (override != null) return override;

    final city = cityController.value;
    final fix = _locationListenable?.value.fix;
    if (city == null || fix == null) return ExploreUserMode.browsing;

    final cityCoordinate = LocationCoordinate(
      latitude: city.latitude,
      longitude: city.longitude,
    );
    final distanceKm =
        distanceMetersBetween(fix.coordinate, cityCoordinate) / 1000;
    if (distanceKm <= _localDistanceKm) return ExploreUserMode.local;
    if (distanceKm > _browsingDistanceKm) return ExploreUserMode.browsing;
    return ExploreUserMode.visiting;
  }

  /// Fetches weather for the selected city unless the cached snapshot is
  /// still fresh. Failures are swallowed: the prompt then reports weather as
  /// unknown rather than blocking or inventing it.
  Future<void> ensureFreshWeather({bool force = false}) async {
    final city = cityController.value;
    if (city == null) return;
    if (!force && weather != null) {
      final age = _now().difference(_weather!.fetchedAt);
      if (age < weatherTtl) return;
    }

    final requestKey = _cityKey(city);
    try {
      final snapshot = await _forecastClient.fetchCurrent(
        latitude: city.latitude,
        longitude: city.longitude,
      );
      if (_isDisposed) return;
      // The city may have changed while the fetch was in flight.
      if (_cityKey(cityController.value) != requestKey) return;
      _weather = snapshot;
      _weatherCityKey = requestKey;
      notifyListeners();
    } on Exception {
      // Leave the cache as-is; toPromptContext reports 'unknown'.
    }
  }

  /// Builds the explore prompt context for one model turn.
  ///
  /// Called exactly once per turn by the session's context provider. A
  /// pending city-change note is consumed by this call so only the first
  /// turn after a switch carries it.
  String toPromptContext() {
    final note = _pendingCityChangeNote;
    _pendingCityChangeNote = null;

    final city = cityController.value;
    final localTime = cityLocalTime;
    final prefs = preferencesController.value.promptFacts();
    final games = _gameProgress?.toPromptContext();

    const grounding =
        'Grounding: transit times, fares, opening hours, prices, safety, and '
        'accessibility are "unknown" unless stated here or filled by the '
        'app; never invent them.';

    final lines = <String>[
      ?note,
      city?.promptFacts() ??
          'City: not selected. Ask the user to pick a city or share their '
              'location using generated options; do not infer one.',
      if (localTime == null)
        'Local time in city: unknown.'
      else
        'Local time in city: ${_formatLocalTime(localTime)}.',
      'Weather in city: ${weather?.promptLabel ?? 'unknown'}.',
      _locationListenable?.value.promptContext ??
          'User location snapshot: unavailable (location has not been '
              "shared). Do not infer the user's position.",
      'User mode: ${userMode.name}.',
      ?prefs,
      ?games,
      grounding,
    ];

    return lines.join(' ');
  }

  @override
  void dispose() {
    _isDisposed = true;
    cityController.removeListener(_onCityChanged);
    preferencesController.removeListener(notifyListeners);
    _gameProgress?.removeListener(notifyListeners);
    if (_ownsForecastClient) _forecastClient.close();
    super.dispose();
  }

  void _onCityChanged() {
    final key = _cityKey(cityController.value);
    if (key == _lastCityKey) return;

    final previousKey = _lastCityKey;
    _lastCityKey = key;
    final city = cityController.value;
    if (previousKey != null && city != null) {
      _pendingCityChangeNote =
          'CITY CHANGED to ${city.displayLabel}. Ignore places, routes, and '
          'times from the previous city.';
    }
    unawaited(ensureFreshWeather(force: true));
    notifyListeners();
  }

  static String? _cityKey(SelectedCity? city) {
    if (city == null) return null;
    return '${city.name}|${city.latitude.toStringAsFixed(3)}|'
        '${city.longitude.toStringAsFixed(3)}';
  }

  static const List<String> _weekdays = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  static String _formatLocalTime(DateTime time) {
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '${_weekdays[time.weekday - 1]} $hour:$minute';
  }
}
