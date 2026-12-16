import 'package:flutter_test/flutter_test.dart';
import 'package:portfo_azar/modular_library/modules/profit_loss/profit_loss_calculator.dart';

void main() {
  group('ProfitLossCalculator.netPnl', () {
    test('calculates long profit after fee', () {
      expect(
        ProfitLossCalculator.netPnl(
          direction: 'long',
          entryPrice: 100,
          exitPrice: 110,
          volume: 100,
          feePerHundred: 0.1,
        ),
        closeTo(9.9, 0.000001),
      );
    });

    test('calculates short profit after fee', () {
      expect(
        ProfitLossCalculator.netPnl(
          direction: 'short',
          entryPrice: 100,
          exitPrice: 90,
          volume: 100,
          feePerHundred: 0.1,
        ),
        closeTo(9.9, 0.000001),
      );
    });

    test('uses stored final PnL even when it is zero', () {
      expect(
        ProfitLossCalculator.closedTradePnl({
          'final_pnl': 0,
          'entry_price': 100,
          'exit_price': 110,
          'volume_amount': 100,
          'fee_per_hundred': 0,
        }),
        0,
      );
    });
  });
}
