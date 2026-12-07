import 'dart:async';

import 'package:bayhop/explore/explore_city.dart';
import 'package:bayhop/explore/explore_preferences.dart';
import 'package:bayhop/explore/game_progress.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/util/json.dart' as json_util;
import 'package:bayhop/weather/weather.dart';
import 'package:flutter/foundation.dart';

class ExploreContextController extends ChangeNotifier {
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
    _lastCityKey = cityController.value?.cityKey;
    cityController.addListener(_onCityChanged);
    preferencesController.addListener(notifyListeners);
    _gameProgress?.addListener(notifyListeners);
    _locationListenable?.addListener(_onLocationChanged);
    _lastUserMode = userMode;
    if (cityController.value != null) unawaited(ensureFreshWeather());
  }

  final SelectedCityController cityController;
  final ExplorePreferencesController preferencesController;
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
  ExploreUserMode? _lastUserMode;
  bool _isDisposed = false;

  SelectedCity? get city => cityController.value;
  ExplorePreferences get preferences => preferencesController.value;

  WeatherSnapshot? get weather =>
      _weatherCityKey == cityController.value?.cityKey ? _weather : null;

  DateTime? get cityLocalTime {
    final offset = weather?.utcOffsetSeconds;
    return offset == null
        ? null
        : _now().toUtc().add(Duration(seconds: offset));
  }

  ExploreUserMode get userMode {
    if (preferencesController.value.userModeOverride case final ov?) return ov;
    final city = cityController.value;
    final fix = _locationListenable?.value.fix;
    if (city == null || fix == null) return ExploreUserMode.browsing;

    final km =
        distanceMetersBetween(
          fix.coordinate,
          LocationCoordinate(
            latitude: city.latitude,
            longitude: city.longitude,
          ),
        ) /
        1000;
    if (km <= 30) return ExploreUserMode.local;
    return km > 150 ? ExploreUserMode.browsing : ExploreUserMode.visiting;
  }

  Future<void> ensureFreshWeather({bool force = false}) async {
    final city = cityController.value;
    if (city == null) return;
    if (!force &&
        weather != null &&
        _now().difference(_weather!.fetchedAt) < weatherTtl) {
      return;
    }
    final requestKey = city.cityKey;
    try {
      final snapshot = await _forecastClient.fetchCurrent(
        latitude: city.latitude,
        longitude: city.longitude,
      );
      if (_isDisposed || cityController.value?.cityKey != requestKey) return;
      _weather = snapshot;
      _weatherCityKey = requestKey;
      notifyListeners();
    } on Object {
      // Leave cache as-is; prompt reports unknown.
    }
  }

  String toPromptContext() {
    final note = _pendingCityChangeNote;
    _pendingCityChangeNote = null;
    final city = cityController.value;
    final localTime = cityLocalTime;

    return [
      ?note,
      city?.promptFacts() ??
          'City: not selected. Ask the user to pick a city or share their '
              'location using generated options; do not infer one.',
      if (localTime == null)
        'Local time in city: unknown.'
      else
        'Local time in city: ${json_util.formatLocalDayTime(localTime)}.',
      'Weather in city: ${weather?.promptLabel ?? 'unknown'}.',
      _locationListenable?.value.promptContext ??
          'User location snapshot: unavailable (location has not been '
              "shared). Do not infer the user's position.",
      'User mode: ${userMode.name}.',
      ?preferencesController.value.promptFacts(),
      ?_gameProgress?.toPromptContext(),
      'Grounding: transit times, fares, opening hours, prices, safety, and '
              'accessibility are "unknown" unless stated here or filled by the '
              'app; never invent them.'
          .trim(),
    ].join(' ');
  }

  void _onLocationChanged() {
    final nextMode = userMode;
    if (nextMode != _lastUserMode) {
      _lastUserMode = nextMode;
      notifyListeners();
    }
  }

  void _onCityChanged() {
    final key = cityController.value?.cityKey;
    if (key == _lastCityKey) return;
    final prev = _lastCityKey;
    _lastCityKey = key;
    _lastUserMode = userMode;
    final city = cityController.value;
    if (prev != null && city != null) {
      _pendingCityChangeNote =
          'CITY CHANGED to ${city.displayLabel}. Ignore places, routes, and '
          'times from the previous city.';
    }
    unawaited(ensureFreshWeather(force: true));
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    cityController.removeListener(_onCityChanged);
    preferencesController.removeListener(notifyListeners);
    _gameProgress?.removeListener(notifyListeners);
    _locationListenable?.removeListener(_onLocationChanged);
    if (_ownsForecastClient) _forecastClient.close();
    super.dispose();
  }
}
