import 'package:flutter/material.dart';
import 'profit_loss_page.dart';
import 'profit_targets_page.dart';

/// Groups the profit/loss report and every profit target under one account card.
class ProfitLossManagementPage extends StatelessWidget {
  const ProfitLossManagementPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('مدیریت سود و زیان')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _sectionCard(
          context,
          icon: Icons.analytics_outlined,
          title: 'گزارش سود و زیان',
          subtitle: 'بررسی عملکرد روزانه، هفتگی، ماهانه و کل حساب',
          page: const ProfitLossPage(),
        ),
        _sectionCard(
          context,
          icon: Icons.flag_outlined,
          title: 'تارگت‌های سود',
          subtitle: 'تنظیم و پیگیری اهداف روزانه، هفتگی و ماهانه',
          page: const ProfitTargetsPage(),
        ),
      ],
    ),
  );

  Widget _sectionCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required Widget page,
  }) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    child: ListTile(
      minVerticalPadding: 18,
      leading: CircleAvatar(child: Icon(icon)),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 5),
        child: Text(subtitle),
      ),
      trailing: const Icon(Icons.chevron_left_rounded),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => page),
      ),
    ),
  );
}
