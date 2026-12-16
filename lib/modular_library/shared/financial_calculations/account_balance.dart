/// ترکیب سرمایه اولیه با سود و زیان تحقق‌یافته و شناور.
class AccountBalanceCalculator {
  static double currentCapital({
    required double initialCapital,
    required double realizedPnl,
    required double floatingPnl,
  }) {
    if (![initialCapital, realizedPnl, floatingPnl].every((value) => value.isFinite)) {
      return initialCapital;
    }
    return initialCapital + realizedPnl + floatingPnl;
  }
}
