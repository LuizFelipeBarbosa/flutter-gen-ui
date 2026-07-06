import 'package:bayhop/transit/fare_format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('formatFareAmount', () {
    test('maps major currency codes to symbols', () {
      expect(formatFareAmount(6.5, currencyCode: 'USD'), r'$6.50');
      expect(formatFareAmount(1.75, currencyCode: 'GBP'), '£1.75');
      expect(formatFareAmount(3.2, currencyCode: 'EUR'), '€3.20');
      expect(formatFareAmount(2.8, currencyCode: 'BRL'), r'R$2.80');
    });

    test('drops decimals for zero-decimal currencies', () {
      expect(formatFareAmount(210, currencyCode: 'JPY'), '¥210');
      expect(formatFareAmount(1500, currencyCode: 'KRW'), '₩1500');
    });

    test('suffixes unknown currency codes', () {
      expect(formatFareAmount(2.4, currencyCode: 'PLN'), '2.40 PLN');
      expect(formatFareAmount(12, currencyCode: 'sek'), '12.00 SEK');
    });

    test('keeps the historic dollar prefix when no code is given', () {
      expect(formatFareAmount(4.2), r'$4.20');
      expect(formatFareAmount(4.2, currencyCode: '  '), r'$4.20');
    });
  });
}
