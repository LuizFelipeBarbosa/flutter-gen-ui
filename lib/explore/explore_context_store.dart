import 'package:bayhop/explore/explore_city.dart';
import 'package:bayhop/explore/explore_preferences.dart';
import 'package:bayhop/util/json.dart' as json_util;
import 'package:bayhop/util/versioned_json_store.dart';

class StoredExploreContext {
  const StoredExploreContext({
    this.city,
    this.preferences = const ExplorePreferences(),
  });

  final SelectedCity? city;
  final ExplorePreferences preferences;
}

class ExploreContextStore {
  ExploreContextStore({
    SharedPreferencesLoader? preferencesLoader,
    this.key = defaultKey,
  }) : _store = VersionedJsonStore(
         storageKey: key,
         preferencesLoader: preferencesLoader,
         decode: (payload) => StoredExploreContext(
           city: payload['city'] is Map
               ? SelectedCity.tryParse(payload['city'])
               : null,
           preferences: payload['preferences'] is Map
               ? ExplorePreferences.fromJson(
                   json_util.map(payload['preferences']),
                 )
               : const ExplorePreferences(),
         ),
         encode: (value) => {
           'city': value.city?.toJson(),
           'preferences': value.preferences.toJson(),
         },
       );

  static const defaultKey = 'bayhop.explore_context.v1';
  final String key;
  final VersionedJsonStore<StoredExploreContext> _store;

  Future<StoredExploreContext?> load() => _store.load();
  Future<void> save(StoredExploreContext value) => _store.save(value);
  Future<void> clear() => _store.clear();
}
