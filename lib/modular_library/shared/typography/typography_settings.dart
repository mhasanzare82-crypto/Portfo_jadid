import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

import 'package:portfo_azar/modular_library/shared/database/app_database.dart';

/// Independent, persisted typography preferences. These values only affect rendering.
class TypographySettings extends ChangeNotifier {
  TypographySettings._();
  static final TypographySettings instance = TypographySettings._();

  static const _textFamily = 'PortfoCustomPersianText';
  static const _numberFamily = 'PortfoCustomNumbers';
  static const _englishFamily = 'PortfoCustomEnglish';

  double _textSize = 15, _numberSize = 16, _symbolSize = 22;
  String? _textFontName, _numberFontName, _englishFontName;
  bool _loaded = false;

  double get textSize => _textSize;
  double get numberSize => _numberSize;
  double get symbolSize => _symbolSize;
  String? get textFontName => _textFontName;
  String? get numberFontName => _numberFontName;
  String? get englishFontName => _englishFontName;
  String? get textFontFamily => _textFontName == null ? null : _textFamily;
  String? get numberFontFamily => _numberFontName == null ? null : _numberFamily;
  String? get englishFontFamily => _englishFontName == null ? null : _englishFamily;
  bool get isLoaded => _loaded;

  bool get hasTextFont => _textFontName != null;
  bool get hasNumberFont => _numberFontName != null;
  bool get hasEnglishFont => _englishFontName != null;

  Future<void> load() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'app_settings',
      where: 'setting_key IN (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      whereArgs: const [
        'typography_text_size',
        'typography_number_size',
        'typography_symbol_size',
        'typography_text_font_name',
        'typography_text_font_data',
        'typography_number_font_name',
        'typography_number_font_data',
        'typography_english_font_name',
        'typography_english_font_data',
        // Read old keys so an upgrade never depends on the old preset-font values.
        'typography_text_font',
        'typography_number_font',
        'typography_english_font',
      ],
    );
    final values = <String, String>{
      for (final row in rows)
        row['setting_key'] as String: row['setting_value'] as String,
    };

    _textSize = (double.tryParse(values['typography_text_size'] ?? '') ?? 15)
        .clamp(12, 24).toDouble();
    _numberSize = (double.tryParse(values['typography_number_size'] ?? '') ?? 16)
        .clamp(12, 30).toDouble();
    _symbolSize = (double.tryParse(values['typography_symbol_size'] ?? '') ?? 22)
        .clamp(12, 40).toDouble();

    _textFontName = _nonEmpty(values['typography_text_font_name']);
    _numberFontName = _nonEmpty(values['typography_number_font_name']);
    _englishFontName = _nonEmpty(values['typography_english_font_name']);

    await _restoreFont(_textFamily, values['typography_text_font_data']);
    await _restoreFont(_numberFamily, values['typography_number_font_data']);
    await _restoreFont(_englishFamily, values['typography_english_font_data']);

    _loaded = true;
    notifyListeners();
  }

  String? _nonEmpty(String? value) =>
      value == null || value.trim().isEmpty ? null : value;

  Future<void> _restoreFont(String family, String? encoded) async {
    if (encoded == null || encoded.isEmpty) return;
    try {
      final bytes = base64Decode(encoded);
      await _registerFont(family, bytes);
    } catch (error) {
      debugPrint('Unable to restore custom font $family: $error');
    }
  }

  Future<void> _registerFont(String family, Uint8List bytes) async {
    final loader = FontLoader(family);
    loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
    await loader.load();
  }

  Future<void> update({
    double? textSize,
    double? numberSize,
    double? symbolSize,
  }) async {
    final t = (textSize ?? _textSize).clamp(12, 24).toDouble();
    final n = (numberSize ?? _numberSize).clamp(12, 30).toDouble();
    final s = (symbolSize ?? _symbolSize).clamp(12, 40).toDouble();
    await _saveValues({
      'typography_text_size': t.toString(),
      'typography_number_size': n.toString(),
      'typography_symbol_size': s.toString(),
    });
    _textSize = t;
    _numberSize = n;
    _symbolSize = s;
    _loaded = true;
    notifyListeners();
  }

  /// Stores the selected font bytes in app_settings so it survives app restarts
  /// on Android and web without relying on a temporary picker file path.
  Future<void> setCustomFont({
    required String slot,
    required String fileName,
    required Uint8List bytes,
  }) async {
    if (!const ['text', 'number', 'english'].contains(slot)) {
      throw ArgumentError.value(slot, 'slot', 'Unknown custom font slot');
    }
    if (bytes.isEmpty || bytes.length > 8 * 1024 * 1024) {
      throw ArgumentError('Font file must be between 1 byte and 8 MB.');
    }
    final extension = fileName.split('.').last.toLowerCase();
    if (!const ['ttf', 'otf'].contains(extension)) {
      throw ArgumentError('Only TTF and OTF font files are supported.');
    }

    final family = switch (slot) {
      'text' => _textFamily,
      'number' => _numberFamily,
      _ => _englishFamily,
    };
    await _registerFont(family, bytes);

    await _saveValues({
      'typography_${slot}_font_name': fileName,
      'typography_${slot}_font_data': base64Encode(bytes),
    });

    switch (slot) {
      case 'text':
        _textFontName = fileName;
      case 'number':
        _numberFontName = fileName;
      case 'english':
        _englishFontName = fileName;
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> clearCustomFont(String slot) async {
    if (!const ['text', 'number', 'english'].contains(slot)) {
      throw ArgumentError.value(slot, 'slot', 'Unknown custom font slot');
    }
    await _saveValues({
      'typography_${slot}_font_name': '',
      'typography_${slot}_font_data': '',
    });
    switch (slot) {
      case 'text':
        _textFontName = null;
      case 'number':
        _numberFontName = null;
      case 'english':
        _englishFontName = null;
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> _saveValues(Map<String, String> values) async {
    final db = await AppDatabase.instance.database;
    await db.transaction((txn) async {
      for (final entry in values.entries) {
        await txn.insert(
          'app_settings',
          {'setting_key': entry.key, 'setting_value': entry.value},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<void> reset() async {
    await _saveValues({
      'typography_text_size': '15',
      'typography_number_size': '16',
      'typography_symbol_size': '22',
      'typography_text_font_name': '',
      'typography_text_font_data': '',
      'typography_number_font_name': '',
      'typography_number_font_data': '',
      'typography_english_font_name': '',
      'typography_english_font_data': '',
    });
    _textSize = 15;
    _numberSize = 16;
    _symbolSize = 22;
    _textFontName = null;
    _numberFontName = null;
    _englishFontName = null;
    _loaded = true;
    notifyListeners();
  }
}
