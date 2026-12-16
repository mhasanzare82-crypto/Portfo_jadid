import 'package:flutter_test/flutter_test.dart';
import 'package:portfo_azar/modular_library/modules/trading/calculators/pnl_calculator.dart';
import 'package:portfo_azar/modular_library/modules/trading/models/trade.dart';

Trade _trade({TradeDirection direction=TradeDirection.long,double fee=0})=>Trade(
  tradeId:'test-1',assetSymbol:'GOLDUSDT',tradeDirection:direction,
  tradeType:TradeType.scalp,tradeStatus:TradeStatus.open,tradeTimeframe:'15m',
  entryPrice:100,volumeAmount:1000,marginAmount:100,feePerHundred:fee,
  entryTime:DateTime.utc(2026,1,1),
);

void main(){
  group('PnlCalculator',(){
    test('calculates long gross and net PnL after fees',(){
      final t=_trade(fee:0.1);
      expect(PnlCalculator.grossPnl(t,110),closeTo(100,0.000001));
      expect(PnlCalculator.fee(t),closeTo(1,0.000001));
      expect(PnlCalculator.netPnl(t,110),closeTo(99,0.000001));
    });
    test('calculates short PnL in the inverse direction',(){
      expect(PnlCalculator.grossPnl(_trade(direction:TradeDirection.short),90),closeTo(100,0.000001));
      expect(PnlCalculator.grossPnl(_trade(direction:TradeDirection.short),110),closeTo(-100,0.000001));
    });
    test('returns zero for invalid market prices',(){
      expect(PnlCalculator.netPnl(_trade(),0),0);
    });
  });
}
