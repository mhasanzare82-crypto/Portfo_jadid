import 'package:flutter_test/flutter_test.dart';
import 'package:portfo_azar/features/trading_calculator/calculators/trading_calculator.dart';

void main() {
  group('TradingCalculator', () {
    test('calculates position sizing, fees and risk metrics', () {
      final result = TradingCalculator.calculate(
        margin: 100,
        leverage: 10,
        entryPrice: 100,
        stopPrice: 95,
        targetPrice: 110,
        feePercent: 0.05,
      );
      expect(result.positionValue, 1000);
      expect(result.quantity, 10);
      expect(result.requiredMargin, 100);
      expect(result.roundTripFee, closeTo(1, 0.000001));
      expect(result.riskAmount, 50);
      expect(result.rewardAmount, 100);
      expect(result.riskRewardRatio, 2);
    });

    test('rejects zero or negative inputs', () {
      expect(
        () => TradingCalculator.calculate(
          margin: 0,
          leverage: 10,
          entryPrice: 100,
          stopPrice: 95,
          targetPrice: 110,
          feePercent: 0.05,
        ),
        throwsArgumentError,
      );
    });
  });
}
