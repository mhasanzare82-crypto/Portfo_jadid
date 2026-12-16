import 'package:portfo_azar/modular_library/shared/number_formatting/number_format_settings.dart';
import 'package:flutter/material.dart';
import 'package:portfo_azar/modular_library/modules/account_targets/repositories/profit_targets_repository.dart';

class TargetManagementPage extends StatefulWidget {
  const TargetManagementPage({super.key});
  @override
  State<TargetManagementPage> createState() => _TargetManagementPageState();
}

class _TargetManagementPageState extends State<TargetManagementPage> {
  final _repository = ProfitTargetsRepository();
  final _dailyController = TextEditingController();
  final _weeklyController = TextEditingController();
  final _monthlyController = TextEditingController();
  Map<String, double> _summary = {};
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() { super.initState(); _load(); }

  @override
  void dispose() {
    _dailyController.dispose(); _weeklyController.dispose(); _monthlyController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final data = await _repository.getSummary();
      if (!mounted) return;
      setState(() {
        _summary = data;
        _dailyController.text = _format(data['daily_target_percent'] ?? 0);
        _weeklyController.text = _format(data['weekly_target_percent'] ?? 0);
        _monthlyController.text = _format(data['monthly_target_percent'] ?? 0);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      _message('دریافت اطلاعات تارگت‌ها ناموفق بود: $error', true);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final daily = _parse(_dailyController.text);
    final weekly = _parse(_weeklyController.text);
    final monthly = _parse(_monthlyController.text);
    if (daily == null || weekly == null || monthly == null || daily < 0 || weekly < 0 || monthly < 0) {
      _message('درصد هر سه تارگت باید عدد معتبر و غیرمنفی باشد.', true);
      return;
    }
    setState(() => _saving = true);
    try {
      await _repository.saveTargets(dailyPercent: daily, weeklyPercent: weekly, monthlyPercent: monthly);
      await _load();
      if (!mounted) return;
      setState(() => _saving = false);
      _message('تارگت‌ها با موفقیت ذخیره شدند.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      _message('ذخیره تارگت‌ها ناموفق بود: $error', true);
    }
  }

  double? _parse(String value) {
    final parsed = double.tryParse(value.trim().replaceAll(',', '.'));
    return parsed != null && parsed.isFinite ? parsed : null;
  }
  String _format(double value) => NumberFormatSettings.instance.formatNumber(value);
  String _money(double value) => NumberFormatSettings.instance.formatDollar(value);

  void _message(String value, [bool error = false]) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(SnackBar(
      content: Text(value), backgroundColor: error ? Colors.red : null,
    ));
  }

  Widget _targetField(TextEditingController controller, String label) => TextField(
    controller: controller,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    textDirection: TextDirection.ltr,
    decoration: InputDecoration(labelText: label, suffixText: '%', border: const OutlineInputBorder()),
  );

  Widget _performance(String title, String pnlKey, String amountKey, String progressKey) {
    final pnl = _summary[pnlKey] ?? 0;
    final amount = _summary[amountKey] ?? 0;
    final progress = _summary[progressKey] ?? 0;
    final color = pnl > 0 ? Colors.green : (pnl < 0 ? Colors.red : null);
    return Card(child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        _valueRow('سود/زیان تحقق‌یافته', _money(pnl), color),
        _valueRow('مبلغ تارگت', _money(amount), null),
        _valueRow('میزان تحقق', _format(progress) + '%', progress >= 100 ? Colors.green : null),
        const SizedBox(height: 8),
        LinearProgressIndicator(value: (progress / 100).clamp(0.0, 1.0).toDouble(), minHeight: 9),
        if (amount <= 0)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('برای نمایش درصد تحقق، سرمایه اولیه و درصد تارگت را تنظیم کنید.', style: TextStyle(fontSize: 12)),
          ),
      ]),
    ));
  }

  Widget _valueRow(String label, String value, Color? color) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(children: [
      Expanded(child: Text(label)),
      Text(value, textDirection: TextDirection.ltr, style: TextStyle(fontWeight: FontWeight.w600, color: color)),
    ]),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('مدیریت تارگت‌های سود')),
    body: _loading ? const Center(child: CircularProgressIndicator()) : RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Text('تنظیم تارگت‌ها', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Text('درصد هر تارگت نسبت به سرمایه اولیه محاسبه می‌شود. فقط سود و زیان معاملات بسته‌شده در میزان تحقق لحاظ می‌شود.',
          style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 16),
        _targetField(_dailyController, 'تارگت روزانه'),
        const SizedBox(height: 12),
        _targetField(_weeklyController, 'تارگت هفتگی'),
        const SizedBox(height: 12),
        _targetField(_monthlyController, 'تارگت ماهانه'),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_outlined),
          label: Text(_saving ? 'در حال ذخیره...' : 'ذخیره تارگت‌ها'),
        ),
        const SizedBox(height: 24),
        Text('عملکرد تارگت‌ها', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        _performance('امروز', 'today_pnl', 'daily_target_amount', 'daily_progress'),
        _performance('این هفته', 'week_pnl', 'weekly_target_amount', 'weekly_progress'),
        _performance('این ماه', 'month_pnl', 'monthly_target_amount', 'monthly_progress'),
      ]),
    ),
  );
}
