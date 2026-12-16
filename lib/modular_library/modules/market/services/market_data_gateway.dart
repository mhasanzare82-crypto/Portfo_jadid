import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import 'package:portfo_azar/database/app_database.dart';
import '../models/market_quote.dart';
import '../providers/market_provider_adapters.dart';
import 'lbank_market_service.dart';

class MarketProviderStatus {
  final bool enabled;
  final bool loading;
  final int quoteCount;
  final DateTime? lastSuccessAt;
  final String? error;

  const MarketProviderStatus({
    this.enabled = true,
    this.loading = false,
    this.quoteCount = 0,
    this.lastSuccessAt,
    this.error,
  });

  MarketProviderStatus copyWith({
    bool? enabled,
    bool? loading,
    int? quoteCount,
    DateTime? lastSuccessAt,
    String? error,
    bool clearError = false,
  }) => MarketProviderStatus(
    enabled: enabled ?? this.enabled,
    loading: loading ?? this.loading,
    quoteCount: quoteCount ?? this.quoteCount,
    lastSuccessAt: lastSuccessAt ?? this.lastSuccessAt,
    error: clearError ? null : (error ?? this.error),
  );
}

class MarketDataGateway extends ChangeNotifier {
  MarketDataGateway._();
  static final MarketDataGateway instance = MarketDataGateway._();

  final List<MarketProviderAdapter> _providers = createMarketProviderAdapters();
  final Map<String, List<MarketQuote>> _quotesByProvider = {};
  final Map<String, MarketProviderStatus> _statuses = {};
  final Map<String, bool> _enabled = {};
  final Map<String, String> _apiKeys = {};
  Timer? _timer;
  bool _initialized = false;
  bool _refreshing = false;
  bool _lbankListenerAttached = false;
  int _refreshIntervalSeconds = 30;

  List<MarketProviderAdapter> get providers => List.unmodifiable(_providers);
  Map<String, MarketProviderStatus> get statuses => Map.unmodifiable(_statuses);
  Map<String, List<MarketQuote>> get quotesByProvider =>
      Map.unmodifiable(_quotesByProvider);
  int get refreshIntervalSeconds => _refreshIntervalSeconds;
  bool get isRefreshing => _refreshing;

  List<MarketQuote> get allQuotes => _quotesByProvider.values
      .expand((items) => items)
      .toList(growable: false);

  List<MarketQuote> quotesFor(String providerId) =>
      List.unmodifiable(_quotesByProvider[providerId] ?? const []);

  List<MarketQuote> search(String value) {
    final query = value.trim().toUpperCase();
    final rows = allQuotes;
    if (query.isEmpty) return rows;
    return rows.where((q) =>
      q.symbol.contains(query) ||
      q.baseAsset.contains(query) ||
      q.quoteAsset.contains(query)).toList();
  }

  MarketQuote? quoteForSymbol(String symbol, {String? providerId}) {
    final normalized = symbol.trim().toUpperCase().replaceAll('/', '').replaceAll('-', '');
    final candidates = allQuotes.where((q) =>
      (providerId == null || q.providerId == providerId) &&
      (q.symbol == normalized || q.baseAsset == normalized));
    return candidates.isEmpty ? null : candidates.first;
  }

  bool isEnabled(String id) => _enabled[id] ?? true;
  String apiKeyFor(String id) => _apiKeys[id] ?? '';

  Future<void> initialize({bool startPolling = true}) async {
    if (_initialized) {
      if (startPolling) _scheduleNext();
      return;
    }
    await _loadSettings();
    for (final provider in _providers) {
      _statuses[provider.id] = MarketProviderStatus(enabled: isEnabled(provider.id));
    }
    _initialized = true;
    if (!_lbankListenerAttached) {
      LBankMarketService.instance.addListener(_syncLbankQuotes);
      _lbankListenerAttached = true;
    }
    notifyListeners();
    if (startPolling) {
      unawaited(refreshAll());
      _scheduleNext();
    }
  }

