import 'package:bayhop/explore/game_progress.dart';
import 'package:bayhop/util/versioned_json_store.dart';

class GameProgressStore {
  GameProgressStore({
    SharedPreferencesLoader? preferencesLoader,
    this.key = defaultKey,
  }) : _store = VersionedJsonStore(
         storageKey: key,
         preferencesLoader: preferencesLoader,
         decode: GameProgressState.fromJson,
         encode: (state) => state.toJson(),
       );

  static const defaultKey = 'bayhop.game_progress.v1';
  final String key;
  final VersionedJsonStore<GameProgressState> _store;

  Future<GameProgressState?> load() => _store.load();
  Future<void> save(GameProgressState state) => _store.save(state);
  Future<void> clear() => _store.clear();
}
