import 'dart:async';

import 'package:flutter/material.dart';

import '../../../features/market/models/market_quote.dart';
import '../../../features/market/providers/market_provider_adapters.dart';
import '../../../features/market/services/market_data_gateway.dart';
import '../models/market_candle.dart';
import '../services/market_candle_service.dart';

class LatestCandlesPage extends StatefulWidget {
  const LatestCandlesPage({super.key});

  @override
  State<LatestCandlesPage> createState() => _LatestCandlesPageState();
}

class _LatestCandlesPageState extends State<LatestCandlesPage> {
  static const _exchangeNames = <String, String>{
    'binance': 'Binance',
    'bybit': 'Bybit',
    'okx': 'OKX',
    'lbank': 'LBank',
    'kraken': 'Kraken',
    'coinbase': 'Coinbase',
  };
  static const _timeframes = <String, String>{
    '1 دقیقه': '1m',
    '5 دقیقه': '5m',
    '15 دقیقه': '15m',
    '30 دقیقه': '30m',
    '1 ساعت': '1h',
    '2 ساعت': '2h',
    '4 ساعت': '4h',
    '1 روز': '1d',
    '1 هفته': '1w',
    '1 ماه': '1M',
  };
  static const _defaultTimeframes = <String>{'15m', '1h', '4h'};
  static const _sourceTimeframes = <String, Set<String>>{
    'binance': {'1m','5m','15m','30m','1h','2h','4h','1d','1w','1M'},
    'bybit': {'1m','5m','15m','30m','1h','2h','4h','1d','1w','1M'},
    'okx': {'1m','5m','15m','30m','1h','2h','4h','1d','1w','1M'},
    'lbank': {'1m','5m','15m','30m','1h','4h','1d','1w','1M'},
    'kraken': {'1m','5m','15m','30m','1h','4h','1d','1w'},
    'coinbase': {'1m','5m','15m','1h','1d'},
  };
  static const _futureOnly = <String>{'binance', 'bybit', 'okx', 'lbank'};

  final _gateway = MarketDataGateway.instance;
  final _candleService = MarketCandleService();
  final _searchController = TextEditingController();
  Timer? _refreshTimer;
  List<MarketProviderAdapter> _sources = [];
  String? _sourceId;
  String _marketType = 'spot';
  MarketQuote? _selectedQuote;
  Set<String> _selectedTimeframes = Set<String>.from(_defaultTimeframes);
  Map<String, _CandleState> _candleStates = {};
  bool _initializing = true;
  bool _loadingSymbols = false;
  int _requestToken = 0;
  DateTime? _lastUpdated;
  String? _sourceError;

