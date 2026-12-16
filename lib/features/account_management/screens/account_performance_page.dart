import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/market_data/market_data_service.dart';
import '../../../core/number_formatting/number_format_settings.dart';
import '../../../core/typography/app_numeric_text.dart';
import '../repositories/account_repository.dart';
import '../repositories/capital_management_repository.dart';
import '../repositories/profit_targets_repository.dart';
import 'profit_loss_page.dart';

/// A single page containing the complete account-capital and profit-target
/// workflows. The existing repositories remain the source of truth.
class AccountPerformancePage extends StatefulWidget {
  const AccountPerformancePage({super.key});

  @override
  State<AccountPerformancePage> createState() => _AccountPerformancePageState();
}

class _AccountPerformancePageState extends State<AccountPerformancePage> {
  final _accounts = AccountRepository();
  final _capitalKey = GlobalKey<_CapitalPerformanceSectionState>();
  final _targetsKey = GlobalKey<_ProfitTargetsSectionState>();
  final _profitLossKey = GlobalKey<ProfitLossReportSectionState>();
  Map<String, double> _settings = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadAccountSettings();
  }

  Future<void> _loadAccountSettings() async {
    try {
      final values = await _accounts.getAccountSummary();
      if (!mounted) return;
      setState(() {
        _settings = values;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      _message('بارگذاری اطلاعات حساب ناموفق بود: $error', true);
    }
  }

  void _message(String value, [bool error = false]) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(value),
      backgroundColor: error ? Colors.red : null,
    ));
  }

  Future<void> _editAccountSettings() async {
    Map<String, double> targets;
    try {
      targets = await ProfitTargetsRepository().getSummary();
    } catch (error) {
      _message('بارگذاری مقادیر تارگت‌ها ناموفق بود: $error', true);
      return;
    }

    final initialController = TextEditingController(
      text: (_settings['initial_balance'] ?? 0).toString(),
    );
    final dailyController = TextEditingController(
      text: (targets['daily_target_percent'] ?? 0).toString(),
    );
    final weeklyController = TextEditingController(
      text: (targets['weekly_target_percent'] ?? 0).toString(),
    );
    final monthlyController = TextEditingController(
      text: (targets['monthly_target_percent'] ?? 0).toString(),
    );

    double? parse(String value) {
      final result = double.tryParse(value.trim().replaceAll(',', '.'));
      return result != null && result.isFinite && result >= 0 ? result : null;
    }

    final values = await showDialog<Map<String, double>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تنظیم سرمایه و تارگت‌های سود'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: initialController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                  labelText: 'سرمایه اولیه حساب (دلار)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: dailyController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                  labelText: 'تارگت سود روزانه',
                  suffixText: '%',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: weeklyController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                  labelText: 'تارگت سود هفتگی',
                  suffixText: '%',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: monthlyController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                  labelText: 'تارگت سود ماهانه',
                  suffixText: '%',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () {
              final initial = parse(initialController.text);
              final daily = parse(dailyController.text);
              final weekly = parse(weeklyController.text);
              final monthly = parse(monthlyController.text);
              if (initial == null ||
                  daily == null ||
                  weekly == null ||
                  monthly == null) {
                ScaffoldMessenger.of(dialogContext).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'همه مقادیر باید عدد معتبر و غیرمنفی باشند.',
                    ),
                  ),
                );
                return;
              }
              Navigator.pop(dialogContext, {
                'initial_balance': initial,
                'daily_target_percent': daily,
                'weekly_target_percent': weekly,
                'monthly_target_percent': monthly,
              });
            },
            child: const Text('ذخیره'),
          ),
        ],
      ),
    );

    initialController.dispose();
    dailyController.dispose();
    weeklyController.dispose();
    monthlyController.dispose();

    if (values == null) return;
    try {
      await _accounts.saveAccountSettings(
        initialBalance: values['initial_balance']!,
        dailyTargetAmount: _settings['daily_target_amount'] ?? 0,
        weeklyTargetAmount: _settings['weekly_target_amount'] ?? 0,
        monthlyTargetAmount: _settings['monthly_target_amount'] ?? 0,
      );
      await ProfitTargetsRepository().saveTargets(
        dailyPercent: values['daily_target_percent']!,
        weeklyPercent: values['weekly_target_percent']!,
        monthlyPercent: values['monthly_target_percent']!,
      );
      await _refreshAll();
      _message('سرمایه اولیه و تارگت‌ها با موفقیت ذخیره شدند.');
    } catch (error) {
      _message('ذخیره تنظیمات ناموفق بود: $error', true);
    }
  }

  Future<void> _refreshAll() async {
    await _loadAccountSettings();
    await _capitalKey.currentState?.reload();
    await _targetsKey.currentState?.reload();
    await _profitLossKey.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('عملکرد حساب'),
          actions: [
            IconButton(
              tooltip: 'به‌روزرسانی',
              onPressed: _refreshAll,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _refreshAll,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  children: [
                    Card(
                      child: ListTile(
                        leading: const CircleAvatar(
                          child: Icon(Icons.tune_rounded),
                        ),
                        title: const Text(
                          'تنظیم سرمایه و تارگت‌های سود',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          'سرمایه اولیه: ${NumberFormatSettings.instance.formatDollar(_settings['initial_balance'] ?? 0)}  •  برای ویرایش مقادیر انتخاب کنید',
                        ),
                        trailing: const Icon(Icons.edit_outlined),
                        onTap: _editAccountSettings,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'مدیریت سرمایه',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    _CapitalPerformanceSection(key: _capitalKey),
                    const SizedBox(height: 24),
                    Text(
                      'مدیریت تارگت‌های سود',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    _ProfitTargetsSection(key: _targetsKey),
                    const SizedBox(height: 24),
                    Text(
                      'گزارش سود و زیان',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    ProfitLossReportSection(key: _profitLossKey),
                  ],
                ),
              ),
      );
}

class _CapitalPerformanceSection extends StatefulWidget {
  const _CapitalPerformanceSection({super.key});

  @override
  State<_CapitalPerformanceSection> createState() =>
      _CapitalPerformanceSectionState();
}

class _CapitalPerformanceSectionState
    extends State<_CapitalPerformanceSection> {
  final _repository = CapitalManagementRepository();
  Map<String, Object?> _summary = {};
  bool _loading = true;
  bool _refreshing = false;
  bool _refreshAgain = false;
  String? _error;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    MarketDataService.instance.addListener(_onMarketDataChanged);
    reload();
  }

  @override
  void dispose() {
    MarketDataService.instance.removeListener(_onMarketDataChanged);
    _refreshTimer?.cancel();
    super.dispose();
  }

  void _onMarketDataChanged() {
    _refreshTimer?.cancel();
    _refreshTimer = Timer(const Duration(milliseconds: 700), () {
      if (_refreshing) {
        _refreshAgain = true;
      } else {
        reload(showLoading: false);
      }
    });
  }

  Future<void> reload({bool showLoading = true}) async {
    if (_refreshing) {
      _refreshAgain = true;
      return;
    }
    _refreshing = true;
    if (showLoading && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final result = await _repository.getCapitalSummary();
      if (!mounted) return;
      setState(() {
        _summary = result;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    } finally {
      _refreshing = false;
      if (_refreshAgain && mounted) {
        _refreshAgain = false;
        _refreshTimer?.cancel();
        _refreshTimer = Timer(
          const Duration(milliseconds: 250),
          () => reload(showLoading: false),
        );
      }
    }
  }

  double _value(String key) => (_summary[key] as num?)?.toDouble() ?? 0;
  String _money(double value) =>
      NumberFormatSettings.instance.formatDollar(value);
  bool get _hasOpenTrades =>
      ((_summary['open_trade_count'] as num?)?.toInt() ?? 0) > 0;
  bool get _pricesComplete => _summary['price_fresh'] == true;

  Color _pnlColor(double value) => value > 0
      ? Colors.green
      : value < 0
          ? Colors.red
          : Theme.of(context).colorScheme.onSurface;

  Widget _metric(
    String label,
    double value, {
    bool pnl = false,
    bool emphasis = false,
    bool unavailable = false,
  }) =>
      Card(
        child: ListTile(
          title: Text(label),
          trailing: AppNumericText(
            unavailable ? '—' : _money(value),
            textDirection: TextDirection.ltr,
            style: TextStyle(
              fontWeight: emphasis ? FontWeight.bold : FontWeight.w600,
              color: pnl ? _pnlColor(value) : null,
            ),
          ),
        ),
      );

  List<String> _symbols(String key) =>
      (_summary[key] as List?)?.map((value) => value.toString()).toList() ??
      const [];

  Widget _priceStatus() {
    final openCount = (_summary['open_trade_count'] as num?)?.toInt() ?? 0;
    final missing = _symbols('missing_symbols');
    final stale = _symbols('stale_symbols');
    final String message;
    if (openCount == 0) {
      message = 'معامله بازی وجود ندارد.';
    } else if (_pricesComplete) {
      message =
          'قیمت تمام نمادهای معاملات باز دریافت شده و سرمایه فعلی شامل سود/زیان شناور است.';
    } else {
      message =
          'محاسبه سرمایه فعلی ناقص است؛ تا دریافت قیمت معتبر تمام نمادها، مقدار نهایی نمایش داده نمی‌شود.';
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'وضعیت قیمت‌های بازار',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(message),
            if (missing.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('نمادهای فاقد قیمت: ${missing.join(', ')}'),
            ],
            if (stale.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('قیمت‌های قدیمی‌تر از دو دقیقه: ${stale.join(', ')}'),
            ],
            if (!_pricesComplete && _hasOpenTrades) ...[
              const SizedBox(height: 8),
              Text(
                'سود/زیان محاسبه‌شده برای نمادهای دارای قیمت: ${_money(_value('partial_floating_pnl'))}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
            if (_summary['price_error'] != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  _summary['price_error'].toString(),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return Column(
      children: [
        if (_error != null)
          ListTile(
            leading: const Icon(Icons.error_outline, color: Colors.red),
            title: const Text('خطا در دریافت اطلاعات'),
            subtitle: Text(_error!),
          ),
        _metric(
          'سود و زیان تحقق‌یافته',
          _value('realized_pnl'),
          pnl: true,
        ),
        _metric(
          'سود و زیان شناور معاملات باز',
          _value('floating_pnl'),
          pnl: true,
          unavailable: _hasOpenTrades && !_pricesComplete,
        ),
        _metric(
          'سرمایه فعلی',
          _value('current_capital'),
          emphasis: true,
          unavailable: _hasOpenTrades && !_pricesComplete,
        ),
        const SizedBox(height: 8),
        _priceStatus(),
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            'معاملات باز: ${_summary['open_trade_count'] ?? 0}  •  معاملات بسته: ${_summary['closed_trade_count'] ?? 0}  •  دارای قیمت: ${_summary['priced_open_trade_count'] ?? 0}',
          ),
        ),
      ],
    );
  }
}

class _ProfitTargetsSection extends StatefulWidget {
  const _ProfitTargetsSection({super.key});

  @override
  State<_ProfitTargetsSection> createState() =>
      _ProfitTargetsSectionState();
}

class _ProfitTargetsSectionState extends State<_ProfitTargetsSection> {
  final _repository = ProfitTargetsRepository();
  Map<String, double> _summary = {};
  bool _loading = true;
  bool _refreshing = false;
  bool _refreshAgain = false;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    MarketDataService.instance.addListener(_onMarketDataChanged);
    reload();
  }

  @override
  void dispose() {
    MarketDataService.instance.removeListener(_onMarketDataChanged);
    _refreshTimer?.cancel();
    super.dispose();
  }

  void _onMarketDataChanged() {
    _refreshTimer?.cancel();
    _refreshTimer = Timer(const Duration(milliseconds: 700), () {
      if (_refreshing) {
        _refreshAgain = true;
      } else {
        reload(refreshInputs: false);
      }
    });
  }

  Future<void> reload({bool refreshInputs = true}) async {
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
        _refreshTimer = Timer(
          const Duration(milliseconds: 250),
          () => reload(refreshInputs: false),
        );
      }
    }
  }

  String _format(double value) =>
      NumberFormatSettings.instance.formatNumber(value);
  String _money(double value) =>
      NumberFormatSettings.instance.formatDollar(value);

  void _message(String value, [bool error = false]) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(value),
        backgroundColor: error ? Colors.red : null,
      ));
  }

  Widget _performance(
    String title,
    String pnlKey,
    String realizedKey,
    String floatingKey,
    String amountKey,
    String progressKey,
  ) {
    final pnl = _summary[pnlKey] ?? 0;
    final realized = _summary[realizedKey] ?? 0;
    final floating = _summary[floatingKey] ?? 0;
    final amount = _summary[amountKey] ?? 0;
    final progress = _summary[progressKey] ?? 0;
    final color = pnl > 0 ? Colors.green : (pnl < 0 ? Colors.red : null);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            _valueRow('سود و زیان تحقق‌یافته', _money(realized), null),
            _valueRow('سود و زیان شناور', _money(floating), null),
            _valueRow('مجموع سود/زیان محاسبه‌شده', _money(pnl), color),
            _valueRow('مبلغ تارگت', _money(amount), null),
            _valueRow(
              'میزان تحقق',
              '${_format(progress)}%',
              progress >= 100 ? Colors.green : null,
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: (progress / 100).clamp(0.0, 1.0).toDouble(),
              minHeight: 9,
            ),
            if (amount <= 0)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'برای نمایش درصد تحقق، سرمایه اولیه و درصد تارگت را تنظیم کنید.',
                  style: TextStyle(fontSize: 12),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _valueRow(String label, String value, Color? color) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(child: Text(label)),
            AppNumericText(
              value,
              textDirection: TextDirection.ltr,
              style: TextStyle(fontWeight: FontWeight.w600, color: color),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'درصد هر تارگت نسبت به سرمایه اولیه محاسبه می‌شود. سود تحقق‌یافته معاملات بسته و سود/زیان شناور معاملات باز در عملکرد لحاظ می‌شود.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 24),
        Text(
          'عملکرد تارگت‌ها',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        _performance(
          'امروز',
          'today_pnl',
          'today_realized_pnl',
          'today_floating_pnl',
          'daily_target_amount',
          'daily_progress',
        ),
        _performance(
          'این هفته',
          'week_pnl',
          'week_realized_pnl',
          'week_floating_pnl',
          'weekly_target_amount',
          'weekly_progress',
        ),
        _performance(
          'این ماه',
          'month_pnl',
          'month_realized_pnl',
          'month_floating_pnl',
          'monthly_target_amount',
          'monthly_progress',
        ),
        if ((_summary['missing_price_count'] ?? 0) > 0)
          const Card(
            child: ListTile(
              leading: Icon(Icons.warning_amber_outlined),
              title: Text('بخشی از سود/زیان شناور محاسبه نشده است'),
              subtitle: Text(
                'به دلیل در دسترس نبودن قیمت زنده بعضی نمادهای معاملات باز، میزان تحقق تارگت ممکن است ناقص باشد.',
              ),
            ),
          ),
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text(
            'برای محاسبه دوره‌ای، معامله بسته‌شده بر اساس زمان خروج و معامله باز بر اساس زمان ورود در بازه قرار می‌گیرد.',
            style: TextStyle(fontSize: 12),
          ),
        ),
      ],
    );
  }
}
