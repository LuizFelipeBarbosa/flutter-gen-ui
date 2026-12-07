import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/util/versioned_json_store.dart';

class ItineraryStore {
  ItineraryStore({
    SharedPreferencesLoader? preferencesLoader,
    this.key = defaultKey,
  }) : _store = VersionedJsonStore(
         storageKey: key,
         preferencesLoader: preferencesLoader,
         decode: (payload) => itineraryStopsFromJson(payload['stops']),
         encode: (stops) => {
           'stops': [for (final s in stops) s.toJson()],
         },
       );

  static const defaultKey = 'bayhop.saved_itinerary.v1';
  final String key;
  final VersionedJsonStore<List<ItineraryStop>> _store;

  Future<List<ItineraryStop>> load() async => await _store.load() ?? const [];
  Future<void> save(List<ItineraryStop> stops) => _store.save(stops);
  Future<void> clear() => _store.clear();
}
