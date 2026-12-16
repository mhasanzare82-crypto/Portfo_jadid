import 'package:flutter/material.dart';
import 'trade_management_module_page.dart';

class TradeHistoryPage extends StatelessWidget {
  const TradeHistoryPage({super.key});
  @override
  Widget build(BuildContext context) => const TradeManagementModulePage(
    initialTabIndex: 2,
    showTabs: false,
    showFab: false,
    pageTitle: 'تاریخچه معاملات',
  );
}
