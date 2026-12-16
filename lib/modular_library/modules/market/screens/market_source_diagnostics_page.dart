import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../providers/market_provider_adapters.dart';
import '../services/market_data_gateway.dart';
import '../services/lbank_market_service.dart';

class MarketSourceDiagnosticsPage extends StatefulWidget {
  const MarketSourceDiagnosticsPage({super.key});

  @override
  State<MarketSourceDiagnosticsPage> createState() => _MarketSourceDiagnosticsPageState();
}

class _MarketSourceDiagnosticsPageState extends State<MarketSourceDiagnosticsPage> {
  final _gateway = MarketDataGateway.instance;
  final List<Map<String, dynamic>> _results = [];
  bool _running = false;
  int _completed = 0;
  DateTime? _startedAt;
  DateTime? _finishedAt;

  static const Map<String, List<String>> _endpoints = {
    'biquote': ['https://biquote.io/api/active', 'https://biquote.io/api/latest'],
    'lbank': ['https://openapi.lbank.com/api/v3/market/tickers-full', 'wss://openapi.lbank.com/wss/openapi/public'],
    'coinmarketcap': ['https://pro-api.coinmarketcap.com/public-api/v3/cryptocurrency/listings/latest', 'https://pro-api.coinmarketcap.com/v1/cryptocurrency/listings/latest'],
    'binance': ['https://api.binance.com/api/v3/ticker/24hr', 'https://fapi.binance.com/fapi/v1/ticker/24hr'],
    'bybit': ['https://api.bybit.com/v5/market/tickers?category=spot', 'https://api.bybit.com/v5/market/tickers?category=linear'],
    'okx': ['https://www.okx.com/api/v5/market/tickers?instType=SPOT', 'https://www.okx.com/api/v5/market/tickers?instType=SWAP'],
    'kraken': ['https://api.kraken.com/0/public/AssetPairs', 'https://api.kraken.com/0/public/Ticker'],
    'coinbase': ['https://api.exchange.coinbase.com/products', 'https://api.exchange.coinbase.com/products/{id}/ticker'],
    'coingecko': ['https://api.coingecko.com/api/v3/coins/markets'],
    'coinpaprika': ['https://api.coinpaprika.com/v1/tickers?quotes=USD'],
    'cryptocompare': ['https://min-api.cryptocompare.com/data/top/mktcapfull?limit=1000&tsym=USD'],
  };

  Future<void> _runDiagnostics() async {
    if (_running) return;
    await _gateway.initialize(startPolling: false);
    setState(() {
      _running = true;
      _completed = 0;
      _results.clear();
      _startedAt = DateTime.now().toUtc();
      _finishedAt = null;
    });

    // Pause periodic polling so diagnostic requests do not overlap normal refreshes.
    _gateway.pausePolling();
    try {
      // Sequential execution avoids creating an artificial rate-limit spike.
      for (final provider in _gateway.providers) {
        final result = await _testProvider(provider);
        if (!mounted) return;
        setState(() {
          _results.add(result);
          _completed++;
        });
      }
    } finally {
      _gateway.resumePolling();
      if (mounted) {
        setState(() {
          _running = false;
          _finishedAt = DateTime.now().toUtc();
        });
      }
    }
  }

  List<Map<String, dynamic>> _requestLogFor(MarketProviderAdapter provider) {
    final raw = provider is HttpMarketProviderAdapter
        ? provider.requestDiagnostics
        : provider.id == 'lbank' && LBankMarketService.instance.lastRestDiagnostic != null
            ? [LBankMarketService.instance.lastRestDiagnostic!]
            : const <Map<String, dynamic>>[];
    return raw.map((request) => request.map((key, value) => MapEntry(
      key,
      value is String ? _redact(value, _gateway.apiKeyFor(provider.id)) : value,
    ))).toList();
  }

