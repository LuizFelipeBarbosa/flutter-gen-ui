import 'package:bayhop/explore/explore_city.dart';
import 'package:bayhop/explore/explore_context.dart';
import 'package:bayhop/explore/explore_context_scope.dart';
import 'package:bayhop/explore/explore_context_widgets.dart';
import 'package:bayhop/explore/explore_preferences.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../support/fakes.dart';

void main() {
  testWidgets('ContextChipRow and RegenerationActions render', (t) async {
    t.view.physicalSize = const Size(1600, 400);
    t.view.devicePixelRatio = 1;
    addTearDown(() {
      t.view.resetPhysicalSize();
      t.view.resetDevicePixelRatio();
    });

    await pumpApp(t, const ContextChipRow(chips: [], onAction: _noop));
    expect(find.byType(ActionChip), findsNothing);

    final ev = <(String, Map<String, Object?>)>[];
    const chips = ['Rainy day', 'Budget', 'Scenic', 'Late night', 'Just vibes'];
    await pumpApp(
      t,
      ContextChipRow(chips: chips, onAction: (n, c) => ev.add((n, c))),
    );
    expect(t.takeException(), isNull);
    Color bg(String s) => t
        .widget<ActionChip>(find.widgetWithText(ActionChip, s))
        .backgroundColor!;
    Color a12(Color c) => c.withValues(alpha: 0.12);
    expect(bg('Rainy day'), BayHopColors.tealSoft);
    expect(bg('Budget'), a12(BayHopColors.good));
    expect(bg('Scenic'), BayHopColors.accentSoft);
    expect(bg('Late night'), BayHopColors.ink.withValues(alpha: 0.08));
    expect(bg('Just vibes'), BayHopColors.surface);

    await t.tap(find.text('Rainy day'));
    expect((ev.single.$1, ev.single.$2['label']), ('regenerate', 'Rainy day'));
    expect(
      ev.single.$2['instruction'],
      'Lean into "Rainy day" for the next suggestions.',
    );

    await pumpApp(t, const RegenerationActions(actions: [], onAction: _noop));
    expect(find.byType(ActionChip), findsNothing);

    ev.clear();
    const acts = [
      RegenerationAction(label: 'Rainy', instruction: 'Indoor.'),
      RegenerationAction(label: 'Cheaper', instruction: 'Low-cost.'),
    ];
    await pumpApp(
      t,
      RegenerationActions(actions: acts, onAction: (n, c) => ev.add((n, c))),
    );
    expect(t.takeException(), isNull);
    expect(
      find.byIcon(PhosphorIconsRegular.slidersHorizontal),
      findsNWidgets(2),
    );
    await t.tap(find.text('Cheaper'));
    expect(
      (ev.single.$1, ev.single.$2['label'], ev.single.$2['instruction']),
      ('regenerate', 'Cheaper', 'Low-cost.'),
    );
  });

  testWidgets('ContextInfoPanel info, warning, unknown, live', (t) async {
    const full = ContextInfoPanel(
      weatherLabel: '18C clear',
      localTimeLabel: 'Sat 14:00',
      dayNote: 'Closures.',
      crowdNote: 'Crowds.',
      safetyNote: 'Well-lit.',
      accessibilityNote: 'Step-free.',
      text: 'Good conditions.',
      sources: ['google_places', 'open_meteo'],
    );
    await pumpApp(t, const SingleChildScrollView(child: full));
    expect(t.takeException(), isNull);
    expect(find.byIcon(PhosphorIconsRegular.info), findsOneWidget);
    for (final s in 'Good conditions.|18C clear|Sat 14:00|Closures.'.split(
      '|',
    )) {
      expect(find.text(s), findsOneWidget);
    }
    for (final s in 'Crowds.|Well-lit.|Step-free.'.split('|')) {
      expect(find.text(s), findsOneWidget);
    }
    expect(find.text('Sources: Google Places · Open-Meteo'), findsOneWidget);

    const warn = ContextInfoPanel(
      tone: 'warning',
      dayNote: 'unknown',
      text: 'X',
    );
    await pumpApp(t, warn);
    expect(find.byIcon(PhosphorIconsRegular.warning), findsOneWidget);
    expect(find.byIcon(PhosphorIconsRegular.info), findsNothing);
    expect(find.text('Unknown'), findsNothing);

    const oak = SelectedCity(
      name: 'Oakland',
      countryCode: 'US',
      latitude: 37.8,
      longitude: -122.27,
      timezone: 'America/Los_Angeles',
    );
    final city = SelectedCityController(oak);
    final prefs = ExplorePreferencesController();
    final ctrl = ExploreContextController(
      cityController: city,
      preferencesController: prefs,
      forecastClient: FakeForecastClient(),
      now: testNow,
    );
    addTearDown(() {
      ctrl.dispose();
      city.dispose();
      prefs.dispose();
    });
    const panel = ContextInfoPanel(weatherLabel: 'W', localTimeLabel: 'T');
    await pumpApp(t, ExploreContextScope(controller: ctrl, child: panel));
    await t.pumpAndSettle();
    expect(find.text('18C rain'), findsOneWidget);
    expect(find.text('Sat 02:00'), findsOneWidget);
    expect(find.text('W'), findsNothing);
    expect(find.text('T'), findsNothing);
  });
}

void _noop(String _, Map<String, Object?> _) {}
