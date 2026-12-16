import 'dart:async';

import 'package:flutter/material.dart';
import 'package:portfo_azar/modular_library/shared/market_data/market_data_service.dart';
import 'package:portfo_azar/modular_library/shared/number_formatting/number_format_settings.dart';
import 'package:portfo_azar/modular_library/shared/typography/app_numeric_text.dart';
import 'package:portfo_azar/modular_library/modules/capital/repositories/capital_management_repository.dart';

class CapitalManagementPage extends StatefulWidget {
  const CapitalManagementPage({super.key});

  @override
  State<CapitalManagementPage> createState() => _CapitalManagementPageState();
}

class _CapitalManagementPageState extends State<CapitalManagementPage> {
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
        _refreshTimer = Timer(const Duration(milliseconds: 250),
            () => _load(showLoading: false));
      }
    }
  }

  double _value(String key) =>
      (_summary[key] as num?)?.toDouble() ?? 0;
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
    String message;
    if (openCount == 0) {
      message = 'معامله بازی وجود ندارد.';
    } else if (_pricesComplete) {
      message = 'قیمت تمام نمادهای معاملات باز دریافت شده و سرمایه فعلی شامل سود/زیان شناور است.';
    } else {
      message = 'محاسبه سرمایه فعلی ناقص است؛ تا دریافت قیمت معتبر تمام نمادها، مقدار نهایی نمایش داده نمی‌شود.';
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('وضعیت قیمت‌های بازار',
                style: Theme.of(context).textTheme.titleMedium),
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
                child: Text(_summary['price_error'].toString(),
                    style: const TextStyle(fontSize: 12)),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('مدیریت سرمایه'),
          actions: [
            IconButton(
              onPressed: _load,
              icon: const Icon(Icons.refresh),
              tooltip: 'به‌روزرسانی',
            ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (_error != null)
                      ListTile(
                        leading: const Icon(Icons.error_outline,
                            color: Colors.red),
                        title: const Text('خطا در دریافت اطلاعات'),
                        subtitle: Text(_error!),
                      ),
                    _metric('سرمایه اولیه', _value('initial_capital')),
                    _metric('سود و زیان تحقق‌یافته', _value('realized_pnl'),
                        pnl: true),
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
                    Text(
                      'معاملات باز: ${_summary['open_trade_count'] ?? 0}  •  معاملات بسته: ${_summary['closed_trade_count'] ?? 0}  •  دارای قیمت: ${_summary['priced_open_trade_count'] ?? 0}',
                    ),
                  ],
                ),
              ),
      );
}
