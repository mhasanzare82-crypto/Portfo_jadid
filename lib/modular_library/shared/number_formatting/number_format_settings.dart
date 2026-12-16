import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:portfo_azar/modular_library/shared/database/app_database.dart';

/// App-wide display preferences. Formatting never changes stored/calculated values.
class NumberFormatSettings extends ChangeNotifier {
  NumberFormatSettings._();
  static final NumberFormatSettings instance = NumberFormatSettings._();

  int _decimalPlaces = 2;
  bool _useThousandsSeparator = false;
  bool _usePersianDigits = false;
  bool _loaded = false;

  int get decimalPlaces => _decimalPlaces;
  bool get useThousandsSeparator => _useThousandsSeparator;
  bool get usePersianDigits => _usePersianDigits;
  bool get isLoaded => _loaded;

  Future<void> load() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('app_settings', where: 'setting_key IN (?, ?, ?)',
      whereArgs: const ['number_decimal_places', 'number_thousands_separator', 'number_persian_digits']);
    final values = {for (final row in rows) row['setting_key'] as String: row['setting_value'] as String};
    _decimalPlaces = (int.tryParse(values['number_decimal_places'] ?? '') ?? 2).clamp(0, 5);
    _useThousandsSeparator = values['number_thousands_separator'] == '1';
    _usePersianDigits = values['number_persian_digits'] == '1';
    _loaded = true;
    notifyListeners();
  }

  Future<void> update({int? decimalPlaces, bool? useThousandsSeparator, bool? usePersianDigits}) async {
    final nextDecimals = (decimalPlaces ?? _decimalPlaces).clamp(0, 5);
    final nextGrouping = useThousandsSeparator ?? _useThousandsSeparator;
    final nextPersian = usePersianDigits ?? _usePersianDigits;
    final db = await AppDatabase.instance.database;
    await db.transaction((txn) async {
      for (final entry in <String, String>{
        'number_decimal_places': '$nextDecimals',
        'number_thousands_separator': nextGrouping ? '1' : '0',
        'number_persian_digits': nextPersian ? '1' : '0',
      }.entries) {
        await txn.insert('app_settings', {'setting_key': entry.key, 'setting_value': entry.value},
          conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
    _decimalPlaces = nextDecimals;
    _useThousandsSeparator = nextGrouping;
    _usePersianDigits = nextPersian;
    _loaded = true;
    notifyListeners();
  }

  /// Applies the general decimal setting to ordinary numeric values.
  String formatNumber(num? value, {int? decimals}) {
    if (value == null || !value.isFinite) return '—';
    final digits = (decimals ?? _decimalPlaces).clamp(0, 12);
    var result = value.toStringAsFixed(digits);
    if (_useThousandsSeparator) result = _groupIntegerPart(result);
    return _localizeDigits(result);
  }

  /// Currency and percentage displays deliberately retain their own precision.
  String formatDollar(num? value, {int decimals = 2}) =>
      '\$' + _localizeDigits(_useThousandsSeparator && value != null && value.isFinite
          ? _groupIntegerPart(value.toStringAsFixed(decimals))
          : (value == null || !value.isFinite ? '—' : value.toStringAsFixed(decimals)));

  String formatPercent(num? value, {int decimals = 2}) {
    if (value == null || !value.isFinite) return '—٪';
    final raw = value.toStringAsFixed(decimals);
    final grouped = _useThousandsSeparator ? _groupIntegerPart(raw) : raw;
    return '${_localizeDigits(grouped)}٪';
  }

  String _groupIntegerPart(String value) {
    final parts = value.split('.');
    final integer = parts.first;
    final sign = integer.startsWith('-') ? '-' : '';
    final digits = sign.isEmpty ? integer : integer.substring(1);
    final buffer = StringBuffer(sign);
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
      buffer.write(digits[i]);
    }
    if (parts.length > 1) buffer.write('.${parts[1]}');
    return buffer.toString();
  }

  String _localizeDigits(String value) {
    if (!_usePersianDigits) return value;
    const english = '0123456789';
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    return value.split('').map((char) {
      final index = english.indexOf(char);
      return index < 0 ? char : persian[index];
    }).join();
  }
}
