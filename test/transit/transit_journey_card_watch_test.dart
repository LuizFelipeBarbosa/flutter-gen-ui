import 'package:bayhop/transit/journey_watch_controller.dart';
import 'package:bayhop/transit/live_departures_client.dart';
import 'package:bayhop/transit/transit_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Watch renders only for grounded first ride legs', (
    tester,
  ) async {
    final controller = _controller();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _App(
        controller: controller,
        child: Column(
          children: [
            TransitJourneyCard.fromJson(_journeyJson()),
            TransitJourneyCard.fromJson(
              _journeyJson(
                line: 'regional-rail',
                from: 'Oakland',
                to: 'San Jose',
              ),
            ),
          ],
        ),
      ),
    );

    expect(find.text('Watch'), findsOneWidget);
  });

  testWidgets('Watch toggle starts and stops through the card interaction', (
    tester,
  ) async {
    final controller = _controller();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _App(
        controller: controller,
        child: TransitJourneyCard.fromJson(_journeyJson()),
      ),
    );

    await tester.tap(find.text('Watch'));
    await tester.pump();
    expect(controller.activeTarget, isNotNull);
    expect(controller.state.status, JourneyWatchStatus.watching);
    expect(find.text('Watching'), findsOneWidget);

    await tester.tap(find.text('Watching'));
    await tester.pump();
    expect(controller.activeTarget, isNull);
    expect(controller.state.status, JourneyWatchStatus.idle);
    expect(find.text('Watch'), findsOneWidget);
  });
}

JourneyWatchController _controller() => JourneyWatchController(
  client: _StableClient(),
  onReplan: (_) {},
  now: () => DateTime(2026, 7, 10, 9),
  pollInterval: const Duration(days: 1),
);

Map<String, Object?> _journeyJson({
  String line = 'bart-red',
  String from = 'Downtown Berkeley',
  String to = 'SFO',
}) => {
  'recommended': false,
  'from': from,
  'to': to,
  'depart': '9:10',
  'arrive': '10:05',
  'duration': 55,
  'changes': 0,
  'legs': [
    {
      'type': 'ride',
      'line': line,
      'from': from,
      'to': to,
      'mins': 55,
    },
  ],
};

class _App extends StatelessWidget {
  const _App({required this.controller, required this.child});

  final JourneyWatchController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: JourneyWatchScope(controller: controller, child: child),
        ),
      ),
    );
  }
}

class _StableClient extends LiveDeparturesClient {
  @override
  Future<LiveDepartureBoard> fetchBartDepartures(String stationAbbr) async {
    return const LiveDepartureBoard(
      station: 'Downtown Berkeley',
      departures: [
        LiveDeparture(
          line: 'bart-red',
          destination: 'Millbrae',
          minutes: 10,
        ),
      ],
    );
  }
}
