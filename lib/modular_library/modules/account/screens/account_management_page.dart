import 'package:flutter/material.dart';
import 'package:portfo_azar/modular_library/shared/visual_settings/visual_settings.dart';
import 'classic_account_management_page.dart';
import 'signal_trade_dashboard_page.dart';

/// Selects the dashboard appearance without changing feature or data behavior.
class AccountManagementPage extends StatelessWidget {
  const AccountManagementPage({super.key});

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: VisualSettings.instance,
    builder: (context, _) => VisualSettings.instance.isSignalTrade
      ? const SignalTradeDashboardPage()
      : const ClassicAccountManagementPage(),
  );
}
