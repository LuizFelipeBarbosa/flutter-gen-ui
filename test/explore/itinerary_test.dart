import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/places/places.dart';
import 'package:flutter_test/flutter_test.dart';

Iterable<String> _titles(ItineraryController c) => c.value.map((s) => s.title);

void main() {
  late ItineraryController c;
  setUp(() {
    c = ItineraryController();
    addTearDown(c.dispose);
  });

  test('adds, dedupes, moves, reorders, removes/undoes, prompts', () {
    const park = PlaceResult(
      id: 'place-1',
      displayName: 'Dolores Park',
      formattedAddress: 'Dolores St, San Francisco, CA',
      latitude: 37.7596,
      longitude: -122.4269,
    );
    const dup = PlaceResult(id: 'place-1', displayName: 'Dup');
    expect((c.addPlace(park), c.addPlace(dup)), (true, false));
    expect(c.value.single.title, 'Dolores Park');
    expect(c.value.single.latitude, 37.7596);
    const a = '1 Ferry Building, San Francisco, CA';
    final fb = {'title': ' Ferry Building ', 'address': a, 'category': 'Food'};
    final fb2 = {'title': 'ferry   building', 'address': a.toLowerCase()};
    expect((c.addFromAction(fb), c.addFromAction(fb2)), (true, false));
    expect((c.value.length, c.value.last.category), (2, 'Food'));
    final probe = {'title': ' ferry building ', 'address': a.toUpperCase()};
    expect(c.containsActionContext(probe), isTrue);
    expect(c.containsActionContext({'title': 'Twin Peaks'}), isFalse);
    c.clear();
    for (final (t, m) in [('Coffee', 30), ('Museum', 90), ('Dinner', 75)]) {
      c.addFromAction({'title': t, 'durationMinutes': m});
    }
    final id = c.value[2].localId;
    c.move(id, -1);
    expect(_titles(c), ['Coffee', 'Dinner', 'Museum']);
    final prompt = c.toPromptContext();
    expect(prompt, contains('Avoid duplicate stops'));
    expect(prompt, contains('Dinner | 75 min visit time'));
    c.remove(id);
    expect(_titles(c), ['Coffee', 'Museum']);
    c.clear();
    expect(c.value, isEmpty);
    expect(c.toPromptContext(), contains('Itinerary: empty'));
    for (final t in ['A', 'B', 'C']) {
      c.addFromAction({'title': t});
    }
    for (final (from, to, want) in [
      (0, 2, ['B', 'C', 'A']),
      (2, 0, ['A', 'B', 'C']),
      (1, 1, ['A', 'B', 'C']),
      (0, 99, ['B', 'C', 'A']),
    ]) {
      c.reorder(from, to);
      expect(_titles(c), want);
    }
    final rem = c.removeStop(c.value[1].localId)!;
    expect((rem.$1.title, rem.$2), ('C', 1));
    expect(c.insertStop(rem.$2, rem.$1), isTrue);
    expect(c.insertStop(1, rem.$1), isFalse);
    expect(c.removeStop('missing'), isNull);
    expect(c.insertStop(99, c.removeStop(c.value.first.localId)!.$1), isTrue);
    expect(_titles(c).last, 'B');
  });

  test('json, replaceAll, edit replace, bulk add, transit prompt', () {
    final stop = ItineraryStop(
      localId: 'stop-8',
      placeId: 'place-1',
      title: 'Ferry Building',
      address: '1 Ferry Building, San Francisco, CA',
      category: 'Food',
      durationMinutes: 45,
      latitude: 37.7955,
      longitude: -122.3937,
      googleMapsUri: Uri.parse('https://maps.google.com/?cid=place-1'),
      notes: 'Snack stop',
    );
    final dec = ItineraryStop.fromJson(stop.toJson());
    expect(dec.toJson(), stop.toJson());
    expect(dec.googleMapsUri, stop.googleMapsUri);
    c.replaceAll(const [
      ItineraryStop(localId: 'stop-7', title: 'Coffee'),
      ItineraryStop(localId: 'stop-9', title: 'Museum'),
      ItineraryStop(localId: 'stop-3', title: 'coffee'),
    ]);
    expect(_titles(c), ['Coffee', 'Museum']);
    c.addFromAction({'title': 'Dinner'});
    expect(c.value.last.localId, 'stop-10');
    const rep = ItineraryEditReplacement(title: 'Gallery');
    final ed = applyItineraryEditOperations(c.value, const [
      ItineraryEditOperation(
        op: 'replace',
        targetTitle: 'Museum',
        replacement: rep,
      ),
    ]);
    expect(ed.stops[1].localId, 'stop-11');
    expect(ed.replacementLocalIds, {'stop-11'});
    expect(ed.removedOrReplacedLocalIds, {'stop-9'});
    c
      ..clear()
      ..addFromAction({'title': 'Coffee'});
    final res = c.addFromActions([
      {'title': 'coffee'},
      {'title': 'Museum', 'durationMinutes': 90},
      {'title': 'museum', 'durationMinutes': 30},
      {'title': 'Dinner'},
    ]);
    expect((res.added, res.skipped, res.total), (2, 2, 4));
    expect(_titles(c), ['Coffee', 'Museum', 'Dinner']);
    expect(c.value[1].durationMinutes, 90);
    c
      ..clear()
      ..addFromAction(stop.toActionContext());
    final transit = c.toTransitPromptContext();
    for (final p in [
      'Saved itinerary stops in order',
      '45 min visit time',
      'coords 37.79550',
      'coordinate-bearing results can appear as Google Map markers',
    ]) {
      expect(transit, contains(p));
    }
    expect(
      c.containsActionContext({
        'title': 'Ferry Building',
        'place': {'id': stop.placeId, 'displayName': 'Ferry Building'},
      }),
      isTrue,
    );

    final noOpMove = applyItineraryEditOperations(c.value, const [
      ItineraryEditOperation(
        op: 'move',
        targetTitle: 'Ferry Building',
        newIndex: 0,
      ),
    ]);
    expect(noOpMove.appliedCount, 0);
  });
}
