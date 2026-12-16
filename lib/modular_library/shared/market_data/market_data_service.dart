import 'package:flutter/foundation.dart';

import 'package:portfo_azar/modular_library/modules/market/models/lbank_ticker.dart';
import 'package:portfo_azar/modular_library/modules/market/services/lbank_market_service.dart';

/// App-wide read-only facade for live market prices.
///
/// Feature modules should depend on this service instead of creating their
/// own exchange clients. The LBank implementation remains the single source
/// of ticker updates and notifies all listeners after each successful refresh.
class MarketDataService extends ChangeNotifier {
  MarketDataService._() {
    _source.addListener(_onSourceChanged);
  }

  static final MarketDataService instance = MarketDataService._();

  final LBankMarketService _source = LBankMarketService.instance;
  bool _started = false;

  bool get isStarted => _started;
  bool get isLoading => _source.isLoading;
  bool get isLive => _source.isLive;
  String? get lastError => _source.lastError;
  DateTime? get lastSuccessfulUpdate {
    if (_source.tickers.isEmpty) return null;
    return _source.tickers.values
        .map((ticker) => ticker.updatedAt)
        .reduce((a, b) => a.isAfter(b) ? a : b);
  }

  Map<String, LBankTicker> get tickers => _source.tickers;
  List<String> get symbols => _source.symbols;

  Future<void> initialize({bool forceRefresh = false}) async {
    _started = true;
    await _source.initialize(forceRefresh: forceRefresh);
    notifyListeners();
  }

  Future<void> refresh() => initialize(forceRefresh: true);

  /// Resolves common user-entered forms such as btcusdt, BTC/USDT or BTC-USDT.
  String normalizeSymbol(String input) {
    var value = input.trim().toUpperCase();
    value = value.replaceAll(RegExp(r'[^A-Z0-9]'), '');
    if (value.isEmpty) return value;
    if (!value.endsWith('USDT') && _source.tickerFor('${value}USDT') != null) {
      value = '${value}USDT';
    }
    return value;
  }

  LBankTicker? tickerFor(String symbol) {
    final normalized = normalizeSymbol(symbol);
    if (normalized.isEmpty) return null;
    return _source.tickerFor(normalized);
  }

  double? priceFor(String symbol) => tickerFor(symbol)?.lastPrice;

  DateTime? updatedAtFor(String symbol) => tickerFor(symbol)?.updatedAt;

  void _onSourceChanged() {
    if (!hasListeners) return;
    notifyListeners();
  }

  @override
  void dispose() {
    _source.removeListener(_onSourceChanged);
    super.dispose();
  }
}
