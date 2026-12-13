import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/market_candle.dart';

class MarketCandleService {
  MarketCandleService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const Map<String, String> _lbankIntervals = {
    '1m': '1m', '5m': '5m', '15m': '15m', '30m': '30m',
    '1h': '1h', '4h': '4h', '1d': '1d', '1w': '1w', '1M': '1M',
  };
  static const Map<String, String> _kucoinIntervals = {
    '1m': '1min', '5m': '5min', '15m': '15min', '30m': '30min',
    '1h': '1hour', '4h': '4hour', '1d': '1day', '1w': '1week', '1M': '1month',
  };
  static const Map<String, int> _coinbaseIntervals = {
    '1m': 60, '5m': 300, '15m': 900, '30m': 1800,
    '1h': 3600, '4h': 21600, '1d': 86400,
  };
  static const Map<String, int> _krakenIntervals = {
    '1m': 1, '5m': 5, '15m': 15, '30m': 30,
    '1h': 60, '4h': 240, '1d': 1440, '1w': 10080,
  };

  Future<List<MarketCandle>> fetchCandles({
    required String exchange,
    required String symbol,
    required String interval,
    required String marketType,
    int limit = 300,
  }) async {
    final normalized = _normalizeSymbol(symbol);
    if (normalized.isEmpty) throw ArgumentError('نماد معاملاتی معتبر نیست.');
    final isFutures = marketType == 'futures';
    if (isFutures && const {'kucoin', 'kraken', 'coinbase'}.contains(exchange)) {
      throw UnsupportedError('این صرافی در این نسخه فقط نمودار اسپات عمومی ارائه می‌کند.');
    }

    switch (exchange) {
      case 'Binance':
        return _binance(normalized, interval, isFutures, limit);
      case 'Bybit':
        return _bybit(normalized, interval, isFutures, limit);
      case 'OKX':
        return _okx(normalized, interval, isFutures, limit);
      case 'Bitget':
        return _bitget(normalized, interval, isFutures, limit);
      case 'KuCoin':
        return _kucoin(normalized, interval, limit);
      case 'Kraken':
        return _kraken(normalized, interval);
      case 'Coinbase':
        return _coinbase(normalized, interval, limit);
      case 'LBank':
        return _lbank(normalized, interval, isFutures, limit);
      default:
        throw ArgumentError('صرافی پشتیبانی نمی‌شود: $exchange');
    }
  }

  String _normalizeSymbol(String input) => input.trim().toUpperCase()
      .replaceAll(RegExp(r'[^A-Z0-9]'), '');

  String _quoteSeparated(String symbol) {
    for (final quote in ['USDT', 'USDC', 'USD', 'BTC', 'ETH', 'EUR']) {
      if (symbol.endsWith(quote) && symbol.length > quote.length) {
        return '${symbol.substring(0, symbol.length - quote.length)}-$quote';
      }
    }
    throw ArgumentError('نماد باید شامل ارز مظنه باشد؛ مانند BTCUSDT.');
  }

  String _baseAsset(String symbol) => _quoteSeparated(symbol).split('-').first;

