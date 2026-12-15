import 'package:flutter/material.dart';

import '../../../core/number_formatting/number_format_settings.dart';
import '../services/market_data_gateway.dart';
import 'market_source_diagnostics_page.dart';
import '../../market_charts/screens/market_charts_page.dart';

class MarketDataGatewayPage extends StatefulWidget {
  const MarketDataGatewayPage({super.key});

  @override
  State<MarketDataGatewayPage> createState() => _MarketDataGatewayPageState();
}

class _MarketDataGatewayPageState extends State<MarketDataGatewayPage> {
  final _gateway = MarketDataGateway.instance;
  final _search = TextEditingController();
  final Map<String, TextEditingController> _keyControllers = {};
  bool _ready = false;
  bool _savingKeys = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() => _query = _search.text.trim()));
    _initialize();
  }

  Future<void> _initialize() async {
    await _gateway.initialize(startPolling: true);
    for (final id in const ['coinmarketcap', 'cryptocompare', 'coingecko', 'coinpaprika']) {
      _keyControllers[id] = TextEditingController(text: _gateway.apiKeyFor(id));
    }
    if (!mounted) return;
    setState(() => _ready = true);
  }

  @override
  void dispose() {
    _search.dispose();
    for (final controller in _keyControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _saveKeys() async {
    setState(() => _savingKeys = true);
    try {
      for (final entry in _keyControllers.entries) {
        await _gateway.setApiKey(entry.key, entry.value.text);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تنظیمات کلیدهای API ذخیره شد.')),
        );
      }
    } finally {
      if (mounted) setState(() => _savingKeys = false);
    }
  }

  String _price(double value) =>
      NumberFormatSettings.instance.formatNumber(value);

  String _lastUpdate(DateTime? value) {
    if (value == null) return 'هنوز دریافت موفقی ثبت نشده';
    final local = value.toLocal();
    return 'آخرین دریافت موفق: ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}:${local.second.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('درگاه یکپارچه قیمت بازار'),
      actions: [
        IconButton(
          tooltip: 'باز کردن نمودار بازار',
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => const MarketChartsPage(),
          )),
          icon: const Icon(Icons.show_chart),
        ),
        IconButton(
          tooltip: 'آزمایش و عیب‌یابی همه منابع',
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => const MarketSourceDiagnosticsPage(),
          )),
          icon: const Icon(Icons.bug_report_outlined),
        ),
        IconButton(
          tooltip: 'دریافت همه منابع',
          onPressed: _gateway.isRefreshing ? null : _gateway.refreshAll,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: !_ready
      ? const Center(child: CircularProgressIndicator())
      : AnimatedBuilder(
          animation: _gateway,
          builder: (context, _) {
            final all = _gateway.search(_query);
            return ListView(
              padding: const EdgeInsets.symmetric(vertical: 8),
              children: [
                ListTile(
                  title: const Text('۱۱ منبع مستقل قیمت'),
                  subtitle: Text(
                    '${_gateway.providers.where((p) => _gateway.isEnabled(p.id)).length} منبع فعال · ${_gateway.allQuotes.length} قیمت ذخیره‌شده در حافظه',
                  ),
                  trailing: _gateway.isRefreshing
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.cloud_sync_outlined),
                ),
                const Divider(),
                ListTile(
                  title: const Text('فاصله به‌روزرسانی'),
                  subtitle: const Text('فاصله درخواست‌های دوره‌ای منابع REST؛ اتصال زنده LBank مستقل است.'),
                  trailing: DropdownButton<int>(
                    value: [15, 30, 60, 120, 300].contains(_gateway.refreshIntervalSeconds)
                      ? _gateway.refreshIntervalSeconds : 30,
                    items: const [
                      DropdownMenuItem(value: 15, child: Text('۱۵ ثانیه')),
                      DropdownMenuItem(value: 30, child: Text('۳۰ ثانیه')),
                      DropdownMenuItem(value: 60, child: Text('۱ دقیقه')),
                      DropdownMenuItem(value: 120, child: Text('۲ دقیقه')),
                      DropdownMenuItem(value: 300, child: Text('۵ دقیقه')),
                    ],
                    onChanged: (value) {
                      if (value != null) _gateway.setRefreshInterval(value);
                    },
                  ),
                ),
                const Divider(),
                const ListTile(
                  title: Text('وضعیت اتصال منابع'),
                  subtitle: Text('فعال‌سازی هر منبع مستقل است؛ خطای یک منبع دریافت منابع دیگر را متوقف نمی‌کند.'),
                ),
                ..._gateway.providers.map((provider) {
                  final status = _gateway.statuses[provider.id] ?? const MarketProviderStatus();
                  return Column(
                    children: [
                      SwitchListTile(
                        value: _gateway.isEnabled(provider.id),
                        onChanged: (value) => _gateway.setProviderEnabled(provider.id, value),
                        title: Text(provider.name),
                        subtitle: Text(
                          status.loading ? 'در حال دریافت...' :
                          status.error != null ? 'خطا: ${status.error} · قیمت‌های موفق قبلی حفظ شده‌اند' :
                          (status.lastSuccessAt != null &&
                            DateTime.now().difference(status.lastSuccessAt!) >
                              Duration(seconds: _gateway.refreshIntervalSeconds * 2))
                            ? 'داده‌های قبلی قدیمی شده‌اند · ${_lastUpdate(status.lastSuccessAt)}'
                            : '${status.quoteCount} نماد · ${_lastUpdate(status.lastSuccessAt)}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        secondary: Icon(
                          status.loading ? Icons.sync :
                          status.error != null ? Icons.error_outline :
                          status.lastSuccessAt != null ? Icons.check_circle_outline : Icons.cloud_outlined,
                          color: status.error != null ? Colors.red : null,
                        ),
                      ),
                      const Divider(height: 1, indent: 16),
                    ],
                  );
                }),
                const ListTile(
                  title: Text('کلیدهای API اختیاری'),
                  subtitle: Text('برای منابعی که کلید می‌خواهند وارد کنید. کلیدها فقط در پایگاه داده محلی برنامه ذخیره می‌شوند.'),
                ),
                ..._keyControllers.entries.map((entry) => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                  child: TextField(
                    controller: entry.value,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: _keyLabel(entry.key),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                )),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: FilledButton(
                    onPressed: _savingKeys ? null : _saveKeys,
                    child: Text(_savingKeys ? 'در حال ذخیره...' : 'ذخیره کلیدهای API'),
                  ),
                ),
                const Divider(),
                const ListTile(title: Text('جست‌وجوی قیمت دریافتی')),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TextField(
                    controller: _search,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      hintText: 'نماد، مانند BTCUSDT یا BTCUSD',
                      suffixIcon: _query.isEmpty ? null : IconButton(
                        onPressed: _search.clear,
                        icon: const Icon(Icons.clear),
                      ),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                if (all.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('هنوز قیمتی برای نمایش دریافت نشده است.', textAlign: TextAlign.center),
                  )
                else
                  ...all.take(300).map((quote) => ListTile(
                    dense: true,
                    title: Text('${quote.symbol} · ${quote.providerName}'),
                    subtitle: Text(quote.updatedAt == null
                      ? 'زمان منبع در پاسخ API موجود نبود · دریافت محلی: ${quote.receivedAt.toLocal()}'
                      : '${quote.priceKind} · زمان منبع: ${quote.updatedAt!.toLocal()}'),
                    trailing: Text(
                      _price(quote.price),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  )),
                if (all.length > 300)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text('برای جلوگیری از سنگین‌شدن صفحه، ۳۰۰ نتیجه اول از ${all.length} نتیجه نمایش داده شد.'),
                  ),
              ],
            );
          },
        ),
  );

  String _keyLabel(String id) {
    switch (id) {
      case 'coinmarketcap': return 'CoinMarketCap API Key';
      case 'cryptocompare': return 'CryptoCompare API Key';
      case 'coingecko': return 'CoinGecko Demo API Key';
      case 'coinpaprika': return 'CoinPaprika API Key (در صورت نیاز)';
      default: return id;
    }
  }
}