  Future<Map<String, dynamic>> _testProvider(MarketProviderAdapter provider) async {
    final watch = Stopwatch()..start();
    final started = DateTime.now().toUtc();
    if (provider is HttpMarketProviderAdapter) provider.clearRequestDiagnostics();
    try {
      if (provider.id == 'lbank') {
        final lbank = LBankMarketService.instance;
        await lbank.initialize(forceRefresh: true);
        if (lbank.lastError != null) throw StateError(lbank.lastError!);
      }
      final quotes = await provider.fetch(apiKey: _gateway.apiKeyFor(provider.id))
          .timeout(const Duration(seconds: 65));
      watch.stop();
      final missingTimestamp = quotes.where((q) => q.updatedAt == null).length;
      final invalidTimestamp = quotes.where((q) =>
        q.updatedAt != null &&
        (q.updatedAt!.isAfter(DateTime.now().toUtc().add(const Duration(minutes: 5))) ||
         q.updatedAt!.isBefore(DateTime.utc(2000)))).length;
      final stage = quotes.isEmpty ? 'empty_data' :
        (invalidTimestamp > 0 ? 'timestamp_invalid' :
         (missingTimestamp == quotes.length ? 'timestamp_missing' :
          (missingTimestamp > 0 ? 'partial_timestamp_missing' : 'success')));
      return {
        'providerId': provider.id,
        'providerName': provider.name,
        'enabledInSettings': _gateway.isEnabled(provider.id),
        'stage': stage,
        'startedAtUtc': started.toIso8601String(),
        'durationMs': watch.elapsedMilliseconds,
        'httpStatus': null,
        'symbolCount': quotes.length,
        'missingTimestampCount': missingTimestamp,
        'invalidTimestampCount': invalidTimestamp,
        'endpoints': _endpoints[provider.id] ?? const [],
        'requests': _requestLogFor(provider),
        'error': quotes.isEmpty ? 'Provider returned zero valid quotes.' : null,
      };
    } catch (error) {
      watch.stop();
      final message = _redact(error.toString(), _gateway.apiKeyFor(provider.id));
      final status = RegExp(r'HTTP\s+(\d{3})', caseSensitive: false).firstMatch(message)?.group(1);
      return {
        'providerId': provider.id,
        'providerName': provider.name,
        'enabledInSettings': _gateway.isEnabled(provider.id),
        'stage': _classifyError(message),
        'startedAtUtc': started.toIso8601String(),
        'durationMs': watch.elapsedMilliseconds,
        'httpStatus': status == null ? null : int.tryParse(status),
        'symbolCount': 0,
        'missingTimestampCount': null,
        'invalidTimestampCount': null,
        'endpoints': _endpoints[provider.id] ?? const [],
        'requests': provider is HttpMarketProviderAdapter ? List<Map<String, dynamic>>.from(provider.requestDiagnostics) : const [],
        'error': message,
      };
    }
  }

  String _redact(String message, String apiKey) {
    var safe = message;
    if (apiKey.trim().isNotEmpty) safe = safe.replaceAll(apiKey.trim(), '[REDACTED_API_KEY]');
    safe = safe.replaceAll(RegExp(r'(authorization|x-cmc_pro_api_key|apikey)\s*[:=]\s*[^,;\s]+', caseSensitive: false), r'$1=[REDACTED]');
    return safe.length > 1600 ? '${safe.substring(0, 1600)}…[TRUNCATED]' : safe;
  }

  String _classifyError(String message) {
    final value = message.toLowerCase();
    if (value.contains('timeout')) return 'timeout';
    if (value.contains('socket') || value.contains('host lookup') ||
        value.contains('connection') || value.contains('failed host')) return 'network_or_dns';
    if (RegExp(r'http\s+\d{3}').hasMatch(value)) return 'http_error';
    if (value.contains('api error') || value.contains('retcode') ||
        value.contains('unauthorized') || value.contains('forbidden')) return 'api_error';
    if (value.contains('format') || value.contains('type') ||
        value.contains('timestamp') || value.contains('parse')) return 'parse_or_schema_error';
    return 'provider_exception';
  }

