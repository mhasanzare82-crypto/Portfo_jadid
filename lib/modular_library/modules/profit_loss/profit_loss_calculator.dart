/// محاسبات سود و زیان تحقق‌یافته برای گزارش‌های دوره‌ای.
class ProfitLossCalculator {
  static double netPnl({
    required String direction,
    required double entryPrice,
    required double exitPrice,
    required double volume,
    required double feePerHundred,
  }) {
    if (entryPrice <= 0 || exitPrice <= 0 || volume <= 0) return 0;
    final change = direction == 'short'
        ? (entryPrice - exitPrice) / entryPrice
        : (exitPrice - entryPrice) / entryPrice;
    final gross = volume * change;
    final fee = feePerHundred > 0 ? (volume / 100) * feePerHundred : 0.0;
    return gross - fee;
  }

  static double closedTradePnl(Map<String, Object?> row) {
    final stored = _number(row['final_pnl']);
    if (row['final_pnl'] != null) return stored;
    final exitPrice = _number(row['exit_price']);
    if (row['exit_price'] == null || exitPrice <= 0) return 0;
    return netPnl(
      direction: row['trade_direction']?.toString() ?? 'long',
      entryPrice: _number(row['entry_price']),
      exitPrice: exitPrice,
      volume: _number(row['volume_amount']),
      feePerHundred: _number(row['fee_per_hundred']),
    );
  }

  static double _number(Object? value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }
}
