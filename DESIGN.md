# BayHop Design System (`DESIGN.md`)

BayHop is a Bay Area transit and city exploration app designed around **Bay Editorial × Swiss Transit Wayfinding** — tactile warm paper, crisp charcoal ink, authentic regional rail colors, and calm, grounded utility.

## Visual Identity & Tokens

### Surfaces (Warm Paper & Stone)
- **Sheet & Panel Canvas (`bgTop` / `bgBottom`)**: `#F6F4EF` / `#EFECE4` (warm paper — never cold blue-gray).
- **Elevated Card & Floating Control (`surface`)**: `#FFFFFF` with a `1px` warm border (`#E2DDD3`) and tight neutral grounding shadow (`rgba(22, 21, 19, 0.08)`, blur `12`, y `4`).
- **Recessed Well / Subtle Fill (`chipBg`)**: `#ECE7DD`.
- **Structural Hairline (`hairline`)**: `#E3DDD3`; strong divider (`faintLine`): `#CFC8BC`.

### Ink Hierarchy (WCAG AA Verified on `#FFFFFF` and `#F6F4EF`)
- **Primary Ink (`ink`)**: `#161513`
- **Secondary Ink (`ink2`)**: `#3E3A35`
- **Muted Metadata (`muted`)**: `#635E56` (≥ 5.4:1 contrast)
- **Eyebrow / Subtle Labels (`faint`)**: `#716B62` (≥ 4.5:1 contrast)

### Accents & Functional Color
- **Primary Interactive Chrome**: `#161513` (charcoal ink buttons, active tabs, and primary actions).
- **Signature Bay Accent — Golden Gate Vermilion (`accent`)**: `#D44A27` (saved itinerary count/pins, active bookmarks, brand transit arc, primary highlights).
- **Coastal Accent — Bay Slate Teal (`teal`)**: `#0E5E63` (live location follow, verified indicators, informational callouts).
- **Semantic Status**: Live/Good `#1F7A4C`, Warning `#C87A00` / text `#965B00`, Severe `#CC2929` / text `#A81E1E`.
- **Official Transit Lines (`lib/transit/transit_lines.dart`)**: BART, Muni Metro, and Caltrain official colors remain the **only** bright saturated palette in Transit mode.

### Typography (Offline-Bundled in `assets/google_fonts/`)
- **Display / Editorial Headings**: `Bricolage Grotesque` (`w600`, `w700`), tight tracking (`-0.4` to `-1.2`).
- **UI Body & Wayfinding**: `Hanken Grotesk` (`w400`–`w800`), minimum `14px` for primary body copy.
- **Data, ETAs, Times & Fares**: `JetBrains Mono` (`w500`–`w800`) with `FontFeature.tabularFigures()` enabled so ticking times and numbers align without jitter.

### Geometry & Components
- **Component Foundation**: Custom-themed `forui` (`lib/theme/bayhop_theme.dart`) — never use default zinc/slate `forui` or stock Material 3 seeded widgets.
- **Iconography**: `phosphoricons_flutter` (`PhosphorIconsRegular` for idle chrome, `PhosphorIconsBold` / `PhosphorIconsFill` for active/selected states).
- **Corner Smoothing (`figma_squircle`)**: Continuous squircle corners — `16px` hero cards, `12px` inputs/thumbnails, `8px` transit line bullets, `24px` sheet tops.
- **Hierarchy Over Boxes**: Use grouped hairline lists (`FTileGroup` / subtle `1px` dividers) for scannable rows (idle actions, search suggestions, place lists, itinerary stops, map spotlight pins). Reserve elevated cards strictly for primary hero objects.

## Copy & Voice
Write like a knowledgeable local transit guide, never an AI assistant:
- Use product-domain progress copy (`"Checking live routes…"`, `"Finding places nearby…"`).
- Hide missing/ungrounded fields cleanly rather than printing `"Unknown"` rows.
- Keep descriptions concise, concrete, and free of travel-brochure clichés (`"hidden gem"`, `"unforgettable"`, `"curated"`).

## Anti-AI Ban List (Hard Rules)
Never introduce any of the following into BayHop:
1. **No blue-to-purple gradients** (`aiBlue → aiPurple`, neon glows, or gradient-masked wordmarks/image fallbacks).
2. **No sparkle icons** (`Icons.auto_awesome`, `auto_awesome_rounded`, or star-burst "AI" badges).
3. **No heavy frosted glassmorphism** (`BackdropFilter` blur + translucent white borders on every floating control).
4. **No colored drop-glow shadows** (purple/blue tinted `BoxShadow`).
5. **No box-in-box nesting** (rounded cards inside rounded cards) or `4px` colored left-border accent stripes on cards.
6. **No rainbow pastel icon squares** behind list-row icons.
7. **No chip/pill walls** (prefer inline middot-separated typographic metadata like `2h 30m · Easy · 1.2 km`).
8. **No AI-wrapper copy** (`"Thinking…"`, `"Designing your cards…"`, `"The model…"`, `"Show as cards"`, `"Regenerate"`, `"generated result cards"`).
