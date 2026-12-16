import 'package:flutter/material.dart';
import 'trade_management_module_page.dart';

class NewTradePage extends StatelessWidget {
  const NewTradePage({super.key});
  @override
  Widget build(BuildContext context) => const TradeManagementModulePage(
    initialTabIndex: 0,
    showTabs: false,
    showFab: false,
    openNewTradeOnStart: true,
    pageTitle: 'معامله جدید',
  );
}
