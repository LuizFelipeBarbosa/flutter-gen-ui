# BayHop 🚆🧭

[![style: very good analysis][very_good_analysis_badge]][very_good_analysis_link]
[![License: MIT][license_badge]][license_link]

**BayHop** is a Bay Area transit & exploration app where the assistant answers in _live user interface_ instead of plain text. Ask _"Downtown Berkeley → SFO, leave now"_ or _"Plan a playful Oakland food crawl"_ and a language model streams back real Flutter cards — trip plans, live departure boards, place lists, service alerts — rendered on top of Google Maps on supported platforms.

It's a **Generative UI (GenUI)** app built on Flutter and the [`genui`](https://pub.dev/packages/genui) package, and it started life as the [Very Good Ventures GenUI Hackathon Starter](https://github.com/VGVentures/genui_hackathon_starter). This README covers both: **what BayHop is** and **how to build on the GenUI architecture underneath it**.

<!-- Add screenshots/GIFs of the Transit and Explore modes here. -->

---

## What's inside

BayHop is a map-first shell (`lib/shell_page.dart`): one full-bleed Google Map, one floating search pill, and one draggable sheet that hosts **Transit** and **Explore** as modes behind a compact segmented toggle — no bottom navigation bar. A floating badge over the map opens the saved itinerary as a modal sheet.

### 🚆 Transit mode (`lib/transit/transit_sheet_content.dart` + `transit_mode_controller.dart`)

A full-bleed Google Map with a draggable, frosted bottom sheet that hosts the live generated UI on Android, iOS, and web. Ask for a route or departures and the model replies with:

- **Journey cards** — origin → destination trip options with a step-by-step timeline (walk / ride / change legs) and a colored route drawn on the map.
- **Live departure boards** — real-time data from **BART** (`api.bart.gov`) and the **511 SF Bay Open Data** SIRI feed (Muni, Caltrain, AC Transit, ferries, and other monitored operators), with a 60-second cache and 30-second auto-refresh. Falls back to clearly-labeled _Planned_/_Estimated_ rows when a live fetch fails.
- **Service alerts and notes** for delays and disruptions.

On web, exposed map areas support panning and zooming. The Transit sheet still supports mouse dragging to raise/lower the generated UI, and wheel scrolling over the sheet stays with the UI instead of zooming the map.

### 🧭 Explore mode (`lib/explore/explore_sheet_content.dart` + `explore_mode_controller.dart`)

A generative, transit-aware experience engine for **any city in the world** — it answers "what can I experience by transit right now, given my context, mood, constraints, and selected city?":

- **Auto-generated overview** the moment you open Explore or switch city: a hero card with live weather/local time, context chips, and personalized experience suggestions — each explaining *why* it fits your context.
- **City picker** (keyless Open-Meteo geocoding) and a **Tune sheet** for interests, budget, walking tolerance, accessibility needs, trip length, mood, and whether you're local / visiting / planning / browsing. Your city and preferences persist.
- **Grounded cards, honest gaps** — photos, ratings, prices, and hours come from **Google Places (New)**; transit times, transfers, and fares from the **Google Routes API**; weather and city-local time from **Open-Meteo**. Anything the app can't verify renders as an explicit *Unknown* with a per-card confidence badge — the model is forbidden from inventing schedules, fares, or safety facts.
- **Experience shapes**: one-line transit crawls, no-transfer adventures, rainy-day indoor routes, food crawls, architecture walks, end-of-line adventures, layover plans, hidden gems, family-friendly and accessibility-aware routes, and more.
- **Transit games** — Transit Bingo, Mystery Station, Route Roulette, Neighborhood Quest, Line Crawl, Trivia, and City Passport, with tappable checkpoints and persisted badges.
- **Refinement chips** on every result (cheaper, less walking, no transfers, add food, indoor, safer at night…), plus model-generated regeneration actions.
- A persistent **itinerary** you build by adding places (saved locally via `shared_preferences`). Add buttons flip to a check once a place is saved, the floating badge "hops" to confirm, and the itinerary sheet supports drag-to-reorder, remove-with-undo, and **Route this trip** back in Transit mode. Generated timelines also offer **Start navigation**, which routes the stops in Transit without saving them.

