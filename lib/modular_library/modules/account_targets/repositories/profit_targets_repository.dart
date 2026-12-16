import 'package:portfo_azar/modular_library/shared/market_data/market_data_service.dart';
import 'package:portfo_azar/modular_library/shared/database/app_database.dart';
import 'package:portfo_azar/modular_library/modules/account_targets/profit_targets_calculator.dart';

/// Target progress includes closed-trade realized PnL and current floating
/// PnL for open trades. Open PnL is assigned to the trade's entry period.
class ProfitTargetsRepository {
  Future<Map<String, double>> getSummary({DateTime? now}) async {
    final db = await AppDatabase.instance.database;
    final accountRows = await db.query('account_info', limit: 1);
    final account = accountRows.isEmpty ? <String, Object?>{} : accountRows.first;
    double number(String key) {
      final value = account[key];
      if (value is num) return value.toDouble();
      return double.tryParse(value?.toString() ?? '') ?? 0;
    }

    final initialBalance = number('initial_balance');
    final dailyPercent = number('daily_target_percent');
    final weeklyPercent = number('weekly_target_percent');
    final monthlyPercent = number('monthly_target_percent');
    final current = now ?? DateTime.now();
    final todayStart = DateTime(current.year, current.month, current.day);
    final weekStart = todayStart.subtract(Duration(days: todayStart.weekday - 1));
    final monthStart = DateTime(current.year, current.month, 1);
    final tomorrow = todayStart.add(const Duration(days: 1));
    final nextWeek = weekStart.add(const Duration(days: 7));
    final nextMonth = DateTime(current.year, current.month + 1, 1);

    final rows = await db.query(
      'trades',
      columns: ['asset_symbol', 'trade_status', 'trade_direction',
        'volume_amount', 'fee_per_hundred', 'entry_price', 'exit_price',
        'final_pnl', 'exit_time', 'entry_time'],
      where: 'trade_status IN (?, ?)',
      whereArgs: ['open', 'closed'],
    );
    double todayRealized = 0, weekRealized = 0, monthRealized = 0;
    double todayFloating = 0, weekFloating = 0, monthFloating = 0;
    double totalRealized = 0, totalFloating = 0;
    final missingSymbols = <String>{};

    for (final row in rows) {
      final isOpen = row['trade_status']?.toString() == 'open';
      double pnl;
      DateTime? periodDate;
      if (isOpen) {
        final symbol = row['asset_symbol']?.toString().trim().toUpperCase() ?? '';
        final price = MarketDataService.instance.priceFor(symbol);
        final updatedAt = MarketDataService.instance.updatedAtFor(symbol);
        final stale = updatedAt == null ||
            DateTime.now().difference(updatedAt) > const Duration(minutes: 2);
        if (symbol.isEmpty || price == null || price <= 0 || stale) {
          if (symbol.isNotEmpty) missingSymbols.add(symbol);
          continue;
        }
        pnl = ProfitTargetsCalculator.openTradePnl(row, price);
        periodDate = DateTime.tryParse(row['entry_time']?.toString() ?? '');
        totalFloating += pnl;
      } else {
        pnl = ProfitTargetsCalculator.tradePnl(row);
        periodDate = DateTime.tryParse(row['exit_time']?.toString() ?? '');
        totalRealized += pnl;
      }
      if (periodDate == null) continue;
      if (!periodDate.isBefore(todayStart) && periodDate.isBefore(tomorrow)) {
        if (isOpen) { todayFloating += pnl; } else { todayRealized += pnl; }
      }
      if (!periodDate.isBefore(weekStart) && periodDate.isBefore(nextWeek)) {
        if (isOpen) { weekFloating += pnl; } else { weekRealized += pnl; }
      }
      if (!periodDate.isBefore(monthStart) && periodDate.isBefore(nextMonth)) {
        if (isOpen) { monthFloating += pnl; } else { monthRealized += pnl; }
      }
    }

    final dailyAmount = ProfitTargetsCalculator.targetAmount(initialBalance: initialBalance, targetPercent: dailyPercent);
    final weeklyAmount = ProfitTargetsCalculator.targetAmount(initialBalance: initialBalance, targetPercent: weeklyPercent);
    final monthlyAmount = ProfitTargetsCalculator.targetAmount(initialBalance: initialBalance, targetPercent: monthlyPercent);
    final todayPnl = todayRealized + todayFloating;
    final weekPnl = weekRealized + weekFloating;
    final monthPnl = monthRealized + monthFloating;
    return {
      'initial_balance': initialBalance,
      'daily_target_percent': dailyPercent, 'weekly_target_percent': weeklyPercent, 'monthly_target_percent': monthlyPercent,
      'daily_target_amount': dailyAmount, 'weekly_target_amount': weeklyAmount, 'monthly_target_amount': monthlyAmount,
      'today_pnl': todayPnl, 'week_pnl': weekPnl, 'month_pnl': monthPnl,
      'today_realized_pnl': todayRealized, 'week_realized_pnl': weekRealized, 'month_realized_pnl': monthRealized,
      'today_floating_pnl': todayFloating, 'week_floating_pnl': weekFloating, 'month_floating_pnl': monthFloating,
      'total_realized_pnl': totalRealized, 'total_floating_pnl': totalFloating,
      'missing_price_count': missingSymbols.length.toDouble(),
      'daily_progress': ProfitTargetsCalculator.progressPercent(realizedPnl: todayPnl, targetAmount: dailyAmount),
      'weekly_progress': ProfitTargetsCalculator.progressPercent(realizedPnl: weekPnl, targetAmount: weeklyAmount),
      'monthly_progress': ProfitTargetsCalculator.progressPercent(realizedPnl: monthPnl, targetAmount: monthlyAmount),
    };
  }

  Future<void> saveTargets({required double dailyPercent, required double weeklyPercent, required double monthlyPercent}) async {
    final db = await AppDatabase.instance.database;
    final values = <String, Object?>{
      'daily_target_percent': dailyPercent, 'weekly_target_percent': weeklyPercent, 'monthly_target_percent': monthlyPercent,
    };
    final rows = await db.query('account_info', columns: ['id'], limit: 1);
    if (rows.isEmpty) {
      await db.insert('account_info', {
        'initial_balance': 0.0, 'daily_target_amount': 0.0, 'weekly_target_amount': 0.0, 'monthly_target_amount': 0.0, ...values,
      });
    } else {
      await db.update('account_info', values, where: 'id = ?', whereArgs: [rows.first['id']]);
    }
  }
}
