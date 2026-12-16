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
    final change = isShort
        ? (entryPrice - exitPrice) / entryPrice
        : (exitPrice - entryPrice) / entryPrice;
    final gross = volume * change;
    final fee = feePerHundred > 0 ? (volume / 100) * feePerHundred : 0.0;
    return gross - fee;
  }
}
