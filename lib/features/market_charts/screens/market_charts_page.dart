import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../models/market_candle.dart';
import '../services/market_candle_service.dart';

class MarketChartsPage extends StatefulWidget {
  const MarketChartsPage({super.key});

  @override
  State<MarketChartsPage> createState() => _MarketChartsPageState();
}

class _MarketChartsPageState extends State<MarketChartsPage> {
  static const _exchanges = ['Binance','Bybit','OKX','Bitget','KuCoin','Kraken','Coinbase','LBank'];
  static const _intervals = <String,String>{
    '1 دقیقه':'1m','5 دقیقه':'5m','15 دقیقه':'15m','30 دقیقه':'30m',
    '1 ساعت':'1h','4 ساعت':'4h','1 روز':'1d','1 هفته':'1w','1 ماه':'1M',
  };
  static const _spotOnly = {'KuCoin','Kraken','Coinbase'};

  final _symbolController = TextEditingController(text:'BTCUSDT');
  final _candleService = MarketCandleService();
  late final WebViewController _webController;
  Timer? _refreshTimer;
  String _exchange='Binance';
  String _interval='15 دقیقه';
  String _marketType='futures';
  List<MarketCandle> _candles=[];
  bool _loading=false;
  bool _chartReady=false;
  bool _requestInProgress=false;
  String? _error;
  DateTime? _lastUpdated;

