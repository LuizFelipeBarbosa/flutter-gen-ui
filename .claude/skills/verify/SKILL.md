---
name: verify
description: Build, launch, and drive the BayHop Flutter web app to verify map/GenUI changes end-to-end with a CDP-driven Chrome (geolocation override, clicks, screenshots).
---

# Verifying BayHop end-to-end (web)

## Build + serve (use release, not `flutter run -d web-server`)

Dev-mode web-server wedges its debug service if the first browser client
dies, and loads 900+ DDC modules per boot. Release is fast and stable:

```bash
flutter build web --dart-define-from-file=.env   # needs .env with GOOGLE_MAPS_API_KEY etc.
cd build/web && python3 -m http.server 8098 &
```

## Drive it: raw-CDP Chrome driver (no Playwright needed)

Node ≥22 has a built-in WebSocket client. A ~200-line driver script that
launches Chrome with `--remote-debugging-port`, attaches via CDP, and exposes
an HTTP control plane worked well; a known-good copy of the pattern lives in
the session scratchpad as `drive.mjs` (rewrite from this spec if gone):

- Launch: `/Applications/Google Chrome.app/.../Google Chrome
  --remote-debugging-port=9333 --user-data-dir=<tmp> --window-size=430,932`.
  **Run headed** — headless (both default and SwiftShader) fails to
  rasterize map tiles/overlay canvases at some zooms and produces grey maps
  that look like app bugs.
- Grant location + fake position: `Browser.grantPermissions
  {permissions:['geolocation']}` then `Emulation.setGeolocationOverride`
  (page session). Re-set override to simulate movement — the geolocator
  stream picks it up live.
- Control endpoints to expose: `/nav?url=` `/shot?name=` `/click?x=&y=`
  `/drag?...` `/geo?lat=&lng=&acc=` `/type?text=` `/key?key=` `/eval?expr=`
  `/console`.
- Click coordinates are CSS pixels; Flutter renders to canvas so target by
  screenshot inspection. Landmarks at 430×932: search pill ≈(250,39),
  recenter button ≈(461,147), sheet suggestions start ≈y 680.
- Launch Chrome with `nohup`/detached so stopping the driver doesn't kill
  the page; on reattach, find the existing target via `Target.getTargets`.

## Flows worth driving

1. Boot → blue dot at overridden position, nearest-stop chip.
2. Recenter → follow mode (solid blue button); `/geo` move → camera tracks;
   `/drag` on map → follow disengages.
3. Tap the "… → SFO" suggestion → live LLM turn (~30 s) → journey card
   auto-selects → route line + camera fit.
4. Tap a red place pin (Explore/search results) → directions card,
   Walk|Drive|Transit tabs with live computeRoutes durations.

## Gotchas

- **Test web-sensitive numeric code with `flutter test --platform chrome`.**
  dart2js/DDC normalize bitwise results to unsigned 32 bits; the VM suite
  passes while web silently corrupts (this caught a polyline-decoder bug the
  whole VM suite missed).
- To split "my bug vs environment": `git stash -u` → rebuild → same flow →
  compare → `git stash pop`.
- `/eval` + monkey-patching `google.maps.Polyline` captures the actual
  paths handed to the map — decisive when pixels are ambiguous.
- Map JSON console is quiet; check `/console` for Flutter `debugPrint`s.
- To seed a saved itinerary, write localStorage on the app origin and reload:
  `localStorage.setItem('flutter.bayhop.saved_itinerary.v1',
  JSON.stringify(JSON.stringify({version:1, stops:[...]})))` — the double
  encode is required (shared_preferences_web JSON-encodes every value).