  Map<String, dynamic> _buildReport() => {
    'reportType': 'PortfoJadidMarketSourceDiagnostics',
    'reportVersion': 1,
    'createdAtUtc': DateTime.now().toUtc().toIso8601String(),
    'startedAtUtc': _startedAt?.toIso8601String(),
    'finishedAtUtc': _finishedAt?.toIso8601String(),
    'totalProviders': _gateway.providers.length,
    'testedProviders': _results.length,
    'summary': {
      'success': _results.where((r) => r['stage'] == 'success').length,
      'failed': _results.where((r) => r['stage'] != 'success').length,
    },
    'providers': _results,
    'privacy': 'API keys, authorization headers, signatures and account secrets are excluded.',
  };

  Future<void> _copyReport() async {
    if (_results.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: const JsonEncoder.withIndent('  ').convert(_buildReport())));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('گزارش عیب‌یابی کپی شد؛ آن را همین‌جا برای من ارسال کن.')),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('آزمایش و عیب‌یابی منابع قیمت')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'این آزمایش هر ۱۱ منبع را جداگانه و به‌ترتیب اجرا می‌کند. در زمان آزمایش، درخواست‌های دوره‌ای درگاه متوقف نمی‌شوند؛ اجرای آزمایش به‌صورت ترتیبی است تا فشار اضافی و خطای محدودیت درخواست ایجاد نشود.',
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _running ? null : _runDiagnostics,
          icon: const Icon(Icons.play_arrow),
          label: Text(_running ? 'در حال آزمایش $_completed از ${_gateway.providers.length}' : 'شروع آزمایش همه منابع'),
        ),
        if (_running) ...[
          const SizedBox(height: 12),
          LinearProgressIndicator(value: _gateway.providers.isEmpty ? null : _completed / _gateway.providers.length),
        ],
        if (_results.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('آزمایش‌شده: ${_results.length} از ${_gateway.providers.length}'),
          OutlinedButton.icon(
            onPressed: _running ? null : _copyReport,
            icon: const Icon(Icons.copy),
            label: const Text('کپی گزارش کامل برای ارسال'),
          ),
          const SizedBox(height: 8),
          ..._results.map((result) {
            final ok = result['stage'] == 'success';
            return Card(
              child: ExpansionTile(
                leading: Icon(ok ? Icons.check_circle : Icons.error_outline, color: ok ? Colors.green : Colors.red),
                title: Text(result['providerName']?.toString() ?? ''),
                subtitle: Text(
                  '${result['stage']} · ${result['durationMs']} ms · ${result['symbolCount']} نماد',
                ),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  _detail('مرحله', result['stage']),
                  _detail('کد HTTP', result['httpStatus']?.toString() ?? 'ثبت نشده / قابل استخراج نبود'),
                  _detail('تعداد نماد', result['symbolCount']?.toString()),
                  _detail('تایم‌استمپ خالی', result['missingTimestampCount']?.toString()),
                  _detail('تایم‌استمپ نامعتبر', result['invalidTimestampCount']?.toString()),
                  if (result['error'] != null) _detail('خطا', result['error'].toString()),
                  if ((result['requests'] as List).isNotEmpty) ...[
                    const SizedBox(height: 6),
                    const Align(alignment: Alignment.centerRight, child: Text('جزئیات تک‌تک درخواست‌ها')),
                    ...((result['requests'] as List).map((request) => _detail(
                      '${request['method']} · HTTP ${request['httpStatus'] ?? '—'} · ${request['durationMs']} ms',
                      '${request['url']}\\n${request['transportError'] ?? request['decodeError'] ?? ''}',
                    ))),
                  ],
                  const SizedBox(height: 6),
                  const Text('نشانی‌های API مورد استفاده در پیاده‌سازی:'),
                  ...((result['endpoints'] as List).map((e) => SelectableText(e.toString()))),
                ],
              ),
            );
          }),
        ],
      ],
    ),
  );

  Widget _detail(String label, String? value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Align(alignment: Alignment.centerRight, child: Text('$label: ${value ?? '—'}')),
  );
}