  Future<void> _loadSettings() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'app_settings',
      columns: ['setting_value'],
      where: 'setting_key = ?',
      whereArgs: const ['market_data_gateway'],
      limit: 1,
    );
    if (rows.isEmpty) return;
    try {
      final data = jsonDecode(rows.first['setting_value'] as String);
      if (data is! Map) return;
      final enabled = data['enabled'];
      if (enabled is Map) {
        for (final entry in enabled.entries) {
          _enabled[entry.key.toString()] = entry.value == true;
        }
      }
      final keys = data['apiKeys'];
      if (keys is Map) {
        for (final entry in keys.entries) {
          final value = entry.value?.toString() ?? '';
          if (value.isNotEmpty) _apiKeys[entry.key.toString()] = value;
        }
      }
      final interval = int.tryParse(data['refreshIntervalSeconds']?.toString() ?? '');
      if (interval != null) _refreshIntervalSeconds = interval.clamp(5, 3600).toInt();
    } catch (_) {
      // Invalid saved settings are ignored; provider defaults remain usable.
    }
  }

  Future<void> _saveSettings() async {
    final db = await AppDatabase.instance.database;
    final value = jsonEncode({
      'enabled': _enabled,
      'apiKeys': _apiKeys,
      'refreshIntervalSeconds': _refreshIntervalSeconds,
    });
    await db.insert(
      'app_settings',
      {'setting_key': 'market_data_gateway', 'setting_value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> setProviderEnabled(String id, bool value) async {
    _enabled[id] = value;
    final current = _statuses[id] ?? const MarketProviderStatus();
    _statuses[id] = current.copyWith(enabled: value, clearError: true);
    await _saveSettings();
    notifyListeners();
    if (value) {
      await refreshProvider(id);
    } else {
      _quotesByProvider.remove(id);
    }
    notifyListeners();
  }

  Future<void> setApiKey(String id, String value) async {
    if (value.trim().isEmpty) {
      _apiKeys.remove(id);
    } else {
      _apiKeys[id] = value.trim();
    }
    await _saveSettings();
  }

  void pausePolling() {
    _timer?.cancel();
    _timer = null;
  }

  void resumePolling() {
    _scheduleNext();
  }

  Future<void> setRefreshInterval(int seconds) async {
    _refreshIntervalSeconds = seconds.clamp(5, 3600).toInt();
    await _saveSettings();
    _scheduleNext();
    notifyListeners();
  }

  void _syncLbankQuotes() {
    if (!isEnabled('lbank')) return;
    final adapters = _providers.whereType<LBankAdapter>();
    if (adapters.isEmpty) return;
    final quotes = adapters.first.snapshot();
    if (quotes.isEmpty) return;
    _quotesByProvider['lbank'] = quotes;
    final old = _statuses['lbank'] ?? const MarketProviderStatus();
    _statuses['lbank'] = old.copyWith(
      enabled: true,
      loading: false,
      quoteCount: quotes.length,
      lastSuccessAt: DateTime.now(),
      clearError: true,
    );
    notifyListeners();
  }

  bool _isTransient(Object error) {
    final message = error.toString().toLowerCase();
    return message.contains('timeout') ||
        message.contains('socket') ||
        message.contains('connection') ||
        message.contains('http 429') ||
        RegExp(r'http 5\d\d').hasMatch(message);
  }

  Future<List<MarketQuote>> _fetchWithRetry(MarketProviderAdapter provider) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        return await provider.fetch(apiKey: apiKeyFor(provider.id))
            .timeout(const Duration(seconds: 55));
      } catch (error) {
        if (attempt == 0 && _isTransient(error)) {
          await Future<void>.delayed(const Duration(seconds: 2));
          continue;
        }
        rethrow;
      }
    }
    throw StateError('Provider retry loop ended unexpectedly: ${provider.id}');
  }

  Future<void> refreshProvider(String id) async {
    final matches = _providers.where((p) => p.id == id);
    final provider = matches.isEmpty ? null : matches.first;
    if (provider == null || !isEnabled(id)) return;
    final old = _statuses[id] ?? const MarketProviderStatus();
    _statuses[id] = old.copyWith(loading: true, clearError: true);
    notifyListeners();
    try {
      final quotes = await _fetchWithRetry(provider);
      if (!isEnabled(id)) return;
      _quotesByProvider[id] = quotes;
      _statuses[id] = old.copyWith(
        enabled: true,
        loading: false,
        quoteCount: quotes.length,
        lastSuccessAt: DateTime.now(),
        clearError: true,
      );
    } catch (error) {
      if (!isEnabled(id)) return;
      _statuses[id] = old.copyWith(
        enabled: true,
        loading: false,
        error: error.toString(),
      );
    }
    notifyListeners();
  }

  Future<void> refreshAll() async {
    if (_refreshing) return;
    _refreshing = true;
    notifyListeners();
    try {
      await Future.wait(_providers.where((p) => isEnabled(p.id))
          .map((p) => refreshProvider(p.id)));
    } finally {
      _refreshing = false;
      notifyListeners();
    }
  }

  void _scheduleNext() {
    _timer?.cancel();
    _timer = Timer(Duration(seconds: _refreshIntervalSeconds), () async {
      await refreshAll();
      _scheduleNext();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (_lbankListenerAttached) {
      LBankMarketService.instance.removeListener(_syncLbankQuotes);
      _lbankListenerAttached = false;
    }
    super.dispose();
  }
}
