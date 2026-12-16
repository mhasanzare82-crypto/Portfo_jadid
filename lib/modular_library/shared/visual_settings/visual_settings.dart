import 'package:flutter/foundation.dart';
import 'package:portfo_azar/modular_library/shared/database/app_database.dart';
import 'package:sqflite/sqflite.dart';

/// Persists the selected visual theme independently from business logic.
class VisualSettings extends ChangeNotifier {
  VisualSettings._();
  static final VisualSettings instance = VisualSettings._();

  static const classic = 'classic';
  static const signalTrade = 'signal_trade';

  String _style = classic;
  bool _loaded = false;

  String get style => _style;
  bool get isSignalTrade => _style == signalTrade;
  bool get isLoaded => _loaded;

  Future<void> load() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('app_settings',
      columns: ['setting_value'],
      where: 'setting_key = ?',
      whereArgs: const ['visual_style'],
      limit: 1);
    if (rows.isNotEmpty) {
      final stored = rows.first['setting_value'] as String?;
      _style = stored == signalTrade ? signalTrade : classic;
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> setStyle(String value) async {
    if (value != classic && value != signalTrade) {
      throw ArgumentError.value(value, 'value', 'Unknown visual style');
    }
    final db = await AppDatabase.instance.database;
    await db.insert('app_settings',
      {'setting_key': 'visual_style', 'setting_value': value},
      conflictAlgorithm: ConflictAlgorithm.replace);
    _style = value;
    _loaded = true;
    notifyListeners();
  }
}
