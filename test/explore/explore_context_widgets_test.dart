import 'package:bayhop/explore/explore_city.dart';
import 'package:bayhop/explore/explore_context.dart';
import 'package:bayhop/explore/explore_context_scope.dart';
import 'package:bayhop/explore/explore_context_widgets.dart';
import 'package:bayhop/explore/explore_preferences.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/weather/weather.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ContextChipRow', () {
    testWidgets('renders the given chips', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ContextChipRow(
              chips: ['Rainy day', 'Budget friendly'],
              onAction: _ignoreAction,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('Rainy day'), findsOneWidget);
      expect(find.text('Budget friendly'), findsOneWidget);
    });

    testWidgets('an empty chip list renders nothing', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ContextChipRow(chips: [], onAction: _ignoreAction),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(ActionChip), findsNothing);
    });

    testWidgets('tints chips by keyword', (tester) async {
      tester.view.physicalSize = const Size(1600, 400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ContextChipRow(
              chips: [
                'Rainy afternoon',
                'Budget friendly',
                'Scenic overlook',
                'Late night eats',
                'Just vibes',
              ],
              onAction: _ignoreAction,
            ),
          ),
        ),
      );
      await tester.pump();

      Color colorFor(String label) => tester
          .widget<ActionChip>(find.widgetWithText(ActionChip, label))
          .backgroundColor!;

      expect(
        colorFor('Rainy afternoon'),
        BayHopColors.aiBlue.withValues(alpha: 0.12),
      );
      expect(
        colorFor('Budget friendly'),
        BayHopColors.good.withValues(alpha: 0.12),
      );
      expect(
        colorFor('Scenic overlook'),
        BayHopColors.aiPurple.withValues(alpha: 0.12),
      );
      expect(
        colorFor('Late night eats'),
        BayHopColors.ink.withValues(alpha: 0.08),
      );
      expect(colorFor('Just vibes'), BayHopColors.chipBg);
    });

    testWidgets(
      'tapping a chip dispatches regenerate with an instruction and label',
      (tester) async {
        final events = <(String, Map<String, Object?>)>[];
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ContextChipRow(
                chips: const ['Rainy day'],
                onAction: (name, context) => events.add((name, context)),
              ),
            ),
          ),
        );
        await tester.pump();

        await tester.tap(find.text('Rainy day'));
        await tester.pump();

        expect(events, hasLength(1));
        final (name, context) = events.single;
        expect(name, 'regenerate');
        expect(
          context['instruction'],
          'Lean into "Rainy day" for the next suggestions.',
        );
        expect(context['label'], 'Rainy day');
      },
    );
  });

  group('RegenerationActions', () {
    testWidgets("renders each action's label with a spark avatar", (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: RegenerationActions(
              actions: [
                RegenerationAction(
                  label: 'Make it rainy-day friendly',
                  instruction: 'Prefer indoor stops.',
                ),
                RegenerationAction(
                  label: 'Cheaper please',
                  instruction: 'Prefer free or low-cost stops.',
                ),
              ],
              onAction: _ignoreAction,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('Make it rainy-day friendly'), findsOneWidget);
      expect(find.text('Cheaper please'), findsOneWidget);
      expect(find.byIcon(Icons.auto_awesome_rounded), findsNWidgets(2));
    });

    testWidgets('an empty action list renders nothing', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: RegenerationActions(actions: [], onAction: _ignoreAction),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(ActionChip), findsNothing);
    });

    testWidgets(
      'tapping an action dispatches regenerate with its instruction',
      (tester) async {
        final events = <(String, Map<String, Object?>)>[];
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: RegenerationActions(
                actions: const [
                  RegenerationAction(
                    label: 'Cheaper please',
                    instruction: 'Prefer free or low-cost stops.',
                  ),
                ],
                onAction: (name, context) => events.add((name, context)),
              ),
            ),
          ),
        );
        await tester.pump();

        await tester.tap(find.text('Cheaper please'));
        await tester.pump();

        expect(events, hasLength(1));
        final (name, context) = events.single;
        expect(name, 'regenerate');
        expect(context['instruction'], 'Prefer free or low-cost stops.');
        expect(context['label'], 'Cheaper please');
      },
    );
  });

  group('ContextInfoPanel', () {
    testWidgets(
      'renders the text, notes, and sources footer with an info tone',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: ContextInfoPanel(
                  weatherLabel: '18C clear',
                  localTimeLabel: 'Sat 14:00',
                  dayNote: 'Fleet Week road closures nearby.',
                  crowdNote: 'Expect weekend crowds.',
                  safetyNote: 'Well-lit and busy after dark.',
                  accessibilityNote: 'Step-free from the plaza.',
                  sources: ['google_places', 'open_meteo'],
                  text: 'Good conditions for an outdoor plan.',
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(find.byIcon(Icons.info_outline_rounded), findsOneWidget);
        expect(
          find.text('Good conditions for an outdoor plan.'),
          findsOneWidget,
        );
        expect(find.text('18C clear'), findsOneWidget);
        expect(find.text('Sat 14:00'), findsOneWidget);
        expect(
          find.text('Fleet Week road closures nearby.'),
          findsOneWidget,
        );
        expect(find.text('Expect weekend crowds.'), findsOneWidget);
        expect(find.text('Well-lit and busy after dark.'), findsOneWidget);
        expect(find.text('Step-free from the plaza.'), findsOneWidget);
        expect(
          find.text('Sources: Google Places · Open-Meteo'),
          findsOneWidget,
        );
      },
    );

    testWidgets('a warning tone shows the warning icon', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ContextInfoPanel(
              tone: 'warning',
              text: 'Trail closed for maintenance.',
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
      expect(find.byIcon(Icons.info_outline_rounded), findsNothing);
    });

    testWidgets('an unknown dayNote renders a muted Unknown value', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: ContextInfoPanel(dayNote: 'unknown')),
        ),
      );
      await tester.pump();

      expect(find.text('Unknown'), findsOneWidget);
    });

    testWidgets(
      'live weather and local time overwrite the model-provided labels',
      (tester) async {
        final harness = _ContextHarness(city: _tokyo);
        addTearDown(harness.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ExploreContextScope(
                controller: harness.controller,
                child: const ContextInfoPanel(
                  weatherLabel: 'Model weather',
                  localTimeLabel: 'Model time',
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('18C rain'), findsOneWidget);
        expect(find.text('Sat 07:30'), findsOneWidget);
        expect(find.text('Model weather'), findsNothing);
        expect(find.text('Model time'), findsNothing);
      },
    );
  });
}

