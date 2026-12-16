import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';

import '../models/lbank_ticker.dart';

enum LBankConnectionState { idle, loading, connecting, live, reconnecting, error }

class LBankMarketService extends ChangeNotifier {
  LBankMarketService._();
  static final LBankMarketService instance = LBankMarketService._();

  static final Uri _tickerUri =
      Uri.parse('https://openapi.lbank.com/api/v3/market/tickers-full');
  static final Uri _socketUri =
      Uri.parse('wss://openapi.lbank.com/wss/openapi/public');

  final Map<String, LBankTicker> _tickers = {};
  List<String> _symbols = [];
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _socketSubscription;
  Timer? _heartbeat;
  Timer? _reconnectTimer;
  bool _disposed = false;
  bool _loading = false;
  Future<void>? _initialization;
  bool _connecting = false;
  int _reconnectAttempt = 0;
  String? _lastError;
  Map<String, dynamic>? _lastRestDiagnostic;
  LBankConnectionState _state = LBankConnectionState.idle;

  Map<String, LBankTicker> get tickers => Map.unmodifiable(_tickers);
  List<String> get symbols => List.unmodifiable(_symbols);
  bool get isLoading => _loading;
  String? get lastError => _lastError;
  Map<String, dynamic>? get lastRestDiagnostic => _lastRestDiagnostic == null ? null : Map.unmodifiable(_lastRestDiagnostic!);
  LBankConnectionState get connectionState => _state;
  bool get isLive => _state == LBankConnectionState.live;

  LBankTicker? tickerFor(String symbol) => _tickers[symbol.trim().toUpperCase()];

  Future<void> initialize({bool forceRefresh = false}) {
    // All screens and the unified gateway share one in-flight REST bootstrap.
    if (_loading && _initialization != null) return _initialization!;
    if (!forceRefresh && _symbols.isNotEmpty) {
      if (_channel == null) _connect();
      return Future<void>.value();
    }
    final future = _initializeInternal();
    _initialization = future;
    return future.whenComplete(() {
      if (identical(_initialization, future)) _initialization = null;
    });
  }

  Future<void> _initializeInternal() async {
    _loading = true;
    _state = LBankConnectionState.loading;
    _lastError = null;
    notifyListeners();
    try {
      await _loadInitialTickers();
      if (_symbols.isEmpty) {
        throw StateError('LBank returned no valid linear futures tickers.');
      }
      _loading = false;
      _lastError = null;
      notifyListeners();
      _connect();
    } catch (error) {
      _loading = false;
      _lastError = error.toString();
      _state = LBankConnectionState.error;
      notifyListeners();
    }
  }

