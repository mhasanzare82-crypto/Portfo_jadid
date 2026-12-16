import 'package:portfo_azar/modular_library/shared/financial_calculations/realized_pnl.dart';

/// رابط سازگار محاسبات سود و زیان گزارش‌های دوره‌ای.
class ProfitLossCalculator {
  static double netPnl({
    required String direction,
    required double entryPrice,
    required double exitPrice,
    required double volume,
    required double feePerHundred,
  }) {
    return RealizedPnlCalculator.netPnl(
      // در منطق قدیمی این مسیر، مقایسه short حساس به حروف بوده است.
      isShort: direction == 'short',
      entryPrice: entryPrice,
      exitPrice: exitPrice,
      volume: volume,
      feePerHundred: feePerHundred,
    );
  }

  static double closedTradePnl(Map<String, Object?> row) {
    final stored = _number(row['final_pnl']);
    // وجود final_pnl حتی با مقدار صفر، در این گزارش بر محاسبه مجدد اولویت دارد.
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
