class TradingCalculatorResult {
  final double positionValue;
  final double quantity;
  final double requiredMargin;
  final double roundTripFee;
  final double riskAmount;
  final double rewardAmount;
  final double riskRewardRatio;
  final double liquidationPrice;
  final double maintenanceMargin;
  final double budgetCost;

  const TradingCalculatorResult({
    required this.positionValue,
    required this.quantity,
    required this.requiredMargin,
    required this.roundTripFee,
    required this.riskAmount,
    required this.rewardAmount,
    required this.riskRewardRatio,
    required this.liquidationPrice,
    required this.maintenanceMargin,
    required this.budgetCost,
  });
}

class TradingCalculator {
  /// Independent position sizing and risk calculations; never invokes PnL.
  static TradingCalculatorResult calculate({
    required double margin,
    required double leverage,
    required double entryPrice,
    required double stopPrice,
    required double targetPrice,
    required double feePercent,
    bool isLong = true,
    double maintenanceMarginRatio = 0,
    double budgetCost = 0,
  }) {
    if (!margin.isFinite || !leverage.isFinite || !entryPrice.isFinite ||
        !stopPrice.isFinite || !targetPrice.isFinite ||
        !feePercent.isFinite || !maintenanceMarginRatio.isFinite ||
        !budgetCost.isFinite || margin <= 0 || leverage <= 0 ||
        entryPrice <= 0 || stopPrice <= 0 || targetPrice <= 0 ||
        feePercent < 0 || maintenanceMarginRatio < 0 || budgetCost < 0) {
      throw ArgumentError('مقادیر واردشده معتبر نیستند.');
    }
    if (isLong ? (stopPrice >= entryPrice || targetPrice <= entryPrice)
        : (stopPrice <= entryPrice || targetPrice >= entryPrice)) {
      throw ArgumentError('جایگاه حد سود و حد ضرر با جهت معامله هم‌خوانی ندارد.');
    }

    final positionValue = margin * leverage;
    final quantity = positionValue / entryPrice;
    final requiredMargin = positionValue / leverage;
    final roundTripFee = positionValue * feePercent / 100 * 2;
    final riskAmount = positionValue * (entryPrice - stopPrice).abs() / entryPrice;
    final rewardAmount = positionValue * (targetPrice - entryPrice).abs() / entryPrice;
    final riskRewardRatio = riskAmount == 0.0 ? 0.0 : rewardAmount / riskAmount;
    final maintenance = positionValue * maintenanceMarginRatio / 100;
    final liquidationDistance = (1 / leverage) - (maintenanceMarginRatio / 100);
    final liquidationPrice = isLong
        ? entryPrice * (1 - liquidationDistance)
        : entryPrice * (1 + liquidationDistance);
    final totalBudgetCost = budgetCost + requiredMargin + roundTripFee;

    return TradingCalculatorResult(
      positionValue: positionValue,
      quantity: quantity,
      requiredMargin: requiredMargin,
      roundTripFee: roundTripFee,
      riskAmount: riskAmount,
      rewardAmount: rewardAmount,
      riskRewardRatio: riskRewardRatio,
      liquidationPrice: liquidationPrice > 0 ? liquidationPrice : 0,
      maintenanceMargin: maintenance,
      budgetCost: totalBudgetCost,
    );
  }
}
