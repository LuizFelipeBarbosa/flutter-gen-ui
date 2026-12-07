@Tags(['web-critical'])
library;

import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/transit/transit_lines.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseLineHexColor', () {
    test('parses a plain 6-digit hex value', () {
      expect(parseLineHexColor('0019A8'), const Color(0xFF0019A8));
    });

    test('parses a color whose 32-bit value has the sign bit set', () {
      expect(parseLineHexColor('ED1C24'), const Color(0xFFED1C24));
    });

    test('parses a #-prefixed hex value', () {
      expect(parseLineHexColor('#0019A8'), const Color(0xFF0019A8));
    });

    test('parses lowercase hex digits', () {
      expect(parseLineHexColor('0019a8'), const Color(0xFF0019A8));
    });

    test('parses whitespace-padded hex values', () {
      expect(parseLineHexColor('  0019A8  '), const Color(0xFF0019A8));
    });

    test('rejects 3-digit shorthand', () {
      expect(parseLineHexColor('019'), isNull);
    });

    test('rejects 8-digit values', () {
      expect(parseLineHexColor('FF0019A8'), isNull);
    });

    test('rejects garbage input', () {
      expect(parseLineHexColor('not-a-color'), isNull);
    });

    test('rejects null', () {
      expect(parseLineHexColor(null), isNull);
    });

    test('rejects an empty string', () {
      expect(parseLineHexColor(''), isNull);
    });
  });

  group('resolvedLineFor', () {
    test('branded ids always win, even with a colorHex override', () {
      final resolved = resolvedLineFor(id: 'bart-red', colorHex: '0019A8');

      expect(resolved, same(lineFor('bart-red')));
    });

    test('regional ids pick up the real agency color, label, and operator', () {
      final resolved = resolvedLineFor(
        id: 'regional-rail',
        colorHex: '0019A8',
        label: 'Victoria',
        operatorName: 'Transport for London',
      );

      expect(resolved.color, const Color(0xFF0019A8));
      expect(
        resolved.textColor,
        BayHopColors.contrastOn(const Color(0xFF0019A8)),
      );
      expect(resolved.label, 'Victoria');
      expect(resolved.shortLabel, 'Victoria');
      expect(resolved.operatorName, 'Transport for London');
    });

    test('returns the const bucket when no extra data is supplied', () {
      expect(
        resolvedLineFor(id: 'regional-bus'),
        same(lineFor('regional-bus')),
      );
    });

    test(
      'unknown ids fall back to fallbackTransitLine with the given color',
      () {
        final resolved = resolvedLineFor(
          id: 'mystery-line',
          colorHex: '0019A8',
        );

        expect(resolved.id, fallbackTransitLine.id);
        expect(resolved.color, const Color(0xFF0019A8));
      },
    );
  });

  group('transitLineStyleFor', () {
    test('extracts color, short name, and agency', () {
      final style = transitLineStyleFor({
        'color': '#0019a8',
        'nameShort': 'Victoria',
        'name': 'Victoria line',
        'agencies': [
          {'name': 'Transport for London'},
        ],
      });

      expect(style.colorHex, '0019A8');
      expect(style.label, 'Victoria');
      expect(style.operatorName, 'Transport for London');
    });

    test('falls back to the full name when nameShort is missing', () {
      final style = transitLineStyleFor({
        'color': '0019A8',
        'name': 'Victoria line',
      });

      expect(style.label, 'Victoria line');
    });

    test('returns an empty colorHex for an invalid color', () {
      final style = transitLineStyleFor({'color': 'not-a-color'});

      expect(style.colorHex, '');
    });
  });

  group('resolveBartStation', () {
    test('matches longer aliases before shorter ones', () {
      final station = resolveBartStation('Departures at 12th St Oakland');

      expect(station?.name, '12th St Oakland');
      expect(station?.abbr, '12TH');
    });

    test('resolves airport and Berkeley station names', () {
      expect(resolveBartStation('Downtown Berkeley to SFO')?.abbr, 'DBRK');
      expect(resolveBartStation('next trains from SFO')?.abbr, 'SFIA');
    });

    test('resolves station names from abbreviations', () {
      final station = bartStationForAbbr('EMBR');

      expect(station?.name, 'Embarcadero');
      expect(station?.abbr, 'EMBR');
    });
  });

  test('includes generic 511 line styles', () {
    expect(lineFor(regionalBusLineId).label, 'Bus');
    expect(lineFor(regionalRailLineId).label, 'Rail');
    expect(lineFor(regionalFerryLineId).label, 'Ferry');
    expect(lineFor(regionalTransitLineId).label, 'Line');
    expect(
      transitLineIdFor(
        {
          'name': 'Antioch - SFIA/Millbrae',
          'nameShort': 'YL-S',
          'color': '#FFFF33',
          'agencies': [
            {'name': 'Bay Area Rapid Transit'},
          ],
        },
        {'type': 'SUBWAY'},
      ),
      'bart-yellow',
    );
    expect(
      transitLineIdFor(
        {
          'name': 'T Third',
          'nameShort': 'T',
          'agencies': [
            {'name': 'San Francisco Municipal Transportation Agency'},
          ],
        },
        {'type': 'TRAM'},
      ),
      'muni-t',
    );
  });
}
