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
    final change = isShort
        ? (entryPrice - marketPrice) / entryPrice
        : (marketPrice - entryPrice) / entryPrice;
    final gross = volume * change;
    final fee = feePerHundred > 0 ? (volume / 100) * feePerHundred : 0.0;
    return gross - fee;
  }
}
