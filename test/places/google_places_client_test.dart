import 'dart:async';
import 'dart:convert';

import 'package:bayhop/places/places.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../support/fakes.dart';

const _base = 'https://places.test';
const _key = 'places-key';
const _coffeeJson = '''
{"places":[{"id":"coffee-1","displayName":{"text":"Sightglass Coffee"},
"formattedAddress":"270 7th St, San Francisco, CA","rating":4.6,
"userRatingCount":912,"priceLevel":"PRICE_LEVEL_MODERATE",
"types":["coffee_shop","cafe","food"],"websiteUri":"https://sightglasscoffee.com",
"googleMapsUri":"https://maps.google.com/?cid=coffee-1",
"nationalPhoneNumber":"(415) 555-0100","currentOpeningHours":{"openNow":true},
"location":{"latitude":37.776,"longitude":-122.408},
"photos":[{"name":"places/coffee-1/photos/photo-1","widthPx":800,"heightPx":600,
"authorAttributions":[{"displayName":"A Photographer",
"uri":"https://example.com/profile"}]}]}]}''';
const _textBody = '''
{"textQuery":"coffee","maxResultCount":3,"includedType":"cafe","openNow":true,
"languageCode":"en","regionCode":"US","locationBias":{"circle":{
"center":{"latitude":37.78,"longitude":-122.41},"radius":800}}}''';
const _souvlaJson = '''
{"places":[{"id":"food-1","displayName":{"text":"Souvla"},
"formattedAddress":"San Francisco, CA","regularOpeningHours":{"openNow":false}}]}''';
const _nearbyBody = '''
{"maxResultCount":5,"includedTypes":["restaurant"],"excludedTypes":["bar"],
"rankPreference":"DISTANCE","locationRestriction":{"circle":{
"center":{"latitude":37.776,"longitude":-122.408},"radius":1200}}}''';
const _minCoffee =
    '{"places":[{"id":"coffee-1","displayName":{"text":"Sightglass Coffee"}}]}';
const _err403 = '''
{"error":{"code":403,"status":"PERMISSION_DENIED",
"message":"API key not valid. Please pass a valid API key."}}''';
const _parkJson = '''
{"id":"park-1","displayName":{"text":"Dolores Park"},
"regularOpeningHours":{"weekdayDescriptions":
["Monday: 6:00 AM – 10:00 PM","Tuesday: 6:00 AM – 10:00 PM"]},
"accessibilityOptions":{"wheelchairAccessibleEntrance":true}}''';

