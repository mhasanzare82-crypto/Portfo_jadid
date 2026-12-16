import 'package:flutter/material.dart';
import 'trade_management_module_page.dart';

class OpenTradesPage extends StatelessWidget {
  const OpenTradesPage({super.key});
  @override
  Widget build(BuildContext context) => const TradeManagementModulePage(
    initialTabIndex: 1,
    showTabs: false,
    showFab: false,
    pageTitle: 'معاملات باز',
  );
}
