import 'package:flutter/material.dart';

import 'account_performance_page.dart';
import 'profit_loss_page.dart';

/// Entry point for account performance and the independent PnL report.
class AccountManagementHubPage extends StatelessWidget {
  const AccountManagementHubPage({super.key});

  Future<void> _openPage(BuildContext context, Widget page) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => page),
    );
  }

  Widget _actionCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) =>
      Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: ListTile(
          minVerticalPadding: 18,
          leading: CircleAvatar(child: Icon(icon)),
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Text(subtitle),
          ),
          trailing: const Icon(Icons.chevron_left_rounded),
          onTap: onTap,
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('مدیریت حساب')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _actionCard(
              icon: Icons.monitor_heart_outlined,
              title: 'عملکرد حساب',
              subtitle:
                  'سرمایه اولیه، مدیریت سرمایه و تنظیم و پیگیری تارگت‌های سود',
              onTap: () =>
                  _openPage(context, const AccountPerformancePage()),
            ),
            const SizedBox(height: 12),
            _actionCard(
              icon: Icons.analytics_outlined,
              title: 'گزارش سود و زیان',
              subtitle: 'عملکرد روزانه، هفتگی، ماهانه و کل حساب',
              onTap: () => _openPage(context, const ProfitLossPage()),
            ),
          ],
        ),
      );
}
