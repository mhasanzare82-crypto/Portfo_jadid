import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class LBankKline {
  const LBankKline({
    required this.time,
    required this.open,
    required this.high,
    required this.low,
    required this.close,
    required this.volume,
  });

  final DateTime time;
  final double open;
  final double high;
  final double low;
  final double close;
  final double volume;

  factory LBankKline.fromRest(Map<String, dynamic> json) {
    return LBankKline(
      time: DateTime.fromMillisecondsSinceEpoch(
        int.parse(json['timestamp'].toString()),
        isUtc: true,
      ),
      open: double.parse(json['open'].toString()),
      high: double.parse(json['high'].toString()),
      low: double.parse(json['low'].toString()),
      close: double.parse(json['close'].toString()),
      volume: double.tryParse((json['qty'] ?? '0').toString()) ?? 0,
    );
  }

  factory LBankKline.fromWebSocket(Map<String, dynamic> json) {
    return LBankKline(
      time: DateTime.fromMillisecondsSinceEpoch(
        (json['t'] as num).toInt(),
        isUtc: true,
      ),
      open: double.parse(json['o'].toString()),
      high: double.parse(json['h'].toString()),
      low: double.parse(json['l'].toString()),
      close: double.parse(json['c'].toString()),
      volume: double.tryParse((json['v'] ?? '0').toString()) ?? 0,
    );
  }
}

/// Public, read-only LBank linear-futures K-line feed.
/// REST supplies history; the public WebSocket updates the active candle.
class LBankKlineService {
  static const String _restUrl =
      'https://openapi.lbank.com/api/v3/market/kline';
  static const String _socketUrl =
      'wss://openapi.lbank.com/wss/openapi/public';

  final StreamController<List<LBankKline>> _controller =
      StreamController<List<LBankKline>>.broadcast();

  final Map<int, LBankKline> _candles = <int, LBankKline>{};

  WebSocket? _socket;
  StreamSubscription<dynamic>? _socketSubscription;
  Timer? _heartbeat;
  Timer? _reconnect;
  bool _disposed = false;
  bool _connecting = false;
  String _symbol = 'GOLDUSDT';
  String _interval = '1m';
  int _generation = 0;

  Stream<List<LBankKline>> get candlesStream => _controller.stream;

  Future<void> connect({
    required String symbol,
    required String interval,
  }) async {
    if (_disposed) return;
    final normalized = symbol.trim().toUpperCase();
    if (normalized.isEmpty) return;

    _generation++;
    final generation = _generation;
    _symbol = normalized;
    _interval = interval;
    _stopSocket();
    _candles.clear();
    _emit();

    await _loadHistory(generation);
    if (_disposed || generation != _generation) return;
    await _openSocket(generation);
  }

  Future<void> _loadHistory(int generation) async {
    // LBank V3 requires the current Unix timestamp in nanoseconds
    // in the ex-timestamp request header (milliseconds are not accepted).
    final requestTimestampNs =
        (DateTime.now().microsecondsSinceEpoch * 1000).toString();

    final response = await http.post(
      Uri.parse(_restUrl),
      headers: {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        'ex-timestamp': requestTimestampNs,
      },
      body: jsonEncode({
        'category': 'linear',
        'symbol': _symbol,
        'interval': _interval,
        'limit': 300,
      }),
    ).timeout(const Duration(seconds: 20));

    if (_disposed || generation != _generation) return;
    if (response.statusCode != 200) {
      throw HttpException(
        'LBank K-Line HTTP ${response.statusCode}: ${response.body}',
      );
    }

    final root = jsonDecode(response.body);
    if (root is! Map) {
      throw const FormatException('پاسخ نامعتبر از سرویس کندل LBank');
    }
    if (root['code'].toString() != '200') {
      throw FormatException(
        'LBank K-Line: ${root['message'] ?? root['code']}',
      );
    }

    final data = root['data'];
    final rawList = data is Map ? data['list'] : data;
    if (rawList is! List) {
      throw const FormatException('فهرست کندل‌ها در پاسخ LBank پیدا نشد');
    }

    for (final item in rawList) {
      if (item is! Map) continue;
      try {
        final candle = LBankKline.fromRest(
          Map<String, dynamic>.from(item),
        );
        _candles[candle.time.millisecondsSinceEpoch] = candle;
      } catch (error) {
        debugPrint('LBank REST candle parse error: $error');
      }
    }
    _emit();
  }