void main() {
  late http.Request sent;
  GooglePlacesClient mk(
    FutureOr<http.Response> Function(http.Request) fn, {
    DateTime Function()? now,
  }) => GooglePlacesClient(
    apiKey: _key,
    baseUrl: _base,
    now: now,
    httpClient: MockClient((r) async {
      sent = r;
      return fn(r);
    }),
  );

  test('text & nearby search requests, card parsing, and photo URI', () async {
    final c = mk((_) => http.Response(_coffeeJson, 200));
    const bias = PlaceSearchCircle(
      latitude: 37.78,
      longitude: -122.41,
      radiusMeters: 800,
    );
    final res = await c.searchText(
      query: ' coffee ',
      maxResultCount: 3,
      includedType: 'cafe',
      languageCode: 'en',
      regionCode: 'US',
      openNow: true,
      locationBias: bias,
    );
    final mask = _hdr(sent, 'X-Goog-FieldMask');
    expect((sent.method, _hdr(sent, 'X-Goog-Api-Key')), ('POST', _key));
    expect(sent.url.toString(), '$_base/v1/places:searchText');
    expect(mask, GooglePlacesClient.defaultFieldMask);
    expect(mask, allOf(contains('places.location'), contains('places.photos')));
    expect(jsonDecode(sent.body), jsonDecode(_textBody));

    final p = res.single;
    expect((p.id, p.displayName), ('coffee-1', 'Sightglass Coffee'));
    expect(p.formattedAddress, '270 7th St, San Francisco, CA');
    expect((p.rating, p.userRatingCount, p.openNow), (4.6, 912, true));
    expect((p.latitude, p.longitude, p.photos.length), (37.776, -122.408, 1));
    expect(p.primaryPhoto?.name, 'places/coffee-1/photos/photo-1');
    expect(p.primaryPhoto?.attributionLabel, 'A Photographer');
    expect(p.metadata, ['4.6 (912)', r'$$', 'Open now']);
    expect(p.tags, ['Coffee Shop', 'Cafe', 'Food']);
    expect(p.googleMapsUri.toString(), 'https://maps.google.com/?cid=coffee-1');

    final uri = c.photoMediaUri(p.primaryPhoto!)!;
    expect(uri.path, '/v1/places/coffee-1/photos/photo-1/media');
    expect(uri.queryParameters, {
      'key': _key,
      'maxWidthPx': '480',
      'maxHeightPx': '320',
    });

    final nb = mk((_) => http.Response(_souvlaJson, 200));
    final nRes = await nb.searchNearby(
      latitude: 37.776,
      longitude: -122.408,
      radiusMeters: 1200,
      maxResultCount: 5,
      includedTypes: ['restaurant', ' '],
      excludedTypes: ['bar'],
      rankPreference: NearbyRankPreference.distance,
    );
    expect(sent.url.toString(), '$_base/v1/places:searchNearby');
    expect(jsonDecode(sent.body), jsonDecode(_nearbyBody));
    expect((nRes.single.displayName, nRes.single.openNow), ('Souvla', false));
  });

  test('guards, errors, and hours/accessibility round-trip', () async {
    final noKey = GooglePlacesClient(
      apiKey: '   ',
      httpClient: unexpectedHttpClient('Places'),
    );
    await expectLater(noKey.searchText(query: 'c'), _err('GOOGLE_PLACES'));
    const p0 = PlacePhoto(name: 'places/a/photos/b');
    expect(noKey.photoMediaUri(p0), isNull);
    final keyed = GooglePlacesClient(apiKey: _key);
    expect(keyed.photoMediaUri(const PlacePhoto(name: '   ')), isNull);

    final apiErr = mk((_) => http.Response(_err403, 403));
    await expectLater(apiErr.searchText(query: 'coffee'), _err('not valid'));

    final netErr = mk((_) => throw http.ClientException('socket closed'));
    final call = netErr.searchNearby(
      latitude: 37.776,
      longitude: -122.408,
      radiusMeters: 1200,
    );
    await expectLater(call, _err('Google Places request failed'));

    const hrs = ['Monday: 6:00 AM – 10:00 PM', 'Tuesday: 6:00 AM – 10:00 PM'];
    final full = PlaceResult.fromJson(_obj(_parkJson));
    final rt = PlaceResult.fromJson(full.toJson());
    expect(full.weekdayDescriptions, hrs);
    expect(rt.weekdayDescriptions, hrs);
    expect(full.wheelchairAccessibleEntrance, isTrue);
    expect(rt.wheelchairAccessibleEntrance, isTrue);
    expect(rt.latitude, full.latitude);
    expect(rt.longitude, full.longitude);
    expect(rt.openNow, full.openNow);
    expect(rt.phoneNumber, full.phoneNumber);

    final mapDisplay = PlaceResult.fromJson(
      _obj('{"displayName":{"languageCode":"en"}}'),
    );
    expect(mapDisplay.displayName, 'Place');
    expect(mapDisplay.id, 'place');

    final min = PlaceResult.fromJson(
      _obj('{"id":"p2","displayName":{"text":"Park"}}'),
    );
    expect(min.weekdayDescriptions, isEmpty);
    expect(min.wheelchairAccessibleEntrance, isNull);
    expect(min.toJson(), isNot(contains('regularOpeningHours')));
    expect(min.toJson(), isNot(contains('accessibilityOptions')));
  });

  test('TTL cache, in-flight dedup, error retry, and frozen lists', () async {
    var now = DateTime.parse('2026-07-06T12:00:00Z');
    var reqs = 0;
    http.Response hit(http.Request _) {
      reqs++;
      return http.Response(_minCoffee, 200);
    }

    final c = mk(hit, now: () => now);
    final first = await c.searchText(query: 'coffee');
    expect(await c.searchText(query: 'coffee'), same(first));
    expect(first.clear, throwsUnsupportedError);
    expect(reqs, 1);
    await c.searchText(query: 'tea');
    expect(reqs, 2);
    now = now.add(const Duration(minutes: 11));
    await c.searchText(query: 'coffee');
    expect(reqs, 3);

    var concurrent = 0;
    final gate = Completer<void>();
    final dedup = mk((_) async {
      concurrent++;
      await gate.future;
      return http.Response('{"places":[]}', 200);
    });
    final pair = [dedup.searchText(query: 'c'), dedup.searchText(query: 'c')];
    gate.complete();
    await Future.wait(pair);
    expect(concurrent, 1);

    var tries = 0;
    final flaky = mk(
      (_) => http.Response(
        ++tries == 1 ? 'e' : '{"places":[]}',
        tries == 1 ? 500 : 200,
      ),
    );
    await expectLater(flaky.searchText(query: 'coffee'), _err(''));
    await flaky.searchText(query: 'coffee');
    expect(tries, 2);
  });
}

Map<String, Object?> _obj(String s) => jsonDecode(s) as Map<String, Object?>;

Matcher _err(String s) => throwsA(
  isA<PlacesException>().having((e) => e.message, 'msg', contains(s)),
);

String? _hdr(http.Request r, String k) => r.headers.entries
    .where((e) => e.key.toLowerCase() == k.toLowerCase())
    .firstOrNull
    ?.value;
