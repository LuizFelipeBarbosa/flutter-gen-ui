import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/places/places_scope.dart';
import 'package:bayhop/transit/live_departures_board.dart';
import 'package:bayhop/transit/live_departures_client.dart';
import 'package:bayhop/transit/live_departures_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

void main() {
  const embr = LiveDeparturesRequest.bart(stationAbbr: 'EMBR');
  Future<void> pump(WidgetTester t, Widget w) async {
    await pumpApp(t, SingleChildScrollView(child: w));
    await t.pump();
  }

  testWidgets('LiveDeparturesScope shares client; override wins', (t) async {
    final s1 = _DepClient();
    const b1 = LiveTransitDeparturesBoard(request: embr);
    await pump(t, LiveDeparturesScope(client: s1, child: b1));
    expect(s1.calls, 1);
    await t.pumpWidget(const SizedBox.shrink());
    expect(s1.closed, isFalse);

    final s2 = _DepClient();
    final inj = _DepClient();
    final b2 = LiveTransitDeparturesBoard(request: embr, client: inj);
    await pump(t, LiveDeparturesScope(client: s2, child: b2));
    expect(inj.calls, 1);
    expect(s2.calls, 0);
    await t.pumpWidget(const SizedBox.shrink());
    expect(inj.closed, isFalse);
  });

  testWidgets('PlacesScope shares client and never closes it', (t) async {
    final c = _PlaceClient();
    final card = ExplorerOptionCard(
      title: 'Ferry Building',
      query: 'ferry building',
      actionName: 'openOption',
      placeQuery: 'Ferry Building San Francisco',
      onAction: (_, _) {},
    );
    await pump(t, PlacesScope(client: c, child: card));
    expect(c.queries, hasLength(1));
    await t.pumpWidget(const SizedBox.shrink());
    expect(c.closed, isFalse);
  });
}

class _DepClient extends FakeLiveDeparturesClient {
  int calls = 0;
  bool closed = false;
  @override
  Future<LiveDepartureBoard> fetch(LiveDeparturesRequest r) {
    calls++;
    return super.fetch(r);
  }

  @override
  void close() => closed = true;
}

class _PlaceClient extends FakePlacesClient {
  bool closed = false;
  @override
  void close() => closed = true;
}
