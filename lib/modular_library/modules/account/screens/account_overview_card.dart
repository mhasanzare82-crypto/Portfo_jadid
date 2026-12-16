import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';

import 'package:portfo_azar/modular_library/shared/market_data/market_data_service.dart';
import 'package:portfo_azar/modular_library/shared/number_formatting/number_format_settings.dart';
import 'package:portfo_azar/modular_library/shared/typography/app_numeric_text.dart';
import 'package:portfo_azar/modular_library/shared/database/app_database.dart';
import '../../market/models/market_quote.dart';
import '../../market/services/market_data_gateway.dart';
import 'package:portfo_azar/modular_library/modules/capital/repositories/capital_management_repository.dart';

/// Live account snapshot and a selectable live market ticker shared by dashboards.
class AccountOverviewCard extends StatefulWidget {
  const AccountOverviewCard({super.key});

  @override
  State<AccountOverviewCard> createState() => _AccountOverviewCardState();
}

class _AccountOverviewCardState extends State<AccountOverviewCard> {
  static const _selectedSymbolSetting = 'dashboard_price_symbol';

  final _repository = CapitalManagementRepository();
  final _gateway = MarketDataGateway.instance;
  final _symbolSearch = TextEditingController();

  Map<String, Object?> _summary = {};
  bool _loading = true;
  String? _error;
  bool _refreshing = false;
  bool _refreshAgain = false;
  bool _marketReady = false;
  String _selectedSymbol = 'BTCUSDT';
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    MarketDataService.instance.addListener(_onMarketDataChanged);
    _gateway.addListener(_onGatewayChanged);
    _load();
    _initializeMarketTicker();
  }

  @override
  void dispose() {
    MarketDataService.instance.removeListener(_onMarketDataChanged);
    _gateway.removeListener(_onGatewayChanged);
    _refreshTimer?.cancel();
    _symbolSearch.dispose();
    super.dispose();
  }

  Future<void> _initializeMarketTicker() async {
    try {
      final db = await AppDatabase.instance.database;
      final rows = await db.query(
        'app_settings',
        columns: ['setting_value'],
        where: 'setting_key = ?',
        whereArgs: const [_selectedSymbolSetting],
        limit: 1,
      );
      final saved = rows.isEmpty
          ? null
          : rows.first['setting_value']?.toString().trim().toUpperCase();
      if (saved != null && saved.isNotEmpty && mounted) {
        setState(() => _selectedSymbol = saved);
      }
      await _gateway.initialize(startPolling: true);
    } catch (_) {
      // The account overview remains usable even if market initialization fails.
    } finally {
      if (mounted) setState(() => _marketReady = true);
    }
  }

  void _onGatewayChanged() {
    if (mounted) setState(() {});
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
        _refreshTimer = Timer(
          const Duration(milliseconds: 250),
          () => _load(showLoading: false),
        );
      }
    }
  }

  double _value(String key) =>
      (_summary[key] as num?)?.toDouble() ?? 0;

  String _money(double value) =>
      '${NumberFormatSettings.instance.formatNumber(value, decimals: 2)} \$';

  bool get _pricesComplete => _summary['price_fresh'] == true;

  int get _openCount =>
      (_summary['open_trade_count'] as num?)?.toInt() ?? 0;
  int get _closedCount =>
      (_summary['closed_trade_count'] as num?)?.toInt() ?? 0;

  MarketQuote? get _selectedQuote {
    final normalized = _selectedSymbol.trim().toUpperCase().replaceAll('/', '').replaceAll('-', '');
    final matches = _gateway.allQuotes.where((quote) =>
        quote.symbol.toUpperCase().replaceAll('/', '').replaceAll('-', '') == normalized &&
        quote.price > 0 && quote.price.isFinite).toList();
    if (matches.isEmpty) return null;
    matches.sort((a, b) {
      if (MarketDataService.instance.isLive && a.providerId == 'lbank' && b.providerId != 'lbank') return -1;
      if (MarketDataService.instance.isLive && b.providerId == 'lbank' && a.providerId != 'lbank') return 1;
      return b.receivedAt.compareTo(a.receivedAt);
    });
    return matches.first;
  }

  List<MarketQuote> get _availableSymbols {
    final bySymbol = <String, MarketQuote>{};
    for (final quote in _gateway.allQuotes) {
      if (quote.price <= 0 || !quote.price.isFinite) continue;
      final old = bySymbol[quote.symbol];
      if (old == null ||
          (MarketDataService.instance.isLive && quote.providerId == 'lbank' && old.providerId != 'lbank') ||
          (!(MarketDataService.instance.isLive && old.providerId == 'lbank') && quote.receivedAt.isAfter(old.receivedAt))) {
        bySymbol[quote.symbol] = quote;
      }
    }
    final result = bySymbol.values.toList()
      ..sort((a, b) => a.symbol.compareTo(b.symbol));
    return result;
  }

  String _tickerPrice(MarketQuote quote) {
    final decimals = quote.price >= 1000 ? 2 : quote.price >= 1 ? 4 : quote.price >= 0.01 ? 6 : 8;
    return NumberFormatSettings.instance.formatNumber(quote.price, decimals: decimals);
  }

  Future<void> _selectSymbol(String symbol) async {
    final normalized = symbol.trim().toUpperCase();
    if (normalized.isEmpty) return;
    setState(() => _selectedSymbol = normalized);
    try {
      final db = await AppDatabase.instance.database;
      await db.insert(
        'app_settings',
        {'setting_key': _selectedSymbolSetting, 'setting_value': normalized},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (_) {
      // Keep the in-memory selection if local preference persistence fails.
    }
  }

  Future<void> _openSymbolPicker() async {
    _symbolSearch.clear();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final query = _symbolSearch.text.trim().toUpperCase();
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                16, 8, 16, MediaQuery.of(context).viewInsets.bottom + 16,
              ),
              child: SizedBox(
                height: MediaQuery.of(context).size.height * 0.72,
                child: Column(
                  children: [
                    const Text(
                      'انتخاب نماد قیمت لحظه‌ای',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _symbolSearch,
                      autofocus: true,
                      onChanged: (_) => setSheetState(() {}),
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: 'جست‌وجوی نماد؛ مانند BTCUSDT',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    AnimatedBuilder(
                      animation: _gateway,
                      builder: (context, _) {
                        final symbols = _availableSymbols.where((quote) =>
                            quote.symbol.contains(query) ||
                            quote.baseAsset.contains(query) ||
                            quote.quoteAsset.contains(query)).take(250).toList();
                        return Expanded(
                          child: symbols.isEmpty
                              ? Center(
                                  child: Text(_gateway.isRefreshing || !_marketReady
                                      ? 'در حال دریافت فهرست نمادها...'
                                      : 'نمادی با این عبارت در قیمت‌های دریافتی پیدا نشد.'),
                                )
                              : ListView.separated(
                                  itemCount: symbols.length,
                                  separatorBuilder: (_, __) => const Divider(height: 1),
                                  itemBuilder: (context, index) {
                                    final quote = symbols[index];
                                    return ListTile(
                                      dense: true,
                                      title: Text(quote.symbol),
                                      subtitle: Text(quote.providerName),
                                      trailing: Text(_tickerPrice(quote)),
                                      onTap: () {
                                        Navigator.pop(sheetContext);
                                        _selectSymbol(quote.symbol);
                                      },
                                    );
                                  },
                                ),
                        );
                      },
                    ),
                    AnimatedBuilder(
                      animation: _gateway,
                      builder: (context, _) => _gateway.isRefreshing
                          ? const LinearProgressIndicator()
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _liveTicker() {
    final quote = _selectedQuote;
    return Semantics(
      button: true,
      label: 'انتخاب نماد قیمت لحظه‌ای، $_selectedSymbol',
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: _openSymbolPicker,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 112, maxWidth: 160),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.expand_more, size: 14, color: Colors.green),
                    Flexible(
                      child: Text(
                        _selectedSymbol,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.green,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    quote == null ? '—' : _tickerPrice(quote),
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [],
                        ),
                  ),
                ),
                if (quote != null)
                  Text(
                    quote.providerName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 9,
                        ),
                  )
                else
                  Text(
                    _marketReady ? 'قیمت در دسترس نیست' : 'در حال اتصال',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(fontSize: 9),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _metric(String label, String value, {Color? color}) => Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 5),
              AppNumericText(
                value,
                textDirection: value.endsWith(' \$') ? TextDirection.ltr : null,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      );

  Color _pnlColor(double value) => value > 0
      ? Colors.green
      : value < 0
          ? Colors.red
          : Theme.of(context).colorScheme.onSurface;

  @override
  Widget build(BuildContext context) {
    final initial = _value('initial_capital');
    final realized = _value('realized_pnl');
    final floatingAvailable = _pricesComplete || _openCount == 0;
    final floating = _value('floating_pnl');
    final current = _value('current_capital');

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      const Icon(Icons.account_balance_outlined),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'نمای کلی حساب',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
                _liveTicker(),
                IconButton(
                  tooltip: 'به‌روزرسانی نمای کلی',
                  visualDensity: VisualDensity.compact,
                  onPressed: _loading ? null : () => _load(),
                  icon: const Icon(Icons.refresh, size: 20),
                ),
              ],
            ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    'خطا در دریافت نمای کلی: $_error',
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _metric('سرمایه اولیه', _money(initial)),
                  _metric(
                    'سرمایه فعلی',
                    floatingAvailable ? _money(current) : '—',
                  ),
                ],
              ),
              const Divider(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _metric(
                    'سود و زیان تحقق‌یافته',
                    _money(realized),
                    color: _pnlColor(realized),
                  ),
                  _metric(
                    'سود و زیان شناور',
                    floatingAvailable ? _money(floating) : '—',
                    color: floatingAvailable ? _pnlColor(floating) : null,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'معاملات باز: $_openCount',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      'معاملات بسته: $_closedCount',
                      textAlign: TextAlign.end,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
              if (!floatingAvailable)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'برای نمایش سرمایه فعلی و سود/زیان شناور، قیمت معتبر تمام معاملات باز لازم است. '
                    'قیمت دریافت‌شده: ${_summary['priced_open_trade_count'] ?? 0} از $_openCount',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.error,
                        ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
