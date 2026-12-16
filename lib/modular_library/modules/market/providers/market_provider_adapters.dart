import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/market_quote.dart';
import '../services/lbank_market_service.dart';

abstract class MarketProviderAdapter {
  String get id;
  String get name;
  Future<List<MarketQuote>> fetch({String? apiKey});
}

abstract class HttpMarketProviderAdapter implements MarketProviderAdapter {
  HttpMarketProviderAdapter({http.Client? client}) : client = client ?? http.Client();
  final http.Client client;
  final List<Map<String, dynamic>> requestDiagnostics = [];

  void clearRequestDiagnostics() => requestDiagnostics.clear();

  Future<dynamic> getJson(String url, {Map<String, String> headers = const {}}) async {
    final watch = Stopwatch()..start();
    var recorded = false;
    try {
      final response = await client.get(Uri.parse(url), headers: {
        'Accept': 'application/json',
        'User-Agent': 'PortfoJadid/1.0',
        ...headers,
      }).timeout(const Duration(seconds: 35));
      watch.stop();
      requestDiagnostics.add({
        'method': 'GET',
        'url': url,
        'httpStatus': response.statusCode,
        'durationMs': watch.elapsedMilliseconds,
        'responseBytes': utf8.encode(response.body).length,
        'contentType': response.headers['content-type'],
      });
      recorded = true;
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('$name HTTP ${response.statusCode}: ${response.body.substring(0, response.body.length.clamp(0, 220).toInt())}');
      }
      dynamic decoded;
      try {
        decoded = jsonDecode(response.body);
      } catch (error) {
        requestDiagnostics.last['decodeError'] = error.toString();
        rethrow;
      }
      if (decoded is Map && decoded['error'] is List && (decoded['error'] as List).isNotEmpty) {
        throw Exception('$name API: ${(decoded['error'] as List).join(', ')}');
      }
      return decoded;
    } catch (error) {
      if (!recorded) {
        watch.stop();
        requestDiagnostics.add({
          'method': 'GET',
          'url': url,
          'httpStatus': null,
          'durationMs': watch.elapsedMilliseconds,
          'transportError': error.toString(),
        });
      }
      rethrow;
    }
  }

  double? number(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    final parsed = double.tryParse(value.toString());
    return parsed != null && parsed.isFinite ? parsed : null;
  }

  DateTime? date(dynamic value) {
    if (value == null) return null;
    if (value is num) {
      final n = value.toInt();
      return DateTime.fromMillisecondsSinceEpoch(n < 100000000000 ? n * 1000 : n, isUtc: true);
    }
    final numeric = int.tryParse(value.toString());
    if (numeric != null) {
      return DateTime.fromMillisecondsSinceEpoch(numeric < 100000000000 ? numeric * 1000 : numeric, isUtc: true);
    }
    return DateTime.tryParse(value.toString())?.toUtc();
  }

  MarketQuote? quote({
    required String symbol,
    required dynamic price,
    required Map<String, dynamic> raw,
    String? quoteAsset,
    String priceKind = 'Last',
    dynamic updatedAt,
    dynamic change1h,
    dynamic change24h,
    dynamic high24h,
    dynamic low24h,
    dynamic volume24h,
    dynamic marketCap,
    dynamic bid,
    dynamic ask,
    dynamic mark,
    dynamic index,
  }) {
    final p = number(price);
    if (symbol.trim().isEmpty || p == null || p <= 0) return null;
    return MarketQuote.fromValues(
      providerId: id,
      providerName: name,
      symbol: symbol,
      quoteAsset: quoteAsset,
      price: p,
      priceKind: priceKind,
      updatedAt: date(updatedAt),
      change1hPct: number(change1h),
      change24hPct: number(change24h),
      high24h: number(high24h),
      low24h: number(low24h),
      volume24h: number(volume24h),
      marketCap: number(marketCap),
      bid: number(bid),
      ask: number(ask),
      markPrice: number(mark),
      indexPrice: number(index),
      raw: raw,
    );
  }
}

class BiQuoteAdapter extends HttpMarketProviderAdapter {
  @override String get id => 'biquote';
  @override String get name => 'BiQuote';

