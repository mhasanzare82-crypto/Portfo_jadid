import 'dart:async';

import 'package:flutter/material.dart';

import '../../lbankchartfutures/services/lbank_kline_service.dart';
import '../../lbankchartfutures/widgets/lbank_candlestick_chart.dart';
import '../../market/models/market_quote.dart';
import '../../market/services/market_data_gateway.dart';
import '../services/market_candle_service.dart';

/// Market chart fed by the same exchange quotes shown in the Markets gateway.
/// Only exchange providers with a real public OHLC endpoint are offered here.
class MarketChartsPage extends StatefulWidget {
  const MarketChartsPage({super.key});

  @override
  State<MarketChartsPage> createState() => _MarketChartsPageState();
}

class _MarketChartsPageState extends State<MarketChartsPage> {
  static const Map<String, String> _exchangeNames = {
    'binance': 'Binance',
    'bybit': 'Bybit',
    'okx': 'OKX',
    'lbank': 'LBank',
    'kraken': 'Kraken',
    'coinbase': 'Coinbase',
  };

  final MarketDataGateway _gateway = MarketDataGateway.instance;
  final MarketCandleService _candleService = MarketCandleService();
  final TextEditingController _searchController = TextEditingController();
  String _providerId = 'binance';
  MarketQuote? _selectedQuote;
  String _query = '';
  String _interval = '15m';
  int _chartRevision = 0;
  bool _initializing = true;
  String? _initializationError;
  final Set<String> _unavailableSymbols = <String>{};

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onSearchChanged);
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      await _gateway.initialize(startPolling: true);
      await _gateway.refreshAll();
      // The app may already be refreshing the gateway from its startup hook.
      // Wait for that pass to finish before issuing any missing-provider refreshes.
      var waitCount = 0;
      while (_gateway.isRefreshing && waitCount < 250) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        waitCount++;
      }
      for (final id in _exchangeNames.keys) {
        if (_gateway.isEnabled(id) && _gateway.quotesFor(id).isEmpty) {
          await _gateway.refreshProvider(id);
        }
      }
      if (!mounted) return;
      setState(() {
        _initializing = false;
        _initializationError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _initializing = false;
        _initializationError = error.toString();
      });
    }
  }

  void _onSearchChanged() {
    setState(() => _query = _searchController.text.trim().toUpperCase());
  }

  String _marketType(MarketQuote quote) {
    final rawType = (quote.raw['marketType'] ?? '').toString().toLowerCase();
    if (quote.providerId == 'lbank') return 'futures';
    if (quote.providerId == 'kraken' || quote.providerId == 'coinbase') {
      return 'spot';
    }
    if (rawType == 'spot') return 'spot';
    if (rawType == 'linear' || rawType == 'futures' || rawType == 'swap') {
      return 'futures';
    }
    return 'spot';
  }

  String _quoteKey(MarketQuote quote) =>
      '${quote.providerId}|${quote.symbol}|${_marketType(quote)}';

  List<MarketQuote> get _providerQuotes {
    final rows = _gateway.quotesFor(_providerId);
    final unique = <String, MarketQuote>{};
    for (final quote in rows) {
      final key = _quoteKey(quote);
      if (_unavailableSymbols.contains(key)) continue;
      if (_query.isNotEmpty &&
          !quote.symbol.toUpperCase().contains(_query) &&
          !quote.baseAsset.toUpperCase().contains(_query)) {
        continue;
      }
      unique[key] = quote;
    }
    return unique.values.toList()
      ..sort((a, b) => a.symbol.compareTo(b.symbol));
  }

  Future<List<LBankKline>> _loadSelectedCandles(
    String symbol,
    String interval,
  ) async {
    final quote = _selectedQuote;
    if (quote == null) throw StateError('ابتدا یک نماد از بازار انتخاب کن.');
    final exchange = _exchangeNames[quote.providerId];
    if (exchange == null) {
      throw UnsupportedError('این منبع API کندل عمومی ندارد.');
    }
    try {
      final candles = await _candleService.fetchCandles(
        exchange: exchange,
        symbol: symbol,
        interval: interval,
        marketType: _marketType(quote),
        limit: 300,
      );
      return candles
          .map((candle) => LBankKline(
                time: candle.time,
                open: candle.open,
                high: candle.high,
                low: candle.low,
                close: candle.close,
                volume: candle.volume,
              ))
          .toList(growable: false);
    } catch (error) {
      final key = _quoteKey(quote);
      if (mounted) {
        setState(() {
          _unavailableSymbols.add(key);
          _selectedQuote = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'برای ${quote.symbol} از ${quote.providerName} داده کندلی معتبر وجود ندارد؛ نماد از فهرست چارت حذف شد.',
            ),
          ),
        );
      }
      rethrow;
    }
  }

  void _selectProvider(String? value) {
    if (value == null || value == _providerId) return;
    setState(() {
      _providerId = value;
      _selectedQuote = null;
      _searchController.clear();
      _chartRevision++;
    });
  }

  void _selectQuote(MarketQuote quote) {
    setState(() {
      _selectedQuote = quote;
      _chartRevision++;
    });
  }

  void _refreshMarket() {
    _gateway.refreshProvider(_providerId);
    if (_selectedQuote != null) {
      setState(() => _chartRevision++);
    }
  }

  @override
  void dispose() {
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    _candleService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('نمودار بازار'),
        actions: [
          IconButton(
            tooltip: 'به‌روزرسانی نماد و کندل',
            onPressed: _refreshMarket,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: AnimatedBuilder(
        animation: _gateway,
        builder: (context, _) {
          if (_initializing) {
            return const Center(child: CircularProgressIndicator());
          }
          final providers = _exchangeNames.keys
              .where((id) => _gateway.isEnabled(id))
              .toList(growable: false);
          final activeProvider = providers.contains(_providerId)
              ? _providerId
              : (providers.isEmpty ? null : providers.first);
          if (activeProvider != null && activeProvider != _providerId) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _selectProvider(activeProvider);
            });
          }
          final quotes = _providerQuotes;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: activeProvider,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'منبع دارای داده کندلی',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: providers
                            .map((id) => DropdownMenuItem(
                                  value: id,
                                  child: Text(_exchangeNames[id]!),
                                ))
                            .toList(),
                        onChanged: _selectProvider,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        textCapitalization: TextCapitalization.characters,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(
                          labelText: 'جست‌وجوی نماد',
                          hintText: 'BTCUSDT',
                          prefixIcon: Icon(Icons.search),
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_initializationError != null)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.warning_amber, color: Colors.orange),
                  title: Text(_initializationError!),
                ),
              if (providers.isEmpty)
                const Expanded(
                  child: Center(
                    child: Text(
                      'هیچ منبع فعال دارای API کندل پیدا نشد. ابتدا منابع بازار را فعال و به‌روزرسانی کن.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              else if (_selectedQuote == null)
                Expanded(
                  child: quotes.isEmpty
                      ? Center(
                          child: Text(
                            _gateway.statuses[_providerId]?.error ??
                                'نمادی برای این منبع پیدا نشد.',
                            textAlign: TextAlign.center,
                          ),
                        )
                      : ListView.separated(
                          itemCount: quotes.length,
                          separatorBuilder: (_, __) =>
                              const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final quote = quotes[index];
                            final market = _marketType(quote) == 'futures'
                                ? 'فیوچرز'
                                : 'اسپات';
                            return ListTile(
                              dense: true,
                              title: Text(
                                quote.symbol,
                                textDirection: TextDirection.ltr,
                              ),
                              subtitle: Text(
                                '${quote.providerName} · $market',
                              ),
                              trailing: const Icon(Icons.show_chart),
                              onTap: () => _selectQuote(quote),
                            );
                          },
                        ),
                )
              else ...[
                ListTile(
                  dense: true,
                  title: Text(
                    _selectedQuote!.symbol,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    '${_selectedQuote!.providerName} · '
                    '${_marketType(_selectedQuote!) == 'futures' ? 'فیوچرز' : 'اسپات'}',
                  ),
                  leading: IconButton(
                    tooltip: 'بازگشت به فهرست نمادها',
                    onPressed: () => setState(() {
                      _selectedQuote = null;
                      _chartRevision++;
                    }),
                    icon: const Icon(Icons.arrow_back),
                  ),
                  trailing: DropdownButton<String>(
                    value: _interval,
                    underline: const SizedBox.shrink(),
                    items: const [
                      DropdownMenuItem(value: '1m', child: Text('1m')),
                      DropdownMenuItem(value: '5m', child: Text('5m')),
                      DropdownMenuItem(value: '15m', child: Text('15m')),
                      DropdownMenuItem(value: '1h', child: Text('1h')),
                      DropdownMenuItem(value: '4h', child: Text('4h')),
                      DropdownMenuItem(value: '1d', child: Text('1D')),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      setState(() {
                        _interval = value;
                        _chartRevision++;
                      });
                    },
                  ),
                ),
                Expanded(
                  child: LBankCandlestickChart(
                    key: ValueKey(
                      '${_quoteKey(_selectedQuote!)}|$_interval|$_chartRevision',
                    ),
                    symbol: _selectedQuote!.symbol,
                    drawingScope: _selectedQuote!.providerId,
                    initialInterval: _interval,
                    candleLoader: _loadSelectedCandles,
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
