import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';

import '../../../database/app_database.dart';
import '../../../features/market/models/market_quote.dart';
import '../../../features/market/providers/market_provider_adapters.dart';
import '../../../features/market/services/market_data_gateway.dart';
import '../models/market_candle.dart';
import '../services/market_candle_service.dart';

class _CandleRowConfig {
  const _CandleRowConfig({
    required this.id,
    required this.sourceId,
    required this.marketType,
    required this.symbol,
    required this.interval,
    required this.count,
  });

  final String id;
  final String sourceId;
  final String marketType;
  final String symbol;
  final String interval;
  final int count;

  _CandleRowConfig copyWith({
    String? sourceId,
    String? marketType,
    String? symbol,
    String? interval,
    int? count,
  }) => _CandleRowConfig(
    id: id,
    sourceId: sourceId ?? this.sourceId,
    marketType: marketType ?? this.marketType,
    symbol: symbol ?? this.symbol,
    interval: interval ?? this.interval,
    count: count ?? this.count,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'sourceId': sourceId,
    'marketType': marketType,
    'symbol': symbol,
    'interval': interval,
    'count': count,
  };

  factory _CandleRowConfig.fromJson(Map value) => _CandleRowConfig(
    id: value['id']?.toString() ?? DateTime.now().microsecondsSinceEpoch.toString(),
    sourceId: value['sourceId']?.toString() ?? 'binance',
    marketType: value['marketType']?.toString() ?? 'spot',
    symbol: value['symbol']?.toString() ?? 'BTCUSDT',
    interval: value['interval']?.toString() ?? '15m',
    count: (value['count'] as num?)?.toInt() ?? 10,
  );
}

class _CandleRowState {
  const _CandleRowState({
    this.candles = const [],
    this.loading = false,
    this.error,
    this.updatedAt,
  });
  final List<MarketCandle> candles;
  final bool loading;
  final String? error;
  final DateTime? updatedAt;
}

class LatestCandlesPage extends StatefulWidget {
  const LatestCandlesPage({super.key});

  @override
  State<LatestCandlesPage> createState() => _LatestCandlesPageState();
}

class _LatestCandlesPageState extends State<LatestCandlesPage> {
  static const _sourceNames = <String, String>{
    'binance': 'Binance',
    'bybit': 'Bybit',
    'okx': 'OKX',
    'lbank': 'LBank',
    'kraken': 'Kraken',
    'coinbase': 'Coinbase',
  };
  static const _timeframes = <String, String>{
    '1 دقیقه': '1m',
    '5 دقیقه': '5m',
    '15 دقیقه': '15m',
    '30 دقیقه': '30m',
    '1 ساعت': '1h',
    '2 ساعت': '2h',
    '4 ساعت': '4h',
    '1 روز': '1d',
    '1 هفته': '1w',
    '1 ماه': '1M',
  };
  static const _sourceTimeframes = <String, Set<String>>{
    'binance': {'1m','5m','15m','30m','1h','2h','4h','1d','1w','1M'},
    'bybit': {'1m','5m','15m','30m','1h','2h','4h','1d','1w','1M'},
    'okx': {'1m','5m','15m','30m','1h','2h','4h','1d','1w','1M'},
    'lbank': {'1m','5m','15m','30m','1h','4h','1d','1w','1M'},
    'kraken': {'1m','5m','15m','30m','1h','4h','1d','1w'},
    'coinbase': {'1m','5m','15m','1h','1d'},
  };
  static const _futureSources = {'binance', 'bybit', 'okx', 'lbank'};
  static const _counts = [5, 10, 20, 50, 100];

  final _gateway = MarketDataGateway.instance;
  final _candleService = MarketCandleService();
  final Map<String, _CandleRowState> _states = {};
  final Map<String, int> _requestTokens = {};
  List<MarketProviderAdapter> _sources = [];
  List<_CandleRowConfig> _rows = [];
  Timer? _refreshTimer;
  bool _initializing = true;
  String? _initialError;

