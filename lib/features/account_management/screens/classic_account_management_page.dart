import 'package:flutter/material.dart';
import 'account_management_hub_page.dart';
import 'account_overview_card.dart';
import 'markets_management_page.dart';
import 'settings_page.dart';
import '../../../features/trade_management/screens/trade_management_page.dart';
import '../../technical_chart/screens/technical_chart_page.dart';
import '../../lbankchartfutures/screens/lbank_chart_futures_page.dart';
import '../../market_charts/screens/market_charts_page.dart';
import '../../market_charts/screens/latest_candles_page.dart';

class ClassicAccountManagementPage extends StatelessWidget {
  const ClassicAccountManagementPage({super.key});

  Future<void> _openPage(BuildContext context, Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('مدیریت حساب'),
      actions: [
        IconButton(
          tooltip: 'تنظیمات',
          icon: const Icon(Icons.settings_outlined),
          onPressed: () => _openPage(context, const SettingsPage()),
        ),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const AccountOverviewCard(),
        _actionCard(context, icon: Icons.candlestick_chart_outlined,
          title: 'چارت LBank', page: const LBankChartFuturesPage()),
        _actionCard(context, icon: Icons.show_chart_rounded,
          title: 'نمودار بازار', page: const MarketChartsPage()),
        _actionCard(context, icon: Icons.candlestick_chart,
          title: 'آخرین کندل‌ها', page: const LatestCandlesPage()),
        _actionCard(context, icon: Icons.account_balance_wallet_outlined,
          title: 'مدیریت حساب', page: const AccountManagementHubPage()),
        _actionCard(context, icon: Icons.swap_horiz_rounded,
          title: 'مدیریت معاملات', page: const TradeManagementPage()),
        _actionCard(context, icon: Icons.hub_outlined,
          title: 'بازارها', page: const MarketsManagementPage()),
        _actionCard(context, icon: Icons.query_stats_outlined,
          title: 'چارت تحلیل', page: const TechnicalChartPage()),
      ],
    ),
  );

  Widget _actionCard(BuildContext context, {
    required IconData icon,
    required String title,
    required Widget page,
  }) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    child: ListTile(
      minVerticalPadding: 20,
      leading: CircleAvatar(child: Icon(icon)),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      onTap: () => _openPage(context, page),
    ),
  );
}
