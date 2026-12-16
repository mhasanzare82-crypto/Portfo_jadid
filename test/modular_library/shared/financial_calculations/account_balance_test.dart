import 'package:flutter_test/flutter_test.dart';
import 'package:portfo_azar/modular_library/shared/financial_calculations/account_balance.dart';

void main() {
  test('combines initial capital, realized PnL and floating PnL', () {
    expect(AccountBalanceCalculator.currentCapital(
      initialCapital: 1000, realizedPnl: 50, floatingPnl: -20,
    ), 1030);
  });

  test('returns initial capital when a PnL input is not finite', () {
    expect(AccountBalanceCalculator.currentCapital(
      initialCapital: 1000, realizedPnl: double.nan, floatingPnl: 10,
    ), 1000);
  });
}
