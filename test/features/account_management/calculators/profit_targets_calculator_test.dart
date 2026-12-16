import 'package:flutter_test/flutter_test.dart';
import 'package:portfo_azar/modular_library/modules/account_targets/profit_targets_calculator.dart';

void main() {
  group('ProfitTargetsCalculator', () {
    test('calculates target amount from initial balance and percentage', () {
      expect(ProfitTargetsCalculator.targetAmount(initialBalance: 2000, targetPercent: 2.5), 50);
    });
    test('returns zero target amount for a zero initial balance', () {
      expect(ProfitTargetsCalculator.targetAmount(initialBalance: 0, targetPercent: 5), 0);
    });
    test('calculates positive and negative progress', () {
      expect(ProfitTargetsCalculator.progressPercent(realizedPnl: 25, targetAmount: 50), 50);
      expect(ProfitTargetsCalculator.progressPercent(realizedPnl: -10, targetAmount: 50), -20);
    });
    test('uses persisted PnL when available', () {
      expect(ProfitTargetsCalculator.tradePnl({'final_pnl': 12.5}), 12.5);
    });
    test('calculates floating PnL for open long and short trades', () {
      expect(ProfitTargetsCalculator.openTradePnl({
        'trade_direction': 'long', 'entry_price': 100, 'volume_amount': 100,
        'fee_per_hundred': 1,
      }, 110), 9);
      expect(ProfitTargetsCalculator.openTradePnl({
        'trade_direction': 'short', 'entry_price': 100, 'volume_amount': 100,
        'fee_per_hundred': 1,
      }, 90), 9);
    });
    test('returns zero for invalid live market price even when a fee is configured', () {
      expect(ProfitTargetsCalculator.openTradePnl({
        'trade_direction': 'long', 'entry_price': 100, 'volume_amount': 100,
        'fee_per_hundred': 1,
      }, 0), 0);
    });
    test('recalculates long and short PnL when persisted value is zero', () {
      expect(ProfitTargetsCalculator.tradePnl({
        'final_pnl': 0, 'trade_direction': 'long', 'entry_price': 100,
        'exit_price': 110, 'volume_amount': 100, 'fee_per_hundred': 0,
      }), 10);
      expect(ProfitTargetsCalculator.tradePnl({
        'final_pnl': 0, 'trade_direction': 'short', 'entry_price': 100,
        'exit_price': 90, 'volume_amount': 100, 'fee_per_hundred': 0,
      }), 10);
    });
  });
}
