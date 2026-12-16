import 'package:portfo_azar/modular_library/shared/financial_calculations/floating_pnl.dart';
import 'package:portfo_azar/modular_library/shared/financial_calculations/realized_pnl.dart';

import 'package:portfo_azar/modular_library/shared/financial_calculations/floating_pnl.dart';
import 'package:portfo_azar/modular_library/shared/financial_calculations/realized_pnl.dart';

class ProfitTargetsCalculator {
  static double targetAmount({
    required double initialBalance,
    required double targetPercent,
  }) {
    if (!initialBalance.isFinite ||
        !targetPercent.isFinite ||
        initialBalance <= 0 ||
        targetPercent <= 0) {
      return 0;
    }
    return initialBalance * targetPercent / 100;
  }

  static double progressPercent({
    required double realizedPnl,
    required double targetAmount,
  }) {
    if (!realizedPnl.isFinite || !targetAmount.isFinite || targetAmount <= 0) {
      return 0;
    }
    return realizedPnl / targetAmount * 100;
  }

  static double tradePnl(Map<String, Object?> row) {
    final stored = _number(row['final_pnl']);
    // Preserve legacy fallback: a stored zero is recalculated from trade data.
    if (stored != 0) return stored;
    final entry = _number(row['entry_price']);
    final exit = _number(row['exit_price']);
    final volume = _number(row['volume_amount']);
    if (entry <= 0 || exit <= 0 || volume <= 0) return 0;
    final direction = row['trade_direction']?.toString().toLowerCase();
    return RealizedPnlCalculator.netPnl(
      isShort: direction == 'short',
      entryPrice: entry,
      exitPrice: exit,
      volume: volume,
      feePerHundred: _number(row['fee_per_hundred']),
    );
  }

  static double openTradePnl(Map<String, Object?> row, double marketPrice) {
    final entry = _number(row['entry_price']);
    final volume = _number(row['volume_amount']);
    // Keep the existing finite-price guard before calling shared arithmetic.
    if (!marketPrice.isFinite || marketPrice <= 0 || entry <= 0 || volume <= 0) return 0;
    final direction = row['trade_direction']?.toString().toLowerCase();
    return FloatingPnlCalculator.netPnl(
      isShort: direction == 'short',
      entryPrice: entry,
      marketPrice: marketPrice,
      volume: volume,
      feePerHundred: _number(row['fee_per_hundred']),
    );
  }

  static double _number(Object? value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }
}
