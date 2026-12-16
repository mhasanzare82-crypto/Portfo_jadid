import 'package:flutter_test/flutter_test.dart';
import 'package:portfo_azar/modular_library/shared/financial_calculations/realized_pnl.dart';

void main() {
  group('RealizedPnlCalculator', () {
    test('calculates long and short realized PnL after fees', () {
      expect(RealizedPnlCalculator.netPnl(
        isShort: false, entryPrice: 100, exitPrice: 110,
        volume: 100, feePerHundred: 0.1,
      ), closeTo(9.9, 0.000001));
      expect(RealizedPnlCalculator.netPnl(
        isShort: true, entryPrice: 100, exitPrice: 90,
        volume: 100, feePerHundred: 0.1,
      ), closeTo(9.9, 0.000001));
    });

    test('returns zero for invalid entry, exit or volume', () {
      expect(RealizedPnlCalculator.netPnl(
        isShort: false, entryPrice: 0, exitPrice: 110,
        volume: 100, feePerHundred: 0,
      ), 0);
    });
  });
}
