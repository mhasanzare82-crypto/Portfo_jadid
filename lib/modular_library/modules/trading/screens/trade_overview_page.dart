import 'package:flutter/material.dart';
import 'trade_management_module_page.dart';

class TradeOverviewPage extends StatelessWidget {
  const TradeOverviewPage({super.key});
  @override
  Widget build(BuildContext context) => const TradeManagementModulePage(
    initialTabIndex: 0,
    showTabs: false,
    showFab: false,
    pageTitle: 'نمای کلی معاملات',
  );
}
