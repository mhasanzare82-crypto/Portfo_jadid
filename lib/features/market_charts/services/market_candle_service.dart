import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/market_candle.dart';

class MarketCandleService {
  MarketCandleService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const Map<String, String> _lbankIntervals = {
    '1m':'1m','5m':'5m','15m':'15m','30m':'30m','1h':'1h',
    '4h':'4h','1d':'1d','1w':'1w','1M':'1o',
  };
  static const Map<String, String> _kucoinIntervals = {
    '1m':'1min','5m':'5min','15m':'15min','30m':'30min',
    '1h':'1hour','4h':'4hour','1d':'1day','1w':'1week','1M':'1month',
  };
  static const Map<String, int> _coinbaseIntervals = {
    '1m':60,'5m':300,'15m':900,'1h':3600,'1d':86400,
  };
  static const Map<String, int> _krakenIntervals = {
    '1m':1,'5m':5,'15m':15,'30m':30,'1h':60,'4h':240,'1d':1440,'1w':10080,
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
    final futures = marketType == 'futures';
    if (futures && const {'KuCoin','Kraken','Coinbase'}.contains(exchange)) {
      throw UnsupportedError('در این نسخه API عمومی کندل فیوچرز این صرافی در دسترس نیست؛ بازار اسپات را انتخاب کن.');
    }
    switch (exchange) {
      case 'Binance': return _binance(normalized, interval, futures, limit);
      case 'Bybit': return _bybit(normalized, interval, futures, limit);
      case 'OKX': return _okx(normalized, interval, futures, limit);
      case 'Bitget': return _bitget(normalized, interval, futures, limit);
      case 'KuCoin': return _kucoin(normalized, interval, limit);
      case 'Kraken': return _kraken(normalized, interval);
      case 'Coinbase': return _coinbase(normalized, interval, limit);
      case 'LBank': return _lbank(normalized, interval, futures, limit);
      default: throw ArgumentError('صرافی پشتیبانی نمی‌شود: $exchange');
    }
  }

  String _normalizeSymbol(String value) => value.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  String _pair(String symbol) {
    for (final quote in ['USDT','USDC','USD','BTC','ETH','EUR']) {
      if (symbol.endsWith(quote) && symbol.length > quote.length) {
        return '${symbol.substring(0, symbol.length-quote.length)}-$quote';
      }
    }
    throw ArgumentError('نماد باید شامل ارز مظنه باشد؛ مانند BTCUSDT.');
  }

