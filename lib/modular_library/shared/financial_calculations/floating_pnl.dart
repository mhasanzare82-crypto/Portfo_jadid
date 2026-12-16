import 'package:portfo_azar/modular_library/shared/finance/pnl_math.dart';

/// محاسبه مستقل سود و زیان شناور؛ قیمت لحظه‌ای از بیرون تزریق می‌شود.
class FloatingPnlCalculator {
  static double netPnl({
    required bool isShort,
    required double entryPrice,
    required double marketPrice,
    required double volume,
    required double feePerHundred,
  }) {
    if (entryPrice <= 0 || marketPrice <= 0 || volume <= 0) return 0;
    return PnlMath.netPnl(
      entryPrice: entryPrice,
      price: marketPrice,
      volume: volume,
      isShort: isShort,
      feePerHundred: feePerHundred,
    );
  }
}
