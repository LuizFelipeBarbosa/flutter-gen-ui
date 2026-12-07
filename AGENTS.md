# Repository Guidelines

## Project Structure & Module Organization

BayHop is a Flutter/Dart GenUI app. Main application code lives in `lib/`. `lib/main.dart` and `lib/app.dart` bootstrap the app, while `lib/shell_page.dart` owns the map-first shell: one Google Map, a floating search pill, a draggable sheet with Transit/Explore modes behind a segmented toggle, and an itinerary badge. There is no bottom navigation bar.

The main feature areas are:

- `lib/shell/`: shell chrome, including the sheet, mode toggle, search bar, itinerary badge and sheet, recenter button, GenUI error/plain-answer cards, generation progress, and surface motion.
- `lib/transit/`: Transit catalog, widgets, controller, sheet content, BART/511/Transitland live departures, line palette, route geometry, and BayHop design tokens and atoms.
- `lib/explore/`: Explore catalog, widgets, controller, sheet content, itinerary persistence, game progress, preferences, and city search.
- `lib/model/`: the `ModelClient` abstraction in `lib/model/model_client.dart` and the concrete `InceptionModelClient` in `lib/model/inception_model_client.dart`.
- `lib/location/`: geolocation plus Google Maps background and overlays.
- `lib/directions/`: turn-by-turn directions, including the Google Directions client, route overlay, and encoded-polyline handling.
- `lib/places/`: the Google Places (New) client and result models.
- `lib/util/`: shared `async_cache`, `http_json`, JSON, and string helpers. Reuse these instead of adding feature-private copies.
- `lib/weather/`: the Open-Meteo forecast client.

The app-owned GenUI pipeline is at the top of `lib/`: `lib/conversation.dart` provides `GenUiSession` and its tool-grounding, progressive streaming, in-place patching, and retry/rollback turn loop; `lib/a2ui_response_parser.dart` provides synchronous (`parseA2uiResponse`) and incremental (`IncrementalA2uiParser`) A2UI extraction; `lib/genui_system_prompt.dart` assembles the compact system prompt and output contract; `lib/genui_basic_catalog.dart` curates the base A2UI primitives; `lib/genui_tools.dart` defines read-only live grounding tools (`search_places`, `check_transit_route`, `get_live_departures`); and `lib/genui/creative_catalog_widgets.dart` provides shared composable primitives (`SectionCard`, `ComparisonMatrix`, `StatStrip`, `QuickBuilderCard`). Transit uses `lib/catalog.dart` with `lib/prompt.dart`; Explore uses `lib/explore/explore_catalog.dart` with `lib/explore/explore_prompt.dart`.

Platform scaffolding is kept in `android/`, `ios/`, `macos/`, and `web/`. Current planning notes belong in `docs/brainstorm/` or `docs/plan/`; delete them when the plan is superseded. The well-populated `test/` tree mirrors `lib/` where practical, with feature directories plus shared top-level GenUI tests and harnesses.

### Model configuration

`InceptionModelClient` is the default and only production-wired model client. It calls an OpenAI-compatible chat-completions endpoint. `INCEPTION_API_KEY` is required and must be supplied at build time with `--dart-define-from-file=.env`; a plain shell `export` is not read by `String.fromEnvironment`.

`lib/model/inception_model_client.dart` also reads these optional build-time overrides:

- `BAYHOP_MODEL_BASE_URL` (default `https://api.inceptionlabs.ai/v1`)
- `BAYHOP_MODEL_ID` (default `mercury-3`)
- `BAYHOP_MODEL_TEMPERATURE` (default `0.75`)
- `BAYHOP_MODEL_MAX_TOKENS` (default `8192`)
- `BAYHOP_MODEL_REASONING_EFFORT` (default `medium`); the sentinel value `none` omits `reasoning_effort` from the request instead of sending the literal value.

There is no second concrete model client in this codebase. Two abandoned alternate-provider clients were removed as dead code in commit `6658794`; endpoint and model variations belong in the `BAYHOP_MODEL_*` overrides rather than additional provider subclasses.

## Build, Test, and Development Commands

- `flutter pub get`: install Dart and Flutter dependencies from `pubspec.yaml`.
- `flutter analyze`: run static analysis with the repository's `very_good_analysis` rules.
- `dart format .`: format Dart files using the standard formatter.
- `flutter test`: run Flutter unit and widget tests.
- `flutter run -d macos --dart-define-from-file=.env`: run the desktop shell with `INCEPTION_API_KEY` in `.env`. Use Chrome, iOS, or Android for an interactive Google Map.

Run `flutter doctor` when setting up a new machine or debugging toolchain issues.

## Coding Style & Naming Conventions

Follow idiomatic Dart with two-space indentation and trailing commas where they improve formatting. Keep widgets, model clients, and session logic separated by responsibility. Use `UpperCamelCase` for types, `lowerCamelCase` for members and local variables, and `snake_case.dart` for file names.

The repository includes `package:very_good_analysis` and disables mandatory public API docs. Prefer readable, direct code. Keep the primary logic path obvious; move secondary details into local private helpers only when that makes the caller easier to understand.

## Testing Guidelines

`flutter test` runs the default full suite using `flutter_test` and `mocktail`: more than 70 `*_test.dart` files under `test/`, mirroring `lib/` where practical. Keep ordinary tests offline and cover prompt/catalog assumptions and model-client error paths without live API calls. `flutter analyze` must report zero issues under the `very_good_analysis` lint set configured by `analysis_options.yaml`.

Run `tool/run_web_tests.sh` for the Chrome-only lane. It runs `test/directions/encoded_polyline_test.dart` and `test/transit/transit_lines_test.dart` with `flutter test --platform chrome` to catch dart2js-corrupted bitwise/integer arithmetic that VM tests cannot expose. Both files carry the `web-critical` tag registered in `dart_test.yaml`.

`test/genui_render_harness.dart` is the shared render harness used by GenUI catalog/surface widget tests. It builds the production A2UI envelope, parses it, drives a real `SurfaceController`, pumps the resulting `Surface`, and provides offline fake dependencies.

`test/live_genui_smoke_test.dart` is an opt-in test against the real Inception API:

```sh
flutter test test/live_genui_smoke_test.dart --dart-define-from-file=.env --dart-define=RUN_LIVE_GENUI_SMOKE=true
```

Without `RUN_LIVE_GENUI_SMOKE=true`, its network tests are skipped; when enabled, `.env` must provide `INCEPTION_API_KEY`.

## Commit & Pull Request Guidelines

Recent history uses short, imperative subjects, sometimes with Conventional Commit prefixes such as `feat:` and `docs:`. Keep that style: `feat: add custom catalog item`, `fix system prompt`, or `docs: update setup steps`.

Pull requests should include a clear summary, relevant issue links, test results (`flutter analyze`, `flutter test`), and screenshots or screen recordings for visible UI changes. Do not commit API keys; pass `INCEPTION_API_KEY` through `.env` with `--dart-define-from-file` or equivalent local editor configuration.
