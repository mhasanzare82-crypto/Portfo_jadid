import 'package:sqflite/sqflite.dart';
import 'package:portfo_azar/modular_library/modules/trading/models/trade.dart';
import 'trade_pnl_history_repository.dart';
import 'package:portfo_azar/database/app_database.dart';

class TradeRepository {
  final AppDatabase _database;
  TradeRepository({AppDatabase? database}) : _database = database ?? AppDatabase.instance;

  Future<void> createTrade(Trade trade) async {
    final db=await _database.database;
    await db.transaction((tx) async {
      await tx.insert('trades',trade.toMap(),conflictAlgorithm: ConflictAlgorithm.abort);
      await _saveImages(tx,trade);
    });
    if(trade.tradeStatus==TradeStatus.open){await TradePnlHistoryRepository.instance.ensureEntrySample(trade);}
  }

  Future<void> updateTrade(Trade trade) async {
    final db=await _database.database;
    await db.transaction((tx) async {
      final count=await tx.update('trades',trade.toMap(),where:'trade_id = ?',whereArgs:[trade.tradeId]);
      if(count==0) throw StateError('معامله پیدا نشد.');
      await tx.delete('trade_images',where:'trade_id = ?',whereArgs:[trade.tradeId]);
      await _saveImages(tx,trade);
    });
    if(trade.tradeStatus==TradeStatus.closed){await TradePnlHistoryRepository.instance.recordFinalSample(trade);}
    else{await TradePnlHistoryRepository.instance.ensureEntrySample(trade);}
  }

  Future<void> closeTrade({
    required String tradeId, required double exitPrice, required DateTime exitTime,
    required double finalPnl, required double finalRoiPercent, required double finalRoiDollar,
    required double finalRiskReward, required double maxDrawdownPricePercent,
    required double maxDrawdownDollar, required double maxDrawdownMarginPercent,
    required int durationSeconds,
  }) async {
    final trade=await getTrade(tradeId);
    if(trade==null) throw StateError('معامله پیدا نشد.');
    await updateTrade(trade.copyWith(
      tradeStatus:TradeStatus.closed,exitPrice:exitPrice,exitTime:exitTime,
      finalPnl:finalPnl,finalRoiPercent:finalRoiPercent,finalRoiDollar:finalRoiDollar,
      finalRiskReward:finalRiskReward,maxDrawdownPricePercent:maxDrawdownPricePercent,
      maxDrawdownDollar:maxDrawdownDollar,maxDrawdownMarginPercent:maxDrawdownMarginPercent,
      durationSeconds:durationSeconds,
    ));
  }

  Future<void> deleteTrade(String id) async {
    final db=await _database.database;
    await db.transaction((tx) async {
      await tx.delete('trade_images',where:'trade_id = ?',whereArgs:[id]);
      await tx.delete('trade_pnl_history',where:'trade_id = ?',whereArgs:[id]);
      await tx.delete('trades',where:'trade_id = ?',whereArgs:[id]);
    });
  }

  Future<Trade?> getTrade(String id) async {
    final db=await _database.database;
    final rows=await db.query('trades',where:'trade_id = ?',whereArgs:[id],limit:1);
    if(rows.isEmpty)return null;
    return Trade.fromMap(rows.first,imagePaths:await _getImages(db,id));
  }

  Future<List<Trade>> getAllTrades() async {
    final db=await _database.database;
    final rows=await db.query('trades',orderBy:'entry_time DESC');
    return _rowsToTrades(db,rows);
  }
  Future<List<Trade>> getOpenTrades() async => _getByStatus('open');
  Future<List<Trade>> getClosedTrades() async => _getByStatus('closed');

  Future<List<Trade>> _getByStatus(String status) async {
    final db=await _database.database;
    final rows=await db.query('trades',where:'trade_status = ?',whereArgs:[status],orderBy:'entry_time DESC');
    return _rowsToTrades(db,rows);
  }

  Future<List<Trade>> _rowsToTrades(Database db,List<Map<String,dynamic>> rows) async {
    final result=<Trade>[];
    for(final row in rows) {
      final id=row['trade_id']?.toString() ?? '';
      result.add(Trade.fromMap(row,imagePaths:await _getImages(db,id)));
    }
    return result;
  }

  Future<void> _saveImages(DatabaseExecutor db,Trade trade) async {
    for(final path in trade.imagePaths) {
      await db.insert('trade_images',{'trade_id':trade.tradeId,'image_path':path});
    }
  }
  Future<List<String>> _getImages(DatabaseExecutor db,String id) async {
    final rows=await db.query('trade_images',columns:['image_path'],where:'trade_id = ?',whereArgs:[id],orderBy:'id ASC');
    return rows.map((r)=>r['image_path'].toString()).toList();
  }
  Future<List<Map<String,dynamic>>> getPnlHistory(String tradeId) async {
    final db=await _database.database;
    return db.query('trade_pnl_history',where:'trade_id = ?',whereArgs:[tradeId],orderBy:'recorded_at ASC');
  }
}
