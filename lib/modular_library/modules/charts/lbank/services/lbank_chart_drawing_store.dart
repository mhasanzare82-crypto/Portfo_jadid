import 'package:shared_preferences/shared_preferences.dart';

import '../models/lbank_chart_drawing.dart';

/// Stores drawings separately for each market symbol and candle interval.
class LBankChartDrawingStore {
  static const String _keyPrefix = 'lbank_chart_drawings_v1';

  String _key(String symbol, String interval) {
    final safeSymbol = symbol.trim().toUpperCase().replaceAll(
          RegExp(r'[^A-Z0-9_-]'),
          '_',
        );
    final safeInterval = interval.trim().toLowerCase();
    return '${_keyPrefix}_${safeSymbol}_${safeInterval}';
  }

  Future<List<LBankChartDrawing>> load({
    required String symbol,
    required String interval,
  }) async {
    final preferences = await SharedPreferences.getInstance();
    final source = preferences.getString(_key(symbol, interval));
    if (source == null || source.isEmpty) return const [];
    try {
      return LBankChartDrawingCodec.decode(source);
    } on FormatException {
      // Ignore corrupt/obsolete drawing data instead of preventing the chart
      // itself from loading.
      return const [];
    } on TypeError {
      return const [];
    }
  }

  Future<bool> save({
    required String symbol,
    required String interval,
    required List<LBankChartDrawing> drawings,
  }) async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.setString(
      _key(symbol, interval),
      LBankChartDrawingCodec.encode(drawings),
    );
  }

  Future<bool> clear({
    required String symbol,
    required String interval,
  }) async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.remove(_key(symbol, interval));
  }
}