### ⚙️ Under the hood

- **Generative UI core** — every card is described by the model as **A2UI** (agent-to-UI) JSON and rendered live into a `genui` `Surface`. The model can only ever ask for widgets you've registered in a **catalog**, so it can never request something the app can't draw.
- **Pluggable model clients** — ships with **Inception Labs Mercury 2** as the default LLM, plus ready-to-swap Google Gemini and Featherless clients behind one `ModelClient` interface.
- **Real device location** — `geolocator` finds your position and the nearest Bay Area transit stop, which is fed to the model as context.
- **Google Maps overlays** — route polylines plus a compact custom pin language (blue user dot, ink-ringed origin dot, blue destination teardrop, line-colored transfer dots, purple numbered itinerary discs, red search teardrops) drawn at runtime into marker bitmaps, so pins render identically — and stay tappable — on web and native.
- **BayHop design system** — a light-mode "generative transit" look: a fixed palette, a blue→purple AI gradient, transit-line bullets, and Space Grotesk / Hanken Grotesk / JetBrains Mono typography (`lib/transit/bayhop_tokens.dart`, `bayhop_atoms.dart`).

---

## What is GenUI, in one minute

A normal chat app sends your message to a model and gets **text** back. A GenUI app sends your message to a model and gets back a structured description of a **user interface** (in a format called **A2UI**). The `genui` package turns that description into live Flutter widgets on screen.

The model can only ever describe widgets you've told it about. That list of allowed widgets is the **catalog**. Because the same catalog is fed to the model _and_ used to render, the model can never ask for something your app can't draw.

So the two knobs you'll touch most are:

- **The catalog** — _what_ the model can build (the widget vocabulary).
- **The prompt** — _how_ the model should behave (persona, tone, domain rules).

BayHop has two of each, one per tab:

| Tab     | Catalog                                                   | System prompt                     |
| ------- | --------------------------------------------------------- | --------------------------------- |
| Transit | `lib/catalog.dart` (+ `lib/transit/transit_catalog.dart`) | `lib/prompt.dart`                 |
| Explore | `lib/explore/explore_catalog.dart`                        | `lib/explore/explore_prompt.dart` |

Everything else is plumbing that connects those to a model and to the screen.

---

## How BayHop works

```
your message
   │
   ▼
GenUiSession (lib/conversation.dart)
   │   combines catalog + system prompt via PromptBuilder.chat(...)
   │   adds per-turn context (time, location, itinerary)
   ▼
ModelClient (default: InceptionModelClient → Mercury 2)
   │   streams A2UI JSON chunks
   ▼
A2uiTransportAdapter → SurfaceController
   │
   ▼
live Flutter widgets in a genui Surface
```

`GenUiSession` (`lib/conversation.dart`) is the heart of the pipeline. It ties together the four pieces from the `genui` package — the `SurfaceController` (renders), the transport (carries A2UI chunks), the `Conversation` (tracks state), and the `ModelClient` (talks to the LLM) — and owns their lifecycle as a single unit. Each tab builds its own session with its own catalog and prompt.

### Model clients

All providers sit behind one abstraction, `ModelClient` (`lib/model/model_client.dart`). It owns the conversation history and exposes the streaming response; a concrete client only implements `generateResponse()`. Swap providers by passing a different `modelClientBuilder` to `GenUiSession` — nothing else changes.

