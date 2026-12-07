# BayHop 🚆🧭

[![style: very good analysis][very_good_analysis_badge]][very_good_analysis_link]
[![License: MIT][license_badge]][license_link]

**BayHop** is a Flutter **Generative UI (GenUI)** transit and city-exploration app. Instead of answering prompts with walls of markdown text, the assistant replies with **live, interactive Flutter widgets** — route cards, real-time departure boards, grounded place cards, multi-stop itineraries, transit games, and map pins — rendered inside a map-first shell.

It ships with hand-tuned SF Bay Area transit coverage (BART, Muni Metro, Caltrain, AC Transit, VTA, Bay Area ferries, and other 511 operators) alongside worldwide trip planning, departures, and city exploration.

Built with Flutter, Dart, and [`genui`](https://pub.dev/packages/genui) (`0.9.2`, pinned to match the app-owned A2UI prompt and parser pipeline), originally bootstrapped from the [Very Good Ventures GenUI Hackathon Starter](https://github.com/VGVentures/genui_hackathon_starter).

---

## Table of Contents

- [Product Overview](#product-overview)
- [How Generative UI Works in BayHop](#how-generative-ui-works-in-bayhop)
  - [The Core Concept: Catalog + Prompt + A2UI](#the-core-concept-catalog--prompt--a2ui)
  - [End-to-End Turn Pipeline](#end-to-end-turn-pipeline)
  - [Wire Format (A2UI v0.9 Contract)](#wire-format-a2ui-v09-contract)
  - [Generate Structure, Ground Facts Live](#generate-structure-ground-facts-live)
  - [Two-Way Interaction Loop (Local Actions vs. Model Turns)](#two-way-interaction-loop-local-actions-vs-model-turns)
  - [Catalog Reference](#catalog-reference)
  - [Session History, Snapshots & Persistence](#session-history-snapshots--persistence)
- [Model Configuration](#model-configuration)
- [Getting Started](#getting-started)
- [Configuration Reference](#configuration-reference)
- [Deployment (Netlify)](#deployment-netlify)
- [Project Structure](#project-structure)
- [Testing & Code Quality](#testing--code-quality)
- [Extending BayHop](#extending-bayhop)
- [Notes, Limitations & Credits](#notes-limitations--credits)

---

## Product Overview

BayHop uses a **map-first shell** (`lib/shell_page.dart`) with no bottom navigation bar: one full-bleed Google Map, a floating search pill, a recenter/follow button, a floating **Itinerary** badge that opens a modal sheet, and a single draggable bottom sheet switching between **Transit** and **Explore** via a segmented toggle.

### 🚆 Transit Mode (`lib/transit/`)

- **Trip planning (`TransitJourney`)** — 1–3 trip options with recommended highlight, departure/arrival times, duration, transfer count, fare, crowd level, and ordered ride/change/walk legs. Selecting a card draws its route on Google Maps and asynchronously upgrades the polyline via Google Directions when available.
- **Live departure boards (`TransitLiveDepartures`)** — real-time boards from **BART** (`api.bart.gov`, working out of the box via BART's public demo key), **511 SF Bay Open Data** SIRI (Muni, Caltrain, AC Transit, VTA, ferries, and other monitored operators), and **Transitland** for worldwide cities. Boards cache responses for 60 seconds, auto-refresh every 30 seconds while the app is active, and fall back to clearly labeled planned/estimated `TransitDepartures` when live data is unavailable.
- **Journey Watch (`journey_watch_controller.dart`)** — watches a selected BART or Caltrain 511 departure in the background (polling every 75 seconds), surfaces an alert banner if the train drifts late or disappears from the live board, and offers one-tap **Replan** directly back into the Transit GenUI session.
- **Saved-itinerary multi-stop routing (`saved_itinerary_transit_planner.dart` + `TransitItinerary`)** — pre-computes data-backed transit, walking, and driving segments between saved stops using Google Routes and Google Directions, then hands structured facts JSON to the model to render a swipeable per-segment pager (`TransitItinerary`) without hallucinating arrival times.
- **Service alerts, notes, nearby POIs & handoffs** — `TransitAlert`, `TransitNote`, `TransitPlaceSearch` (Google Places), `MapSpotlight` (spatial map pins), `TransitExploreBranch` (one-tap jump into Explore for a destination or corridor), and `SuggestedFollowUps`.

### 🧭 Explore Mode (`lib/explore/`)

- **Worldwide transit-aware city guide** — automatically generates a personalized city overview on open or city switch using live local weather and time (**Open-Meteo**), your selected city (keyless **Open-Meteo** geocoding + **BigDataCloud** reverse geocoding from GPS), and your saved preferences.
- **Tune sheet (`preferences_sheet.dart`)** — persists user mode (`local`, `visiting`, `planning`, `browsing`), interests, budget, walking tolerance, accessibility needs, trip length, and mood.
- **Grounded cards & honest gaps** — photos, ratings, prices, and hours come from **Google Places (New)**; hop times, transfers, and fares come from **Google Routes**. Unverified fields render explicitly as `unknown` with per-card confidence badges (`live`, `verified`, `estimated`, `unknown`).
- **Interactive timelines & user-confirmed itinerary edits** — multi-stop previews (`GeneratedItineraryTimeline`) can save stops or launch **Start navigation** in Transit without saving. `ItineraryEditProposal` lets the model suggest moving, removing, or replacing saved stops without applying anything until the user taps **Apply**.
- **Transit games (`InteractiveGameCard`)** — playable Transit Bingo, Mystery Station, Route Roulette, Neighborhood Quest, Line Crawl, Trivia, and Passport Challenge with tappable checkpoints and locally persisted badges (`GameProgressStore`).
- **Remix chips & back-stack history** — built-in remix chips (*Cheaper*, *Less walking*, *No transfers*, *Add food*, *Indoor*, *More scenic*, *Adventurous*, *Safer at night*, etc.), model-generated `RegenerationActions`, up to 20 back-navigable surface snapshots, and per-city session restoration.

### 🗺️ Map, Itinerary & Turn-by-Turn Directions (`lib/location/`, `lib/directions/`, `lib/shell/`)

- **Custom Google Maps markers (`map_pin_icons.dart`)** — user dot, origin dot, destination teardrop, line-colored transfer dots, numbered purple itinerary discs, Places pins, and `MapSpotlight` annotations rendered into bitmaps at runtime so pins look consistent and stay tappable across web, iOS, and Android.
- **Persistent itinerary (`itinerary_sheet.dart`, `itinerary_store.dart`)** — drag-to-reorder stops, remove with undo, jump straight to **Route this trip** in Transit, and live-sync numbered map pins.
- **Multi-mode turn-by-turn directions (`lib/directions/`)** — tapping a map marker or place opens a dedicated directions sheet fetching **transit**, **walking**, and **driving** routes via Google Routes/Directions with encoded-polyline overlays and a 2-minute cache.

---

## How Generative UI Works in BayHop

### The Core Concept: Catalog + Prompt + A2UI

In a traditional chat app, the user sends text and the model replies with prose. In BayHop, the model replies with **A2UI (`v0.9`)** — a structured JSON specification of UI surfaces and components — which Flutter's `genui` `SurfaceController` turns into live widgets.

Two abstractions control everything the model can produce:

1. **The Catalog (`Catalog`)** — declares every widget the model is allowed to emit, along with its JSON Schema (`json_schema_builder`), short example JSON, and Flutter `CatalogWidgetBuilder`. Because the **same** catalog both generates the schema sent in the system prompt *and* instantiates widgets at render time, the model can never invent an unsupported widget type.
2. **The System Prompt** — defines the domain persona, composition recipes, and strict grounding rules.

BayHop runs two independent `GenUiSession` instances, one per mode:

| Mode | Catalog | System Prompt | Controller |
| --- | --- | --- | --- |
| **Transit** | `lib/catalog.dart` (`BasicCatalogItems` + 10 items in `lib/transit/transit_catalog.dart`) | `lib/prompt.dart` | `lib/transit/transit_mode_controller.dart` |
| **Explore** | `lib/explore/explore_catalog.dart` (`BasicCatalogItems` + 12 custom items) | `lib/explore/explore_prompt.dart` | `lib/explore/explore_mode_controller.dart` |

---

### End-to-End Turn Pipeline

BayHop uses an **app-owned GenUI turn pipeline** (`lib/conversation.dart`, `lib/a2ui_response_parser.dart`, `lib/genui_system_prompt.dart`) rather than blindly streaming raw LLM output straight into the widget tree. This enables transactional validation, clean rollback, automatic retry with error feedback, and predictable degradation.

```text
User prompt or interactive card tap (UserActionEvent)
  │
  ▼
GenUiSession (lib/conversation.dart)
  ├─ 1. Build system prompt once (lib/genui_system_prompt.dart):
  │       appPrompt + A2UI v0.9 protocol + output contract
  │       + catalog prompt rules + A2uiMessage JSON Schema
  ├─ 2. Prepend per-turn context via contextProvider:
  │       current 24h clock time + GPS/nearest stop + saved itinerary
  │       (+ Explore city, live weather/time, preferences, game progress)
  │
  ▼
InceptionModelClient (lib/model/inception_model_client.dart)
  ├─ Sends sliding history window (last 12 messages) over SSE stream
  ├─ Updates liveResponse as chunks arrive ──► GenerationProgress
  │     ("Thinking…" → "Designing your cards…" → "Building card N…")
  └─ Detects timeouts (12s connect / 20s idle) & truncation (finish_reason == "length")
  │
  ▼
parseA2uiResponse (lib/a2ui_response_parser.dart)
  └─ Synchronously extracts A2uiMessage objects from fenced ```json blocks
     (or bare balanced JSON) and separates any stray prose text
  │
  ▼
GenUiSession._apply() → SurfaceController (package:genui)
  ├─ Applies messages transactionally (suppressing intermediate rebuilds)
  ├─ Checks that a touched surface has id "root"
  └─ Validates every touched surface against catalog.definition
        │
        ├─ Valid & clean ──────────────────────► Render in genui Surface
        ├─ Invalid / truncated / missing root ─► Delete created surfaces,
        │                                        roll back ModelClient.history,
        │                                        auto-retry (up to 2 attempts)
        │                                        with exact validation/truncation hint
        └─ Still failing after retries ────────► Graceful fallback:
              • Root surface with minor issues → Surface + GenUiDegradedBanner
              • Plain text only                → GenUiPlainAnswerCard ("Show as cards")
              • Config / timeout / API / JSON  → GenUiErrorCard ("Retry")
```

#### What happens on every step

1. **System prompt & JSON Schema assembly (`lib/genui_system_prompt.dart`)** — `buildGenUiSystemPrompt()` stitches together the mode's domain prompt, the A2UI `v0.9` protocol rules, the single-fenced-JSON-array output format, catalog prompt fragments, and the auto-generated schema from `A2uiMessage.a2uiMessageSchema(catalog)`.
2. **Per-turn context injection (`lib/conversation.dart`)** — Every user turn (or UI interaction payload) is wrapped with the current time (`Current time is HH:mm.`) and the live context string from `contextProvider` (location snapshot, nearest Bay Area stop, saved itinerary, and in Explore: selected city, weather, preferences, and game progress).
3. **Streaming & live progress (`lib/model/inception_model_client.dart`, `lib/shell/generation_progress.dart`)** — `InceptionModelClient` streams OpenAI-compatible Server-Sent Events (`text/event-stream`). As tokens arrive, `ModelClient.latestResponse` updates a `ValueNotifier<String>` that `GenerationProgress` inspects to show real-time phases (*Thinking…* → *Designing your cards…* → *Building card N…*) above a shimmer skeleton.
4. **Synchronous extraction (`lib/a2ui_response_parser.dart`)** — Once the turn stream finishes, `parseA2uiResponse()` extracts `CreateSurface`, `UpdateComponents`, `UpdateDataModel`, and `DeleteSurface` messages from fenced ```` ```json ```` blocks (or balanced bare JSON arrays/objects) while isolating any out-of-band text.
5. **Validation, rollback & automatic retry (`lib/conversation.dart`)** — `GenUiSession._apply()` applies parsed messages to `SurfaceController`, verifies that a `"root"` component exists, and runs `SurfaceDefinition.validate(_catalog.definition)`.
   - If the attempt fails validation, lacks `"root"`, has malformed JSON, or was truncated (`ModelResponseTruncatedException`), `GenUiSession` **deletes any newly created surfaces**, **rolls back `ModelClient.history`** to before the turn, and retries once (`maxAttemptsPerTurn = 2`) with an appended reminder containing the exact validation error or truncation notice.
   - Missing API keys (`ModelConfigurationException`) and non-retryable HTTP errors (anything other than 408, 429, or 5xx) stop immediately without retrying.
   - If the conversation exceeds 48 messages, `GenUiSession` trims older messages down to 24 (aligned on a user message boundary), and `InceptionModelClient` sends a sliding window of the most recent 12 messages per API call.
6. **Clean fallback states (`lib/shell/`)** — Users never see raw broken JSON:
   - `GenUiDegradedBanner` — shown above a renderable surface that still had minor issues on the final retry, with a **Regenerate** action.
   - `GenUiPlainAnswerCard` — shown if the model answered in plain text instead of cards, with a **Show as cards** retry action.
   - `GenUiErrorCard` — shown for missing configuration, timeouts, API errors, or unparseable replies, with a **Retry** action.

---

### Wire Format (A2UI v0.9 Contract)

Every turn creates a fresh surface via a single fenced `json` code block containing a two-element JSON array: first `createSurface`, then `updateComponents` (including exactly one component with `"id": "root"`, typically a `Column` referencing child component IDs):

```json
[
  {
    "version": "v0.9",
    "createSurface": {
      "surfaceId": "s1",
      "catalogId": "https://a2ui.org/specification/v0_9/basic_catalog.json",
      "sendDataModel": true
    }
  },
  {
    "version": "v0.9",
    "updateComponents": {
      "surfaceId": "s1",
      "components": [
        {
          "id": "root",
          "component": "Column",
          "align": "stretch",
          "children": ["journey", "explore", "poi"]
        },
        {
          "id": "journey",
          "component": "TransitJourney",
          "recommended": true,
          "tag": "Direct",
          "from": "Downtown Berkeley",
          "to": "SFO",
          "depart": "9:05",
          "arrive": "10:03",
          "duration": 58,
          "changes": 0,
          "fare": "11.95",
          "crowd": "Some seats",
          "legs": [
            {
              "type": "ride",
              "line": "bart-red",
              "from": "Downtown Berkeley",
              "to": "SFO",
              "mins": 58,
              "stops": 18
            }
          ]
        },
        {
          "id": "explore",
          "component": "TransitExploreBranch",
          "title": "Explore near SFO",
          "subtitle": "Arrival-friendly coffee, food, and quick stops",
          "badge": "Explore",
          "destination": "SFO",
          "query": "Explore arrival-friendly places near SFO after taking BART",
          "actionName": "open_explore"
        },
        {
          "id": "poi",
          "component": "TransitPlaceSearch",
          "title": "Coffee near arrival",
          "query": "coffee near SFO BART",
          "includedType": "cafe",
          "maxResultCount": 4
        }
      ]
    }
  }
]
```

Prompts cap responses at roughly **8 compact components** so responses stay fast and avoid token truncation.

---

### Generate Structure, Ground Facts Live

A central design rule in BayHop is that **the LLM chooses layout, intent, and narrative, while real APIs supply live facts and imagery**. The model is forbidden from inventing image URLs, coordinates, or live departure times.

Instead, generated widgets resolve live data on mount through inherited scopes wired by `BayHopShellPage` (`PlacesScope`, `LiveDeparturesScope`, `MapPlaceOverlayScope`, `MapFocusScope`, `ExploreContextScope`, `ItineraryScope`, `GameProgressScope`):

| Generated Component | What the LLM Emits | What the App Grounds Live |
| --- | --- | --- |
| `TransitLiveDepartures` | `source` (`bart` / `511` / `global`) + station code, agency/stop, or lat/lng | Real-time departures from **BART**, **511 SF Bay SIRI**, or **Transitland** (60s cache, 30s refresh) |
| `ExplorePlaceSearch` / `TransitPlaceSearch` | Natural-language `query`, optional `includedType` / bias | Venues, photos, ratings, addresses, and coordinates via **Google Places (New)** + map markers |
| `PlaceStoryCard` / `ExploreHeroCard` | Narrative + `placeQuery` (with city name) | Photo, rating, price, hours, accessibility via **Google Places (New)**; live weather & local time via **Open-Meteo** |
| `MapSpotlight` | Pin labels + `placeQuery` list (no invented coordinates) | Coordinates resolved via **Google Places (New)**, pushed to `MapPlaceOverlayScope` & camera focused via `MapFocusScope` |
| `TransitRoutePreview` | Hop labels + `destinationQuery` with `"unknown"` placeholders | Travel time, walking time, transfers, and fares via **Google Routes API** |
| `TransitItinerary` | Exact copy of pre-computed `segments` array | Pre-fetched *before* the LLM turn by `SavedItineraryTransitPlanner` via **Google Routes** & **Google Directions** |

---

### Two-Way Interaction Loop (Local Actions vs. Model Turns)

Generated cards are not static views — tapping buttons, chips, or cards dispatches `UserActionEvent` payloads through `Surface`. BayHop splits these events cleanly into two paths:

1. **Handled locally by an `ActionDelegate` (no LLM round-trip)**
   - **`TransitActionDelegate`** (`lib/transit/transit_sheet_content.dart`):
     - `open_explore` / `explore_place` → switches the shell to Explore mode and runs the query.
     - `follow_up` → submits the self-contained follow-up query in Transit mode.
     - `add_itinerary_stop` → saves the venue to `ItineraryController` with a confirmation snackbar.
   - **`ExploreActionDelegate`** (`lib/explore/explore_sheet_content.dart`):
     - `add_itinerary_stop`, `save_experience`, `add_itinerary_stops` → saves one or many stops to the itinerary with deduplication.
     - `apply_itinerary_edits` → applies user-confirmed `move` / `remove` / `replace` operations from `ItineraryEditProposal`.
     - `start_navigation` → hands the generated stops straight to Transit routing without saving them.
     - `game_start` / `game_check` → starts a transit game or toggles a checkpoint and awards badges in `GameProgressController`.
     - `share` → copies formatted experience details to the clipboard.
2. **Forwarded to the LLM via `SurfaceController.onSubmit` (next GenUI turn)**
   - Any `UserActionEvent` that the `ActionDelegate` returns `false` for — such as tapping an Explore `GeneratedExperienceCard` (`open_experience` / `open_place`), a `ContextChipRow` chip, or a `RegenerationActions` chip — bubbles into `SurfaceController.onSubmit`.
   - `GenUiSession._onControllerSubmit()` filters out internal `genui` validation error reports and sends the interaction payload as the next prompt to the model, generating a fresh drilled-down surface.

---

### Catalog Reference

Both catalogs extend `BasicCatalogItems.asCatalog()` (`Column`, `Row`, `Text`, `Button`, `Image`, etc.) with domain-specific components.

#### Transit Catalog (`lib/catalog.dart` + `lib/transit/transit_catalog.dart`)

| Component | Purpose |
| --- | --- |
| `TransitJourney` | Trip option card (1–3 options, one marked `recommended`) with times, fare, crowd, ordered ride/change/walk legs, map selection, and Journey Watch support. |
| `TransitItinerary` | Swipeable multi-segment trip pager for saved itineraries (`available`, `alternatives` with walk/drive, or `unavailable`). |
| `TransitLiveDepartures` | Live departure board backed by BART, 511 SF Bay, or Transitland (`source: bart \| 511 \| global`). |
| `TransitDepartures` | Planned or model-estimated departure board fallback (`live: false`). |
| `TransitExploreBranch` | Tappable Explore handoff card for a destination, transfer hub, or corridor. |
| `TransitPlaceSearch` | Live Google Places POI list near a stop or corridor; plots results as map pins. |
| `MapSpotlight` | Curated legend of 2+ places resolved via Google Places and spotlighted on the map. |
| `TransitAlert` | Line service status card (`good`, `minor`, `major`). |
| `TransitNote` | Short neutral or warning note (fares, transfers, unavailable timing). |
| `SuggestedFollowUps` | 2–4 tappable self-contained follow-up query chips (rendered last). |

#### Explore Catalog (`lib/explore/explore_catalog.dart`)

| Component | Purpose |
| --- | --- |
| `ExploreHeroCard` | City overview hero card with greeting, theme, badges, Places-grounded hero image, and live Open-Meteo weather/time strip. |
| `ContextChipRow` | Tappable context descriptor chips (e.g., *Rainy*, *Indoor*, *No Transfer*, *Cheap*). |
| `GeneratedExperienceCard` | Tappable experience idea (`open_experience` or `open_place`) with `whyRecommended`, duration, transit difficulty, walking/budget labels, and confidence badge. |
| `PlaceStoryCard` | Narrative spotlight for one destination, grounded via Google Places (`placeQuery`) with photo, rating, hours, and nearby pairings. |
| `TransitRoutePreview` | Single transit hop preview whose live times, transfers, and fares are filled by Google Routes. |
| `GeneratedItineraryTimeline` | Ordered multi-stop plan (`stop`, `food`, `rest`) with bulk **Add all** and **Start navigation** actions. |
| `ItineraryEditProposal` | User-confirmed proposal to `move`, `remove`, or `replace` existing saved itinerary stops. |
| `InteractiveGameCard` | Playable transit game (`transit_bingo`, `mystery_station`, `route_roulette`, `neighborhood_quest`, `line_crawl`, `trivia`, `passport_challenge`) with checkpoints and badge rewards. |
| `ContextInfoPanel` | Trust panel surfacing live conditions, caveats, and explicit data sources (`google_places`, `google_routes`, `open_meteo`, `model_estimate`). |
| `RegenerationActions` | Model-authored concrete refinement chips that rewrite the current result. |
| `ExplorePlaceSearch` | Grounded Google Places venue browser (`list`, `carousel`, or `mosaic`) with map pin sync. |
| `MapSpotlight` | Shared curated spatial pin legend resolved via Google Places and focused on the map. |

---

### Session History, Snapshots & Persistence

- **Explore browse stack (`lib/explore/explore_mode_controller.dart`)** — Each completed Explore surface is captured as an immutable `ExploreSurfaceSnapshot` (up to 20 entries), powering instant **Back** navigation without re-querying the LLM.
- **Per-city Explore session restore (`lib/explore/explore_session_store.dart`)** — The active Explore conversation history is saved per city key. Reopening the app restores the last valid surface synchronously via `GenUiSession.restoreConversation()` instead of spending a new LLM turn.
- **Local persistence (`lib/util/versioned_json_store.dart`)** — Saved itinerary stops (`ItineraryStore`), selected city and preferences (`ExploreContextStore`), and transit game progress/badges (`GameProgressStore`) persist locally via versioned JSON stores backed by `shared_preferences`.

---

## Model Configuration

`InceptionModelClient` (`lib/model/inception_model_client.dart`) is the sole production-wired `ModelClient`. It calls any **OpenAI-compatible `/chat/completions`** streaming endpoint and defaults to **Inception Labs Mercury 3** (`https://api.inceptionlabs.ai/v1`, model `mercury-3`).

Override the model or endpoint at build time without writing code:

| Variable | Default | Notes |
| --- | --- | --- |
| `INCEPTION_API_KEY` | *(required)* | Bearer token sent in `Authorization: Bearer ...`. |
| `BAYHOP_MODEL_BASE_URL` | `https://api.inceptionlabs.ai/v1` | Base URL for any OpenAI-compatible chat-completions server. |
| `BAYHOP_MODEL_ID` | `mercury-3` | Model identifier sent in the request payload. |
| `BAYHOP_MODEL_TEMPERATURE` | `0.75` | Sampling temperature. |
| `BAYHOP_MODEL_MAX_TOKENS` | `8192` | Max output tokens per turn. |
| `BAYHOP_MODEL_REASONING_EFFORT` | `medium` | Accepts `instant`, `low`, `medium`, `high`, or **`none`** (omits `reasoning_effort` completely for OpenAI-compatible providers that reject non-standard fields). |

To integrate a non-OpenAI-compatible protocol instead, subclass `ModelClient` (`lib/model/model_client.dart`), implement `Stream<String> generateResponse()`, and pass its constructor as `modelClientBuilder` to `GenUiSession` (or via `BayHopShellPage`).

---

## Getting Started

### 1. Prerequisites

BayHop targets a Flutter SDK shipping **Dart `^3.12.1`** (see `pubspec.yaml`). Install Flutter from [docs.flutter.dev/get-started/install](https://docs.flutter.dev/get-started/install) and verify your setup:

```sh
flutter doctor
```

Supported platforms in this repo: **Web (Chrome), iOS, Android, and macOS**.

- **Interactive Google Map** works on **Chrome (web), iOS, and Android**.
- **macOS desktop** runs the full GenUI shell, but displays an unsupported-map panel because `google_maps_flutter` does not support native macOS.

### 2. Configure API Keys

Keys are injected at **compile time** via `--dart-define` / `--dart-define-from-file` (`String.fromEnvironment`). A plain shell `export` is **not** read by Flutter, and editing `.env` requires a full app restart (not hot reload).

```sh
cp .env.example .env
# Edit .env and paste at least INCEPTION_API_KEY
```

`.env` is gitignored. Missing optional keys degrade **per feature** — the app still runs cleanly.

#### Platform setup for Google Maps

Google Places (`GOOGLE_PLACES_API_KEY`) and Google Maps SDK (`GOOGLE_MAPS_API_KEY`) are configured separately:

- **Web**: Set `GOOGLE_MAPS_API_KEY` in `.env`. `lib/location/google_maps_javascript_loader_web.dart` dynamically loads the Maps JavaScript SDK from that key before rendering the map.
- **Android**: Add `MAPS_API_KEY=your_android_key` to `android/local.properties` **and** set `GOOGLE_MAPS_API_KEY` in `.env` so the Flutter UI knows native Maps is configured.
- **iOS**: Copy `ios/Flutter/MapsSecrets.xcconfig.example` to `ios/Flutter/MapsSecrets.xcconfig`, set `GOOGLE_MAPS_API_KEY=your_ios_key`, **and** set `GOOGLE_MAPS_API_KEY` in `.env`.

### 3. Install Dependencies & Run

```sh
flutter pub get

# Web (Chrome) — interactive Google Map on any OS
flutter run -d chrome --dart-define-from-file=.env

# iOS / Android — interactive Google Map
flutter run -d ios      --dart-define-from-file=.env
flutter run -d <device> --dart-define-from-file=.env

# macOS desktop — shell without interactive map
flutter run -d macos --dart-define-from-file=.env
```

> **Web CORS note:** Browsers may block direct requests to `api.bart.gov`. Set `BART_PROXY_BASE_URL` in `.env` to route BART requests through a small CORS-friendly proxy.

> **Web map interaction note:** `PointerInterceptor` ensures dragging the sheet and wheel/trackpad scrolling over generated cards stay with the UI instead of panning or zooming the underlying map.

---

## Configuration Reference

All settings are supplied via `--dart-define` or `.env` (`--dart-define-from-file=.env`):

| Variable | Required? | Purpose | Default / Behavior When Unset |
| --- | --- | --- | --- |
| `INCEPTION_API_KEY` | **Yes** | Authenticates `InceptionModelClient` (default: Mercury 3) | Model calls fail fast with a configuration error card |
| `GOOGLE_PLACES_API_KEY` | Optional | Google Places (New) cards, photos, hours, `MapSpotlight`, and POI markers | Place search cards show a configuration warning; stories render without live Places grounding |
| `GOOGLE_MAPS_API_KEY` | Optional | Google Maps rendering (web JS loader + native presence flag) and default key for Google Routes/Directions | Map shows a missing-key panel; route timing falls back when Routes API is unavailable |
| `GOOGLE_ROUTES_API_KEY` | Optional | Dedicated Google Routes API key for saved-itinerary planning, `TransitRoutePreview`, and turn-by-turn directions | Falls back to `GOOGLE_MAPS_API_KEY` |
| `KEY_511` | Optional | 511 SF Bay Open Data SIRI live departures (Muni, Caltrain, AC Transit, VTA, ferries…) | BART still works; 511 boards report an error / fall back |
| `TRANSITLAND_API_KEY` | Optional | Live and scheduled departure boards outside the SF Bay Area | Global boards show a warning note |
| `BART_API_KEY` | Optional | Personal BART API key | Uses BART's public demo key (`MW9S-E7SL-26DU-VV8V`) |
| `BART_PROXY_BASE_URL` | Optional | Proxy base URL for BART API calls (useful for web CORS) | Calls `api.bart.gov` directly |
| `BAYHOP_MODEL_BASE_URL` | Optional | OpenAI-compatible API base URL | `https://api.inceptionlabs.ai/v1` |
| `BAYHOP_MODEL_ID` | Optional | Model ID | `mercury-3` |
| `BAYHOP_MODEL_TEMPERATURE` | Optional | Sampling temperature | `0.75` |
| `BAYHOP_MODEL_MAX_TOKENS` | Optional | Max output tokens per turn | `8192` |
| `BAYHOP_MODEL_REASONING_EFFORT` | Optional | Reasoning effort (`instant`, `low`, `medium`, `high`, or `none`) | `medium` |

Keyless services used automatically with zero configuration: **Open-Meteo** (weather forecasts + city geocoding) and **BigDataCloud** (reverse geocoding on initial GPS fix).

---

## Deployment (Netlify)

The repo ships with a ready-to-use Git-based Netlify web deployment config:

- **`netlify.toml`** runs `bash tool/netlify_build.sh`, publishes `build/web`, sets SPA fallback redirects (`/* → /index.html`), and applies `no-cache` / `must-revalidate` headers to entry assets (`index.html`, `flutter_bootstrap.js`, `version.json`, `main.dart.js`).
- **`tool/netlify_build.sh`** installs Flutter (`FLUTTER_VERSION`, pinned to `3.44.4` in `netlify.toml`) if needed, runs `flutter pub get`, forwards configured Netlify environment variables (`INCEPTION_API_KEY`, `GOOGLE_PLACES_API_KEY`, `GOOGLE_MAPS_API_KEY`, `KEY_511`, `TRANSITLAND_API_KEY`, `BART_API_KEY`, `BART_PROXY_BASE_URL`) as `--dart-define` flags, and runs `flutter build web --release`.

> **Security note for public web deploys:** Values passed via `--dart-define` are compiled into client-delivered JavaScript. Restrict browser-facing Google keys by HTTP referrer and move sensitive server tokens behind a backend proxy before public production deployment.

---

## Project Structure

```text
lib/
├── main.dart                       # Entry point → runApp(MainApp)
├── app.dart                        # MaterialApp "BayHop", Hanken Grotesk theme, text-scale clamping
├── shell_page.dart                 # Map-first shell; wires scopes, location, itinerary, modes & directions
│
├── conversation.dart               # GenUiSession: turn loop, context injection, validation, rollback & retry
├── a2ui_response_parser.dart       # Synchronous A2UI extraction from fenced/bare JSON replies
├── genui_system_prompt.dart        # System prompt + A2UI v0.9 protocol + catalog JSON Schema assembly
├── catalog.dart                    # Transit catalog = BasicCatalogItems + transitCatalogItems
├── prompt.dart                     # Transit system prompt (Bay Area + worldwide transit rules)
│
├── model/
│   ├── model_client.dart           # ModelClient abstraction, message history & typed exceptions
│   └── inception_model_client.dart # OpenAI-compatible SSE client (default: Inception Mercury 3)
│
├── shell/                          # Shell chrome: draggable sheet, mode toggle, search pill,
│                                   #   itinerary badge/sheet, recenter button, generation progress,
│                                   #   error/plain-answer/degraded cards, surface motion
├── transit/                        # Transit mode: catalog (10 items), widgets, controller, sheet,
│                                   #   BART/511/Transitland live departures, Journey Watch,
│                                   #   saved-itinerary planner, route geometry, BayHop tokens & atoms
├── explore/                        # Explore mode: catalog (12 items), prompt, widgets, controller,
│                                   #   sheet, city picker, Tune preferences, itinerary controller/store,
│                                   #   game progress, session snapshot/restore store
├── directions/                     # Multi-mode turn-by-turn directions (Google Routes/Directions,
│                                   #   encoded polyline decoder, route overlay, sheet UI)
├── location/                       # Geolocator tracking, Google Maps widget & web JS loader,
│                                   #   custom marker bitmaps, MapSpotlight, Bay Area stop dataset,
│                                   #   Open-Meteo geocoding & BigDataCloud reverse geocoding
├── places/                         # Google Places (New) client, result models & PlacesScope
├── weather/                        # Keyless Open-Meteo forecast client
└── util/                           # Shared KeyedAsyncCache, HTTP/JSON helpers & versioned JSON stores

test/                               # Offline unit & widget test suite mirroring lib/
├── genui_render_harness.dart       # Production A2UI envelope + SurfaceController + offline fakes
├── live_genui_smoke_test.dart      # Opt-in live smoke test against the real Inception API
└── ...                             # Directions, Explore, Location, Model, Places, Shell, Transit, Util, Weather

tool/
├── run_web_tests.sh                # Chrome-only test lane for dart2js-sensitive bitwise arithmetic
└── netlify_build.sh                # Netlify Flutter Web release build script
```

---

## Testing & Code Quality

BayHop enforces `very_good_analysis` (`analysis_options.yaml`) with zero warnings and maintains an offline `flutter_test` + `mocktail` suite mirroring `lib/`.

```sh
# Static analysis (must report zero issues)
flutter analyze

# Format Dart sources
dart format .

# Full offline unit & widget test suite
flutter test
```

### Shared GenUI Render Harness (`test/genui_render_harness.dart`)

Catalog and surface widget tests use `test/genui_render_harness.dart`, which wraps component examples in the real production A2UI `v0.9` envelope, parses them with `parseA2uiResponse`, drives a real `SurfaceController`, pumps a `Surface`, and injects offline fakes (`FakePlacesClient`, `FakeLiveDeparturesClient`, `MapPlaceOverlayController`).

### Chrome Web-Critical Test Lane (`tool/run_web_tests.sh`)

```sh
bash tool/run_web_tests.sh
```

Runs `test/directions/encoded_polyline_test.dart` and `test/transit/transit_lines_test.dart` (tagged `web-critical` in `dart_test.yaml`) under `flutter test --platform chrome` to catch dart2js bitwise/integer arithmetic differences that Dart VM tests cannot expose.

### Opt-In Live GenUI Smoke Test (`test/live_genui_smoke_test.dart`)

Skipped during normal `flutter test` runs. To exercise the real Inception API end to end (requires `INCEPTION_API_KEY` in `.env`):

```sh
flutter test test/live_genui_smoke_test.dart \
  --dart-define-from-file=.env \
  --dart-define=RUN_LIVE_GENUI_SMOKE=true
```

---

## Extending BayHop

- **Add a new generated UI component:** Define a `CatalogItem` with a `json_schema_builder` schema, example JSON, and `widgetBuilder` in `lib/transit/transit_catalog.dart` or `lib/explore/explore_catalog.dart`, and add usage guidance to its prompt rules. Because `buildGenUiSystemPrompt()` derives the JSON Schema directly from the catalog, the model can emit your new widget immediately.
- **Wire a local card action:** Dispatch a `UserActionEvent` from your widget and handle it in `TransitActionDelegate` or `ExploreActionDelegate` for local side-effects — or leave it unhandled to send the interaction payload straight back to `GenUiSession` as the next generative turn.
- **Tune persona or domain rules:** Edit `lib/prompt.dart` (Transit) or `lib/explore/explore_prompt.dart` (Explore).
- **Use another OpenAI-compatible model:** Set `BAYHOP_MODEL_BASE_URL`, `BAYHOP_MODEL_ID`, `INCEPTION_API_KEY`, and `BAYHOP_MODEL_REASONING_EFFORT=none` in `.env`.

---

## Notes, Limitations & Credits

- **BART public demo key:** The bundled `MW9S-E7SL-26DU-VV8V` key is BART's public demo key — suitable for development, not high-volume production traffic.
- **Route geometry fallback:** When Google Directions is unconfigured or unavailable, Transit route overlays fall back to approximate polylines constructed from built-in Bay Area station coordinates.
- **Google Maps platform support:** Google Maps is the only map renderer; native macOS displays an unsupported-map panel. Default Google POI and transit-station labels are styled out so BayHop's own pins remain clean and readable.
- **Data providers:** BART Real-Time API, 511 SF Bay Open Data, Transitland, Google Maps Platform (Maps SDK, Places API New, Routes & Directions APIs), Open-Meteo (forecasts & geocoding), and BigDataCloud (reverse geocoding).
- **License:** MIT — see [`LICENSE`](LICENSE).

---

Originally bootstrapped from the GenUI Hackathon Starter by [Very Good Ventures][very_good_ventures_link] 🦄

[license_badge]: https://img.shields.io/badge/license-MIT-blue.svg
[license_link]: https://opensource.org/licenses/MIT
[very_good_analysis_badge]: https://img.shields.io/badge/style-very_good_analysis-B22C89.svg
[very_good_analysis_link]: https://pub.dev/packages/very_good_analysis
[very_good_ventures_link]: https://verygood.ventures
