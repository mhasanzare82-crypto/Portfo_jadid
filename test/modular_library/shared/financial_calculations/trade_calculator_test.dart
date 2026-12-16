import 'package:flutter_test/flutter_test.dart';
import 'package:portfo_azar/modular_library/shared/financial_calculations/trade_calculator.dart';

void main() {
  group('TradeCalculator', () {
    test('calculates gross, fee and net PnL for a long position', () {
      final gross = TradeCalculator.grossPnl(
        isShort: false, entryPrice: 100, marketPrice: 110, volume: 1000,
      );
      final fee = TradeCalculator.fee(volume: 1000, feePerHundred: 0.1);
      expect(gross, 100);
      expect(fee, 1);
      expect(TradeCalculator.netPnl(
        isShort: false, entryPrice: 100, marketPrice: 110,
        volume: 1000, feePerHundred: 0.1,
      ), 99);
    });

    test('calculates short position in inverse direction', () {
      expect(TradeCalculator.grossPnl(
        isShort: true, entryPrice: 100, marketPrice: 90, volume: 1000,
      ), 100);
      expect(TradeCalculator.grossPnl(
        isShort: true, entryPrice: 100, marketPrice: 110, volume: 1000,
      ), -100);
    });

    test('calculates risk, reward and risk/reward ratio', () {
      final risk = TradeCalculator.riskDistance(100, 95);
      final reward = TradeCalculator.rewardDistance(100, 115);
      expect(risk, 5);
      expect(reward, 15);
      expect(TradeCalculator.riskReward(
        riskDistance: risk, rewardDistance: reward,
      ), 3);
    });
  });
}
