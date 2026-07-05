/// Resolves the API key used by Google Routes API clients (transit planning
/// and tap-a-place directions).
///
/// Precedence: [explicit], then `GOOGLE_ROUTES_API_KEY`, then
/// `GOOGLE_MAPS_API_KEY`. The dedicated Routes key must beat the Maps key
/// when both are set — the Maps key is frequently restricted to map
/// rendering (referrer-locked, Routes API not enabled), and the README
/// documents `GOOGLE_ROUTES_API_KEY` as the override with the Maps key as
/// the fallback.
///
/// The environment keys are parameters only so tests can exercise the
/// precedence; production callers pass [explicit] at most.
String googleRoutesApiKey({
  String? explicit,
  String routesKey = const String.fromEnvironment('GOOGLE_ROUTES_API_KEY'),
  String mapsKey = const String.fromEnvironment('GOOGLE_MAPS_API_KEY'),
}) {
  final explicitKey = explicit?.trim();
  if (explicitKey != null && explicitKey.isNotEmpty) return explicitKey;
  if (routesKey.isNotEmpty) return routesKey;
  return mapsKey;
}
