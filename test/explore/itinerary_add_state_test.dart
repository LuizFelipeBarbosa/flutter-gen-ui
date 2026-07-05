import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/explore/itinerary_scope.dart';
import 'package:bayhop/places/places.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget buildSearch() {
    return ExplorePlaceSearch(
      title: 'Test places',
      query: 'test places',
      client: _FakePlacesClient(),
      onAction: (_, _) {},
    );
  }

  Future<void> pumpWithScope(
    WidgetTester tester,
    ItineraryController controller,
    Widget child,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ItineraryScope(
          controller: controller,
          child: Scaffold(body: SingleChildScrollView(child: child)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('without a scope, add buttons render the plain add icon', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: buildSearch())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('Add to itinerary'), findsNWidgets(3));
    expect(find.byTooltip('In itinerary'), findsNothing);
  });

  testWidgets('a saved stop flips its add button to a disabled check', (
    tester,
  ) async {
    final controller = ItineraryController()
      ..addFromAction({'id': 'view-stop', 'title': 'View Stop'});
    addTearDown(controller.dispose);

    await pumpWithScope(tester, controller, buildSearch());

    expect(find.byTooltip('Add to itinerary'), findsNWidgets(2));
    expect(find.byTooltip('In itinerary'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
  });

  testWidgets('adding a stop live flips its button without a rebuild', (
    tester,
  ) async {
    final controller = ItineraryController();
    addTearDown(controller.dispose);

    await pumpWithScope(tester, controller, buildSearch());
    expect(find.byTooltip('In itinerary'), findsNothing);

    controller.addFromAction({'id': 'coffee-stop', 'title': 'Coffee Stop'});
    await tester.pumpAndSettle();

    expect(find.byTooltip('In itinerary'), findsOneWidget);
  });
}

class _FakePlacesClient extends GooglePlacesClient {
  _FakePlacesClient() : super(apiKey: 'test-key');

  @override
  Future<List<PlaceResult>> searchText({
    required String query,
    int maxResultCount = 10,
    PlaceSearchCircle? locationBias,
    String? includedType,
    String? languageCode,
    String? regionCode,
    bool? openNow,
  }) async {
    return const [
      PlaceResult(
        id: 'coffee-stop',
        displayName: 'Coffee Stop',
        types: ['cafe'],
      ),
      PlaceResult(id: 'view-stop', displayName: 'View Stop', types: ['park']),
      PlaceResult(
        id: 'museum-stop',
        displayName: 'Museum Stop',
        types: ['museum'],
      ),
    ];
  }
}
