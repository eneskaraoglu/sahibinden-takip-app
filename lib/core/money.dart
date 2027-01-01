import 'package:intl/intl.dart';

class Money {
  const Money(this.amount, this.currency);

  final int amount;
  final String currency;
}

final _priceRe = RegExp(
  r'(\d{1,3}(?:\.\d{3})+|\d+)(?:,\d{1,2})?\s*(TL|TRY|₺|USD|\$|EUR|€|GBP|£)',
  caseSensitive: false,
);

String normalizeCurrency(String raw) {
  switch (raw.toUpperCase()) {
    case 'TL':
    case 'TRY':
    case '₺':
      return 'TL';
    case 'USD':
    case r'$':
      return 'USD';
    case 'EUR':
    case '€':
      return 'EUR';
    case 'GBP':
    case '£':
      return 'GBP';
  }
  return raw.toUpperCase();
}

/// "865.000 TL", "1.250.000,50 TL", "12.500 $" gibi metinlerden fiyatı okur.
/// Kuruş hanesi atılır.
Money? parseMoney(String? text) {
  if (text == null) return null;
  final m = _priceRe.firstMatch(text);
  if (m == null) return null;
  final digits = m.group(1)!.replaceAll('.', '');
  final amount = int.tryParse(digits);
  if (amount == null) return null;
  return Money(amount, normalizeCurrency(m.group(2)!));
}

final _numberFormat = NumberFormat.decimalPattern('tr');

String formatPrice(int? amount, [String? currency]) {
  if (amount == null) return '—';
  final c = currency == null || currency.isEmpty ? 'TL' : currency;
  return '${_numberFormat.format(amount)} $c';
}

/// Yüzde değişim, örn. "-%5,8" ya da "+%12".
String formatPercentChange(int oldValue, int newValue) {
  if (oldValue == 0) return '';
  final pct = (newValue - oldValue) * 100 / oldValue;
  final abs = pct.abs();
  final text = abs >= 10 ? abs.toStringAsFixed(0) : abs.toStringAsFixed(1).replaceAll('.', ',');
  return '${pct < 0 ? '-' : '+'}%$text';
}
