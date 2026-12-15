import 'package:flutter/material.dart';

import '../../market/models/market_quote.dart';
import '../../market/services/market_data_gateway.dart';
import '../../market_charts/services/market_candle_service.dart';
import '../services/lbank_kline_service.dart';
import '../widgets/lbank_candlestick_chart.dart';

/// LBank chart entry with live, multi-source market symbol search.
class LBankChartFuturesPage extends StatefulWidget {
  const LBankChartFuturesPage({super.key});

  @override
  State<LBankChartFuturesPage> createState() => _LBankChartFuturesPageState();
}

class _LBankChartFuturesPageState extends State<LBankChartFuturesPage> {
  final MarketDataGateway _gateway = MarketDataGateway.instance;
  final MarketCandleService _candleService = MarketCandleService();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final Map<String, List<LBankKline>> _candleCache = {};

  MarketQuote? _selectedQuote;
  String _query = '';
  bool _showResults = false;
  bool _loadingMarkets = true;
  bool _checkingCandles = false;
  bool _chartAvailable = false;
  String? _candleError;
  static const String _defaultInterval = '1m';

  static const Map<String, String> _candleExchanges = {
    'binance': 'Binance',
    'bybit': 'Bybit',
    'okx': 'OKX',
    'lbank': 'LBank',
    'kraken': 'Kraken',
    'coinbase': 'Coinbase',
  };

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onSearchChanged);
    _searchFocus.addListener(() {
      if (_searchFocus.hasFocus && _query.isNotEmpty && mounted) {
        setState(() => _showResults = true);
      }
    });
    _initializeMarkets();
  }

  Future<void> _initializeMarkets() async {
    try {
      await _gateway.initialize(startPolling: true);
      var waitCount = 0;
      while (_gateway.isRefreshing && waitCount < 300) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        waitCount++;
      }
      if (_gateway.allQuotes.isEmpty) {
        await _gateway.refreshAll();
      }
    } catch (error) {
      _candleError = error.toString();
    } finally {
      if (mounted) setState(() => _loadingMarkets = false);
    }
  }

  void _onSearchChanged() {
    final value = _searchController.text.trim().toUpperCase();
    setState(() {
      _query = value;
      _showResults = value.isNotEmpty;
    });
  }

  String _marketType(MarketQuote quote) {
    if (quote.providerId == 'lbank') return 'futures';
    if (quote.providerId == 'kraken' || quote.providerId == 'coinbase') {
      return 'spot';
    }
    final rawType = (quote.raw['marketType'] ?? '').toString().toLowerCase();
    if (rawType == 'spot') return 'spot';
    if (rawType == 'linear' || rawType == 'futures' || rawType == 'swap') {
      return 'futures';
    }
    return 'spot';
  }

  String _quoteKey(MarketQuote quote) =>
      '${quote.providerId}|${quote.symbol}|${_marketType(quote)}';

  String _drawingScope(MarketQuote quote) =>
      '${quote.providerId}|${_marketType(quote)}';

  List<MarketQuote> get _searchResults {
    if (_query.isEmpty) return const [];
    final rows = _gateway.allQuotes.where((quote) {
      final symbol = quote.symbol.toUpperCase();
      final base = quote.baseAsset.toUpperCase();
      return symbol.startsWith(_query) || base.startsWith(_query);
    }).toList();
    rows.sort((a, b) {
      final symbolOrder = a.symbol.compareTo(b.symbol);
      if (symbolOrder != 0) return symbolOrder;
      final providerOrder = a.providerName.compareTo(b.providerName);
      if (providerOrder != 0) return providerOrder;
      return _marketType(a).compareTo(_marketType(b));
    });
    return rows;
  }

  MarketQuote? get _latestSelectedQuote {
    final selected = _selectedQuote;
    if (selected == null) return null;
    for (final quote in _gateway.allQuotes) {
      if (_quoteKey(quote) == _quoteKey(selected)) return quote;
    }
    return selected;
  }

  Future<List<LBankKline>> _loadCandles(
    MarketQuote quote,
    String interval,
  ) async {
    final exchange = _candleExchanges[quote.providerId];
    if (exchange == null) {
      throw UnsupportedError('این منبع فقط قیمت ارائه می‌کند و API کندل آن در دسترس نیست.');
    }
    final key = '${_quoteKey(quote)}|$interval';
    final cached = _candleCache[key];
    if (cached != null && cached.isNotEmpty) return cached;

    final candles = await _candleService.fetchCandles(
      exchange: exchange,
      symbol: quote.symbol,
      interval: interval,
      marketType: _marketType(quote),
      limit: 300,
    );
    final converted = candles.map((candle) => LBankKline(
      time: candle.time,
      open: candle.open,
      high: candle.high,
      low: candle.low,
      close: candle.close,
      volume: candle.volume,
    )).toList(growable: false);
    if (converted.isEmpty) {
      throw StateError('برای این نماد کندل معتبر دریافت نشد.');
    }
    _candleCache[key] = converted;
    return converted;
  }

  Future<void> _selectQuote(MarketQuote quote) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _selectedQuote = quote;
      _showResults = false;
      _checkingCandles = true;
      _chartAvailable = false;
      _candleError = null;
    });
    try {
      // Probe a real OHLC response before deciding whether to show the chart.
      await _loadCandles(quote, _defaultInterval);
      if (!mounted) return;
      setState(() {
        _chartAvailable = true;
        _checkingCandles = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _chartAvailable = false;
        _checkingCandles = false;
        _candleError = error.toString();
      });
    }
  }

  void _clearSelection() {
    setState(() {
      _selectedQuote = null;
      _chartAvailable = false;
      _checkingCandles = false;
      _candleError = null;
      _query = '';
      _showResults = false;
      _searchController.clear();
    });
  }

  String _formatPrice(double value) {
    if (value.abs() >= 1000) return value.toStringAsFixed(2);
    if (value.abs() >= 1) return value.toStringAsFixed(4);
    if (value.abs() >= 0.01) return value.toStringAsFixed(6);
    return value.toStringAsPrecision(6);
  }

  String _formatChange(double? value) {
    if (value == null || !value.isFinite) return '—';
    return '${value > 0 ? '+' : ''}${value.toStringAsFixed(2)}%';
  }

  Color _changeColor(double? value, BuildContext context) {
    if (value == null || value == 0) return Theme.of(context).colorScheme.onSurfaceVariant;
    return value > 0 ? Colors.green : Colors.red;
  }

  String _sourceLabel(MarketQuote quote) {
    final type = _marketType(quote) == 'futures' ? 'فیوچرز' : 'اسپات';
    return '${quote.providerName} · $type';
  }

  // Keep the symbol, price, change, and source columns in RTL order.
  Widget _resultHeader(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
      fontWeight: FontWeight.w700,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: Row(
        children: [
          Expanded(flex: 30, child: Text('نماد', style: style)),
          Expanded(flex: 24, child: Text('قیمت', style: style, textAlign: TextAlign.end)),
          Expanded(flex: 22, child: Text('تغییر٪', style: style, textAlign: TextAlign.end)),
          Expanded(flex: 30, child: Text('صرافی / منبع', style: style, textAlign: TextAlign.end)),
        ],
        ),
      ),
    );
  }

  Widget _resultRow(MarketQuote quote) {
    final theme = Theme.of(context);
    final change = quote.change24hPct;
    return InkWell(
      onTap: () => _selectQuote(quote),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
          child: Row(
            children: [
              Expanded(
                flex: 30,
                child: Text(
                  quote.symbol,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textDirection: TextDirection.ltr,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Expanded(
                flex: 24,
                child: Text(
                  _formatPrice(quote.price),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  textDirection: TextDirection.ltr,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Expanded(
                flex: 22,
                child: Text(
                  _formatChange(change),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  textDirection: TextDirection.ltr,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: _changeColor(change, context),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Expanded(
                flex: 30,
                child: Text(
                  _sourceLabel(quote),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: theme.textTheme.labelSmall,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSearchResults() {
    final results = _searchResults;
    if (_loadingMarkets) {
      return const Expanded(child: Center(child: CircularProgressIndicator()));
    }
    if (results.isEmpty) {
      return const Expanded(
        child: Center(child: Text('نمادی با این ابتدای نام در منابع بازار پیدا نشد.')),
      );
    }
    return Expanded(
      child: Column(
        children: [
          _resultHeader(context),
          const Divider(height: 1),
          Expanded(
            child: ListView.separated(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              itemCount: results.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, index) => _resultRow(results[index]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPriceOnly(MarketQuote quote) {
    final change = quote.change24hPct;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.show_chart, size: 42),
            const SizedBox(height: 12),
            Text(
              'نمودار کندلی این نماد در این منبع در دسترس نیست',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              quote.symbol,
              textDirection: TextDirection.ltr,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              _formatPrice(quote.price),
              textDirection: TextDirection.ltr,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _formatChange(change),
              textDirection: TextDirection.ltr,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: _changeColor(change, context),
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(_sourceLabel(quote)),
            if (_candleError != null) ...[
              const SizedBox(height: 10),
              Text(
                'قیمت از منبع بازار دریافت شده است؛ داده OHLC قابل دریافت نبود.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSelectedView(MarketQuote quote) {
    if (_checkingCandles) {
      return const Expanded(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 12),
              Text('در حال بررسی داده کندلی نماد…'),
            ],
          ),
        ),
      );
    }
    if (!_chartAvailable) {
      return Expanded(child: _buildPriceOnly(quote));
    }
    return Expanded(
      child: LBankCandlestickChart(
        key: ValueKey('${_quoteKey(quote)}'),
        symbol: quote.symbol,
        drawingScope: _drawingScope(quote),
        initialInterval: _defaultInterval,
        candleLoader: (symbol, interval) => _loadCandles(quote, interval),
      ),
    );
  }

  @override
  void dispose() {
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    _searchFocus.dispose();
    _candleService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('چارت LBank Futures'),
        actions: [
          IconButton(
            tooltip: 'به‌روزرسانی منابع بازار',
            onPressed: () async {
              setState(() => _loadingMarkets = true);
              await _gateway.refreshAll();
              if (mounted) setState(() => _loadingMarkets = false);
            },
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: AnimatedBuilder(
          animation: _gateway,
          builder: (context, _) {
            final selected = _latestSelectedQuote;
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
                  child: TextField(
                    controller: _searchController,
                    focusNode: _searchFocus,
                    textCapitalization: TextCapitalization.characters,
                    textDirection: TextDirection.ltr,
                    onTap: () {
                      if (_query.isNotEmpty) setState(() => _showResults = true);
                    },
                    decoration: InputDecoration(
                      labelText: 'جست‌وجوی پیشرفته نماد بازار',
                      hintText: 'مثلاً BTC یا BTCUSDT',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'پاک کردن جست‌وجو',
                              onPressed: _searchController.clear,
                              icon: const Icon(Icons.close),
                            ),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                if (_showResults && _query.isNotEmpty)
                  _buildSearchResults()
                else if (selected != null) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'بازگشت به جست‌وجو',
                          onPressed: _clearSelection,
                          icon: const Icon(Icons.arrow_back),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                selected.symbol,
                                textDirection: TextDirection.ltr,
                                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                _sourceLabel(selected),
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              _formatPrice(selected.price),
                              textDirection: TextDirection.ltr,
                              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              _formatChange(selected.change24hPct),
                              textDirection: TextDirection.ltr,
                              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                color: _changeColor(selected.change24hPct, context),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  _buildSelectedView(selected),
                ] else if (_loadingMarkets) ...[
                  const Expanded(child: Center(child: CircularProgressIndicator())),
                ] else ...[
                  const Expanded(
                    child: Center(
                      child: Text(
                        'برای جست‌وجوی نماد، نام یا ابتدای نماد را تایپ کن.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