  @override
  void initState() {
    super.initState();
    _webController=WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF10151D))
      ..setNavigationDelegate(NavigationDelegate(
        onPageFinished: (_) {
          _chartReady=true;
          _pushCandles();
        },
        onWebResourceError: (error) {
          if(mounted && error.isForMainFrame==true) {
            setState(()=>_error='بارگذاری موتور نمودار ناموفق بود: ${error.description}');
          }
        },
      ));
    _webController.loadHtmlString(_chartHtml());
    _loadCandles();
    _refreshTimer=Timer.periodic(const Duration(seconds:15),(_)=>_loadCandles(silent:true));
  }

  String get _symbol=>_symbolController.text.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'),'');
  bool get _supportsFutures=>!_spotOnly.contains(_exchange);

  String _chartHtml()=>'''
<!doctype html><html><head>
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1">
<style>
html,body,#chart{margin:0;padding:0;width:100%;height:100%;overflow:hidden;background:#10151d}\n#tv-attribution{position:absolute;right:8px;bottom:5px;z-index:5;color:#94a3b8;background:rgba(16,21,29,.8);font:11px Arial;padding:3px 6px;text-decoration:none}
</style>
<script src="https://unpkg.com/lightweight-charts@4.2.3/dist/lightweight-charts.standalone.production.js"></script>
</head><body><div id="chart"></div><a id="tv-attribution" href="https://www.tradingview.com/" target="_blank" rel="noopener">Charts by TradingView</a><script>
(function(){
  if(!window.LightweightCharts){document.getElementById('chart').innerText='Chart library unavailable';return;}
  const el=document.getElementById('chart');
  const chart=LightweightCharts.createChart(el,{
    width:el.clientWidth,height:el.clientHeight,
    layout:{background:{type:'solid',color:'#10151d'},textColor:'#cbd5e1'},
    grid:{vertLines:{color:'#202a38'},horzLines:{color:'#202a38'}},
    rightPriceScale:{borderColor:'#344154'},
    timeScale:{borderColor:'#344154',timeVisible:true,secondsVisible:false},
    crosshair:{mode:LightweightCharts.CrosshairMode.Normal},
    localization:{locale:'en-US'}
  });
  const candles=chart.addCandlestickSeries({
    upColor:'#16a085',downColor:'#e05260',
    borderUpColor:'#16a085',borderDownColor:'#e05260',
    wickUpColor:'#16a085',wickDownColor:'#e05260'
  });
  const volume=chart.addHistogramSeries({
    priceFormat:{type:'volume'},
    priceScaleId:'volume',
    lastValueVisible:false,priceLineVisible:false
  });
  chart.priceScale('volume').applyOptions({scaleMargins:{top:0.82,bottom:0}});
  window.setMarketData=function(rows){
    if(!Array.isArray(rows))return;
    candles.setData(rows);
    volume.setData(rows.map(x=>({time:x.time,value:x.volume,color:x.close>=x.open?'rgba(22,160,133,.48)':'rgba(224,82,96,.48)'})));
    if(!window.hasMarketData){chart.timeScale().fitContent();window.hasMarketData=true;}
  };
  window.addEventListener('resize',()=>chart.applyOptions({width:el.clientWidth,height:el.clientHeight}));
  window.chartReady=true;
})();
</script></body></html>
''';

  Future<void> _pushCandles() async {
    if(!_chartReady || _candles.isEmpty) return;
    final json=jsonEncode(_candles.map((c)=>c.toChartJson()).toList());
    try { await _webController.runJavaScript('window.setMarketData && window.setMarketData($json);'); }
    catch (_) { /* Keep native candle data and retry on next refresh. */ }
  }

  Future<void> _loadCandles({bool silent=false}) async {
    if(_requestInProgress || _symbol.isEmpty) return;
    _requestInProgress=true;
    if(mounted && !silent) setState(()=>_loading=true);
    try {
      final result=await _candleService.fetchCandles(
        exchange:_exchange,symbol:_symbol,interval:_interval,
        marketType:_marketType,limit:300,
      );
      if(!mounted)return;
      setState((){
        _candles=result;
        _lastUpdated=DateTime.now();
        _error=null;
        _loading=false;
      });
      await _pushCandles();
    } catch(error) {
      if(!mounted)return;
      setState((){
        _error=error.toString();
        _loading=false;
      });
    } finally {
      _requestInProgress=false;
    }
  }

  void _selectExchange(String? value) {
    if(value==null)return;
    setState((){
      _exchange=value;
      if(!_supportsFutures) _marketType='spot';
    });
    _loadCandles();
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _symbolController.dispose();
    _candleService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar:AppBar(
        title:const Text('نمودار بازار'),
        actions:[IconButton(
          tooltip:'به‌روزرسانی',
          onPressed:()=>_loadCandles(),
          icon:const Icon(Icons.refresh),
        )],
      ),
      body:Column(children:[
        Padding(
          padding:const EdgeInsets.fromLTRB(12,12,12,8),
          child:Column(children:[
            Row(children:[
              Expanded(flex:3,child:TextField(
                controller:_symbolController,
                textCapitalization:TextCapitalization.characters,
                textDirection:TextDirection.ltr,
                onSubmitted:(_)=>_loadCandles(),
                decoration:const InputDecoration(
                  labelText:'نماد معاملاتی',hintText:'BTCUSDT',
                  prefixIcon:Icon(Icons.search),isDense:true,
                  border:OutlineInputBorder(),
                ),
              )),
              const SizedBox(width:8),
              Expanded(flex:2,child:DropdownButtonFormField<String>(
                value:_exchange,isExpanded:true,
                decoration:const InputDecoration(labelText:'صرافی',isDense:true,border:OutlineInputBorder()),
                items:_exchanges.map((e)=>DropdownMenuItem(value:e,child:Text(e))).toList(),
                onChanged:_selectExchange,
              )),
            ]),
            const SizedBox(height:8),
            Row(children:[
              Expanded(child:DropdownButtonFormField<String>(
                value:_marketType,isExpanded:true,
                decoration:const InputDecoration(labelText:'بازار',isDense:true,border:OutlineInputBorder()),
                items:[
                  const DropdownMenuItem(value:'spot',child:Text('اسپات')),
                  if(_supportsFutures) const DropdownMenuItem(value:'futures',child:Text('فیوچرز')),
                ],
                onChanged:(v){if(v!=null){setState(()=>_marketType=v);_loadCandles();}},
              )),
              const SizedBox(width:8),
              Expanded(child:DropdownButtonFormField<String>(
                value:_interval,isExpanded:true,
                decoration:const InputDecoration(labelText:'تایم‌فریم',isDense:true,border:OutlineInputBorder()),
                items:_intervals.entries.map((e)=>DropdownMenuItem(value:e.value,child:Text(e.key))).toList(),
                onChanged:(v){if(v!=null){setState(()=>_interval=v);_loadCandles();}},
              )),
              const SizedBox(width:8),
              IconButton.filled(
                tooltip:'دریافت کندل‌ها',
                onPressed:()=>_loadCandles(),
                icon:const Icon(Icons.show_chart),
              ),
            ]),
          ]),
        ),
        if(_loading) const LinearProgressIndicator(minHeight:2),
        if(_error!=null) Padding(
          padding:const EdgeInsets.fromLTRB(12,6,12,6),
          child:Row(children:[
            const Icon(Icons.warning_amber_rounded,color:Colors.orange,size:18),
            const SizedBox(width:6),
            Expanded(child:Text(_error!,maxLines:3,overflow:TextOverflow.ellipsis,
              style:TextStyle(color:Theme.of(context).colorScheme.error,fontSize:12))),
          ]),
        ),
        Expanded(child:Container(
          color:const Color(0xFF10151D),
          child:WebViewWidget(controller:_webController),
        )),
        Padding(
          padding:const EdgeInsets.symmetric(horizontal:12,vertical:7),
          child:Row(children:[
            Expanded(child:Text(
              '$_exchange • ${_marketType=='futures'?'فیوچرز':'اسپات'} • ${_candles.length} کندل',
              style:Theme.of(context).textTheme.bodySmall,
            )),
            Text(
              _lastUpdated==null?'در انتظار داده':'به‌روزرسانی: ${_lastUpdated!.hour.toString().padLeft(2,'0')}:${_lastUpdated!.minute.toString().padLeft(2,'0')}',
              style:Theme.of(context).textTheme.bodySmall,
            ),
          ]),
        ),
      ]),
    );
  }
}
