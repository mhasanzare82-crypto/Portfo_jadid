import 'package:portfo_azar/modular_library/shared/number_formatting/number_format_settings.dart';
import 'package:portfo_azar/modular_library/shared/typography/app_numeric_text.dart';
import 'package:flutter/material.dart';

import '../models/lbank_ticker.dart';
import '../services/lbank_market_service.dart';

class LBankMarketsPage extends StatefulWidget {
  const LBankMarketsPage({super.key});

  @override
  State<LBankMarketsPage> createState() => _LBankMarketsPageState();
}

class _LBankMarketsPageState extends State<LBankMarketsPage> {
  final _service = LBankMarketService.instance;
  final _search = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    _search.addListener(_onSearchChanged);
    _service.initialize();
  }

  @override
  void dispose() {
    _search.removeListener(_onSearchChanged);
    _search.dispose();
    super.dispose();
  }

  void _onSearchChanged() => setState(() => _query = _search.text.trim().toUpperCase());

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('بازارهای Futures - LBank'),
          actions: [
            IconButton(
              tooltip: 'به‌روزرسانی بازار',
              onPressed: _service.refresh,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: AnimatedBuilder(
          animation: _service,
          builder: (context, _) {
            final symbols = _service.symbols.where((symbol) {
              if (_query.isEmpty) return true;
              return symbol.contains(_query);
            }).toList();
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                  child: TextField(
                    controller: _search,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              onPressed: () => _search.clear(),
                              icon: const Icon(Icons.clear),
                            ),
                      hintText: 'جست‌وجوی نماد، مانند BTCUSDT',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                _ConnectionBanner(service: _service),
                Expanded(
                  child: _service.isLoading && symbols.isEmpty
                      ? const Center(child: CircularProgressIndicator())
                      : symbols.isEmpty
                          ? Center(
                              child: Text(
                                _service.lastError ??
                                    'نمادی مطابق جست‌وجو پیدا نشد.',
                                textAlign: TextAlign.center,
                              ),
                            )
                          : RefreshIndicator(
                              onRefresh: _service.refresh,
                              child: ListView.separated(
                                physics: const AlwaysScrollableScrollPhysics(),
                                itemCount: symbols.length,
                                separatorBuilder: (_, __) =>
                                    const Divider(height: 1, indent: 16),
                                itemBuilder: (context, index) {
                                  final symbol = symbols[index];
                                  final ticker = _service.tickerFor(symbol);
                                  return _MarketTickerTile(
                                    symbol: symbol,
                                    ticker: ticker,
                                  );
                                },
                              ),
                            ),
                ),
              ],
            );
          },
        ),
      );
}

class _ConnectionBanner extends StatelessWidget {
  const _ConnectionBanner({required this.service});
  final LBankMarketService service;

  @override
  Widget build(BuildContext context) {
    final live = service.isLive;
    final loading = service.isLoading;
    final text = live
        ? 'اتصال زنده برقرار است'
        : loading
            ? 'دریافت فهرست بازارها...'
            : service.connectionState == LBankConnectionState.reconnecting
                ? 'اتصال در حال برقراری مجدد است'
                : service.lastError ?? 'در انتظار اتصال به LBank';
    return ListTile(
      dense: true,
      leading: Icon(
        Icons.circle,
        size: 11,
        color: live ? Colors.green : Colors.orange,
      ),
      title: Text(text, style: Theme.of(context).textTheme.bodySmall),
      trailing: AppNumericText(
        '${service.symbols.length} نماد',
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }
}

class _MarketTickerTile extends StatelessWidget {
  const _MarketTickerTile({required this.symbol, required this.ticker});
  final String symbol;
  final LBankTicker? ticker;

  String _price(double value) => NumberFormatSettings.instance.formatNumber(value);

  @override
  Widget build(BuildContext context) {
    final change = ticker?.change24h;
    final positive = (change ?? 0) >= 0;
    return ListTile(
      title: AppEnglishText(symbol, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: ticker == null
          ? const Text('در انتظار قیمت...')
          : AppNumericText(
              'Mark: ${ticker!.markPrice == null ? '—' : _price(ticker!.markPrice!)}'
              '   Index: ${ticker!.indexPrice == null ? '—' : _price(ticker!.indexPrice!)}',
            ),
      trailing: ticker == null
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                AppNumericText(
                  _price(ticker!.lastPrice),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                AppNumericText(
                  change == null ? '—' : '${NumberFormatSettings.instance.formatPercent(change * 100)}',
                  style: TextStyle(
                    color: positive ? Colors.green : Colors.red,
                    
                  ),
                ),
              ],
            ),
    );
  }
}
