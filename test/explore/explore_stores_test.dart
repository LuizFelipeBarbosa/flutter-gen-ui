import 'package:bayhop/explore/explore_city.dart';
import 'package:bayhop/explore/explore_context_store.dart';
import 'package:bayhop/explore/explore_preferences.dart';
import 'package:bayhop/explore/explore_session_store.dart';
import 'package:bayhop/explore/game_progress.dart';
import 'package:bayhop/explore/game_progress_store.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/explore/itinerary_store.dart';
import 'package:bayhop/model/model_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void _seed(String key, String raw) =>
    SharedPreferences.setMockInitialValues({key: raw});

Future<void> _rejects(
  String key,
  Future<Object?> Function() load,
  List<String> raws, [
  Matcher m = isNull,
]) async {
  for (final raw in raws) {
    _seed(key, raw);
    expect(await load(), m);
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('ItineraryStore round-trip and malformed data', () async {
    final s = ItineraryStore();
    await s.save(const [
      ItineraryStop(
        localId: 'stop-1',
        placeId: 'place-1',
        title: 'Dolores Park',
        address: 'Dolores St, San Francisco, CA',
        category: 'Park',
        latitude: 37.7596,
        longitude: -122.4269,
      ),
    ]);
    final v = await s.load();
    expect(v, hasLength(1));
    expect(v[0].localId, 'stop-1');
    expect((v[0].title, v[0].latitude), ('Dolores Park', 37.7596));

    await _rejects(ItineraryStore.defaultKey, s.load, [
      'not json',
      '{"version":99,"stops":[{"localId":"stop-1","title":"Future"}]}',
    ], isEmpty);
    _seed(
      ItineraryStore.defaultKey,
      '{"version":1,"stops":['
      '{"localId":"stop-1","title":"Valid"},{"localId":"stop-2"},"bad"]}',
    );
    expect((await s.load()).map((e) => e.title), ['Valid']);
  });

  test('ExploreContextStore round-trip, clear, errors', () async {
    final s = ExploreContextStore();
    expect(await s.load(), isNull);
    await s.save(
      const StoredExploreContext(
        city: SelectedCity(
          name: 'Oakland',
          countryCode: 'US',
          latitude: 37.8044,
          longitude: -122.2712,
        ),
        preferences: ExplorePreferences(
          interests: ['food'],
          budget: ExploreBudget.low,
        ),
      ),
    );
    final v = await s.load();
    expect((v?.city?.name, v?.city?.countryCode), ('Oakland', 'US'));
    expect(v?.preferences.interests, ['food']);
    expect(v?.preferences.budget, ExploreBudget.low);
    await s.clear();
    expect(await s.load(), isNull);
    await _rejects(ExploreContextStore.defaultKey, s.load, [
      'not json',
      '{"version":99,"city":{},"preferences":{}}',
    ]);
  });

  test('GameProgressStore round-trip, clear, errors', () async {
    final s = GameProgressStore();
    expect(await s.load(), isNull);
    final day = DateTime.utc(2026, 7, 4);
    await s.save(
      GameProgressState(
        active: const ActiveGameProgress(
          gameType: 'transit_bingo',
          title: 'Transit Bingo',
          reward: 'Transit Bingo champion',
          checkpoints: [
            GameCheckpoint(label: 'Ride BART', done: true),
            GameCheckpoint(label: 'Ride Muni'),
          ],
        ),
        badges: [
          EarnedBadge(
            label: 'Scavenger Hunt champion',
            gameType: 'scavenger_hunt',
            city: 'Oakland',
            earnedAt: day,
          ),
        ],
      ),
    );
    final v = await s.load();
    expect(v?.active?.title, 'Transit Bingo');
    expect(v?.active?.checkpoints.first.done, isTrue);
    expect(v?.badges.single.label, 'Scavenger Hunt champion');
    expect(v?.badges.single.earnedAt, day);
    await s.clear();
    expect(await s.load(), isNull);
    await _rejects(GameProgressStore.defaultKey, s.load, [
      'not json',
      '{"version":99,"active":null,"badges":[]}',
    ]);
  });

  test('ExploreSessionStore round-trip, trim, errors', () async {
    const k = 'Oakland|37.804|-122.271';
    final s = ExploreSessionStore();
    Future<void> save(List<ModelMessage> h, [String req = 'Req']) => s.save(
      StoredExploreSession(cityKey: k, latestRequest: req, history: h),
    );

    await save(const [
      ModelMessage.user('user prompt'),
      ModelMessage.model('model response'),
    ], 'Find dinner nearby');
    final v = await s.load();
    expect((v?.cityKey, v?.latestRequest), (k, 'Find dinner nearby'));
    expect(v?.history.map((m) => (m.role, m.text)), [
      (MessageRole.user, 'user prompt'),
      (MessageRole.model, 'model response'),
    ]);

    await save(List.generate(15, (i) => ModelMessage.user('message-$i')));
    expect(
      (await s.load())?.history.map((m) => m.text),
      List.generate(12, (i) => 'message-${i + 3}'),
    );

    final now = DateTime.now().millisecondsSinceEpoch;
    final stale = now - const Duration(hours: 24, minutes: 1).inMilliseconds;
    await _rejects(ExploreSessionStore.defaultKey, s.load, [
      'not json',
      '{"version":99,"cityKey":"$k","savedAtMillis":$now}',
      '{"version":1,"cityKey":"$k","savedAtMillis":$stale,"history":[]}',
    ]);

    SharedPreferences.setMockInitialValues({});
    await save([ModelMessage.model('x' * 160000)], 'Huge');
    expect(await s.load(), isNull);
  });
}