| Client                   | File                                      | Default model               | API key env var     | Status                 |
| ------------------------ | ----------------------------------------- | --------------------------- | ------------------- | ---------------------- |
| `InceptionModelClient`   | `lib/model/inception_model_client.dart`   | `mercury-2`                 | `INCEPTION_API_KEY` | **Default (wired in)** |
| `GeminiModelClient`      | `lib/model/gemini_model_client.dart`      | `gemini-3.5-flash`          | `GEMINI_API_KEY`    | Available — opt in     |
| `FeatherlessModelClient` | `lib/model/featherless_model_client.dart` | `Qwen/Qwen2.5-72B-Instruct` | `FEATHERLESS_API_KEY` | Available — opt in   |

To switch models, supply the matching key and pass the builder, e.g. `GenUiSession(modelClientBuilder: GeminiModelClient.new, ...)`. To add a new provider, write a `ModelClient` subclass.

---

## Getting started

### 1. Install Flutter

BayHop targets the Flutter SDK that ships **Dart `^3.12.1`** (see [`pubspec.yaml`](pubspec.yaml)). If you've never installed Flutter, follow the official guide for your OS at [docs.flutter.dev/get-started/install](https://docs.flutter.dev/get-started/install), then confirm your toolchain:

```sh
flutter doctor
```

You want green checkmarks for **Flutter** plus at least one run target (Xcode for iOS, the Android toolchain for Android, or Chrome for web). For the interactive Google Map, use **Chrome**, **iOS**, or **Android**. The native macOS app remains usable, but it shows an unsupported-map panel instead of an interactive map.

> Supported app platforms in this repo: **macOS, iOS, Android, and web**. The real Google Maps renderer is supported on **iOS, Android, and web**. (There are no `windows/` or `linux/` desktop folders; run `flutter create .` if you want to add them.)

### 2. Get your API keys

