import 'package:portfo_azar/modular_library/modules/trading/models/trade.dart';
import 'package:portfo_azar/modular_library/shared/finance/pnl_math.dart';


class PnlCalculator {
  static double grossPnl(Trade t, double price) {
    final entry=t.entryPrice;
    if(entry==null || entry<=0 || price<=0 || t.volumeAmount<=0) return 0;
    return PnlMath.grossPnl(
      entryPrice: entry, price: price, volume: t.volumeAmount,
      isShort: t.tradeDirection == TradeDirection.short,
    );
  }
  static double fee(Trade t) => PnlMath.fee(
    volume: t.volumeAmount, feePerHundred: t.feePerHundred,
  );
  static double netPnl(Trade t,double price)=>PnlMath.netPnl(
    entryPrice: t.entryPrice ?? 0, price: price, volume: t.volumeAmount,
    isShort: t.tradeDirection == TradeDirection.short,
    feePerHundred: t.feePerHundred,
  );
  static double pnlPercentOfVolume(Trade t,double p)=>t.volumeAmount<=0?0:netPnl(t,p)/t.volumeAmount*100;
  static double pnlPercentOfMargin(Trade t,double p)=>t.marginAmount<=0?0:netPnl(t,p)/t.marginAmount*100;
  static double tradeProfit(Trade t,double p)=>netPnl(t,p).clamp(0,double.infinity).toDouble();
  static double tradeLoss(Trade t,double p)=>(-netPnl(t,p)).clamp(0,double.infinity).toDouble();
  static double stopLossPnl(Trade t)=>t.stopPrice==null?0:grossPnl(t,t.stopPrice!);
  static double targetPnl(Trade t)=>t.targetPrice==null?0:grossPnl(t,t.targetPrice!);
  static double riskDistance(Trade t)=>t.entryPrice==null||t.stopPrice==null?0:(t.entryPrice!-t.stopPrice!).abs();
  static double rewardDistance(Trade t)=>t.entryPrice==null||t.targetPrice==null?0:(t.targetPrice!-t.entryPrice!).abs();
  static double riskReward(Trade t){final r=riskDistance(t);return r<=0?0:rewardDistance(t)/r;}
  static double riskValue(Trade t){final e=t.entryPrice;final r=riskDistance(t);return t.volumeAmount<=0||e==null||e<=0||r<=0?0:t.volumeAmount*r/e;}
  static double rewardValue(Trade t){final e=t.entryPrice;final r=rewardDistance(t);return t.volumeAmount<=0||e==null||e<=0||r<=0?0:t.volumeAmount*r/e;}
  static double riskPercentOfVolume(Trade t)=>t.volumeAmount<=0?0:riskValue(t)/t.volumeAmount*100;
  static double rewardPercentOfVolume(Trade t)=>t.volumeAmount<=0?0:rewardValue(t)/t.volumeAmount*100;
}
