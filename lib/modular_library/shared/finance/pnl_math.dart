/// Pure shared PnL arithmetic used by account, reporting and trade modules.
/// Storage/fallback policies remain in the calling module; this class only
/// owns the common gross-PnL and fee formulas.
class PnlMath {
  const PnlMath._();

  static double grossPnl({
    required double entryPrice,
    required double price,
    required double volume,
    required bool isShort,
  }) {
    if (entryPrice <= 0 || price <= 0 || volume <= 0) return 0;
    final change = isShort
        ? (entryPrice - price) / entryPrice
        : (price - entryPrice) / entryPrice;
    return volume * change;
  }

  static double fee({
    required double volume,
    required double feePerHundred,
  }) {
    if (volume <= 0 || feePerHundred <= 0) return 0;
    return (volume / 100) * feePerHundred;
  }

  static double netPnl({
    required double entryPrice,
    required double price,
    required double volume,
    required bool isShort,
    required double feePerHundred,
  }) =>
      grossPnl(
        entryPrice: entryPrice,
        price: price,
        volume: volume,
        isShort: isShort,
      ) -
      fee(volume: volume, feePerHundred: feePerHundred);
}
