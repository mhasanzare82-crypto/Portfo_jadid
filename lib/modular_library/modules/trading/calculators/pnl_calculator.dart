import 'package:portfo_azar/modular_library/modules/trading/models/trade.dart';
import 'package:portfo_azar/modular_library/shared/financial_calculations/trade_calculator.dart';

/// آداپتور مدل Trade به محاسبات مستقل و قابل استفاده مجدد.
class PnlCalculator {
  static double grossPnl(Trade t, double price) => TradeCalculator.grossPnl(
        isShort: t.tradeDirection == TradeDirection.short,
        entryPrice: t.entryPrice,
        marketPrice: price,
        volume: t.volumeAmount,
      );

  static double fee(Trade t) => TradeCalculator.fee(
        volume: t.volumeAmount,
        feePerHundred: t.feePerHundred,
      );

  static double netPnl(Trade t, double price) => TradeCalculator.netPnl(
        isShort: t.tradeDirection == TradeDirection.short,
        entryPrice: t.entryPrice,
        marketPrice: price,
        volume: t.volumeAmount,
        feePerHundred: t.feePerHundred,
      );

  static double pnlPercentOfVolume(Trade t, double price) =>
      TradeCalculator.pnlPercentOfVolume(
        netPnl: netPnl(t, price),
        volume: t.volumeAmount,
      );

  static double pnlPercentOfMargin(Trade t, double price) =>
      TradeCalculator.pnlPercentOfMargin(
        netPnl: netPnl(t, price),
        margin: t.marginAmount,
      );

  static double tradeProfit(Trade t, double price) =>
      TradeCalculator.tradeProfit(netPnl(t, price));

  static double tradeLoss(Trade t, double price) =>
      TradeCalculator.tradeLoss(netPnl(t, price));

  static double stopLossPnl(Trade t) =>
      t.stopPrice == null ? 0 : grossPnl(t, t.stopPrice!);

  static double targetPnl(Trade t) =>
      t.targetPrice == null ? 0 : grossPnl(t, t.targetPrice!);

  static double riskDistance(Trade t) =>
      TradeCalculator.riskDistance(t.entryPrice, t.stopPrice);

  static double rewardDistance(Trade t) =>
      TradeCalculator.rewardDistance(t.entryPrice, t.targetPrice);

  static double riskReward(Trade t) => TradeCalculator.riskReward(
        riskDistance: riskDistance(t),
        rewardDistance: rewardDistance(t),
      );

  static double riskValue(Trade t) => TradeCalculator.riskValue(
        volume: t.volumeAmount,
        entryPrice: t.entryPrice,
        riskDistance: riskDistance(t),
      );

  static double rewardValue(Trade t) => TradeCalculator.rewardValue(
        volume: t.volumeAmount,
        entryPrice: t.entryPrice,
        rewardDistance: rewardDistance(t),
      );

  static double riskPercentOfVolume(Trade t) =>
      TradeCalculator.riskPercentOfVolume(
        riskValue: riskValue(t),
        volume: t.volumeAmount,
      );

  static double rewardPercentOfVolume(Trade t) =>
      TradeCalculator.rewardPercentOfVolume(
        rewardValue: rewardValue(t),
        volume: t.volumeAmount,
      );
}
