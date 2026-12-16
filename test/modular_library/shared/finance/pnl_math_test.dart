import 'package:flutter_test/flutter_test.dart';
import 'package:portfo_azar/modular_library/shared/finance/pnl_math.dart';

void main() {
  group('PnlMath', () {
    test('calculates long gross PnL', () {
      expect(PnlMath.grossPnl(
        entryPrice: 100, price: 110, volume: 250, isShort: false,
      ), closeTo(25, 0.000001));
    });

    test('calculates short gross PnL', () {
      expect(PnlMath.grossPnl(
        entryPrice: 100, price: 90, volume: 250, isShort: true,
      ), closeTo(25, 0.000001));
    });

    test('calculates long and short net PnL after fee', () {
      expect(PnlMath.netPnl(
        entryPrice: 100, price: 110, volume: 250,
        isShort: false, feePerHundred: 0.4,
      ), closeTo(24, 0.000001));
      expect(PnlMath.netPnl(
        entryPrice: 100, price: 90, volume: 250,
        isShort: true, feePerHundred: 0.4,
      ), closeTo(24, 0.000001));
    });

    test('returns zero gross PnL for invalid entry, price or volume', () {
      expect(PnlMath.grossPnl(
        entryPrice: 0, price: 100, volume: 100, isShort: false,
      ), 0);
      expect(PnlMath.grossPnl(
        entryPrice: 100, price: -1, volume: 100, isShort: false,
      ), 0);
      expect(PnlMath.grossPnl(
        entryPrice: 100, price: 110, volume: 0, isShort: false,
      ), 0);
    });

    test('returns zero fee for non-positive volume or fee rate', () {
      expect(PnlMath.fee(volume: 100, feePerHundred: 0), 0);
      expect(PnlMath.fee(volume: 0, feePerHundred: 1), 0);
      expect(PnlMath.fee(volume: 100, feePerHundred: -1), 0);
    });
  });
}