  @override
  void initState() {
    super.initState();
    _initialize();
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => _refreshAll(silent: true),
    );
  }

  Future<void> _initialize() async {
    try {
      await _gateway.initialize(startPolling: false);
      final sources = _gateway.providers
          .where((provider) => _sourceNames.containsKey(provider.id))
          .where((provider) => _gateway.isEnabled(provider.id))
          .toList()
        ..sort((a, b) => _sourceNames.keys.toList().indexOf(a.id)
            .compareTo(_sourceNames.keys.toList().indexOf(b.id)));
      final db = await AppDatabase.instance.database;
      final saved = await db.query(
        'app_settings',
        columns: ['setting_value'],
        where: 'setting_key = ?',
        whereArgs: const ['latest_candle_rows_v2'],
        limit: 1,
      );
      var rows = <_CandleRowConfig>[];
      if (saved.isNotEmpty) {
        try {
          final decoded = jsonDecode(saved.first['setting_value'] as String);
          if (decoded is List) {
            rows = decoded.whereType<Map>()
                .map(_CandleRowConfig.fromJson).toList();
          }
        } catch (_) {
          rows = [];
        }
      }
      if (rows.isEmpty && sources.isNotEmpty) {
        final source = sources.first.id;
        rows = [
          _CandleRowConfig(
            id: DateTime.now().microsecondsSinceEpoch.toString(),
            sourceId: source,
            marketType: 'spot',
            symbol: 'BTCUSDT',
            interval: '4h',
            count: 10,
          ),
        ];
      }
      rows = rows.where((row) => sources.any((s) => s.id == row.sourceId))
          .map((row) => _normalizeConfig(row, sources)).toList();
      if (!mounted) return;
      setState(() {
        _sources = sources;
        _rows = rows;
        _initializing = false;
      });
      await _saveRows();
      await _refreshAll();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _initializing = false;
        _initialError = error.toString();
      });
    }
  }

  _CandleRowConfig _normalizeConfig(
    _CandleRowConfig row,
    List<MarketProviderAdapter> sources,
  ) {
    final supported = _sourceTimeframes[row.sourceId] ?? const <String>{'15m'};
    return row.copyWith(
      interval: supported.contains(row.interval) ? row.interval : supported.first,
      marketType: row.sourceId == 'lbank'
          ? 'futures'
          : (_futureSources.contains(row.sourceId) ? row.marketType : 'spot'),
      count: row.count.clamp(1, 500).toInt(),
    );
  }

  Future<void> _saveRows() async {
    final db = await AppDatabase.instance.database;
    await db.insert(
      'app_settings',
      {
        'setting_key': 'latest_candle_rows_v2',
        'setting_value': jsonEncode(_rows.map((row) => row.toJson()).toList()),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> _refreshAll({bool silent = false}) async {
    final snapshot = List<_CandleRowConfig>.from(_rows);
    await Future.wait(snapshot.map((row) => _refreshRow(row, silent: silent)));
  }

  Future<void> _refreshRow(_CandleRowConfig row, {bool silent = false}) async {
    final token = (_requestTokens[row.id] ?? 0) + 1;
    _requestTokens[row.id] = token;
    if (mounted) {
      setState(() {
        _states[row.id] = _CandleRowState(
          candles: _states[row.id]?.candles ?? const [],
          loading: !silent,
        );
      });
    }
    try {
      final candles = await _candleService.fetchCandles(
        exchange: _sourceNames[row.sourceId]!,
        symbol: row.symbol,
        interval: row.interval,
        marketType: row.marketType,
        limit: row.count,
      );
      if (!mounted || _requestTokens[row.id] != token ||
          !_rows.any((item) => item.id == row.id)) return;
      setState(() {
        _states[row.id] = _CandleRowState(
          candles: candles.length > row.count
              ? candles.sublist(candles.length - row.count)
              : candles,
          updatedAt: DateTime.now(),
        );
      });
    } catch (error) {
      if (!mounted || _requestTokens[row.id] != token) return;
      setState(() {
        _states[row.id] = _CandleRowState(
          candles: _states[row.id]?.candles ?? const [],
          error: error.toString(),
          updatedAt: _states[row.id]?.updatedAt,
        );
      });
    }
  }

  Future<void> _updateRow(_CandleRowConfig updated) async {
    setState(() {
      _rows = _rows.map((row) => row.id == updated.id ? updated : row).toList();
      _states.remove(updated.id);
    });
    await _saveRows();
    await _refreshRow(updated);
  }

  Future<void> _addRow() async {
    if (_sources.isEmpty) return;
    final source = _sources.first.id;
    final row = _CandleRowConfig(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      sourceId: source,
      marketType: 'spot',
      symbol: 'BTCUSDT',
      interval: '15m',
      count: 10,
    );
    setState(() => _rows = [..._rows, row]);
    await _saveRows();
    await _refreshRow(row);
  }

  Future<void> _chooseCustomCount(_CandleRowConfig row) async {
    final controller = TextEditingController(text: row.count.toString());
    final value = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تعداد کندل‌ها'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(
            hintText: 'مثلاً ۳۰',
            helperText: 'عدد بین ۱ تا ۵۰۰',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () {
              final parsed = int.tryParse(controller.text.trim());
              if (parsed == null || parsed < 1 || parsed > 500) return;
              Navigator.pop(dialogContext, parsed);
            },
            child: const Text('تأیید'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value != null && mounted) {
      await _updateRow(row.copyWith(count: value));
    }
  }

  Future<void> _removeRow(_CandleRowConfig row) async {
    setState(() {
      _rows = _rows.where((item) => item.id != row.id).toList();
      _states.remove(row.id);
      _requestTokens[row.id] = (_requestTokens[row.id] ?? 0) + 1;
    });
    await _saveRows();
  }

  Future<void> _moveRow(int index, int offset) async {
    final target = index + offset;
    if (target < 0 || target >= _rows.length) return;
    setState(() {
      final updated = List<_CandleRowConfig>.from(_rows);
      final item = updated.removeAt(index);
      updated.insert(target, item);
      _rows = updated;
    });
    await _saveRows();
  }

  Future<void> _chooseAsset(_CandleRowConfig row) async {
    final provider = _sources.where((source) => source.id == row.sourceId);
    if (provider.isEmpty) return;
    await _gateway.refreshProvider(row.sourceId);
    if (!mounted) return;
    final quotes = _gateway.quotesFor(row.sourceId)
        .where((quote) => row.marketType == 'futures'
            ? _isFuturesQuote(quote) : !_isFuturesQuote(quote))
        .toList()
      ..sort((a, b) => a.symbol.compareTo(b.symbol));
    final controller = TextEditingController();
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final query = controller.text.trim().toUpperCase();
          final filtered = quotes.where((quote) =>
            quote.symbol.contains(query) ||
            quote.baseAsset.contains(query) ||
            quote.quoteAsset.contains(query)).take(250).toList();
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                16, 16, 16, MediaQuery.of(context).viewInsets.bottom + 12,
              ),
              child: SizedBox(
                height: MediaQuery.of(context).size.height * .72,
                child: Column(children: [
                  TextField(
                    controller: controller,
                    autofocus: true,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'جستجوی نماد',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setSheetState(() {}),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: filtered.isEmpty
                        ? const Center(child: Text('نمادی پیدا نشد.'))
                        : ListView.builder(
                            itemCount: filtered.length,
                            itemBuilder: (_, index) => ListTile(
                              dense: true,
                              title: Text(filtered[index].symbol,
                                  textDirection: TextDirection.ltr),
                              onTap: () => Navigator.pop(
                                sheetContext, filtered[index].symbol,
                              ),
                            ),
                          ),
                  ),
                ]),
              ),
            ),
          );
        },
      ),
    );
    controller.dispose();
    if (selected == null || !mounted) return;
    await _updateRow(row.copyWith(symbol: selected));
  }

  bool _isFuturesQuote(MarketQuote quote) {
    if (quote.providerId == 'lbank') return true;
    final type = quote.raw['marketType']?.toString().toLowerCase();
    return type == 'futures' || type == 'linear' || type == 'swap';
  }

  Future<void> _selectSource(_CandleRowConfig row, String? sourceId) async {
    if (sourceId == null || sourceId == row.sourceId) return;
    final supported = _sourceTimeframes[sourceId]!;
    final updated = row.copyWith(
      sourceId: sourceId,
      marketType: sourceId == 'lbank'
          ? 'futures'
          : (_futureSources.contains(sourceId) ? row.marketType : 'spot'),
      interval: supported.contains(row.interval) ? row.interval : supported.first,
      symbol: 'BTCUSDT',
    );
    await _updateRow(updated);
  }

  String _timeframeLabel(String interval) => _timeframes.entries
      .firstWhere((entry) => entry.value == interval,
          orElse: () => MapEntry(interval, interval)).key;

  String _formatNumber(double value) {
    if (value == 0) return '0';
    final digits = value.abs() >= 1000 ? 2 : (value.abs() >= 1 ? 4 : 8);
    return value.toStringAsFixed(digits)
        .replaceFirst(RegExp(r'(\.\d*?)0+$'), r'$1')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  Widget _buildRow(_CandleRowConfig row, int index) {
    final state = _states[row.id] ?? const _CandleRowState(loading: true);
    final sources = _sources;
    final supported = _sourceTimeframes[row.sourceId] ?? const <String>{};
    final last = state.candles.isEmpty ? null : state.candles.last;
    final isForming = last != null && DateTime.now().toUtc().isBefore(
      last.time.add(Duration(seconds: _intervalSeconds(row.interval))),
    );
    return Card(
      key: ValueKey(row.id),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text(
                '${row.symbol} • ${_timeframeLabel(row.interval)} • ${row.count} کندل',
                style: const TextStyle(fontWeight: FontWeight.w700),
                textDirection: TextDirection.ltr,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            IconButton(
              tooltip: 'به‌روزرسانی این ردیف',
              visualDensity: VisualDensity.compact,
              onPressed: () => _refreshRow(row),
              icon: const Icon(Icons.refresh, size: 19),
            ),
            PopupMenuButton<String>(
              tooltip: 'مدیریت ردیف',
              onSelected: (value) {
                if (value == 'up') _moveRow(index, -1);
                if (value == 'down') _moveRow(index, 1);
                if (value == 'delete') _removeRow(row);
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'up', child: Text('انتقال به بالا')),
                PopupMenuItem(value: 'down', child: Text('انتقال به پایین')),
                PopupMenuItem(value: 'delete', child: Text('حذف ردیف')),
              ],
            ),
          ]),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            value: row.sourceId,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'منبع داده', border: OutlineInputBorder(), isDense: true,
            ),
            items: sources.map((source) => DropdownMenuItem(
              value: source.id, child: Text(source.name),
            )).toList(),
            onChanged: (value) => _selectSource(row, value),
          ),
          const SizedBox(height: 8),
          Row(children: [
            if (_futureSources.contains(row.sourceId)) ...[
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: row.marketType,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'بازار', border: OutlineInputBorder(), isDense: true,
                  ),
                  items: row.sourceId == 'lbank'
                      ? const [
                          DropdownMenuItem(value: 'futures', child: Text('فیوچرز')),
                        ]
                      : const [
                          DropdownMenuItem(value: 'spot', child: Text('اسپات')),
                          DropdownMenuItem(value: 'futures', child: Text('فیوچرز')),
                        ],
                  onChanged: (value) {
                    if (value != null) {
                      _updateRow(row.copyWith(marketType: value, symbol: 'BTCUSDT'));
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _chooseAsset(row),
                icon: const Icon(Icons.search),
                label: Text(row.symbol, overflow: TextOverflow.ellipsis),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                value: row.interval,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'تایم‌فریم', border: OutlineInputBorder(), isDense: true,
                ),
                items: _timeframes.entries
                    .where((entry) => supported.contains(entry.value))
                    .map((entry) => DropdownMenuItem(
                      value: entry.value, child: Text(entry.key),
                    )).toList(),
                onChanged: (value) {
                  if (value != null) _updateRow(row.copyWith(interval: value));
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButtonFormField<int>(
                value: _counts.contains(row.count) ? row.count : 0,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'تعداد کندل', border: OutlineInputBorder(), isDense: true,
                ),
                hint: Text('${row.count}'),
                items: [
                  ..._counts.map((count) => DropdownMenuItem(
                    value: count, child: Text('$count'),
                  )),
                  const DropdownMenuItem(value: 0, child: Text('تعداد دلخواه')),
                ],
                onChanged: (value) {
                  if (value == null) return;
                  if (value == 0) {
                    _chooseCustomCount(row);
                  } else {
                    _updateRow(row.copyWith(count: value));
                  }
                },
              ),
            ),
          ]),
          const SizedBox(height: 12),
          if (state.error != null)
            Text(
              state.error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 12),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          if (state.loading && state.candles.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else if (state.candles.isNotEmpty) ...[
            SizedBox(
              height: 104,
              child: LayoutBuilder(builder: (context, constraints) {
                final width = math.max(
                  constraints.maxWidth,
                  state.candles.length * 22.0 + 8,
                ).toDouble();
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  reverse: false,
                  child: SizedBox(
                    width: width,
                    height: 104,
                    child: CustomPaint(
                      painter: _CandlesPainter(
                        candles: state.candles,
                        upColor: Colors.green.shade600,
                        downColor: Colors.red.shade600,
                      ),
                    ),
                  ),
                );
              }),
            ),
            Row(children: [
              Expanded(
                child: Text(
                  '${state.candles.length} کندل • قدیمی ← جدید',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              Text(
                isForming ? 'کندل آخر در حال تشکیل' : 'آخرین کندل بسته‌شده',
                style: TextStyle(
                  fontSize: 11,
                  color: isForming ? Colors.orange : Theme.of(context).colorScheme.secondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ]),
            if (last != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'O ${_formatNumber(last.open)}   H ${_formatNumber(last.high)}   L ${_formatNumber(last.low)}   C ${_formatNumber(last.close)}',
                  textDirection: TextDirection.ltr,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ),
          ],
          if (state.updatedAt != null)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Text(
                'به‌روزرسانی: ${state.updatedAt!.hour.toString().padLeft(2, '0')}:${state.updatedAt!.minute.toString().padLeft(2, '0')}',
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
        ]),
      ),
    );
  }

  int _intervalSeconds(String interval) => const {
    '1m': 60, '5m': 300, '15m': 900, '30m': 1800,
    '1h': 3600, '2h': 7200, '4h': 14400,
    '1d': 86400, '1w': 604800, '1M': 2592000,
  }[interval] ?? 900;

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _candleService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_initializing) {
      return Scaffold(
        appBar: AppBar(title: const Text('آخرین کندل‌ها')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('آخرین کندل‌ها'),
        actions: [
          IconButton(
            tooltip: 'به‌روزرسانی همه ردیف‌ها',
            onPressed: () => _refreshAll(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _sources.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _initialError ??
                  'هیچ‌کدام از منابع پشتیبانی‌شده و فعال برای دریافت کندل در دسترس نیستند.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Row(children: [
                  const Expanded(
                    child: Text(
                      'ردیف‌های کندل',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: _addRow,
                    icon: const Icon(Icons.add),
                    label: const Text('افزودن ردیف'),
                  ),
                ]),
                const SizedBox(height: 10),
                if (_rows.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 30),
                    child: Center(child: Text('هنوز ردیفی اضافه نشده است.')),
                  )
                else
                  ..._rows.asMap().entries.map(
                    (entry) => _buildRow(entry.value, entry.key),
                  ),
              ],
            ),
    );
  }
}

