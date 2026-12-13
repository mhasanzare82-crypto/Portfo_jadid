import 'package:flutter/material.dart';
import '../services/backup_service.dart';

class BackupPage extends StatefulWidget {
  const BackupPage({super.key});
  @override State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  final _service = BackupService();
  bool _busy = false;

  Future<void> _run(Future<void> Function() action, String success) async {
    if (_busy) return;
    setState(() => _busy = true);
    try { await action(); if (mounted) _message(success); }
    catch (error) { if (mounted) _message('عملیات ناموفق بود: $error', true); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  void _message(String value, [bool error = false]) {
    ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(
      SnackBar(content: Text(value), backgroundColor: error ? Colors.red : null));
  }

  Future<void> _restore() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('بازیابی نسخه پشتیبان'),
        content: const Text('اطلاعات فعلی برنامه با اطلاعات فایل پشتیبان جایگزین می‌شود. پیش از ادامه، از اطلاعات فعلی نسخه پشتیبان تهیه کنید.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ادامه')),
        ],
      ),
    );
    if (confirmed == true) {
      await _run(_service.restoreFullBackup, 'بازیابی اطلاعات انجام شد. برای مشاهده همه تغییرات، برنامه را دوباره باز کنید.');
    }
  }

  Widget _section(String title, String subtitle, IconData icon, List<Widget> actions) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [Icon(icon, size: 26), const SizedBox(width: 10), Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)))]),
        const SizedBox(height: 6), Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 12), ...actions,
      ]),
    ),
  );

  Widget _action(String title, IconData icon, VoidCallback callback) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: OutlinedButton.icon(onPressed: _busy ? null : callback, icon: Icon(icon), label: Text(title)),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('پشتیبان‌گیری')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      _section('پشتیبان کامل برنامه', 'ذخیره و بازیابی داده‌های جداول برنامه در یک فایل JSON.', Icons.backup_outlined, [
        _action('ایجاد فایل پشتیبان JSON', Icons.download_outlined, () => _run(_service.exportFullBackup, 'فایل پشتیبان JSON آماده شد.')),
        _action('بازیابی از فایل JSON', Icons.restore, _restore),
      ]),
      _section('معاملات بسته‌شده', 'خروجی جزئیات معاملات بسته‌شده برای آرشیو و بررسی.', Icons.receipt_long_outlined, [
        _action('خروجی Excel (.xlsx)', Icons.table_view_outlined, () => _run(_service.exportClosedTradesExcel, 'فایل Excel معاملات بسته‌شده آماده شد.')),
        _action('خروجی Word (.docx)', Icons.description_outlined, () => _run(_service.exportClosedTradesDocx, 'فایل Word معاملات بسته‌شده آماده شد.')),
      ]),
      _section('گزارش عملکرد', 'گزارش شاخص‌های عملکرد بر پایه معاملات بسته‌شده و سود/زیان تحقق‌یافته.', Icons.query_stats_outlined, [
        _action('خروجی Excel (.xlsx)', Icons.table_view_outlined, () => _run(_service.exportPerformanceExcel, 'فایل Excel عملکرد آماده شد.')),
        _action('خروجی Word (.docx)', Icons.description_outlined, () => _run(_service.exportPerformanceDocx, 'فایل Word عملکرد آماده شد.')),
      ]),
      if (_busy) const Padding(padding: EdgeInsets.all(18), child: Center(child: CircularProgressIndicator())),
      const SizedBox(height: 8),
      Text('توجه: در این نسخه، JSON تمام رکوردهای پایگاه داده و مسیر ارجاع رسانه‌ها را نگه می‌دارد؛ محتوای باینری عکس‌ها و فایل‌های صوتی هنوز درون JSON جاسازی نمی‌شود.', style: Theme.of(context).textTheme.bodySmall),
    ]),
  );
}