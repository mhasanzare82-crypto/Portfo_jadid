import 'dart:async';

import 'package:flutter/material.dart';
import 'package:portfo_azar/modular_library/shared/market_data/market_data_service.dart';
import 'package:portfo_azar/modular_library/shared/number_formatting/number_format_settings.dart';
import 'package:portfo_azar/modular_library/shared/typography/app_numeric_text.dart';
import 'package:portfo_azar/modular_library/modules/profit_loss/repositories/profit_loss_repository.dart';

class ProfitLossPage extends StatefulWidget {
  const ProfitLossPage({super.key});

  @override
  State<ProfitLossPage> createState() => _ProfitLossPageState();
}

class _ProfitLossPageState extends State<ProfitLossPage> {
  final _repository = ProfitLossRepository();
  Map<String, Object?> _summary = {};
  bool _loading = true;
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
    super.dispose();
  }

  void _onMarketDataChanged() {
    _refreshTimer?.cancel();
    _refreshTimer = Timer(const Duration(milliseconds: 700), () {
      if (_refreshing) {
        _refreshAgain = true;
      } else {
        _load(showLoading: false);
      }
    });
  }

  Future<void> _load({bool showLoading = true}) async {
    if (_refreshing) {
      _refreshAgain = true;
      return;
    }
    _refreshing = true;
    if (showLoading && mounted) setState(() => _loading = true);
    try {
      final summary = await _repository.getProfitLossSummary();
      if (!mounted) return;
      setState(() {
        _summary = summary;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('خطا در دریافت سود و زیان: $error')),
      );
    } finally {
      _refreshing = false;
      if (_refreshAgain && mounted) {
        _refreshAgain = false;
        _refreshTimer?.cancel();
        _refreshTimer = Timer(const Duration(milliseconds: 250),
            () => _load(showLoading: false));
      }
    }
  }

  double _value(String key) => (_summary[key] as num?)?.toDouble() ?? 0;
  String _money(String key) =>
      NumberFormatSettings.instance.formatDollar(_value(key));

  Widget _period(String title, String prefix) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              ListTile(
                dense: true,
                title: const Text('سود و زیان تحقق‌یافته'),
                trailing: AppNumericText(_money('${prefix}_realized_net')),
              ),
              ListTile(
                dense: true,
                title: const Text('سود و زیان شناور معاملات باز'),
                trailing: AppNumericText(_money('${prefix}_floating_net')),
              ),
              const Divider(),
              ListTile(
                dense: true,
                title: const Text('مجموع سود'),
                trailing: AppNumericText(_money('${prefix}_profit')),
              ),
              ListTile(
                dense: true,
                title: const Text('مجموع ضرر'),
                trailing: AppNumericText(_money('${prefix}_loss')),
              ),
              ListTile(
                dense: true,
                title: const Text('سود / زیان خالص'),
                trailing: AppNumericText(
                  _money('${prefix}_net'),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
      );

  List<String> get _missingSymbols =>
      (_summary['missing_symbols'] as List?)
          ?.map((value) => value.toString())
          .toList() ?? const [];

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('مدیریت سود و زیان'),
          actions: [
            IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _period('عملکرد امروز', 'today'),
                    _period('عملکرد هفته جاری', 'week'),
                    _period('عملکرد ماه جاری', 'month'),
                    _period('عملکرد کل حساب', 'total'),
                    Card(
                      child: Column(
                        children: [
                          ListTile(
                            title: const Text('تعداد معاملات بسته‌شده'),
                            trailing: AppNumericText(_value('closed_trade_count').toStringAsFixed(0)),
                          ),
                          ListTile(
                            title: const Text('تعداد معاملات باز'),
                            trailing: AppNumericText(_value('open_trade_count').toStringAsFixed(0)),
                          ),
                          ListTile(
                            title: const Text('معاملات باز دارای قیمت زنده'),
                            trailing: AppNumericText('${_value('priced_open_trade_count').toStringAsFixed(0)} از ${_value('open_trade_count').toStringAsFixed(0)}'),
                          ),
                        ],
                      ),
                    ),
                    if (_missingSymbols.isNotEmpty)
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.warning_amber_outlined),
                          title: const Text('محاسبه شناور ناقص است'),
                          subtitle: Text('قیمت این نمادها موجود نیست: ${_missingSymbols.join(', ')}'),
                        ),
                      ),
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text(
                        'سود معاملات بسته بر اساس زمان خروج و سود/زیان شناور معاملات باز بر اساس زمان ورود همان معامله در بازه‌های زمانی منظور می‌شود.',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
      );
}