  @override
  Future<List<MarketQuote>> fetch({String? apiKey}) async {
    final active = await getJson('https://biquote.io/api/active');
    final rows = active is List ? active : (active is Map ? (active['data'] ?? active['items'] ?? active['results'] ?? []) : []);
    if (rows is! List || rows.isEmpty) throw Exception('BiQuote returned no active symbols');
    final symbols = rows.whereType<Map>().map((e) => (e['name'] ?? e['symbol'] ?? '').toString()).where((e) => e.isNotEmpty).toSet().toList();
    final output = <MarketQuote>[];
    for (var i = 0; i < symbols.length; i += 80) {
      final batch = symbols.skip(i).take(80);
      final query = batch.map((symbol) => 'symbols=${Uri.encodeQueryComponent(symbol)}').join('&');
      final uri = Uri.parse('https://biquote.io/api/latest?$query');
      final data = await getJson(uri.toString());
      final ticks = data is List ? data : (data is Map ? (data['data'] ?? data['items'] ?? data['ticks'] ?? []) : []);
      if (ticks is! List) continue;
      for (final item in ticks.whereType<Map>()) {
        final row = Map<String, dynamic>.from(item);
        final symbol = (row['symbol'] ?? row['name'] ?? '').toString();
        final bid = number(row['bid']), ask = number(row['ask']);
        final mid = number(row['mid']);
        final last = row['lastPrice'] ?? row['last'];
        final price = mid ?? (bid != null && ask != null && bid > 0 && ask > 0 ? (bid + ask) / 2 : number(last));
        final q = quote(symbol: symbol, price: price, raw: row, quoteAsset: symbol.endsWith('USD') ? 'USD' : null,
          priceKind: mid != null ? 'Mid' : (bid != null && ask != null ? 'Bid/Ask Mid' : 'Last'),
          updatedAt: row['timestamp'] ?? row['lastQuoteAt'], bid: bid, ask: ask);
        if (q != null) output.add(q);
      }
    }
    return output;
  }
}

class LBankAdapter implements MarketProviderAdapter {
  @override String get id => 'lbank';
  @override String get name => 'LBank Futures';

  List<MarketQuote> snapshot() => LBankMarketService.instance.tickers.values
      .where((t) => t.lastPrice > 0)
      .map((t) => MarketQuote.fromValues(
        providerId: id,
        providerName: name,
        symbol: t.symbol,
        quoteAsset: 'USDT',
        price: t.lastPrice,
        priceKind: 'Last',
        updatedAt: t.updatedAt.toUtc(),
        change24hPct: t.change24h == null ? null : t.change24h! * 100,
        high24h: t.high24h,
        low24h: t.low24h,
        volume24h: t.volume24h,
        markPrice: t.markPrice,
        indexPrice: t.indexPrice,
        raw: {'markPrice': t.markPrice, 'indexPrice': t.indexPrice, 'fundingRate': t.fundingRate},
      )).toList();

  @override
  Future<List<MarketQuote>> fetch({String? apiKey}) async {
    final service = LBankMarketService.instance;
    await service.initialize(forceRefresh: service.symbols.isEmpty);
    if (service.symbols.isEmpty) {
      throw Exception(service.lastError ?? 'LBank returned no futures symbols');
    }
    return snapshot();
  }
}

class CoinMarketCapAdapter extends HttpMarketProviderAdapter {
  @override String get id => 'coinmarketcap';
  @override String get name => 'CoinMarketCap';

  @override
  Future<List<MarketQuote>> fetch({String? apiKey}) async {
    final headers = apiKey == null || apiKey.trim().isEmpty ? const <String, String>{} : {'X-CMC_PRO_API_KEY': apiKey.trim()};
    final base = apiKey == null || apiKey.trim().isEmpty ? 'https://pro-api.coinmarketcap.com/public-api/v3/cryptocurrency/listings/latest' : 'https://pro-api.coinmarketcap.com/v1/cryptocurrency/listings/latest';
    final data = await getJson('$base?start=1&limit=5000&convert=USD', headers: headers);
    if (data is! Map || data['data'] is! List) throw Exception('CoinMarketCap returned an invalid listings response');
    final rows = (data['data'] as List).whereType<Map>().toList();
    final counts = <String, int>{};
    for (final row in rows) { final s = (row['symbol'] ?? '').toString().toUpperCase(); if (s.isNotEmpty) counts[s] = (counts[s] ?? 0) + 1; }
    final out = <MarketQuote>[];
    for (final row in rows) {
      final symbol = (row['symbol'] ?? '').toString().toUpperCase();
      final usd = row['quote'] is Map ? (row['quote']['USD'] as Map? ?? {}) : {};
      if (symbol.isEmpty || counts[symbol] != 1) continue;
      final q = quote(symbol: '${symbol}USD', quoteAsset: 'USD', price: usd['price'], raw: Map<String, dynamic>.from(row),
        updatedAt: usd['last_updated'] ?? row['last_updated'], change1h: usd['percent_change_1h'], change24h: usd['percent_change_24h'],
        volume24h: usd['volume_24h'], marketCap: usd['market_cap']);
      if (q != null) out.add(q);
    }
    return out;
  }
}

