@Tags(['web-critical'])
library;

import 'package:bayhop/directions/encoded_polyline.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('decodeEncodedPolyline', () {
    test("decodes Google's documented example", () {
      final points = decodeEncodedPolyline('_p~iF~ps|U_ulLnnqC_mqNvxq`@');

      expect(points, hasLength(3));
      expect(points[0].latitude, closeTo(38.5, 1e-9));
      expect(points[0].longitude, closeTo(-120.2, 1e-9));
      expect(points[1].latitude, closeTo(40.7, 1e-9));
      expect(points[1].longitude, closeTo(-120.95, 1e-9));
      expect(points[2].latitude, closeTo(43.252, 1e-9));
      expect(points[2].longitude, closeTo(-126.453, 1e-9));
    });

    test('returns nothing for an empty string', () {
      expect(decodeEncodedPolyline(''), isEmpty);
    });

    test('keeps complete points when the tail is truncated', () {
      // The second point's longitude chunk is missing entirely.
      final points = decodeEncodedPolyline('_p~iF~ps|U_ulL');

      expect(points, hasLength(1));
      expect(points.single.latitude, closeTo(38.5, 1e-9));
      expect(points.single.longitude, closeTo(-120.2, 1e-9));
    });

    test('stops at a chunk cut off mid-varint', () {
      // '_ul' is an unterminated chunk (continuation bit still set).
      final points = decodeEncodedPolyline('_p~iF~ps|U_ul');

      expect(points, hasLength(1));
    });

    test('terminates cleanly on overlong continuation runs and non-ASCII', () {
      expect(decodeEncodedPolyline('~' * 20), isEmpty);
      expect(decodeEncodedPolyline('\u0100\u0101'), isEmpty);
    });
  });
}