  Future<dynamic> _get(Uri uri) async {
    final response = await _client.get(uri, headers: const {'Accept':'application/json','User-Agent':'PortfoJadid/1.0'})
        .timeout(const Duration(seconds: 25));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('HTTP ${response.statusCode}: ${response.body.substring(0,response.body.length.clamp(0,180).toInt())}');
    }
    return jsonDecode(response.body);
  }

  Future<dynamic> _post(Uri uri, Map<String,dynamic> body, {Map<String,String> headers=const {}}) async {
    final response = await _client.post(uri, headers: {
      'Accept':'application/json','Content-Type':'application/json','User-Agent':'PortfoJadid/1.0',...headers,
    }, body: jsonEncode(body)).timeout(const Duration(seconds: 25));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('HTTP ${response.statusCode}: ${response.body.substring(0,response.body.length.clamp(0,180).toInt())}');
    }
    return jsonDecode(response.body);
  }

  double _n(dynamic value) {
    final result = value is num ? value.toDouble() : double.tryParse(value?.toString() ?? '');
    if (result == null || !result.isFinite) throw FormatException('Invalid candle value: $value');
    return result;
  }

  DateTime _time(dynamic value, {bool seconds=false}) {
    final n = value is num ? value.toInt() : int.parse(value.toString());
    return DateTime.fromMillisecondsSinceEpoch(seconds ? n*1000 : n, isUtc:true);
  }

  List<MarketCandle> _rows(dynamic rows, MarketCandle Function(dynamic) parse) {
    if (rows is! List) throw const FormatException('پاسخ کندل‌ها معتبر نیست.');
    final output=<MarketCandle>[];
    for(final row in rows){try{output.add(parse(row));}catch(_){/* skip malformed rows */}}
    output.sort((a,b)=>a.time.compareTo(b.time));
    if(output.isEmpty) throw StateError('صرافی هیچ کندل معتبری برنگرداند.');
    return output;
  }

  Future<List<MarketCandle>> _binance(String symbol,String interval,bool futures,int limit) async {
    final endpoint=futures?'https://fapi.binance.com/fapi/v1/klines':'https://api.binance.com/api/v3/klines';
    final data=await _get(Uri.parse(endpoint).replace(queryParameters:{'symbol':symbol,'interval':interval,'limit':'$limit'}));
    return _rows(data,(r)=>MarketCandle(time:_time(r[0]),open:_n(r[1]),high:_n(r[2]),low:_n(r[3]),close:_n(r[4]),volume:_n(r[5])));
  }

  Future<List<MarketCandle>> _bybit(String symbol,String interval,bool futures,int limit) async {
    final data=await _get(Uri.https('api.bybit.com','/v5/market/kline',{
      'category':futures?'linear':'spot','symbol':symbol,'interval':({'1w':'W','1M':'M'}[interval]??interval),'limit':'$limit',
    }));
    if(data is! Map || data['retCode']!=0) throw Exception('Bybit: ${data is Map?data['retMsg']:'پاسخ نامعتبر'}');
    return _rows((data['result'] as Map?)?['list'],(r)=>MarketCandle(
      time:_time(r[0]),open:_n(r[1]),high:_n(r[2]),low:_n(r[3]),close:_n(r[4]),volume:_n(r[5])));
  }

  Future<List<MarketCandle>> _okx(String symbol,String interval,bool futures,int limit) async {
    final pair=_pair(symbol);
    final instrument=futures?'$pair-SWAP':pair;
    final bar={'1h':'1H','4h':'4H','1d':'1D','1w':'1W','1M':'1M'}[interval]??interval;
    final data=await _get(Uri.https('www.okx.com','/api/v5/market/candles',{'instId':instrument,'bar':bar,'limit':'$limit'}));
    if(data is! Map || data['code']?.toString()!='0') throw Exception('OKX: ${data is Map?data['msg']:'پاسخ نامعتبر'}');
    return _rows(data['data'],(r)=>MarketCandle(time:_time(r[0]),open:_n(r[1]),high:_n(r[2]),low:_n(r[3]),close:_n(r[4]),volume:_n(r[5])));
  }

  Future<List<MarketCandle>> _bitget(String symbol,String interval,bool futures,int limit) async {
    if(const {'1w','1M'}.contains(interval)) throw UnsupportedError('Bitget این تایم‌فریم را در API کندل فعلی پشتیبانی نمی‌کند.');
    final bar={'1h':'1H','4h':'4H','1d':'1D'}[interval]??interval;
    final data=await _get(Uri.https('api.bitget.com','/api/v3/market/candles',{
      'category':futures?'USDT-FUTURES':'SPOT','symbol':symbol,'interval':bar,'limit':'$limit','type':'market',
    }));
    if(data is! Map || !const {'00000','0'}.contains(data['code']?.toString())) {
      throw Exception('Bitget: ${data is Map?data['msg']:'پاسخ نامعتبر'}');
    }
    return _rows(data['data'],(r)=>MarketCandle(time:_time(r[0]),open:_n(r[1]),high:_n(r[2]),low:_n(r[3]),close:_n(r[4]),volume:_n(r[5])));
  }

  Future<List<MarketCandle>> _kucoin(String symbol,String interval,int limit) async {
    final type=_kucoinIntervals[interval];
    if(type==null) throw UnsupportedError('تایم‌فریم در KuCoin پشتیبانی نمی‌شود.');
    final now=DateTime.now().toUtc().millisecondsSinceEpoch~/1000;
    final start=now-(_intervalSeconds(interval)*limit);
    final data=await _get(Uri.https('api.kucoin.com','/api/v1/market/candles',{
      'symbol':_pair(symbol),'type':type,'startAt':'$start','endAt':'$now',
    }));
    if(data is! Map || data['code']?.toString()!='200000') throw Exception('KuCoin: ${data is Map?data['msg']:'پاسخ نامعتبر'}');
    return _rows(data['data'],(r)=>MarketCandle(time:_time(r[0],seconds:true),open:_n(r[1]),close:_n(r[2]),high:_n(r[3]),low:_n(r[4]),volume:_n(r[5])));
  }

  Future<List<MarketCandle>> _kraken(String symbol,String interval) async {
    final minutes=_krakenIntervals[interval];
    if(minutes==null) throw UnsupportedError('تایم‌فریم در Kraken پشتیبانی نمی‌شود.');
    var pair=_pair(symbol).split('-');
    if(pair[0]=='BTC') pair[0]='XBT';
    if(pair[1]=='BTC') pair[1]='XBT';
    final data=await _get(Uri.https('api.kraken.com','/0/public/OHLC',{
      'pair':'${pair[0]}${pair[1]}','interval':'$minutes',
    }));
    if(data is! Map) throw const FormatException('Kraken response invalid');
    final errors=data['error'];
    if(errors is List && errors.isNotEmpty) throw Exception('Kraken: ${errors.join(', ')}');
    final result=data['result'];
    if(result is! Map) throw const FormatException('Kraken candles missing');
    final keys=result.keys.where((key)=>key!='last').toList();
    if(keys.isEmpty) throw StateError('Kraken candle data is empty.');
    return _rows(result[keys.first],(r)=>MarketCandle(time:_time(r[0],seconds:true),open:_n(r[1]),high:_n(r[2]),low:_n(r[3]),close:_n(r[4]),volume:_n(r[6])));
  }

  Future<List<MarketCandle>> _coinbase(String symbol,String interval,int limit) async {
    final granularity=_coinbaseIntervals[interval];
    if(granularity==null) throw UnsupportedError('تایم‌فریم در Coinbase پشتیبانی نمی‌شود.');
    final end=DateTime.now().toUtc();
    final start=end.subtract(Duration(seconds:granularity*limit));
    final data=await _get(Uri.https('api.exchange.coinbase.com','/products/${_pair(symbol)}/candles',{
      'granularity':'$granularity','start':start.toIso8601String(),'end':end.toIso8601String(),
    }));
    return _rows(data,(r)=>MarketCandle(time:_time(r[0],seconds:true),low:_n(r[1]),high:_n(r[2]),open:_n(r[3]),close:_n(r[4]),volume:_n(r[5])));
  }

  Future<List<MarketCandle>> _lbank(String symbol,String interval,bool futures,int limit) async {
    final ts=(DateTime.now().microsecondsSinceEpoch*1000).toString();
    final data=await _post(Uri.parse('https://openapi.lbank.com/api/v3/market/kline'),{
      'category':futures?'linear':'spot','symbol':symbol,
      'interval':_lbankIntervals[interval]??interval,'limit':limit,
    },headers:{'ex-timestamp':ts});
    if(data is! Map || data['code']?.toString()!='200') {
      throw Exception('LBank: ${data is Map?(data['message']??data['msg']):'پاسخ نامعتبر'}');
    }
    final payload = data['data'];
    final rows = payload is Map ? (payload['list'] ?? payload['data']) : payload;
    return _rows(rows,(r){
      if(r is List) return MarketCandle(time:_time(r[0]),open:_n(r[1]),high:_n(r[2]),low:_n(r[3]),close:_n(r[4]),volume:_n(r[5]));
      return MarketCandle(time:_time(r['timestamp']??r['time']),open:_n(r['open']),high:_n(r['high']),low:_n(r['low']),close:_n(r['close']),volume:_n(r['qty']??r['volume']));
    });
  }

  int _intervalSeconds(String value)=>const {'1m':60,'5m':300,'15m':900,'30m':1800,'1h':3600,'4h':14400,'1d':86400,'1w':604800,'1M':2592000}[value]??900;
  void dispose()=>_client.close();
}
