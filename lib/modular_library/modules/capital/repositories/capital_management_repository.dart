import 'package:portfo_azar/modular_library/shared/market_data/market_data_service.dart';
import 'package:portfo_azar/modular_library/shared/database/app_database.dart';
import 'package:portfo_azar/modular_library/modules/capital/capital_pnl_calculator.dart';

class CapitalManagementRepository {
  Future<Map<String, Object?>> getCapitalSummary() async {
    final db = await AppDatabase.instance.database;
    final accountRows = await db.query('account_info', limit: 1);
    final initialCapital = accountRows.isEmpty
        ? 0.0
        : _number(accountRows.first['initial_balance']);

    final closedRows = await db.query(
      'trades',
      columns: ['trade_direction', 'volume_amount', 'fee_per_hundred',
        'entry_price', 'exit_price', 'final_pnl'],
      where: 'trade_status = ?',
      whereArgs: ['closed'],
    );
    final openRows = await db.query(
      'trades',
      columns: ['asset_symbol', 'trade_direction', 'volume_amount',
        'fee_per_hundred', 'entry_price'],
      where: 'trade_status = ?',
      whereArgs: ['open'],
    );

    final symbols = openRows
        .map((row) => row['asset_symbol']?.toString().trim().toUpperCase() ?? '')
        .where((symbol) => symbol.isNotEmpty)
        .toSet();
    final prices = <String, double>{};
    final missingSymbols = <String>[];
    final staleSymbols = <String>[];
    final refreshedSymbols = <String>[];
    DateTime? latestUpdate;
    for (final symbol in symbols) {
      final price = MarketDataService.instance.priceFor(symbol);
      final updatedAt = MarketDataService.instance.updatedAtFor(symbol);
      if (price == null || price <= 0 || updatedAt == null) {
        missingSymbols.add(symbol);
        continue;
      }
      prices[symbol] = price;
      refreshedSymbols.add(symbol);
      if (latestUpdate == null || updatedAt.isAfter(latestUpdate)) {
        latestUpdate = updatedAt;
      }
      if (DateTime.now().difference(updatedAt) > const Duration(minutes: 2)) {
        staleSymbols.add(symbol);
      }
    }
    missingSymbols.sort();
    staleSymbols.sort();
    refreshedSymbols.sort();

    final realizedPnl = CapitalPnlCalculator.closedPnl(closedRows);
    final partialFloatingPnl = CapitalPnlCalculator.floatingPnl(openRows, prices);
    final complete = missingSymbols.isEmpty && staleSymbols.isEmpty;
    final currentCapital = complete
        ? CapitalPnlCalculator.currentCapital(
            initialCapital: initialCapital,
            realizedPnl: realizedPnl,
            floatingPnl: partialFloatingPnl,
          )
        : null;
    return {
      'initial_capital': initialCapital,
      'realized_pnl': realizedPnl,
      'floating_pnl': complete ? partialFloatingPnl : null,
      'partial_floating_pnl': partialFloatingPnl,
      'current_capital': currentCapital,
      'open_trade_count': openRows.length,
      'closed_trade_count': closedRows.length,
      'priced_open_trade_count': refreshedSymbols.length,
      'price_fresh': complete,
      'refreshed_symbols': refreshedSymbols,
      'stale_symbols': staleSymbols,
      'missing_symbols': missingSymbols,
      'price_error': complete ? null : MarketDataService.instance.lastError,
      'prices_updated_at': latestUpdate?.toIso8601String(),
    };
  }

  double _number(Object? value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }
}