class BinanceAdapter extends HttpMarketProviderAdapter {
  @override String get id => 'binance';
  @override String get name => 'Binance';

  @override
  Future<List<MarketQuote>> fetch({String? apiKey}) async {
    final urls = [
      'https://api.binance.com/api/v3/ticker/24hr',
      'https://fapi.binance.com/fapi/v1/ticker/24hr',
    ];
    final results = await Future.wait(urls.map((url) async {
      try { return {'data': await getJson(url)}; }
      catch (error) { return {'error': error}; }
    }));
    final out = <MarketQuote>[];
    final errors = <Object>[];
    for (var i = 0; i < results.length; i++) {
      final rows = results[i]['data'];
      if (rows is! List) {
        final error = results[i]['error'];
        if (error != null) errors.add(error as Object);
        continue;
      }
      for (final item in rows.whereType<Map>()) {
        final row = Map<String, dynamic>.from(item);
        final symbol = (row['symbol'] ?? '').toString();
        final q = quote(symbol: symbol, price: row['lastPrice'],
          raw: {...row, 'marketType': i == 0 ? 'spot' : 'futures'},
          quoteAsset: symbol.endsWith('USDT') ? 'USDT' : null,
          priceKind: i == 0 ? 'Spot Last' : 'Futures Last',
          change24h: row['priceChangePercent'], high24h: row['highPrice'], low24h: row['lowPrice'],
          volume24h: row['quoteVolume'], updatedAt: row['closeTime']);
        if (q != null) out.add(q);
      }
    }
    if (out.isEmpty && errors.isNotEmpty) throw Exception(errors.join(' | '));
    return out;
  }
}

class BybitAdapter extends HttpMarketProviderAdapter {
  @override String get id => 'bybit';
  @override String get name => 'Bybit';

  @override
  Future<List<MarketQuote>> fetch({String? apiKey}) async {
    final urls = [
      'https://api.bybit.com/v5/market/tickers?category=spot',
      'https://api.bybit.com/v5/market/tickers?category=linear',
    ];
    final results = await Future.wait(urls.map((url) async {
      try { return {'data': await getJson(url)}; }
      catch (error) { return {'error': error}; }
    }));
    final out = <MarketQuote>[];
    final errors = <Object>[];
    for (var i = 0; i < results.length; i++) {
      final response = results[i]['data'];
      if (response is! Map || response['retCode'] != 0) {
        final error = results[i]['error'] ?? (response is Map ? response['retMsg'] : 'Bybit invalid response');
        errors.add(Exception('Bybit: $error'));
        continue;
      }
      final rows = response['result'] is Map ? response['result']['list'] : null;
      if (rows is! List) continue;
      for (final item in rows.whereType<Map>()) {
        final row = Map<String, dynamic>.from(item);
        final symbol = (row['symbol'] ?? '').toString();
        final q = quote(symbol: symbol, price: row['lastPrice'],
          raw: {...row, 'marketType': i == 0 ? 'spot' : 'linear'},
          quoteAsset: symbol.endsWith('USDT') ? 'USDT' : null,
          priceKind: i == 0 ? 'Spot Last' : 'Linear Last',
          change24h: number(row['price24hPcnt']) == null ? null : number(row['price24hPcnt'])! * 100,
          high24h: row['highPrice24h'], low24h: row['lowPrice24h'], volume24h: row['turnover24h'], updatedAt: row['ts']);
        if (q != null) out.add(q);
      }
    }
    if (out.isEmpty && errors.isNotEmpty) throw Exception(errors.join(' | '));
    return out;
  }
}

class OkxAdapter extends HttpMarketProviderAdapter {
  @override String get id => 'okx';
  @override String get name => 'OKX';