  Future<dynamic> _get(Uri uri) async {
    final response = await _client.get(uri, headers: const {
      'Accept': 'application/json',
      'User-Agent': 'PortfoJadid/1.0',
    }).timeout(const Duration(seconds: 25));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('HTTP ${response.statusCode}: ${response.body.substring(0, response.body.length.clamp(0, 180).toInt())}');
    }
    return jsonDecode(response.body);
  }

  Future<dynamic> _post(Uri uri, Map<String, dynamic> body, {Map<String, String> headers = const {}}) async {
    final response = await _client.post(uri, headers: {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'User-Agent': 'PortfoJadid/1.0',
      ...headers,
    }, body: jsonEncode(body)).timeout(const Duration(seconds: 25));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('HTTP ${response.statusCode}: ${response.body.substring(0, response.body.length.clamp(0, 180).toInt())}');
    }
    return jsonDecode(response.body);
  }

  double _n(dynamic value) {
    final parsed = value is num ? value.toDouble() : double.tryParse(value?.toString() ?? '');
    if (parsed == null || !parsed.isFinite) throw FormatException('Invalid candle number: $value');
    return parsed;
  }

  DateTime _time(dynamic value, {bool seconds = false}) {
    final n = value is num ? value.toInt() : int.parse(value.toString());
    return DateTime.fromMillisecondsSinceEpoch(seconds ? n * 1000 : n, isUtc: true);
  }

  List<MarketCandle> _rows(dynamic rows, MarketCandle Function(dynamic) parse) {
    if (rows is! List) throw const FormatException('پاسخ کندل‌ها معتبر نیست.');
    final result = <MarketCandle>[];
    for (final row in rows) {
      try { result.add(parse(row)); } catch (_) { /* Ignore malformed individual rows. */ }
    }
    result.sort((a, b) => a.time.compareTo(b.time));
    if (result.isEmpty) throw StateError('صرافی هیچ کندل معتبری برنگرداند.');
    return result;
  }

  Future<List<MarketCandle>> _binance(String symbol, String interval, bool futures, int limit) async {
    final base = futures ? 'https://fapi.binance.com/fapi/v1/klines' : 'https://api.binance.com/api/v3/klines';
    final data = await _get(Uri.parse(base).replace(queryParameters: {
      'symbol': symbol, 'interval': interval, 'limit': limit.toString(),
    }));
    return _rows(data, (row) => MarketCandle(
      time: _time(row[0]), open: _n(row[1]), high: _n(row[2]),
      low: _n(row[3]), close: _n(row[4]), volume: _n(row[5]),
    ));
  }

  Future<List<MarketCandle>> _bybit(String symbol, String interval, bool futures, int limit) async {
    final data = await _get(Uri.https('api.bybit.com', '/v5/market/kline', {
      'category': futures ? 'linear' : 'spot',
      'symbol': symbol, 'interval': interval, 'limit': limit.toString(),
    }));
    if (data is! Map || data['retCode'] != 0) {
      throw Exception('Bybit: ${data is Map ? data['retMsg'] : 'پاسخ نامعتبر'}');
    }
    final rows = (data['result'] as Map?)?['list'];
    return _rows(rows, (row) => MarketCandle(
      time: _time(row[0]), open: _n(row[1]), high: _n(row[2]),
      low: _n(row[3]), close: _n(row[4]), volume: _n(row[5]),
    ));
  }

  Future<List<MarketCandle>> _okx(String symbol, String interval, bool futures, int limit) async {
    final pair = _quoteSeparated(symbol);
    final instrument = futures ? '${pair}-SWAP' : pair;
    final bar = interval == '1d' ? '1D' : interval == '1w' ? '1W' : interval;
    final data = await _get(Uri.https('www.okx.com', '/api/v5/market/candles', {
      'instId': instrument, 'bar': bar, 'limit': limit.toString(),
    }));
    if (data is! Map || data['code']?.toString() != '0') {
      throw Exception('OKX: ${data is Map ? data['msg'] : 'پاسخ نامعتبر'}');
    }
    return _rows(data['data'], (row) => MarketCandle(
      time: _time(row[0]), open: _n(row[1]), high: _n(row[2]),
      low: _n(row[3]), close: _n(row[4]), volume: _n(row[5]),
    ));
  }

  Future<List<MarketCandle>> _bitget(String symbol, String interval, bool futures, int limit) async {
    final category = futures ? 'USDT-FUTURES' : 'SPOT';
    final bar = interval == '1d' ? '1D' : interval == '1w' ? '1D' : interval;
    final data = await _get(Uri.https('api.bitget.com', '/api/v3/market/candles', {
      'category': category, 'symbol': symbol, 'interval': bar,
      'limit': limit.toString(), 'type': 'market',
    }));
    if (data is! Map || (data['code']?.toString() != '00000' && data['code']?.toString() != '0')) {
      throw Exception('Bitget: ${data is Map ? data['msg'] : 'پاسخ نامعتبر'}');
    }
    return _rows(data['data'], (row) => MarketCandle(
      time: _time(row[0]), open: _n(row[1]), high: _n(row[2]),
      low: _n(row[3]), close: _n(row[4]), volume: _n(row[5]),
    ));
  }

  Future<List<MarketCandle>> _kucoin(String symbol, String interval, int limit) async {
    final pair = _quoteSeparated(symbol);
    final type = _kucoinIntervals[interval];
    if (type == null) throw UnsupportedError('تایم‌فریم در KuCoin پشتیبانی نمی‌شود.');
    final now = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
    final seconds = _intervalSeconds(interval);
    final start = now - (seconds * limit);
    final data = await _get(Uri.https('api.kucoin.com', '/api/v1/market/candles', {
      'symbol': pair, 'type': type, 'startAt': start.toString(), 'endAt': now.toString(),
    }));
    if (data is! Map || data['code']?.toString() != '200000') {
      throw Exception('KuCoin: ${data is Map ? data['msg'] : 'پاسخ نامعتبر'}');
    }
    return _rows(data['data'], (row) => MarketCandle(
      time: _time(row[0], seconds: true), open: _n(row[1]), close: _n(row[2]),
      high: _n(row[3]), low: _n(row[4]), volume: _n(row[5]),
    ));
  }

  Future<List<MarketCandle>> _kraken(String symbol, String interval) async {
    final pair = _quoteSeparated(symbol).replaceAll('-', '');
    final minutes = _krakenIntervals[interval];
    if (minutes == null) throw UnsupportedError('تایم‌فریم در Kraken پشتیبانی نمی‌شود.');
    final data = await _get(Uri.https('api.kraken.com', '/0/public/OHLC', {
      'pair': pair, 'interval': minutes.toString(),
    }));
    if (data is! Map) throw const FormatException('Kraken response invalid');
    final errors = data['error'];
    if (errors is List && errors.isNotEmpty) throw Exception('Kraken: ${errors.join(', ')}');
    final result = data['result'];
    if (result is! Map) throw const FormatException('Kraken candles missing');
    final key = result.keys.where((key) => key != 'last').cast<String?>().firstWhere((key) => key != null, orElse: () => null);
    if (key == null) throw StateError('Kraken candle data is empty.');
    return _rows(result[key], (row) => MarketCandle(
      time: _time(row[0], seconds: true), open: _n(row[1]), high: _n(row[2]),
      low: _n(row[3]), close: _n(row[4]), volume: _n(row[6]),
    ));
  }

  Future<List<MarketCandle>> _coinbase(String symbol, String interval, int limit) async {
    final pair = _quoteSeparated(symbol);
    final granularity = _coinbaseIntervals[interval];
    if (granularity == null) throw UnsupportedError('تایم‌فریم در Coinbase پشتیبانی نمی‌شود.');
    final end = DateTime.now().toUtc();
    final start = end.subtract(Duration(seconds: granularity * limit));
    final data = await _get(Uri.https('api.exchange.coinbase.com', '/products/$pair/candles', {
      'granularity': granularity.toString(),
      'start': start.toIso8601String(), 'end': end.toIso8601String(),
    }));
    return _rows(data, (row) => MarketCandle(
      time: _time(row[0], seconds: true), low: _n(row[1]), high: _n(row[2]),
      open: _n(row[3]), close: _n(row[4]), volume: _n(row[5]),
    ));
  }

  Future<List<MarketCandle>> _lbank(String symbol, String interval, bool futures, int limit) async {
    final timestampNs = (DateTime.now().microsecondsSinceEpoch * 1000).toString();
    final data = await _post(
      Uri.parse('https://openapi.lbank.com/api/v3/market/kline'),
      {
        'category': futures ? 'linear' : 'spot',
        'symbol': symbol,
        'interval': _lbankIntervals[interval] ?? interval,
        'limit': limit,
      },
      headers: {'ex-timestamp': timestampNs},
    );
    if (data is! Map || data['code']?.toString() != '200') {
      throw Exception('LBank: ${data is Map ? (data['message'] ?? data['msg']) : 'پاسخ نامعتبر'}');
    }
    final rows = data['data'];
    return _rows(rows, (row) {
      if (row is List) {
        return MarketCandle(time: _time(row[0]), open: _n(row[1]), high: _n(row[2]),
          low: _n(row[3]), close: _n(row[4]), volume: _n(row[5]));
      }
      return MarketCandle(
        time: _time(row['timestamp'] ?? row['time']),
        open: _n(row['open']), high: _n(row['high']), low: _n(row['low']),
        close: _n(row['close']), volume: _n(row['qty'] ?? row['volume']),
      );
    });
  }

  int _intervalSeconds(String interval) {
    const values = {'1m':60, '5m':300, '15m':900, '30m':1800,
      '1h':3600, '4h':14400, '1d':86400, '1w':604800, '1M':2592000};
    return values[interval] ?? 900;
  }

  void dispose() => _client.close();
}