| Key                                  | Needed for                                                         | Where to get it                                                                                                              |
| ------------------------------------ | ----------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------- |
| **Inception** (`INCEPTION_API_KEY`)  | **Required** — the default model that powers both tabs            | [platform.inceptionlabs.ai](https://platform.inceptionlabs.ai/dashboard/api-keys)                                          |
| **Google Places** (`GOOGLE_PLACES_API_KEY`) | Optional — real place cards in Explore (and Transit place search) | [Google Cloud Console](https://developers.google.com/maps/documentation/places/web-service/get-api-key) → enable **Places API (New)** |
| **Google Maps SDK + Routes** (`GOOGLE_MAPS_API_KEY` / platform key files) | Optional — interactive Google Map plus saved-itinerary transit arrival/departure times | [Google Maps Flutter config](https://developers.google.com/maps/flutter-package/config) plus [Routes API setup](https://developers.google.com/maps/documentation/routes/cloud-setup) |
| **Google Routes override** (`GOOGLE_ROUTES_API_KEY`) | Optional — separate key for saved-itinerary transit timing | [Google Cloud Console](https://developers.google.com/maps/documentation/routes/cloud-setup) → enable **Routes API** |
| **511** (`KEY_511`)                  | Optional — live departures beyond BART (Muni, Caltrain, AC, ferries…) | [511.org Open Data token](https://511.org/open-data/token)                                                              |
| **Transitland** (`TRANSITLAND_API_KEY`) | Optional — live/scheduled departure boards outside the SF Bay Area (any city Transitland covers) | [transit.land signup](https://www.transit.land/documentation#signing-up-for-an-api-key) (free tier, low rate limits) |

**BART real-time departures work out of the box** using BART's public demo key — no setup required. Supply your own with `BART_API_KEY` if you have one. BART and 511 remain the Bay Area sources; Transitland powers departure boards everywhere else.

### 3. Configure your keys

Keys are injected at **build time** as compile-time constants (`String.fromEnvironment`), so they never live in source control. Copy the template and fill in the keys you have:

```sh
cp .env.example .env
# then edit .env and paste your values
```

`.env` is gitignored. At minimum set `INCEPTION_API_KEY`; the other entries can stay blank and those features simply stay off.

Google Places and Google Maps SDK keys are separate. `GOOGLE_PLACES_API_KEY` is used by the Places web service client for cards. Google Maps needs platform setup:

- Android: add `MAPS_API_KEY=your_android_key` to `android/local.properties`.
- iOS: copy `ios/Flutter/MapsSecrets.xcconfig.example` to `ios/Flutter/MapsSecrets.xcconfig` and set `GOOGLE_MAPS_API_KEY=your_ios_key`.
- Web: set `GOOGLE_MAPS_API_KEY` in `.env`; the app loads the Maps JavaScript SDK from that key before rendering the map. Web pins are drawn by the Flutter UI, so no Map ID or marker library is required.

Also set `GOOGLE_MAPS_API_KEY` in `.env` for Android and iOS so the Flutter UI knows the native platform key is configured and does not show the missing-key panel.

There is no `web/maps_config.js` setup anymore. Web map configuration comes from `.env` via `--dart-define-from-file=.env`.

> **Compile-time, not runtime.** Because keys are baked in via `--dart-define`, editing `.env` requires a **restart** (not just hot reload). A plain shell `export INCEPTION_API_KEY=...` is **not** picked up — it must go through `--dart-define`/`--dart-define-from-file`.

### 4. Install dependencies and run

```sh
flutter pub get
```

Then run on your platform of choice, passing the env file:

```sh
# Web (Chrome) — works on any OS and supports the interactive map
flutter run -d chrome --dart-define-from-file=.env

# iOS / Android (device or simulator/emulator running; supports the interactive map)
flutter run -d ios      --dart-define-from-file=.env
flutter run -d <device> --dart-define-from-file=.env

# macOS desktop — usable shell, but Google Maps is unsupported on native desktop
flutter run -d macos --dart-define-from-file=.env
```

The first build takes a minute or two; later runs are faster. Once it's up, pick **Transit** or **Explore**, tap a suggestion, or type a request like _"Next trains from Embarcadero"_.

> **Web note:** browsers may block direct calls to `api.bart.gov` (CORS). Route BART through a small proxy by setting `BART_PROXY_BASE_URL`. Geolocation also prompts differently on web.

> **Web map note:** exposed map areas support panning and zooming. Mouse drag raises/lowers the Transit sheet, and wheel/trackpad scrolling over the sheet stays with the generated UI instead of zooming the map.

> **Tip:** Tired of typing the flag? In VS Code add a `launch.json` config with `"args": ["--dart-define-from-file=.env"]`.

### 5. Deploy on Netlify

This repo includes a Git-based Netlify setup:

- `netlify.toml` tells Netlify to run `bash tool/netlify_build.sh` and publish `build/web`.
- `tool/netlify_build.sh` installs Flutter in Netlify's build environment when needed, runs `flutter pub get`, and builds the Flutter web app.
- The web build uses `--pwa-strategy=none` so new deploys are not held back by Flutter's generated service worker cache.

To connect it:

1. Push this repo to GitHub, GitLab, or Bitbucket.
2. In Netlify, choose **Add new project** -> **Import an existing project**, then select the repo.
3. Leave **Base directory** blank unless the repo is moved into a monorepo subdirectory.
4. Let Netlify read the build settings from `netlify.toml`.
5. Add environment variables in Netlify under **Site configuration** -> **Environment variables**. At minimum set `INCEPTION_API_KEY`; add `GOOGLE_MAPS_API_KEY`, `GOOGLE_PLACES_API_KEY`, `KEY_511`, `TRANSITLAND_API_KEY`, `BART_API_KEY`, or `BART_PROXY_BASE_URL` as needed.
6. Deploy the site. Future pushes to the production branch trigger a fresh Netlify build automatically.

Do not upload or commit `.env` for Netlify. Netlify environment variables replace the local `.env` file during the Git build. For public web deploys, remember that `--dart-define` values are compiled into browser-delivered JavaScript; restrict browser API keys by domain and put sensitive server-side tokens behind a proxy before production use.

---

## Configuration reference

Every setting is a `--dart-define` (or a line in `.env`):

| Variable                | Required?                    | Enables                                                  | Default if unset                       |
| ----------------------- | ---------------------------- | -------------------------------------------------------- | -------------------------------------- |
| `INCEPTION_API_KEY`     | **Yes** (default model)      | The Mercury 2 LLM powering both tabs                     | _Model calls fail with a clear error_  |
| `GOOGLE_PLACES_API_KEY` | For place search             | Explore place cards & Transit place search               | _Place cards show a warning note_      |
| `GOOGLE_MAPS_API_KEY`   | For the map renderer and saved-itinerary transit timing | Loads Maps JavaScript on web, lets Flutter show the native map when Android/iOS platform keys are configured, and calls Google Routes API for data-backed departure/arrival times | _Map shows a missing-key panel; route timing shows unavailable if the key cannot call Routes API_ |
| `GOOGLE_ROUTES_API_KEY` | Optional Routes-only override | Separate Google Routes API key for data-backed departure/arrival times | Falls back to `GOOGLE_MAPS_API_KEY` |
| `KEY_511`               | For non-BART live departures | 511 SF Bay live boards (Muni, Caltrain, AC, ferries…)    | _BART still works; 511 boards error_   |
| `TRANSITLAND_API_KEY`   | For departures outside the Bay Area | Live/scheduled boards in any city Transitland covers | _Global boards show a warning note_    |
| `BART_API_KEY`          | Optional                     | Use your own BART API key                                | Public BART demo key (rate-limited)    |
| `BART_PROXY_BASE_URL`   | Optional                     | Route BART requests through a proxy (e.g. web CORS)      | Direct calls to `api.bart.gov`         |
| `GEMINI_API_KEY`        | Only if you swap to Gemini   | `GeminiModelClient`                                      | —                                      |
| `FEATHERLESS_API_KEY`   | Only if you swap to Featherless | `FeatherlessModelClient`                              | —                                      |

Missing optional keys degrade **per feature** — the app still launches; only the feature that needs the key is affected.

---

## Project layout

```
lib/
├── main.dart                 # entry point → runApp(MainApp)
├── app.dart                  # MaterialApp "BayHop": theme + BayHop design tokens
├── shell_page.dart           # two-tab shell; owns shared location & itinerary state
│
├── conversation.dart         # GenUiSession — app-owned GenUI turn loop (retry, rollback)
├── a2ui_response_parser.dart # synchronous A2UI extraction from a full model reply
├── genui_system_prompt.dart  # assembles the system prompt + strict output contract
├── catalog.dart              # default (Transit) catalog = Basic widgets + transit items
├── prompt.dart               # default (Transit) system prompt — Bay Area transit rules
│
├── model/                    # pluggable LLM clients behind one ModelClient interface
│   ├── model_client.dart     #   the abstraction + the swap point
│   ├── inception_model_client.dart   # ← default (Mercury 2)
│   ├── gemini_model_client.dart      # alternate (opt in)
│   └── featherless_model_client.dart # alternate (opt in)
│
├── shell_page.dart           # the map-first shell: map + search pill + one sheet + badge
├── shell/                    # shell chrome: sheet + mode toggle, search bar, itinerary
│   │                         #   badge/sheet, recenter button, GenUI error card
├── transit/                  # transit GenUI cards, live departures (BART + 511),
│   │                         #   line palette, route geometry, BayHop design system
│   ├── transit_catalog.dart  #   8 transit components the model can emit
│   ├── transit_widgets.dart  #   the card widgets + journey/leg/departure models
│   ├── transit_mode_controller.dart  # transit session + route overlay state
│   ├── transit_sheet_content.dart    # transit sheet body (idle/skeleton/result)
│   ├── bart_departures_client.dart   # BART real-time + 511 Open Data client
│   ├── transit_lines.dart    #   line colors, BART aliases, public demo key
│   ├── transit_route_geometry.dart   # journey → map route overlay
│   ├── bayhop_tokens.dart    #   palette, AI gradient, typography
│   └── bayhop_atoms.dart     #   shared primitives (bullets, journey strip, frosted surface…)
│
├── explore/                  # Explore mode
│   ├── explore_mode_controller.dart  # explore session + browse-history snapshots
│   ├── explore_sheet_content.dart    # explore sheet body (chips + generated content)
│   ├── explore_catalog.dart  #   10 explore components (hero, chips, experience, story, route preview, timeline, game, info panel, regen actions, place search)
│   ├── explore_prompt.dart   #   Explore system prompt
│   ├── explore_widgets.dart  #   explore card widgets (incl. live Places search)
│   ├── itinerary.dart        #   ItineraryStop model + controller (add/reorder/dedupe)
│   ├── itinerary_scope.dart  #   InheritedNotifier so cards show saved state
│   └── itinerary_store.dart  #   shared_preferences persistence
│
├── location/                 # geolocation + map
│   ├── user_location_controller.dart # geolocator-backed location state
│   ├── google_map_background.dart     # Google Maps background + route/POI overlays
│   ├── google_maps_javascript_loader*.dart # web Maps JS loader
│   ├── map_place_overlay.dart         # shared Places/saved-itinerary marker state
│   ├── bay_area_transit_stops.dart    # hardcoded stop dataset + nearest-stop lookup
│   └── ...
│
└── places/                   # Google Places (New) v1 client + result models
```

Start by editing the catalogs and prompts — you can reshape a lot of the experience without touching the plumbing.

---

## Testing & quality

The project lints with [`very_good_analysis`](https://pub.dev/packages/very_good_analysis) and aims for a **zero-issue** analyze and a **green** test run.

```sh
flutter analyze        # static analysis (very_good_analysis rules)
flutter test           # unit + widget tests (flutter_test + mocktail)
dart format .          # format
```

Tests live in `test/`, mirroring the `lib/` structure. For GenUI behavior, cover prompt/catalog assumptions and model-client error paths without requiring a live API call.

---

## Where to go next

- **Teach the model new tricks.** Add a `CatalogItem` to `lib/catalog.dart` or one of the per-tab catalogs. Once it's registered, the model can use it.
- **Change the personality or domain rules.** Edit `lib/prompt.dart` or `lib/explore/explore_prompt.dart`.
- **Try a different model.** Supply the relevant key and pass `GeminiModelClient.new` / `FeatherlessModelClient.new` (or write your own `ModelClient`) to `GenUiSession`.
- **Learn the framework.** See the [`genui` package on pub.dev](https://pub.dev/packages/genui) for the full catalog API and A2UI format.

---

## Notes & limitations

- The bundled BART key (`MW9S-E7SL-26DU-VV8V`) is BART's well-known **public demo key** — fine for local development, not for production traffic.
- Map route geometry is **approximate** (built from hardcoded anchor points and station sequences), not from a routing API.
- Google Maps is the only real map renderer. Native macOS shows an unsupported-map panel instead of falling back to another map provider.
- The map style hides Google's default POI and transit-station labels so BayHop's own route, location, Places, and itinerary pins are the only pins shown.
- Don't ship public web/mobile builds with secrets embedded via `--dart-define`. Use a server-side proxy for production access to keyed APIs (511, Places).

## Data & credits

- Transit data: **BART API** and **511 SF Bay Open Data**.
- Maps: **Google Maps Platform**.
- Places: **Google Places API (New)**.

---

Built on the GenUI Hackathon Starter, developed with 💙 by [Very Good Ventures][very_good_ventures_link] 🦄

[license_badge]: https://img.shields.io/badge/license-MIT-blue.svg
[license_link]: https://opensource.org/licenses/MIT
[very_good_analysis_badge]: https://img.shields.io/badge/style-very_good_analysis-B22C89.svg
[very_good_analysis_link]: https://pub.dev/packages/very_good_analysis
[very_good_ventures_link]: https://verygood.ventures
