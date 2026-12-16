import 'package:portfo_azar/modular_library/shared/market_data/market_data_service.dart';
import 'package:portfo_azar/modular_library/shared/database/app_database.dart';
import 'package:portfo_azar/modular_library/modules/profit_loss/profit_loss_calculator.dart';

/// Combines realized PnL from closed trades with mark-to-market PnL
/// from open trades. Open PnL is attributed to the trade's entry period.
class ProfitLossRepository {
  Future<Map<String, Object?>> getProfitLossSummary({DateTime? now}) async {
    final db = await AppDatabase.instance.database;
    final closedTrades = await db.query(
      'trades',
      columns: ['trade_status', 'trade_direction', 'volume_amount',
        'fee_per_hundred', 'entry_price', 'exit_price', 'final_pnl',
        'exit_time', 'entry_time'],
      where: 'trade_status = ? AND exit_time IS NOT NULL',
      whereArgs: ['closed'],
    );
    final openTrades = await db.query(
      'trades',
      columns: ['asset_symbol', 'trade_direction', 'volume_amount',
        'fee_per_hundred', 'entry_price', 'entry_time'],
      where: 'trade_status = ?',
      whereArgs: ['open'],
    );

    final current = now ?? DateTime.now();
    final todayStart = DateTime(current.year, current.month, current.day);
    final weekStart = todayStart.subtract(Duration(days: todayStart.weekday - 1));
    final monthStart = DateTime(current.year, current.month, 1);
    final tomorrow = todayStart.add(const Duration(days: 1));
    final nextWeek = weekStart.add(const Duration(days: 7));
    final nextMonth = DateTime(current.year, current.month + 1, 1);

    final result = <String, double>{};
    void addPeriod(String period, String kind, double pnl) {
      _add(result, period, pnl);
      _add(result, '${period}_${kind}', pnl);
      _add(result, 'total', 0); // ensures stable aggregate keys
    }
    void addByDate(DateTime? date, String kind, double pnl) {
      addPeriod('total', kind, pnl);
      if (date == null) return;
      if (!date.isBefore(todayStart) && date.isBefore(tomorrow)) {
        addPeriod('today', kind, pnl);
      }
      if (!date.isBefore(weekStart) && date.isBefore(nextWeek)) {
        addPeriod('week', kind, pnl);
      }
      if (!date.isBefore(monthStart) && date.isBefore(nextMonth)) {
        addPeriod('month', kind, pnl);
      }
    }

    for (final trade in closedTrades) {
      final pnl = ProfitLossCalculator.closedTradePnl(trade);
      addByDate(DateTime.tryParse(trade['exit_time']?.toString() ?? ''),
          'realized', pnl);
    }

    final missingSymbols = <String>{};
    final pricedOpenTrades = <String>{};
    double floatingPnl = 0;
    for (final trade in openTrades) {
      final symbol = trade['asset_symbol']?.toString().trim().toUpperCase() ?? '';
      final price = MarketDataService.instance.priceFor(symbol);
      final updatedAt = MarketDataService.instance.updatedAtFor(symbol);
      final stale = updatedAt == null ||
          DateTime.now().difference(updatedAt) > const Duration(minutes: 2);
      if (symbol.isEmpty || price == null || price <= 0 || stale) {
        if (symbol.isNotEmpty) missingSymbols.add(symbol);
        continue;
      }
      pricedOpenTrades.add(symbol);
      final pnl = ProfitLossCalculator.netPnl(
        direction: trade['trade_direction']?.toString() ?? 'long',
        entryPrice: _number(trade['entry_price']),
        exitPrice: price,
        volume: _number(trade['volume_amount']),
        feePerHundred: _number(trade['fee_per_hundred']),
      );
      floatingPnl += pnl;
      addByDate(DateTime.tryParse(trade['entry_time']?.toString() ?? ''),
          'floating', pnl);
    }

    final realizedPnl = result['total_realized_net'] ?? 0;
    final complete = missingSymbols.isEmpty;
    return {
      ...result,
      'today_realized_net': result['today_realized_net'] ?? 0,
      'today_floating_net': result['today_floating_net'] ?? 0,
      'week_realized_net': result['week_realized_net'] ?? 0,
      'week_floating_net': result['week_floating_net'] ?? 0,
      'month_realized_net': result['month_realized_net'] ?? 0,
      'month_floating_net': result['month_floating_net'] ?? 0,
      'total_realized_net': realizedPnl,
      'total_floating_net': floatingPnl,
      'realized_pnl': realizedPnl,
      'floating_pnl': complete ? floatingPnl : null,
      'priced_floating_pnl': floatingPnl,
      'closed_trade_count': closedTrades.length.toDouble(),
      'open_trade_count': openTrades.length.toDouble(),
      'priced_open_trade_count': openTrades.where((row) =>
        pricedOpenTrades.contains(row['asset_symbol']?.toString().trim().toUpperCase())).length.toDouble(),
      'missing_price_count': missingSymbols.length.toDouble(),
      'missing_symbols': missingSymbols.toList()..sort(),
      'prices_complete': complete ? 1.0 : 0.0,
    };
  }

  void _add(Map<String, double> values, String prefix, double pnl) {
    values['${prefix}_net'] = (values['${prefix}_net'] ?? 0) + pnl;
    values['${prefix}_profit'] = (values['${prefix}_profit'] ?? 0) +
        (pnl > 0 ? pnl : 0);
    values['${prefix}_loss'] = (values['${prefix}_loss'] ?? 0) +
        (pnl < 0 ? pnl.abs() : 0);
  }

  double _number(Object? value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }
}