class _CandlesPainter extends CustomPainter {
  const _CandlesPainter({
    required this.candles,
    required this.upColor,
    required this.downColor,
  });

  final List<MarketCandle> candles;
  final Color upColor;
  final Color downColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (candles.isEmpty || size.width <= 0 || size.height <= 0) return;
    var minPrice = candles.first.low;
    var maxPrice = candles.first.high;
    for (final candle in candles) {
      minPrice = math.min(minPrice, candle.low).toDouble();
      maxPrice = math.max(maxPrice, candle.high).toDouble();
    }
    var range = maxPrice - minPrice;
    if (range <= 0) range = math.max(maxPrice.abs() * .001, 0.00000001).toDouble();
    final padding = size.height * .12;
    final usableHeight = size.height - padding * 2;
    double y(double price) =>
        padding + (maxPrice - price) / range * usableHeight;
    final slot = size.width / candles.length;
    final bodyWidth = math.min(12.0, slot * .62).toDouble();
    final wickPaint = Paint()
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    final bodyPaint = Paint()..style = PaintingStyle.fill;

    for (var index = 0; index < candles.length; index++) {
      final candle = candles[index];
      final rising = candle.close >= candle.open;
      final color = rising ? upColor : downColor;
      final centerX = slot * (index + .5);
      wickPaint.color = color;
      canvas.drawLine(
        Offset(centerX, y(candle.high)),
        Offset(centerX, y(candle.low)),
        wickPaint,
      );
      final top = math.min(y(candle.open), y(candle.close)).toDouble();
      final bottom = math.max(y(candle.open), y(candle.close)).toDouble();
      final bodyHeight = math.max(1.5, bottom - top).toDouble();
      bodyPaint.color = color;
      canvas.drawRect(
        Rect.fromLTWH(
          centerX - bodyWidth / 2,
          (top + bottom) / 2 - bodyHeight / 2,
          bodyWidth,
          bodyHeight,
        ),
        bodyPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CandlesPainter oldDelegate) =>
      oldDelegate.candles != candles ||
      oldDelegate.upColor != upColor ||
      oldDelegate.downColor != downColor;
}