void _ignoreAction(String actionName, Map<String, Object?> context) {}

const _tokyo = SelectedCity(
  name: 'Tokyo',
  countryCode: 'JP',
  latitude: 35.6762,
  longitude: 139.6503,
  timezone: 'Asia/Tokyo',
);

class _ContextHarness {
  _ContextHarness({required SelectedCity city})
    : city = SelectedCityController(city),
      forecast = _FakeForecastClient() {
    forecast.now = () => now;
    controller = ExploreContextController(
      cityController: this.city,
      preferencesController: preferences,
      forecastClient: forecast,
      now: () => now,
    );
  }

  final DateTime now = DateTime.utc(2026, 7, 3, 22, 30);
  final SelectedCityController city;
  final preferences = ExplorePreferencesController();
  final _FakeForecastClient forecast;
  late final ExploreContextController controller;

  void dispose() {
    controller.dispose();
    city.dispose();
    preferences.dispose();
  }
}

class _FakeForecastClient extends OpenMeteoForecastClient {
  DateTime Function() now = DateTime.now;

  @override
  Future<WeatherSnapshot> fetchCurrent({
    required double latitude,
    required double longitude,
  }) async {
    return WeatherSnapshot(
      fetchedAt: now(),
      temperatureC: 18.2,
      weatherCode: 61,
      timezone: 'Asia/Tokyo',
      utcOffsetSeconds: 9 * 3600,
    );
  }
}
