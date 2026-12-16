import 'package:portfo_azar/database/app_database.dart';
import 'package:portfo_azar/modular_library/modules/account/models/asset.dart';
class AssetRepository {
  Future<List<Asset>> getAllAssets({bool includeDisabled = true}) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('assets', where: includeDisabled ? null : 'asset_enabled = 1', orderBy:'asset_symbol ASC');
    return rows.map(Asset.fromMap).toList();
  }
  Future<void> createAsset(Asset asset) async {
    final db = await AppDatabase.instance.database;
    final symbol = asset.assetSymbol.trim().toUpperCase();
    if (symbol.isEmpty) throw ArgumentError('نماد دارایی الزامی است.');
    await db.insert('assets', {'asset_symbol':symbol,'asset_name':asset.assetName.trim(),'asset_enabled':asset.assetEnabled ? 1 : 0,'created_at':asset.createdAt.toIso8601String()});
  }
  Future<void> setAssetEnabled(int id, bool enabled) async {
    final db = await AppDatabase.instance.database;
    await db.update('assets', {'asset_enabled':enabled ? 1 : 0}, where:'asset_id = ?', whereArgs:[id]);
  }
  Future<void> deleteAsset(int id) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('assets', columns:['asset_symbol'], where:'asset_id = ?', whereArgs:[id], limit:1);
    if (rows.isEmpty) return;
    final symbol = rows.first['asset_symbol']?.toString();
    if (symbol == 'GOLDUSDT') throw StateError('دارایی GOLDUSDT قابل حذف نیست.');
    final trades = await db.query('trades', columns:['trade_id'], where:'asset_symbol = ?', whereArgs:[symbol], limit:1);
    if (trades.isNotEmpty) throw StateError('این دارایی دارای سابقه معامله است؛ آن را غیرفعال کنید.');
    await db.delete('assets', where:'asset_id = ?', whereArgs:[id]);
  }
}
