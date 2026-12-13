import 'package:flutter/material.dart';
import '../../backup/screens/backup_page.dart';
import 'account_management_hub_page.dart';
import 'account_overview_card.dart';
import 'markets_management_page.dart';
import 'settings_page.dart';
import '../../../features/trade_management/screens/trade_management_page.dart';
import '../../../features/trading_calculator/screens/trading_calculator_page.dart';
import '../../technical_chart/screens/technical_chart_page.dart';
import '../../lbankchartfutures/screens/lbank_chart_futures_page.dart';

class SignalTradeDashboardPage extends StatelessWidget {
  const SignalTradeDashboardPage({super.key});

  Future<void> _openPage(BuildContext context, Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('پورتفو اصلی'),
      actions: [
        IconButton(
          tooltip: 'تنظیمات',
          icon: const Icon(Icons.settings_outlined),
          onPressed: () => _openPage(context, const SettingsPage()),
        ),
        const SizedBox(width: 4),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        const AccountOverviewCard(),
        _dashboardCard(context, icon: Icons.calculate_outlined,
          title: 'ماشین حساب معاملاتی', page: const TradingCalculatorPage()),
        _dashboardCard(context, icon: Icons.backup_outlined,
          title: 'پشتیبان‌گیری', page: const BackupPage()),
        _dashboardCard(context, icon: Icons.candlestick_chart_outlined,
          title: 'چارت LBank', page: const LBankChartFuturesPage()),
        _dashboardCard(context, icon: Icons.account_balance_wallet_outlined,
          title: 'مدیریت حساب', page: const AccountManagementHubPage()),
        _dashboardCard(context, icon: Icons.swap_horiz_rounded,
          title: 'مدیریت معاملات', page: const TradeManagementPage()),
        _dashboardCard(context, icon: Icons.hub_outlined,
          title: 'بازارها', page: const MarketsManagementPage()),
        _dashboardCard(context, icon: Icons.query_stats_outlined,
          title: 'چارت تحلیل', page: const TechnicalChartPage()),
      ],
    ),
  );

  Widget _dashboardCard(BuildContext context, {
    required IconData icon,
    required String title,
    required Widget page,
  }) => Card(
    margin: const EdgeInsets.only(bottom: 14),
    child: ListTile(
      minVerticalPadding: 22,
      leading: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          color: const Color(0x2639C6A5),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: const Color(0xFF39C6A5)),
      ),
      title: Text(title,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
      onTap: () => _openPage(context, page),
    ),
  );
}
