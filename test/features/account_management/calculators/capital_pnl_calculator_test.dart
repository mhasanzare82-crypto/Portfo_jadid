import 'package:flutter_test/flutter_test.dart';
import 'package:portfo_azar/modular_library/modules/capital/capital_pnl_calculator.dart';

void main() {
  group('CapitalPnlCalculator', () {
    test('uses persisted final PnL for closed trades', () {
      expect(CapitalPnlCalculator.closedPnl([
        {'final_pnl': 12.5, 'entry_price': 100, 'exit_price': 110, 'volume_amount': 100, 'trade_direction': 'long'}
      ]), 12.5);
    });

    test('calculates fallback closed PnL for long and short trades', () {
      final trades = [
        {'final_pnl': 0, 'entry_price': 100, 'exit_price': 110, 'volume_amount': 100, 'trade_direction': 'long'},
        {'final_pnl': 0, 'entry_price': 100, 'exit_price': 90, 'volume_amount': 100, 'trade_direction': 'short'},
      ];
      expect(CapitalPnlCalculator.closedPnl(trades), 20);
    });

    test('calculates floating PnL for long and short positions after fees', () {
      final trades = [
        {'asset_symbol':'BTCUSDT','trade_direction':'long','entry_price':100,'volume_amount':100,'fee_per_hundred':1},
        {'asset_symbol':'ETHUSDT','trade_direction':'short','entry_price':100,'volume_amount':100,'fee_per_hundred':1},
      ];
      expect(CapitalPnlCalculator.floatingPnl(trades, {'BTCUSDT':110,'ETHUSDT':90}), 18);
    });

    test('current capital includes realized and floating PnL', () {
      expect(CapitalPnlCalculator.currentCapital(initialCapital: 1000, realizedPnl: 50, floatingPnl: -20), 1030);
    });

    test('does not invent floating PnL when a quote is unavailable', () {
      final trades = [{'asset_symbol':'BTCUSDT','trade_direction':'long','entry_price':100,'volume_amount':100}];
      expect(CapitalPnlCalculator.floatingPnl(trades, {}), 0);
    });
  });
}
