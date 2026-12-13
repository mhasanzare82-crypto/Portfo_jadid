class TradingCalculatorResult {
  final double positionValue;
  final double quantity;
  final double requiredMargin;
  final double roundTripFee;
  final double riskAmount;
  final double rewardAmount;
  final double riskRewardRatio;

  const TradingCalculatorResult({
    required this.positionValue,
    required this.quantity,
    required this.requiredMargin,
    required this.roundTripFee,
    required this.riskAmount,
    required this.rewardAmount,
    required this.riskRewardRatio,
  });
}

class TradingCalculator {
  /// Calculates position sizing and risk metrics without using or changing PnL logic.
  static TradingCalculatorResult calculate({
    required double margin,
    required double leverage,
    required double entryPrice,
    required double stopPrice,
    required double targetPrice,
    required double feePercent,
  }) {
    if (margin <= 0 || leverage <= 0 || entryPrice <= 0 ||
        stopPrice <= 0 || targetPrice <= 0 || feePercent < 0) {
      throw ArgumentError('همه مقادیر باید معتبر و مثبت باشند؛ کارمزد می‌تواند صفر باشد.');
    }

    final positionValue = margin * leverage;
    final quantity = positionValue / entryPrice;
    final requiredMargin = positionValue / leverage;
    final roundTripFee = positionValue * feePercent / 100 * 2;
    final riskAmount = positionValue * (entryPrice - stopPrice).abs() / entryPrice;
    final rewardAmount = positionValue * (targetPrice - entryPrice).abs() / entryPrice;
    final riskRewardRatio = riskAmount == 0.0 ? 0.0 : rewardAmount / riskAmount;

    return TradingCalculatorResult(
      positionValue: positionValue,
      quantity: quantity,
      requiredMargin: requiredMargin,
      roundTripFee: roundTripFee,
      riskAmount: riskAmount,
      rewardAmount: rewardAmount,
      riskRewardRatio: riskRewardRatio,
    );
  }
}