  Future<void> _loadInitialTickers() async {
    // Match signal_trade: one complete linear-futures ticker request.
    // LBank's V3 market endpoint requires a nanosecond ex-timestamp header.
    final timestampNs =
        (DateTime.now().microsecondsSinceEpoch * 1000).toString();
    final watch = Stopwatch()..start();
    try {
      final response = await http.post(
        _tickerUri,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          'ex-timestamp': timestampNs,
        },
        body: jsonEncode({'category': 'linear'}),
      ).timeout(const Duration(seconds: 25));
      watch.stop();
      _lastRestDiagnostic = {
        'method': 'POST',
        'url': _tickerUri.toString(),
        'httpStatus': response.statusCode,
        'durationMs': watch.elapsedMilliseconds,
        'responseBytes': utf8.encode(response.body).length,
      };

      if (response.statusCode != 200) {
        throw Exception('LBank tickers-full HTTP ${response.statusCode}: ${response.body.substring(0, response.body.length.clamp(0, 240).toInt())}');
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Invalid LBank tickers-full response');
      }
      if (decoded['code']?.toString() != '200') {
        final code = decoded['code']?.toString() ?? 'unknown';
        final message = decoded['message']?.toString() ?? 'Unknown API error';
        throw Exception('LBank API error $code: $message');
      }

      final data = decoded['data'];
      final rows = data is Map ? data['list'] : null;
      if (rows is! List) {
        throw const FormatException('LBank tickers-full response has no data.list');
      }

      final nextTickers = <String, LBankTicker>{};
      for (final item in rows.whereType<Map>()) {
        final ticker = LBankTicker.fromRest(Map<String, dynamic>.from(item));
        if (ticker.symbol.isNotEmpty && ticker.lastPrice > 0) {
          nextTickers[ticker.symbol] = ticker;
        }
      }
      if (nextTickers.isEmpty) {
        throw StateError('LBank tickers-full returned no valid futures prices.');
      }

      _tickers
        ..clear()
        ..addAll(nextTickers);
      _symbols = nextTickers.keys.toList()..sort();
    } catch (error) {
      watch.stop();
      _lastRestDiagnostic ??= {
        'method': 'POST',
        'url': _tickerUri.toString(),
        'httpStatus': null,
        'durationMs': watch.elapsedMilliseconds,
        'transportOrParseError': error.toString(),
      };
      _lastRestDiagnostic!['error'] = error.toString();
      rethrow;
    }
  }

  void _connect() {
    if (_disposed || _connecting || _channel != null || _symbols.isEmpty) return;
    _connecting = true;
    _state = _reconnectAttempt == 0
        ? LBankConnectionState.connecting
        : LBankConnectionState.reconnecting;
    notifyListeners();
    try {
      final channel = WebSocketChannel.connect(_socketUri);
      _channel = channel;
      _socketSubscription = channel.stream.listen(
        _handleSocketMessage,
        onError: (Object error) => _handleDisconnect(error),
        onDone: () => _handleDisconnect(null),
        cancelOnError: true,
      );
      channel.ready.then((_) async {
        if (_disposed || !identical(_channel, channel)) return;
        _connecting = false;
        _reconnectAttempt = 0;
        _state = LBankConnectionState.live;
        _lastError = null;
        notifyListeners();
        await _subscribeAll(channel);
        _startHeartbeat(channel);
      }).catchError((Object error) {
        _handleDisconnect(error);
      });
    } catch (error) {
      _connecting = false;
      _handleDisconnect(error);
    }
  }

  Future<void> _subscribeAll(WebSocketChannel channel) async {
    for (var i = 0; i < _symbols.length; i += 30) {
      if (_disposed || !identical(_channel, channel)) return;
      final pairs = _symbols.skip(i).take(30).toList();
      channel.sink.add(jsonEncode({
        'op': 'sub',
        'ts': DateTime.now().millisecondsSinceEpoch,
        'tid': 'linear-tick-${i ~/ 30}',
        'tps': [
          {
            't': 'tick',
            'ch': 'linear',
            'p': {'pairs': pairs},
          }
        ],
      }));
      if (i + 30 < _symbols.length) {
        await Future<void>.delayed(const Duration(milliseconds: 120));
      }
    }
  }

  void _handleSocketMessage(dynamic raw) {
    try {
      final decoded = jsonDecode(raw.toString());
      if (decoded is! Map<String, dynamic>) return;
      final data = decoded['data'];
      if (data is! Map<String, dynamic>) return;
      if (data['op'] == 'pong' || decoded['op'] == 'pong') return;
      final ticker = LBankTicker.fromWebSocket(data);
      if (ticker.symbol.isEmpty || ticker.lastPrice <= 0) return;
      _tickers[ticker.symbol] = ticker;
      notifyListeners();
    } catch (_) {
      // Ignore protocol acknowledgements and malformed frames; the stream stays alive.
    }
  }

  void _startHeartbeat(WebSocketChannel channel) {
    _heartbeat?.cancel();
    _heartbeat = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_disposed || !identical(_channel, channel)) return;
      try {
        channel.sink.add(jsonEncode({
          'op': 'ping',
          'ts': DateTime.now().millisecondsSinceEpoch,
        }));
      } catch (error) {
        _handleDisconnect(error);
      }
    });
  }

  void _handleDisconnect(Object? error) {
    if (_disposed) return;
    _heartbeat?.cancel();
    _heartbeat = null;
    _socketSubscription?.cancel();
    _socketSubscription = null;
    final oldChannel = _channel;
    _channel = null;
    _connecting = false;
    try {
      oldChannel?.sink.close();
    } catch (_) {}
    if (error != null) _lastError = error.toString();
    _state = LBankConnectionState.reconnecting;
    notifyListeners();
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_disposed || _reconnectTimer?.isActive == true) return;
    _reconnectAttempt++;
    final seconds = (2 * _reconnectAttempt).clamp(2, 30).toInt();
    _reconnectTimer = Timer(Duration(seconds: seconds), () {
      _reconnectTimer = null;
      _connect();
    });
  }

  Future<void> refresh() async {
    await initialize(forceRefresh: true);
  }

  @override
  void dispose() {
    _disposed = true;
    _heartbeat?.cancel();
    _reconnectTimer?.cancel();
    _socketSubscription?.cancel();
    _channel?.sink.close();
    super.dispose();
  }
}
