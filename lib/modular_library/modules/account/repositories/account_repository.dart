import 'package:portfo_azar/database/app_database.dart';
class AccountRepository {
  Future<Map<String, double>> getAccountSummary() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('account_info', limit: 1);
    if (rows.isEmpty) return {'initial_balance':0,'daily_target_amount':0,'weekly_target_amount':0,'monthly_target_amount':0};
    final row = rows.first;
    double value(String key) => (row[key] as num?)?.toDouble() ?? 0;
    return {'initial_balance':value('initial_balance'),'daily_target_amount':value('daily_target_amount'),'weekly_target_amount':value('weekly_target_amount'),'monthly_target_amount':value('monthly_target_amount')};
  }
  Future<void> saveAccountSettings({required double initialBalance, required double dailyTargetAmount, required double weeklyTargetAmount, required double monthlyTargetAmount}) async {
    final db = await AppDatabase.instance.database;
    final values = {'initial_balance':initialBalance,'daily_target_amount':dailyTargetAmount,'weekly_target_amount':weeklyTargetAmount,'monthly_target_amount':monthlyTargetAmount};
    final rows = await db.query('account_info', columns:['id'], limit:1);
    if (rows.isEmpty) { await db.insert('account_info', values); }
    else { await db.update('account_info', values, where:'id = ?', whereArgs:[rows.first['id']]); }
  }
}
