import 'package:portfo_azar/modular_library/shared/finance/pnl_math.dart';

/// محاسبه مستقل سود و زیان تحقق‌یافته؛ بدون وابستگی به مدل، دیتابیس یا UI.
class RealizedPnlCalculator {
  static double netPnl({
    required bool isShort,
    required double entryPrice,
    required double exitPrice,
    required double volume,
    required double feePerHundred,
  }) {
    if (entryPrice <= 0 || exitPrice <= 0 || volume <= 0) return 0;
    return PnlMath.netPnl(
      entryPrice: entryPrice,
      price: exitPrice,
      volume: volume,
      isShort: isShort,
      feePerHundred: feePerHundred,
    );
  }
}
