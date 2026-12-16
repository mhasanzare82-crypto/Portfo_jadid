/// محاسبات پایه هر معامله با ورودی‌های ساده و مستقل از مدل Trade.
class TradeCalculator {
  static double grossPnl({
    required bool isShort,
    required double? entryPrice,
    required double marketPrice,
    required double volume,
  }) {
    final entry = entryPrice;
    if (entry == null || entry <= 0 || marketPrice <= 0 || volume <= 0) return 0;
    final change = isShort
        ? (entry - marketPrice) / entry
        : (marketPrice - entry) / entry;
    return volume * change;
  }

  static double fee({
    required double volume,
    required double feePerHundred,
  }) {
    return volume <= 0 || feePerHundred <= 0
        ? 0
        : (volume / 100) * feePerHundred;
  }

  static double netPnl({
    required bool isShort,
    required double? entryPrice,
    required double marketPrice,
    required double volume,
    required double feePerHundred,
  }) {
    return grossPnl(
          isShort: isShort,
          entryPrice: entryPrice,
          marketPrice: marketPrice,
          volume: volume,
        ) -
        fee(volume: volume, feePerHundred: feePerHundred);
  }

  static double pnlPercentOfVolume({
    required double netPnl,
    required double volume,
  }) => volume <= 0 ? 0 : netPnl / volume * 100;

  static double pnlPercentOfMargin({
    required double netPnl,
    required double margin,
  }) => margin <= 0 ? 0 : netPnl / margin * 100;

  static double tradeProfit(double netPnl) =>
      netPnl.clamp(0, double.infinity).toDouble();

  static double tradeLoss(double netPnl) =>
      (-netPnl).clamp(0, double.infinity).toDouble();

  static double riskDistance(double? entryPrice, double? stopPrice) =>
      entryPrice == null || stopPrice == null
          ? 0
          : (entryPrice - stopPrice).abs();

  static double rewardDistance(double? entryPrice, double? targetPrice) =>
      entryPrice == null || targetPrice == null
          ? 0
          : (targetPrice - entryPrice).abs();

  static double riskReward({
    required double riskDistance,
    required double rewardDistance,
  }) => riskDistance <= 0 ? 0 : rewardDistance / riskDistance;

  static double riskValue({
    required double volume,
    required double? entryPrice,
    required double riskDistance,
  }) {
    final entry = entryPrice;
    return volume <= 0 || entry == null || entry <= 0 || riskDistance <= 0
        ? 0
        : volume * riskDistance / entry;
  }

  static double rewardValue({
    required double volume,
    required double? entryPrice,
    required double rewardDistance,
  }) {
    final entry = entryPrice;
    return volume <= 0 || entry == null || entry <= 0 || rewardDistance <= 0
        ? 0
        : volume * rewardDistance / entry;
  }

  static double riskPercentOfVolume({
    required double riskValue,
    required double volume,
  }) => volume <= 0 ? 0 : riskValue / volume * 100;

  static double rewardPercentOfVolume({
    required double rewardValue,
    required double volume,
  }) => volume <= 0 ? 0 : rewardValue / volume * 100;
}