  Future<void> _openSocket(int generation) async {
    if (_disposed || generation != _generation || _connecting) return;
    _connecting = true;
    try {
      final socket = await WebSocket.connect(_socketUrl)
          .timeout(const Duration(seconds: 15));
      if (_disposed || generation != _generation) {
        await socket.close();
        return;
      }

      _socket = socket;
      socket.add(jsonEncode({
        'op': 'sub',
        'ts': DateTime.now().millisecondsSinceEpoch,
        'tid': 'flutter-kline-${generation}',
        'tps': [
          {
            't': 'kline',
            'ch': 'linear',
            'p': {
              'pairs': [_symbol],
              'pd': _interval,
            },
          }
        ],
      }));

      _heartbeat?.cancel();
      _heartbeat = Timer.periodic(const Duration(seconds: 20), (_) {
        if (_socket == socket && socket.readyState == WebSocket.open) {
          socket.add(jsonEncode({
            'op': 'ping',
            'ts': DateTime.now().millisecondsSinceEpoch,
          }));
        }
      });

      _socketSubscription = socket.listen(
        _handleSocketMessage,
        onError: (Object error) {
          debugPrint('LBank K-Line WebSocket error: $error');
          _scheduleReconnect(generation);
        },
        onDone: () => _scheduleReconnect(generation),
        cancelOnError: true,
      );
    } catch (error) {
      debugPrint('LBank K-Line WebSocket connect error: $error');
      _scheduleReconnect(generation);
    } finally {
      _connecting = false;
    }
  }

  void _handleSocketMessage(dynamic message) {
    if (_disposed || message is! String) return;
    try {
      final root = jsonDecode(message);
      if (root is! Map) return;

      final operation = root['op']?.toString();
      if (operation == 'ping') {
        _socket?.add(jsonEncode({
          'op': 'pong',
          'ts': root['ts'] ?? DateTime.now().millisecondsSinceEpoch,
        }));
        return;
      }

      final raw = root['data'];
      if (raw is! Map) return;
      final data = Map<String, dynamic>.from(raw);
      if ((data['s'] ?? '').toString().toUpperCase() != _symbol) return;

      final candle = LBankKline.fromWebSocket(data);
      _candles[candle.time.millisecondsSinceEpoch] = candle;
      _trimAndEmit();
    } catch (error) {
      debugPrint('LBank K-Line WebSocket message parse error: $error');
    }
  }

  void _scheduleReconnect(int generation) {
    if (_disposed || generation != _generation) return;
    _heartbeat?.cancel();
    _heartbeat = null;
    _socketSubscription?.cancel();
    _socketSubscription = null;
    _socket = null;
    _reconnect?.cancel();
    _reconnect = Timer(const Duration(seconds: 4), () {
      if (!_disposed && generation == _generation) {
        _openSocket(generation);
      }
    });
  }

  void _trimAndEmit() {
    final keys = _candles.keys.toList()..sort();
    while (keys.length > 500) {
      _candles.remove(keys.removeAt(0));
    }
    _emit();
  }

  void _emit() {
    if (_disposed || _controller.isClosed) return;
    final keys = _candles.keys.toList()..sort();
    _controller.add(
      keys.map((key) => _candles[key]!).toList(growable: false),
    );
  }

  void _stopSocket() {
    _reconnect?.cancel();
    _reconnect = null;
    _heartbeat?.cancel();
    _heartbeat = null;
    _socketSubscription?.cancel();
    _socketSubscription = null;
    final socket = _socket;
    _socket = null;
    if (socket != null) {
      socket.close();
    }
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _generation++;
    _stopSocket();
    await _controller.close();
  }
}
