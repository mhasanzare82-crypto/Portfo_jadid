import 'package:flutter_test/flutter_test.dart';
import 'package:portfo_azar/modular_library/shared/financial_calculations/floating_pnl.dart';

void main() {
  group('FloatingPnlCalculator', () {
    test('calculates long and short mark-to-market PnL after fees', () {
      expect(FloatingPnlCalculator.netPnl(
        isShort: false, entryPrice: 100, marketPrice: 110,
        volume: 100, feePerHundred: 1,
      ), 9);
      expect(FloatingPnlCalculator.netPnl(
        isShort: true, entryPrice: 100, marketPrice: 90,
        volume: 100, feePerHundred: 1,
      ), 9);
    });

    test('returns zero for an invalid market price', () {
      expect(FloatingPnlCalculator.netPnl(
        isShort: false, entryPrice: 100, marketPrice: 0,
        volume: 100, feePerHundred: 0,
      ), 0);
    });
  });
}
