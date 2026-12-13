import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Public TradingView chart workspace. No exchange credentials are required.
class MarketChartsPage extends StatefulWidget {
  const MarketChartsPage({super.key});

  @override
  State<MarketChartsPage> createState() => _MarketChartsPageState();
}

class _MarketChartsPageState extends State<MarketChartsPage> {
  static const _exchanges = <String, String>{
    'Binance': 'BINANCE',
    'Bybit': 'BYBIT',
    'OKX': 'OKX',
    'Bitget': 'BITGET',
    'KuCoin': 'KUCOIN',
    'Kraken': 'KRAKEN',
    'Coinbase': 'COINBASE',
    'LBank': 'LBANK',
  };
  static const _intervals = <String, String>{
    '1 دقیقه': '1',
    '5 دقیقه': '5',
    '15 دقیقه': '15',
    '30 دقیقه': '30',
    '1 ساعت': '60',
    '4 ساعت': '240',
    '1 روز': 'D',
    '1 هفته': 'W',
    '1 ماه': 'M',
  };

  final _symbolController = TextEditingController(text: 'BTCUSDT');
  late final WebViewController _webController;
  String _exchange = 'Binance';
  String _interval = '15 دقیقه';
  bool _loading = true;
  String? _webError;

  @override
  void initState() {
    super.initState();
    _webController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF10151D))
      ..setNavigationDelegate(NavigationDelegate(
        onPageStarted: (_) {
          if (mounted) setState(() { _loading = true; _webError = null; });
        },
        onPageFinished: (_) {
          if (mounted) setState(() => _loading = false);
        },
        onWebResourceError: (error) {
          if (mounted && error.isForMainFrame == true) {
            setState(() { _loading = false; _webError = error.description; });
          }
        },
      ));
    _loadChart();
  }

  String get _normalizedSymbol => _symbolController.text
      .trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  String get _tvSymbol {
    final symbol = _normalizedSymbol;
    final quote = _exchange == 'Kraken' || _exchange == 'Coinbase'
        ? (symbol.endsWith('USDT') ? 'USD' : '')
        : '';
    final normalized = quote.isEmpty ? symbol : symbol.replaceFirst(RegExp(r'USDT$'), quote);
    return '${_exchanges[_exchange]}:$normalized';
  }

  String _chartHtml() {
    final symbol = jsonEncode(_tvSymbol);
    final interval = jsonEncode(_intervals[_interval]);
    return '''
<!doctype html>
<html>
<head>
<meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1">
<style>
html,body,#tv_chart_container{margin:0;width:100%;height:100%;background:#10151d;overflow:hidden}
</style>
</head>
<body>
<div id="tv_chart_container"></div>
<script src="https://s3.tradingview.com/tv.js"></script>
<script>
(function(){
  var symbol=$symbol, interval=$interval;
  function start(){
    if(!window.TradingView){setTimeout(start,300);return;}
    new TradingView.widget({
      autosize:true, symbol:symbol, interval:interval, timezone:"Etc/UTC",
      theme:"dark", style:"1", locale:"en", enable_publishing:false,
      hide_top_toolbar:false, hide_legend:false, save_image:false,
      allow_symbol_change:true, container_id:"tv_chart_container",
      studies:["Volume@tv-basicstudies"], withdateranges:true,
      details:true, hotlist:false, calendar:false
    });
  }
  start();
})();
</script>
</body>
</html>
''';
  }

  Future<void> _loadChart() async {
    if (_normalizedSymbol.isEmpty) {
      setState(() => _webError = 'نماد معاملاتی را وارد کن.');
      return;
    }
    await _webController.loadHtmlString(_chartHtml());
  }

  @override
  void dispose() {
    _symbolController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(
        title: const Text('نمودار بازار'),
        actions: [
          IconButton(
            tooltip: 'بارگذاری مجدد نمودار',
            onPressed: _loadChart,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: _symbolController,
                        textCapitalization: TextCapitalization.characters,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(
                          labelText: 'نماد معاملاتی',
                          hintText: 'BTCUSDT',
                          prefixIcon: Icon(Icons.search),
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                        onSubmitted: (_) => _loadChart(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: DropdownButtonFormField<String>(
                        value: _exchange,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'صرافی',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                        items: _exchanges.keys.map((name) =>
                          DropdownMenuItem(value: name, child: Text(name))).toList(),
                        onChanged: (value) {
                          if (value == null) return;
                          setState(() => _exchange = value);
                          _loadChart();
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _interval,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'تایم‌فریم',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                        items: _intervals.keys.map((label) =>
                          DropdownMenuItem(value: label, child: Text(label))).toList(),
                        onChanged: (value) {
                          if (value == null) return;
                          setState(() => _interval = value);
                          _loadChart();
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: _loadChart,
                      icon: const Icon(Icons.show_chart),
                      label: const Text('نمایش نمودار'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (_loading) const LinearProgressIndicator(minHeight: 2),
          if (_webError != null)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(_webError!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          Expanded(
            child: Container(
              color: dark ? const Color(0xFF10151D) : const Color(0xFFF4F6F8),
              child: WebViewWidget(controller: _webController),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(
              'نمودار عمومی از طریق TradingView نمایش داده می‌شود؛ دسترسی و نمادهای هر صرافی تابع پوشش داده TradingView است.',
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}
