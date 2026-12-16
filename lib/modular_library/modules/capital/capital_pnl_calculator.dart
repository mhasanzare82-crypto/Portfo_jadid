import 'package:portfo_azar/modular_library/shared/financial_calculations/account_balance.dart';
import 'package:portfo_azar/modular_library/shared/financial_calculations/floating_pnl.dart';
import 'package:portfo_azar/modular_library/shared/financial_calculations/realized_pnl.dart';

/// رابط سازگار با ساختار فعلی داده‌های معاملات و گزارش سرمایه.
class CapitalPnlCalculator {
  static double closedPnl(Iterable<Map<String, Object?>> trades) {
    return trades.fold<double>(0, (sum, trade) {
      final stored = _number(trade['final_pnl']);
      // رفتار قبلی حفظ شده است: مقدار ذخیره‌شده صفر به‌عنوان fallback محاسبه می‌شود.
      if (stored != 0) return sum + stored;
      final direction = trade['trade_direction']?.toString().toLowerCase();
      return sum + RealizedPnlCalculator.netPnl(
        isShort: direction == 'short',
        entryPrice: _number(trade['entry_price']),
        exitPrice: _number(trade['exit_price']),
        volume: _number(trade['volume_amount']),
        feePerHundred: _number(trade['fee_per_hundred']),
      );
    });
  }

  static double floatingPnl(
    Iterable<Map<String, Object?>> trades,
    Map<String, double> prices,
  ) {
    return trades.fold<double>(0, (sum, trade) {
      final symbol = trade['asset_symbol']?.toString().trim().toUpperCase() ?? '';
      final price = prices[symbol] ?? 0;
      if (symbol.isEmpty) return sum;
      final direction = trade['trade_direction']?.toString().toLowerCase();
      return sum + FloatingPnlCalculator.netPnl(
        isShort: direction == 'short',
        entryPrice: _number(trade['entry_price']),
        marketPrice: price,
        volume: _number(trade['volume_amount']),
        feePerHundred: _number(trade['fee_per_hundred']),
      );
    });
  }

  static double currentCapital({
    required double initialCapital,
    required double realizedPnl,
    required double floatingPnl,
  }) =>
      AccountBalanceCalculator.currentCapital(
        initialCapital: initialCapital,
        realizedPnl: realizedPnl,
        floatingPnl: floatingPnl,
      );

  static double _number(Object? value) =>
      value is num ? value.toDouble() : double.tryParse(value?.toString() ?? '') ?? 0;
}