  @override
  Future<List<MarketQuote>> fetch({String? apiKey}) async {
    final urls = [
      'https://www.okx.com/api/v5/market/tickers?instType=SPOT',
      'https://www.okx.com/api/v5/market/tickers?instType=SWAP',
    ];
    final results = await Future.wait(urls.map((url) async {
      try { return {'data': await getJson(url)}; }
      catch (error) { return {'error': error}; }
    }));
    final out = <MarketQuote>[];
    final errors = <Object>[];
    for (var i = 0; i < results.length; i++) {
      final response = results[i]['data'];
      if (response is! Map || response['code'] != '0') {
        final error = results[i]['error'] ?? (response is Map ? response['msg'] : 'OKX invalid response');
        errors.add(Exception('OKX: $error'));
        continue;
      }
      final rows = response['data'];
      if (rows is! List) continue;
      for (final item in rows.whereType<Map>()) {
        final row = Map<String, dynamic>.from(item);
        final instrument = (row['instId'] ?? '').toString();
        final symbol = instrument.replaceAll('-SWAP', '').replaceAll('-', '');
        final q = quote(symbol: symbol, price: row['last'],
          raw: {...row, 'marketType': i == 0 ? 'spot' : 'swap'},
          quoteAsset: symbol.endsWith('USDT') ? 'USDT' : null,
          priceKind: i == 0 ? 'Spot Last' : 'Swap Last',
          high24h: row['high24h'], low24h: row['low24h'], volume24h: row['volCcy24h'], updatedAt: row['ts']);
        if (q != null) out.add(q);
      }
    }
    if (out.isEmpty && errors.isNotEmpty) throw Exception(errors.join(' | '));
    return out;
  }
}

class KrakenAdapter extends HttpMarketProviderAdapter {
  @override String get id => 'kraken';
  @override String get name => 'Kraken';

  @override
  Future<List<MarketQuote>> fetch({String? apiKey}) async {
    final pairsResponse = await getJson('https://api.kraken.com/0/public/AssetPairs');
    final pairs = pairsResponse is Map ? pairsResponse['result'] : null;
    if (pairs is! Map) throw Exception('Kraken returned no asset pairs');
    final keys = pairs.keys.toList();
    final out = <MarketQuote>[];
    for (var i = 0; i < keys.length; i += 40) {
      final batch = keys.skip(i).take(40).join(',');
      final response = await getJson('https://api.kraken.com/0/public/Ticker?pair=$batch');
      final rows = response is Map ? response['result'] : null;
      if (rows is! Map) continue;
      for (final entry in rows.entries) {
        final pair = pairs[entry.key] ?? {};
        final row = Map<String, dynamic>.from(entry.value as Map);
        final alt = (pair['altname'] ?? entry.key).toString().replaceAll('/', '').toUpperCase();
        final last = (row['c'] as List?)?.first;
        final q = quote(symbol: alt, price: last, raw: row, quoteAsset: alt.endsWith('USD') ? 'USD' : null,
          high24h: (row['h'] as List?)?.last, low24h: (row['l'] as List?)?.last,
          volume24h: (row['v'] as List?)?.last, updatedAt: null);
        if (q != null) out.add(q);
      }
    }
    return out;
  }
}

class CoinbaseAdapter extends HttpMarketProviderAdapter {
  @override String get id => 'coinbase';
  @override String get name => 'Coinbase';

  @override
  Future<List<MarketQuote>> fetch({String? apiKey}) async {
    final products = await getJson('https://api.exchange.coinbase.com/products');
    if (products is! List) throw Exception('Coinbase returned no products');
    final ids = products.whereType<Map>()
      .where((p) => p['status'] == 'online' && const ['USD', 'USDT', 'USDC'].contains(p['quote_currency']))
      .map((p) => (p['id'] ?? '').toString()).where((s) => s.isNotEmpty).take(120).toList();
    final out = <MarketQuote>[];
    for (var i = 0; i < ids.length; i += 8) {
      final batch = ids.skip(i).take(8);
      final results = await Future.wait(batch.map((id) async {
        try { return await getJson('https://api.exchange.coinbase.com/products/$id/ticker'); } catch (_) { return null; }
      }));
      for (var j = 0; j < results.length; j++) {
        final row = results[j];
        if (row is! Map) continue;
        final id = ids[i + j];
        final q = quote(symbol: id.replaceAll('-', ''), price: row['price'], raw: Map<String, dynamic>.from(row),
          quoteAsset: id.split('-').last, bid: row['bid'], ask: row['ask'], updatedAt: row['time']);
        if (q != null) out.add(q);
      }
    }
    if (out.isEmpty) throw Exception('Coinbase returned no valid ticker prices');
    return out;
  }
}

class CoinGeckoAdapter extends HttpMarketProviderAdapter {
  @override String get id => 'coingecko';
  @override String get name => 'CoinGecko';

