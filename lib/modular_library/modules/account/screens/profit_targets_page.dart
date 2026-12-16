import 'dart:async';

import 'package:portfo_azar/modular_library/shared/market_data/market_data_service.dart';
import 'package:portfo_azar/modular_library/shared/number_formatting/number_format_settings.dart';
import 'package:portfo_azar/modular_library/shared/typography/app_numeric_text.dart';
import 'package:flutter/material.dart';
import 'package:portfo_azar/modular_library/modules/account_targets/repositories/profit_targets_repository.dart';

class ProfitTargetsPage extends StatefulWidget {
  const ProfitTargetsPage({super.key});
  @override
  State<ProfitTargetsPage> createState() => _ProfitTargetsPageState();
}

class _ProfitTargetsPageState extends State<ProfitTargetsPage> {
  final _repository = ProfitTargetsRepository();
  final _dailyController = TextEditingController();
  final _weeklyController = TextEditingController();
  final _monthlyController = TextEditingController();
  Map<String, double> _summary = {};
  bool _loading = true;
  bool _saving = false;
  bool _refreshing = false;
  bool _refreshAgain = false;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    MarketDataService.instance.addListener(_onMarketDataChanged);
    _load();
  }

  @override
  void dispose() {
    MarketDataService.instance.removeListener(_onMarketDataChanged);
    _refreshTimer?.cancel();
    _dailyController.dispose();
    _weeklyController.dispose();
    _monthlyController.dispose();
    super.dispose();
  }

  void _onMarketDataChanged() {
    _refreshTimer?.cancel();
    _refreshTimer = Timer(const Duration(milliseconds: 700), () {
      if (_refreshing) {
        _refreshAgain = true;
      } else {
        _load(refreshInputs: false);
      }
    });
  }

  Future<void> _load({bool refreshInputs = true}) async {
    if (_refreshing) {
      _refreshAgain = true;
      return;
    }
    _refreshing = true;
    if (refreshInputs && mounted) setState(() => _loading = true);
    try {
      final data = await _repository.getSummary();
      if (!mounted) return;
      setState(() {
        _summary = data;
        if (refreshInputs) {
          _dailyController.text = _format(data['daily_target_percent'] ?? 0);
          _weeklyController.text = _format(data['weekly_target_percent'] ?? 0);
          _monthlyController.text = _format(data['monthly_target_percent'] ?? 0);
        }
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      _message('دریافت اطلاعات تارگت‌ها ناموفق بود: $error', true);
    } finally {
      _refreshing = false;
      if (_refreshAgain && mounted) {
        _refreshAgain = false;
        _refreshTimer?.cancel();
        _refreshTimer = Timer(const Duration(milliseconds: 250),
            () => _load(refreshInputs: false));
      }
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final daily = _parse(_dailyController.text);
    final weekly = _parse(_weeklyController.text);
    final monthly = _parse(_monthlyController.text);
    if (daily == null || weekly == null || monthly == null ||
        daily < 0 || weekly < 0 || monthly < 0) {
      _message('درصد هر سه تارگت باید عدد معتبر و غیرمنفی باشد.', true);
      return;
    }
    setState(() => _saving = true);
    try {
      await _repository.saveTargets(
        dailyPercent: daily, weeklyPercent: weekly, monthlyPercent: monthly,
      );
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

  Widget _performance(String title, String pnlKey, String realizedKey,
      String floatingKey, String amountKey, String progressKey) {
    final pnl = _summary[pnlKey] ?? 0;
    final realized = _summary[realizedKey] ?? 0;
    final floating = _summary[floatingKey] ?? 0;
    final amount = _summary[amountKey] ?? 0;
    final progress = _summary[progressKey] ?? 0;
    final color = pnl > 0 ? Colors.green : (pnl < 0 ? Colors.red : null);
    return Card(child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        _valueRow('سود و زیان تحقق‌یافته', _money(realized), null),
        _valueRow('سود و زیان شناور', _money(floating), null),
        _valueRow('مجموع سود/زیان محاسبه‌شده', _money(pnl), color),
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
      AppNumericText(value, textDirection: TextDirection.ltr,
        style: TextStyle(fontWeight: FontWeight.w600, color: color)),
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
        Text(
          'درصد هر تارگت نسبت به سرمایه اولیه محاسبه می‌شود. سود تحقق‌یافته معاملات بسته و سود/زیان شناور معاملات باز در عملکرد لحاظ می‌شود.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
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
        _performance('امروز', 'today_pnl', 'today_realized_pnl', 'today_floating_pnl', 'daily_target_amount', 'daily_progress'),
        _performance('این هفته', 'week_pnl', 'week_realized_pnl', 'week_floating_pnl', 'weekly_target_amount', 'weekly_progress'),
        _performance('این ماه', 'month_pnl', 'month_realized_pnl', 'month_floating_pnl', 'monthly_target_amount', 'monthly_progress'),
        if ((_summary['missing_price_count'] ?? 0) > 0)
          const Card(child: ListTile(
            leading: Icon(Icons.warning_amber_outlined),
            title: Text('بخشی از سود/زیان شناور محاسبه نشده است'),
            subtitle: Text('به دلیل در دسترس نبودن قیمت زنده بعضی نمادهای معاملات باز، میزان تحقق تارگت ممکن است ناقص باشد.'),
          )),
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text(
            'برای محاسبه دوره‌ای، معامله بسته‌شده بر اساس زمان خروج و معامله باز بر اساس زمان ورود در بازه قرار می‌گیرد.',
            style: TextStyle(fontSize: 12),
          ),
        ),
      ]),
    ),
  );
}