  @override
  void initState() {
    super.initState();
    _initialize();
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 20),
      (_) => _loadLatestCandles(silent: true),
    );
  }

  Future<void> _initialize() async {
    try {
      await _gateway.initialize(startPolling: false);
      final sources = _gateway.providers
          .where((provider) => _exchangeNames.containsKey(provider.id))
          .where((provider) => _gateway.isEnabled(provider.id))
          .toList()
        ..sort((a, b) =>
            _exchangeNames.keys.toList().indexOf(a.id).compareTo(
              _exchangeNames.keys.toList().indexOf(b.id),
            ));
      if (!mounted) return;
      setState(() {
        _sources = sources;
        _sourceId = sources.isEmpty ? null : sources.first.id;
        _selectedTimeframes = _defaultTimeframes.intersection(
          _sourceTimeframes[_sourceId] ?? const <String>{},
        );
        if (_selectedTimeframes.isEmpty && _sourceId != null) {
          _selectedTimeframes = {_sourceTimeframes[_sourceId]!.first};
        }
        _initializing = false;
      });
      if (_sourceId != null) {
        await _loadSymbols();
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _initializing = false;
        _sourceError = error.toString();
      });
    }
  }

  String get _exchange => _exchangeNames[_sourceId] ?? '';
  bool get _supportsFutures => _futureOnly.contains(_sourceId);
  Set<String> get _supportedTimeframes =>
      _sourceTimeframes[_sourceId] ?? const <String>{};

  String _quoteMarketType(MarketQuote quote) {
    if (quote.providerId == 'lbank') return 'futures';
    final rawType = quote.raw['marketType']?.toString().toLowerCase();
    if (rawType == 'futures' || rawType == 'linear' || rawType == 'swap') {
      return 'futures';
    }
    return 'spot';
  }

  List<MarketQuote> get _availableQuotes {
    if (_sourceId == null) return const [];
    final seen = <String>{};
    return _gateway.quotesFor(_sourceId!)
        .where((quote) => _quoteMarketType(quote) == _marketType)
        .where((quote) => seen.add(quote.symbol))
        .toList()
      ..sort((a, b) => a.symbol.compareTo(b.symbol));
  }

  Future<void> _loadSymbols() async {
    final sourceId = _sourceId;
    if (sourceId == null) return;
    setState(() {
      _loadingSymbols = true;
      _sourceError = null;
      _selectedQuote = null;
      _candleStates = {};
      _lastUpdated = null;
    });
    try {
      await _gateway.refreshProvider(sourceId);
      if (!mounted || sourceId != _sourceId) return;
      final quotes = _gateway.quotesFor(sourceId);
      if (quotes.isEmpty) {
        final error = _gateway.statuses[sourceId]?.error;
        throw StateError(error ?? 'این صرافی در حال حاضر نمادی برنگرداند.');
      }
      final marketTypes = quotes.map(_quoteMarketType).toSet();
      if (!marketTypes.contains(_marketType)) {
        _marketType = marketTypes.contains('spot') ? 'spot' : 'futures';
      }
      final available = _availableQuotes;
      setState(() {
        _selectedQuote = available.isEmpty ? null : available.first;
        _loadingSymbols = false;
      });
      if (_selectedQuote != null) await _loadLatestCandles();
    } catch (error) {
      if (!mounted || sourceId != _sourceId) return;
      setState(() {
        _loadingSymbols = false;
        _sourceError = error.toString();
      });
    }
  }

  Future<void> _selectSource(String? value) async {
    if (value == null || value == _sourceId) return;
    setState(() {
      _sourceId = value;
      _marketType = 'spot';
      _selectedTimeframes = _defaultTimeframes.intersection(
        _sourceTimeframes[value] ?? const <String>{},
      );
      if (_selectedTimeframes.isEmpty) {
        _selectedTimeframes = {_sourceTimeframes[value]!.first};
      }
      _selectedQuote = null;
      _candleStates = {};
    });
    await _loadSymbols();
  }

  Future<void> _selectMarketType(String? value) async {
    if (value == null || value == _marketType) return;
    setState(() {
      _marketType = value;
      _selectedQuote = null;
      _candleStates = {};
    });
    final available = _availableQuotes;
    setState(() {
      _selectedQuote = available.isEmpty ? null : available.first;
    });
    if (_selectedQuote != null) await _loadLatestCandles();
  }

  Future<void> _chooseAsset() async {
    final quotes = _availableQuotes;
    if (quotes.isEmpty) return;
    _searchController.clear();
    final selected = await showModalBottomSheet<MarketQuote>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final query = _searchController.text.trim().toUpperCase();
          final filtered = quotes.where((quote) =>
              quote.symbol.contains(query) ||
              quote.baseAsset.contains(query) ||
              quote.quoteAsset.contains(query)).toList();
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                16, 16, 16, MediaQuery.of(context).viewInsets.bottom + 16,
              ),
              child: SizedBox(
                height: MediaQuery.of(context).size.height * .72,
                child: Column(
                  children: [
                    TextField(
                      controller: _searchController,
                      autofocus: true,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(
                        labelText: 'جستجوی نماد',
                        prefixIcon: Icon(Icons.search),
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => setSheetState(() {}),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: filtered.isEmpty
                          ? const Center(child: Text('نمادی پیدا نشد.'))
                          : ListView.builder(
                              itemCount: filtered.length,
                              itemBuilder: (context, index) {
                                final quote = filtered[index];
                                return ListTile(
                                  dense: true,
                                  title: Text(quote.symbol,
                                      textDirection: TextDirection.ltr),
                                  subtitle: Text(quote.providerName),
                                  trailing: _selectedQuote?.symbol == quote.symbol
                                      ? const Icon(Icons.check)
                                      : null,
                                  onTap: () => Navigator.pop(sheetContext, quote),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    if (selected == null || !mounted) return;
    setState(() {
      _selectedQuote = selected;
      _candleStates = {};
    });
    await _loadLatestCandles();
  }

  Future<void> _loadLatestCandles({bool silent = false}) async {
    final quote = _selectedQuote;
    final sourceId = _sourceId;
    if (quote == null || sourceId == null || _selectedTimeframes.isEmpty) return;
    final token = ++_requestToken;
    final timeframes = _selectedTimeframes.toList();
    if (mounted) {
      setState(() {
        for (final interval in timeframes) {
          _candleStates[interval] = const _CandleState(loading: true);
        }
      });
    }
    final results = await Future.wait(timeframes.map((interval) async {
      try {
        final candles = await _candleService.fetchCandles(
          exchange: _exchange,
          symbol: quote.symbol,
          interval: interval,
          marketType: _marketType,
          limit: 2,
        );
        if (candles.isEmpty) {
          return MapEntry(interval, const _CandleState(error: 'کندلی دریافت نشد.'));
        }
        return MapEntry(interval, _CandleState(candle: candles.last));
      } catch (error) {
        return MapEntry(interval, _CandleState(error: error.toString()));
      }
    }));
    if (!mounted || token != _requestToken || sourceId != _sourceId) return;
    setState(() {
      _candleStates = Map.fromEntries(results);
      _lastUpdated = DateTime.now();
    });
  }

  Future<void> _toggleTimeframe(String interval, bool selected) async {
    setState(() {
      if (selected) {
        _selectedTimeframes.add(interval);
      } else {
        _selectedTimeframes.remove(interval);
        _candleStates.remove(interval);
      }
    });
    if (selected) await _loadLatestCandles();
  }

  int _intervalSeconds(String interval) => const {
    '1m': 60,
    '5m': 300,
    '15m': 900,
    '30m': 1800,
    '1h': 3600,
    '2h': 7200,
    '4h': 14400,
    '1d': 86400,
    '1w': 604800,
    '1M': 2592000,
  }[interval] ?? 900;

  String _formatNumber(double value) {
    if (value == 0) return '0';
    final digits = value.abs() >= 1000 ? 2 : (value.abs() >= 1 ? 4 : 8);
    return value.toStringAsFixed(digits)
        .replaceFirst(RegExp(r'(\.\d*?)0+$'), r'$1')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  String _formatTime(DateTime value) {
    final local = value.toLocal();
    String two(int number) => number.toString().padLeft(2, '0');
    return '${local.year}/${two(local.month)}/${two(local.day)}  ${two(local.hour)}:${two(local.minute)}';
  }

  Widget _buildCandleCard(String interval, String label) {
    final state = _candleStates[interval] ?? const _CandleState(loading: true);
    final candle = state.candle;
    final rising = candle != null && candle.close >= candle.open;
    final forming = candle != null &&
        DateTime.now().toUtc().isBefore(
          candle.time.add(Duration(seconds: _intervalSeconds(interval))),
        );
    final directionColor = rising ? Colors.green : Colors.red;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(label,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
                if (state.loading)
                  const SizedBox(
                    width: 16, height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else if (state.error != null)
                  const Icon(Icons.error_outline, color: Colors.orange, size: 18)
                else if (candle != null)
                  Text(
                    forming ? 'در حال تشکیل' : 'بسته‌شده',
                    style: TextStyle(
                      color: forming ? Colors.orange : directionColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
            if (state.error != null) ...[
              const SizedBox(height: 8),
              Text(state.error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                  maxLines: 3, overflow: TextOverflow.ellipsis),
            ] else if (candle != null) ...[
              const SizedBox(height: 8),
              Text('شروع کندل: ${_formatTime(candle.time)}',
                  style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 10),
              Row(
                children: [
                  _valueColumn('Open', candle.open),
                  _valueColumn('High', candle.high),
                  _valueColumn('Low', candle.low),
                  _valueColumn('Close', candle.close, color: directionColor),
                  _valueColumn('Volume', candle.volume),
                ],
              ),
            ] else if (state.loading) ...[
              const SizedBox(height: 8),
              const Text('در حال دریافت آخرین کندل...'),
            ],
          ],
        ),
      ),
    );
  }

  Widget _valueColumn(String label, double value, {Color? color}) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelSmall),
        const SizedBox(height: 4),
        Text(
          _formatNumber(value),
          textDirection: TextDirection.ltr,
          style: TextStyle(fontWeight: FontWeight.w700, color: color, fontSize: 12),
        ),
      ],
    ),
  );

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _searchController.dispose();
    _candleService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_initializing) {
      return Scaffold(
        appBar: AppBar(title: const Text('آخرین کندل‌ها')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('آخرین کندل‌ها'),
        actions: [
          IconButton(
            tooltip: 'به‌روزرسانی',
            onPressed: () => _loadLatestCandles(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          if (_sources.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Text('هیچ‌کدام از اتصال‌های پشتیبانی‌شده صرافی فعال نیستند.'),
              ),
            )
          else ...[
            DropdownButtonFormField<String>(
              value: _sourceId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'منبع صرافی',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              items: _sources.map((source) => DropdownMenuItem(
                value: source.id,
                child: Text(source.name),
              )).toList(),
              onChanged: _selectSource,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _marketType,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'نوع بازار',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      const DropdownMenuItem(value: 'spot', child: Text('اسپات')),
                      if (_supportsFutures)
                        const DropdownMenuItem(value: 'futures', child: Text('فیوچرز')),
                    ],
                    onChanged: _supportsFutures ? _selectMarketType : null,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _loadingSymbols || _availableQuotes.isEmpty
                        ? null : _chooseAsset,
                    icon: const Icon(Icons.search),
                    label: Text(
                      _selectedQuote?.symbol ?? (_loadingSymbols ? 'در حال دریافت...' : 'انتخاب دارایی'),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
            if (_sourceError != null) ...[
              const SizedBox(height: 8),
              Text(_sourceError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            if (_loadingSymbols) const LinearProgressIndicator(minHeight: 2),
            const SizedBox(height: 14),
            const Text('تایم‌فریم‌ها',
                style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 2,
              children: _timeframes.entries.where((entry) => _supportedTimeframes.contains(entry.value)).map((entry) => FilterChip(
                label: Text(entry.key),
                selected: _selectedTimeframes.contains(entry.value),
                onSelected: (selected) =>
                    _toggleTimeframe(entry.value, selected),
              )).toList(),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Expanded(
                  child: Text('آخرین کندل هر تایم‌فریم',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                ),
                if (_lastUpdated != null)
                  Text(
                    'دریافت: ${_formatTime(_lastUpdated!)}',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (_selectedQuote == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: Text('ابتدا یک دارایی انتخاب کن.')),
              )
            else if (_selectedTimeframes.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: Text('حداقل یک تایم‌فریم انتخاب کن.')),
              )
            else
              ..._timeframes.entries
                  .where((entry) => _supportedTimeframes.contains(entry.value) && _selectedTimeframes.contains(entry.value))
                  .map((entry) => _buildCandleCard(entry.value, entry.key)),
          ],
        ],
      ),
    );
  }
}

class _CandleState {
  final MarketCandle? candle;
  final String? error;
  final bool loading;

  const _CandleState({this.candle, this.error, this.loading = false});
}
), r'$1')
        .replaceFirst(RegExp(r'\.
  }

  String _formatTime(DateTime value) {
    final local = value.toLocal();
    String two(int number) => number.toString().padLeft(2, '0');
    return '${local.year}/${two(local.month)}/${two(local.day)}  ${two(local.hour)}:${two(local.minute)}';
  }

  Widget _buildCandleCard(String interval, String label) {
    final state = _candleStates[interval] ?? const _CandleState(loading: true);
    final candle = state.candle;
    final rising = candle != null && candle.close >= candle.open;
    final forming = candle != null &&
        DateTime.now().toUtc().isBefore(
          candle.time.add(Duration(seconds: _intervalSeconds(interval))),
        );
    final directionColor = rising ? Colors.green : Colors.red;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(label,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
                if (state.loading)
                  const SizedBox(
                    width: 16, height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else if (state.error != null)
                  const Icon(Icons.error_outline, color: Colors.orange, size: 18)
                else if (candle != null)
                  Text(
                    forming ? 'در حال تشکیل' : 'بسته‌شده',
                    style: TextStyle(
                      color: forming ? Colors.orange : directionColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
            if (state.error != null) ...[
              const SizedBox(height: 8),
              Text(state.error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                  maxLines: 3, overflow: TextOverflow.ellipsis),
            ] else if (candle != null) ...[
              const SizedBox(height: 8),
              Text('شروع کندل: ${_formatTime(candle.time)}',
                  style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 10),
              Row(
                children: [
                  _valueColumn('Open', candle.open),
                  _valueColumn('High', candle.high),
                  _valueColumn('Low', candle.low),
                  _valueColumn('Close', candle.close, color: directionColor),
                  _valueColumn('Volume', candle.volume),
                ],
              ),
            ] else if (state.loading) ...[
              const SizedBox(height: 8),
              const Text('در حال دریافت آخرین کندل...'),
            ],
          ],
        ),
      ),
    );
  }

  Widget _valueColumn(String label, double value, {Color? color}) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelSmall),
        const SizedBox(height: 4),
        Text(
          _formatNumber(value),
          textDirection: TextDirection.ltr,
          style: TextStyle(fontWeight: FontWeight.w700, color: color, fontSize: 12),
        ),
      ],
    ),
  );

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _searchController.dispose();
    _candleService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_initializing) {
      return const Scaffold(
        appBar: AppBar(title: Text('آخرین کندل‌ها')),
        body: Center(child: CircularProgressIndicator()),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('آخرین کندل‌ها'),
        actions: [
          IconButton(
            tooltip: 'به‌روزرسانی',
            onPressed: () => _loadLatestCandles(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          if (_sources.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Text('هیچ‌کدام از اتصال‌های پشتیبانی‌شده صرافی فعال نیستند.'),
              ),
            )
          else ...[
            DropdownButtonFormField<String>(
              value: _sourceId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'منبع صرافی',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              items: _sources.map((source) => DropdownMenuItem(
                value: source.id,
                child: Text(source.name),
              )).toList(),
              onChanged: _selectSource,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _marketType,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'نوع بازار',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      const DropdownMenuItem(value: 'spot', child: Text('اسپات')),
                      if (_supportsFutures)
                        const DropdownMenuItem(value: 'futures', child: Text('فیوچرز')),
                    ],
                    onChanged: _supportsFutures ? _selectMarketType : null,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _loadingSymbols || _availableQuotes.isEmpty
                        ? null : _chooseAsset,
                    icon: const Icon(Icons.search),
                    label: Text(
                      _selectedQuote?.symbol ?? (_loadingSymbols ? 'در حال دریافت...' : 'انتخاب دارایی'),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
            if (_sourceError != null) ...[
              const SizedBox(height: 8),
              Text(_sourceError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            if (_loadingSymbols) const LinearProgressIndicator(minHeight: 2),
            const SizedBox(height: 14),
            const Text('تایم‌فریم‌ها',
                style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 2,
              children: _timeframes.entries.where((entry) => _supportedTimeframes.contains(entry.value)).map((entry) => FilterChip(
                label: Text(entry.key),
                selected: _selectedTimeframes.contains(entry.value),
                onSelected: (selected) =>
                    _toggleTimeframe(entry.value, selected),
              )).toList(),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Expanded(
                  child: Text('آخرین کندل هر تایم‌فریم',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                ),
                if (_lastUpdated != null)
                  Text(
                    'دریافت: ${_formatTime(_lastUpdated!)}',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (_selectedQuote == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: Text('ابتدا یک دارایی انتخاب کن.')),
              )
            else if (_selectedTimeframes.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: Text('حداقل یک تایم‌فریم انتخاب کن.')),
              )
            else
              ..._timeframes.entries
                  .where((entry) => _supportedTimeframes.contains(entry.value) && _selectedTimeframes.contains(entry.value))
                  .map((entry) => _buildCandleCard(entry.value, entry.key)),
          ],
        ],
      ),
    );
  }
}

class _CandleState {
  final MarketCandle? candle;
  final String? error;
  final bool loading;

  const _CandleState({this.candle, this.error, this.loading = false});
}
), '');
  }

  String _formatTime(DateTime value) {
    final local = value.toLocal();
    String two(int number) => number.toString().padLeft(2, '0');
    return '${local.year}/${two(local.month)}/${two(local.day)}  ${two(local.hour)}:${two(local.minute)}';
  }

  Widget _buildCandleCard(String interval, String label) {
    final state = _candleStates[interval] ?? const _CandleState(loading: true);
    final candle = state.candle;
    final rising = candle != null && candle.close >= candle.open;
    final forming = candle != null &&
        DateTime.now().toUtc().isBefore(
          candle.time.add(Duration(seconds: _intervalSeconds(interval))),
        );
    final directionColor = rising ? Colors.green : Colors.red;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(label,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
                if (state.loading)
                  const SizedBox(
                    width: 16, height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else if (state.error != null)
                  const Icon(Icons.error_outline, color: Colors.orange, size: 18)
                else if (candle != null)
                  Text(
                    forming ? 'در حال تشکیل' : 'بسته‌شده',
                    style: TextStyle(
                      color: forming ? Colors.orange : directionColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
            if (state.error != null) ...[
              const SizedBox(height: 8),
              Text(state.error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                  maxLines: 3, overflow: TextOverflow.ellipsis),
            ] else if (candle != null) ...[
              const SizedBox(height: 8),
              Text('شروع کندل: ${_formatTime(candle.time)}',
                  style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 10),
              Row(
                children: [
                  _valueColumn('Open', candle.open),
                  _valueColumn('High', candle.high),
                  _valueColumn('Low', candle.low),
                  _valueColumn('Close', candle.close, color: directionColor),
                  _valueColumn('Volume', candle.volume),
                ],
              ),
            ] else if (state.loading) ...[
              const SizedBox(height: 8),
              const Text('در حال دریافت آخرین کندل...'),
            ],
          ],
        ),
      ),
    );
  }

  Widget _valueColumn(String label, double value, {Color? color}) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelSmall),
        const SizedBox(height: 4),
        Text(
          _formatNumber(value),
          textDirection: TextDirection.ltr,
          style: TextStyle(fontWeight: FontWeight.w700, color: color, fontSize: 12),
        ),
      ],
    ),
  );

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _searchController.dispose();
    _candleService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_initializing) {
      return const Scaffold(
        appBar: AppBar(title: Text('آخرین کندل‌ها')),
        body: Center(child: CircularProgressIndicator()),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('آخرین کندل‌ها'),
        actions: [
          IconButton(
            tooltip: 'به‌روزرسانی',
            onPressed: () => _loadLatestCandles(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          if (_sources.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Text('هیچ‌کدام از اتصال‌های پشتیبانی‌شده صرافی فعال نیستند.'),
              ),
            )
          else ...[
            DropdownButtonFormField<String>(
              value: _sourceId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'منبع صرافی',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              items: _sources.map((source) => DropdownMenuItem(
                value: source.id,
                child: Text(source.name),
              )).toList(),
              onChanged: _selectSource,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _marketType,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'نوع بازار',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      const DropdownMenuItem(value: 'spot', child: Text('اسپات')),
                      if (_supportsFutures)
                        const DropdownMenuItem(value: 'futures', child: Text('فیوچرز')),
                    ],
                    onChanged: _supportsFutures ? _selectMarketType : null,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _loadingSymbols || _availableQuotes.isEmpty
                        ? null : _chooseAsset,
                    icon: const Icon(Icons.search),
                    label: Text(
                      _selectedQuote?.symbol ?? (_loadingSymbols ? 'در حال دریافت...' : 'انتخاب دارایی'),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
            if (_sourceError != null) ...[
              const SizedBox(height: 8),
              Text(_sourceError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            if (_loadingSymbols) const LinearProgressIndicator(minHeight: 2),
            const SizedBox(height: 14),
            const Text('تایم‌فریم‌ها',
                style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 2,
              children: _timeframes.entries.where((entry) => _supportedTimeframes.contains(entry.value)).map((entry) => FilterChip(
                label: Text(entry.key),
                selected: _selectedTimeframes.contains(entry.value),
                onSelected: (selected) =>
                    _toggleTimeframe(entry.value, selected),
              )).toList(),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Expanded(
                  child: Text('آخرین کندل هر تایم‌فریم',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                ),
                if (_lastUpdated != null)
                  Text(
                    'دریافت: ${_formatTime(_lastUpdated!)}',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (_selectedQuote == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: Text('ابتدا یک دارایی انتخاب کن.')),
              )
            else if (_selectedTimeframes.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: Text('حداقل یک تایم‌فریم انتخاب کن.')),
              )
            else
              ..._timeframes.entries
                  .where((entry) => _supportedTimeframes.contains(entry.value) && _selectedTimeframes.contains(entry.value))
                  .map((entry) => _buildCandleCard(entry.value, entry.key)),
          ],
        ],
      ),
    );
  }
}

class _CandleState {
  final MarketCandle? candle;
  final String? error;
  final bool loading;

  const _CandleState({this.candle, this.error, this.loading = false});
}