  @override
  Future<List<MarketQuote>> fetch({String? apiKey}) async {
    final headers = apiKey == null || apiKey.trim().isEmpty ? const <String, String>{} : {'x-cg-demo-api-key': apiKey.trim()};
    final host = apiKey == null || apiKey.trim().isEmpty ? 'api.coingecko.com' : 'api.coingecko.com';
    final uri = Uri.https(host, '/api/v3/coins/markets', {'vs_currency':'usd','order':'market_cap_desc','per_page':'250','page':'1','sparkline':'false','price_change_percentage':'1h,24h'});
    final data = await getJson(uri.toString(), headers: headers);
    if (data is! List) throw Exception('CoinGecko returned an invalid market list');
    final out = <MarketQuote>[];
    for (final item in data.whereType<Map>()) {
      final row = Map<String, dynamic>.from(item);
      final symbol = (row['symbol'] ?? '').toString().toUpperCase();
      final q = quote(symbol: '${symbol}USD', price: row['current_price'], raw: row, quoteAsset: 'USD',
        change1h: row['price_change_percentage_1h_in_currency'], change24h: row['price_change_percentage_24h'],
        high24h: row['high_24h'], low24h: row['low_24h'], volume24h: row['total_volume'],
        marketCap: row['market_cap'], updatedAt: row['last_updated']);
      if (q != null) out.add(q);
    }
    return out;
  }
}

class CoinPaprikaAdapter extends HttpMarketProviderAdapter {
  @override String get id => 'coinpaprika';
  @override String get name => 'CoinPaprika';

  @override
  Future<List<MarketQuote>> fetch({String? apiKey}) async {
    final headers = apiKey == null || apiKey.trim().isEmpty ? const <String, String>{} : {'Authorization': 'Bearer ${apiKey.trim()}'};
    final data = await getJson('https://api.coinpaprika.com/v1/tickers?quotes=USD', headers: headers);
    if (data is! List) throw Exception('CoinPaprika returned an invalid ticker list');
    final out = <MarketQuote>[];
    for (final item in data.whereType<Map>()) {
      final row = Map<String, dynamic>.from(item);
      final usd = row['quotes'] is Map ? (row['quotes']['USD'] as Map? ?? {}) : {};
      final symbol = (row['symbol'] ?? '').toString().toUpperCase();
      final q = quote(symbol: '${symbol}USD', price: usd['price'], raw: row, quoteAsset: 'USD',
        change1h: usd['percent_change_1h'], change24h: usd['percent_change_24h'],
        volume24h: usd['volume_24h'], marketCap: usd['market_cap'], updatedAt: row['last_updated']);
      if (q != null) out.add(q);
    }
    return out;
  }
}

class CryptoCompareAdapter extends HttpMarketProviderAdapter {
  @override String get id => 'cryptocompare';
  @override String get name => 'CryptoCompare';

  @override
  Future<List<MarketQuote>> fetch({String? apiKey}) async {
    final headers = apiKey == null || apiKey.trim().isEmpty ? const <String, String>{} : {'authorization': 'Apikey ${apiKey.trim()}'};
    final data = await getJson('https://min-api.cryptocompare.com/data/top/mktcapfull?limit=1000&tsym=USD', headers: headers);
    if (data is! Map || data['Response'] == 'Error') throw Exception('CryptoCompare API: ${data is Map ? data['Message'] : 'invalid response'}');
    final rows = data['Data'];
    if (rows is! List) throw Exception('CryptoCompare returned no ticker data');
    final out = <MarketQuote>[];
    for (final item in rows.whereType<Map>()) {
      final coin = item['CoinInfo'] is Map ? item['CoinInfo'] : {};
      final raw = item['RAW'] is Map ? item['RAW']['USD'] : {};
      final symbol = (coin['Name'] ?? '').toString().toUpperCase();
      final q = quote(symbol: '${symbol}USD', price: raw is Map ? raw['PRICE'] : null, raw: Map<String, dynamic>.from(item), quoteAsset: 'USD',
        change24h: raw is Map ? raw['CHANGEPCT24HOUR'] : null,
        high24h: raw is Map ? raw['HIGH24HOUR'] : null, low24h: raw is Map ? raw['LOW24HOUR'] : null,
        volume24h: raw is Map ? raw['VOLUME24HOURTO'] : null, marketCap: raw is Map ? raw['MKTCAP'] : null,
        updatedAt: raw is Map ? raw['LASTUPDATE'] : null);
      if (q != null) out.add(q);
    }
    return out;
  }
}

List<MarketProviderAdapter> createMarketProviderAdapters() => [
  BiQuoteAdapter(),
  LBankAdapter(),
  CoinMarketCapAdapter(),
  BinanceAdapter(),
  BybitAdapter(),
  OkxAdapter(),
  KrakenAdapter(),
  CoinbaseAdapter(),
  CoinGeckoAdapter(),
  CoinPaprikaAdapter(),
  CryptoCompareAdapter(),
];
