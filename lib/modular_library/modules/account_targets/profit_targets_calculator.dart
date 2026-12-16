/// محاسبات مستقل اهداف سود حساب و معامله.
class ProfitTargetsCalculator {
  static double targetAmount({required double initialBalance, required double targetPercent}) {
    if (!initialBalance.isFinite || !targetPercent.isFinite || initialBalance <= 0 || targetPercent <= 0) return 0;
    return initialBalance * targetPercent / 100;
  }

  static double progressPercent({required double realizedPnl, required double targetAmount}) {
    if (!realizedPnl.isFinite || !targetAmount.isFinite || targetAmount <= 0) return 0;
    return realizedPnl / targetAmount * 100;
  }

  static double tradePnl(Map<String, Object?> row) {
    final stored = _number(row['final_pnl']);
    if (stored != 0) return stored;
    final entry = _number(row['entry_price']);
    final exit = _number(row['exit_price']);
    final volume = _number(row['volume_amount']);
    final feePerHundred = _number(row['fee_per_hundred']);
    if (entry <= 0 || exit <= 0 || volume <= 0) return 0;
    final direction = row['trade_direction']?.toString().toLowerCase();
    final change = direction == 'short' ? (entry - exit) / entry : (exit - entry) / entry;
    return volume * change - _fee(volume, feePerHundred);
  }

  static double openTradePnl(Map<String, Object?> row, double marketPrice) {
    final entry = _number(row['entry_price']);
    final volume = _number(row['volume_amount']);
    if (!marketPrice.isFinite || marketPrice <= 0 || entry <= 0 || volume <= 0) return 0;
    final direction = row['trade_direction']?.toString().toLowerCase();
    final change = direction == 'short' ? (entry - marketPrice) / entry : (marketPrice - entry) / entry;
    return volume * change - _fee(volume, _number(row['fee_per_hundred']));
  }

  static double _fee(double volume, double feePerHundred) =>
      volume > 0 && feePerHundred > 0 ? volume / 100 * feePerHundred : 0;

  static double _number(Object? value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }
}
