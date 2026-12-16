import 'package:sqflite/sqflite.dart';

import '../calculators/pnl_calculator.dart';
import 'package:portfo_azar/database/app_database.dart';
import 'package:portfo_azar/modular_library/modules/trading/models/trade.dart';

class TradePnlHistoryPoint {
  const TradePnlHistoryPoint({
    required this.recordedAt,
    required this.marketPrice,
    required this.pnlUsdt,
    required this.roiPercent,
  });

  final DateTime recordedAt;
  final double marketPrice;
  final double pnlUsdt;
  final double roiPercent;

  factory TradePnlHistoryPoint.fromMap(Map<String, Object?> map) {
    return TradePnlHistoryPoint(
      recordedAt: DateTime.parse(map['recorded_at'].toString()),
      marketPrice: (map['market_price'] as num).toDouble(),
      pnlUsdt: (map['pnl_usdt'] as num).toDouble(),
      roiPercent: (map['roi_percent'] as num).toDouble(),
    );
  }
}

class TradePnlHistoryRepository {
  TradePnlHistoryRepository._();
  static final TradePnlHistoryRepository instance =
      TradePnlHistoryRepository._();

  Future<void> ensureEntrySample(Trade trade) async {
    final entryPrice = trade.entryPrice;
    if (entryPrice == null || entryPrice <= 0) return;
    final db = await AppDatabase.instance.database;
    await db.insert(
      'trade_pnl_history',
      {
        'trade_id': trade.tradeId,
        'recorded_at': trade.entryTime.toUtc().toIso8601String(),
        'market_price': entryPrice,
        'pnl_usdt': PnlCalculator.netPnl(trade, entryPrice),
        'roi_percent': PnlCalculator.pnlPercentOfMargin(trade, entryPrice),
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  /// Live PnL is a volatile quote, not a historical trade event.
  /// Keep this method as a no-op for backward compatibility with older callers.
  /// History is written only at entry and when the trade is closed.
  @Deprecated('Live price updates must not be stored in trade PnL history.')
  Future<void> recordLiveSample(Trade trade, double marketPrice,
      {DateTime? recordedAt}) async {
    return;
  }

  Future<void> recordFinalSample(Trade trade) async {
    final exitPrice = trade.exitPrice;
    final exitTime = trade.exitTime;
    if (exitPrice == null || exitPrice <= 0 || exitTime == null) return;
    final db = await AppDatabase.instance.database;
    await db.insert(
      'trade_pnl_history',
      {
        'trade_id': trade.tradeId,
        'recorded_at': exitTime.toUtc().toIso8601String(),
        'market_price': exitPrice,
        'pnl_usdt': trade.finalPnl,
        'roi_percent': trade.finalRoiPercent,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> splitForPartialClose({
    required String sourceTradeId,
    required Trade closedTrade,
    required double closeRatio,
  }) async {
    if (closeRatio <= 0 || closeRatio >= 1) return;
    final db = await AppDatabase.instance.database;
    await db.transaction((txn) async {
      final sourceRows = await txn.query(
        'trade_pnl_history',
        where: 'trade_id = ?',
        whereArgs: [sourceTradeId],
        orderBy: 'recorded_at ASC',
      );
      for (final sourceRow in sourceRows) {
        final copy = Map<String, Object?>.from(sourceRow)
          ..remove('id')
          ..['trade_id'] = closedTrade.tradeId
          ..['pnl_usdt'] =
              (sourceRow['pnl_usdt'] as num).toDouble() * closeRatio;
        await txn.insert(
          'trade_pnl_history',
          copy,
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      await txn.rawUpdate(
        'UPDATE trade_pnl_history SET pnl_usdt = pnl_usdt * ? WHERE trade_id = ?',
        [1 - closeRatio, sourceTradeId],
      );
      final exitPrice = closedTrade.exitPrice;
      final exitTime = closedTrade.exitTime;
      if (exitPrice != null && exitPrice > 0 && exitTime != null) {
        await txn.insert(
          'trade_pnl_history',
          {
            'trade_id': closedTrade.tradeId,
            'recorded_at': exitTime.toUtc().toIso8601String(),
            'market_price': exitPrice,
            'pnl_usdt': closedTrade.finalPnl,
            'roi_percent': closedTrade.finalRoiPercent,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<List<TradePnlHistoryPoint>> getHistory(String tradeId) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'trade_pnl_history',
      where: 'trade_id = ?',
      whereArgs: [tradeId],
      orderBy: 'recorded_at ASC, id ASC',
    );
    return rows.map(TradePnlHistoryPoint.fromMap).toList();
  }
}
