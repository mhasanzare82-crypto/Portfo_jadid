/// محاسبات مستقل سرمایه و سود و زیان تجمیعی حساب.
class CapitalPnlCalculator {
  static double closedPnl(Iterable<Map<String, Object?>> trades) {
    return trades.fold<double>(0, (sum, trade) {
      final stored = _number(trade['final_pnl']);
      if (stored != 0) return sum + stored;
      final entry = _number(trade['entry_price']);
      final exit = _number(trade['exit_price']);
      final volume = _number(trade['volume_amount']);
      if (entry <= 0 || exit <= 0 || volume <= 0) return sum;
      final short = trade['trade_direction']?.toString().toLowerCase() == 'short';
      final gross = volume * (short ? (entry - exit) : (exit - entry)) / entry;
      return sum + gross - _fee(trade);
    });
  }

  static double floatingPnl(Iterable<Map<String, Object?>> trades, Map<String, double> prices) {
    return trades.fold<double>(0, (sum, trade) {
      final symbol = trade['asset_symbol']?.toString().trim().toUpperCase() ?? '';
      final price = prices[symbol] ?? 0;
      final entry = _number(trade['entry_price']);
      final volume = _number(trade['volume_amount']);
      if (symbol.isEmpty || price <= 0 || entry <= 0 || volume <= 0) return sum;
      final short = trade['trade_direction']?.toString().toLowerCase() == 'short';
      final gross = volume * (short ? (entry - price) : (price - entry)) / entry;
      return sum + gross - _fee(trade);
    });
  }

  static double currentCapital({
    required double initialCapital,
    required double realizedPnl,
    required double floatingPnl,
  }) {
    if (![initialCapital, realizedPnl, floatingPnl].every((v) => v.isFinite)) {
      return initialCapital;
    }
    return initialCapital + realizedPnl + floatingPnl;
  }

  static double _fee(Map<String, Object?> trade) {
    final volume = _number(trade['volume_amount']);
    final feePerHundred = _number(trade['fee_per_hundred']);
    return volume > 0 && feePerHundred > 0 ? volume / 100 * feePerHundred : 0;
  }

  static double _number(Object? value) =>
      value is num ? value.toDouble() : double.tryParse(value?.toString() ?? '') ?? 0;
}
