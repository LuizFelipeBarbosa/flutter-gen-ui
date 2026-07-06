/// Currency-aware fare formatting for Google Routes `Money` fares.
library;

const Map<String, String> fareCurrencySymbols = {
  'USD': r'$',
  'GBP': '£',
  'EUR': '€',
  'JPY': '¥',
  'CNY': '¥',
  'KRW': '₩',
  'INR': '₹',
  'BRL': r'R$',
  'CAD': r'CA$',
  'AUD': r'A$',
  'NZD': r'NZ$',
  'HKD': r'HK$',
  'SGD': r'S$',
  'TWD': r'NT$',
  'MXN': r'MX$',
};

/// Currencies conventionally written without decimal places.
const Set<String> _zeroDecimalCurrencies = {'JPY', 'KRW', 'VND'};

/// Formats a fare amount with its currency: `£1.75`, `¥210`, `2.40 PLN`.
/// An empty [currencyCode] keeps the app's historic dollar prefix.
String formatFareAmount(double amount, {String currencyCode = ''}) {
  final code = currencyCode.trim().toUpperCase();
  final text = _zeroDecimalCurrencies.contains(code)
      ? amount.round().toString()
      : amount.toStringAsFixed(2);
  final symbol = fareCurrencySymbols[code];
  if (symbol != null) return '$symbol$text';
  if (code.isEmpty) return '\$$text';
  return '$text $code';
}
