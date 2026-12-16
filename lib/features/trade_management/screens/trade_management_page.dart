import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/trade.dart';
import '../repositories/trade_repository.dart';
import '../calculators/pnl_calculator.dart';
import '../services/live_prices_service.dart';
import 'trade_details_page.dart';
import 'trade_setup_page.dart';

class TradeManagementPage extends StatefulWidget {
  const TradeManagementPage({super.key});
  @override
  State<TradeManagementPage> createState()=>_TradeManagementPageState();
}

class _TradeManagementPageState extends State<TradeManagementPage> {
  final _repo=TradeRepository();
  List<Trade> _open=[],_closed=[];
  bool _loading=true;
  final Map<String,double> _livePrices={};
  Timer? _priceTimer;
  @override void initState(){super.initState();_load();_refreshPrices();_priceTimer=Timer.periodic(const Duration(seconds:12),(_)=>_refreshPrices());}
  @override void dispose(){_priceTimer?.cancel();super.dispose();}
  Future<void> _load() async {
    if(mounted)setState(()=>_loading=true);
    try {
      final values=await Future.wait([_repo.getOpenTrades(),_repo.getClosedTrades()]);
      if(!mounted)return;
      setState(() { _open=values[0]; _closed=values[1]; _loading=false; });
      unawaited(_refreshPrices());
    } catch(e){if(mounted)setState(()=>_loading=false);_message('بارگذاری معاملات ناموفق بود: $e',true);}
  }
  Future<void> _refreshPrices() async {
    final symbols=_open.map((t)=>t.assetSymbol.toUpperCase()).toSet();
    if(symbols.isEmpty)return;
    try{final prices=await LivePricesService.fetch(symbols);if(mounted&&prices.isNotEmpty)setState(()=>_livePrices.addAll(prices));}catch(_){/* retain last valid quote */}
  }
  double _floatingPnl()=>_open.fold(0,(sum,t){final price=_livePrices[t.assetSymbol.toUpperCase()];return sum+(price==null?0:PnlCalculator.netPnl(t,price));});
  void _message(String s,[bool error=false])=>ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s),backgroundColor:error?Colors.red:null));
  double _sumMargin(Iterable<Trade> list)=>list.fold(0,(s,t)=>s+t.marginAmount);
  double _sumPnl(Iterable<Trade> list)=>list.fold(0,(s,t)=>s+t.finalPnl);

  Future<void> _createTrade() async {
    final form=await showDialog<_TradeInput>(context:context,builder:(_)=>const _TradeFormDialog());
    if(form==null)return;
    try {
      final volume=form.margin*form.leverage;
      final draft=Trade(
        tradeId:DateTime.now().microsecondsSinceEpoch.toString(),assetSymbol:form.symbol.toUpperCase(),
        tradeDirection:form.direction,tradeType:form.type,tradeStatus:TradeStatus.open,
        tradeTimeframe:form.timeframe,marginMode:form.marginMode,marginAmount:form.margin,
        leverageValue:form.leverage,volumeAmount:volume,dollarRate:form.dollarRate,
        feePerHundred:form.fee,tradeFee:volume*form.fee/100,entryPrice:form.entry,
        stopPrice:form.stop,targetPrice:form.target,entrySetup:form.setup,
        entryReason:form.reason,entryMotivation:form.motivation,
        expectedScenario:form.scenario,entryTime:DateTime.now(),
        riskDistance:form.stop==null?0:(form.entry-form.stop!).abs(),
        rewardDistance:form.target==null?0:(form.target!-form.entry).abs(),
      );
      final trade=draft.copyWith(
        riskValue:PnlCalculator.riskValue(draft),rewardValue:PnlCalculator.rewardValue(draft),
        tradeRiskReward:PnlCalculator.riskReward(draft),
      );
      await _repo.createTrade(trade);await _load();_message('معامله ثبت شد.');
    }catch(e){_message('ثبت معامله ناموفق بود: $e',true);}
  }

  Future<void> _closeTrade(Trade trade) async {
    final c=TextEditingController();
    final price=await showDialog<double>(context:context,builder:(ctx)=>AlertDialog(
      title:Text('بستن معامله ${trade.assetSymbol}'),
      content:TextField(controller:c,keyboardType:const TextInputType.numberWithOptions(decimal:true),inputFormatters:[FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],decoration:const InputDecoration(labelText:'قیمت خروج')),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(ctx,double.tryParse(c.text.trim())),child:const Text('ثبت خروج'))],
    ));
    c.dispose();if(price==null||price<=0)return;
    final now=DateTime.now();
    final pnl=PnlCalculator.netPnl(trade,price);
    final roi=trade.marginAmount>0?pnl/trade.marginAmount*100:0.0;
    final rr=PnlCalculator.riskDistance(trade)>0?((price-(trade.entryPrice??price)).abs()/PnlCalculator.riskDistance(trade)):0.0;
    try{
      await _repo.closeTrade(tradeId:trade.tradeId,exitPrice:price,exitTime:now,finalPnl:pnl,
        finalRoiPercent:roi,finalRoiDollar:pnl,finalRiskReward:rr,
        maxDrawdownPricePercent:trade.maxDrawdownPricePercent,maxDrawdownDollar:trade.maxDrawdownDollar,
        maxDrawdownMarginPercent:trade.maxDrawdownMarginPercent,durationSeconds:now.difference(trade.entryTime).inSeconds);
      await _load();_message('معامله بسته شد.');
    }catch(e){_message('بستن معامله ناموفق بود: $e',true);}
  }

  Future<void> _deleteTrade(Trade t) async {
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('حذف معامله'),content:Text('معامله ${t.assetSymbol} حذف شود؟'),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('حذف'))]));
    if(yes!=true)return;
    try{await _repo.deleteTrade(t.tradeId);await _load();}catch(e){_message('حذف ناموفق بود: $e',true);}
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('مدیریت معاملات'),
      actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh))],
    ),
    body: _loading
        ? const Center(child: CircularProgressIndicator())
        : _overview(),
  );

  Widget _overview() {
    final recentTrades = [..._open, ..._closed]
      ..sort((a, b) => b.entryTime.compareTo(a.entryTime));

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _createTrade,
              icon: const Icon(Icons.add),
              label: const Text('ثبت معامله جدید'),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _metric('معاملات باز', _open.length.toString(), Icons.lock_open),
          _metric('معاملات بسته', _closed.length.toString(), Icons.lock),
          _metric(
            'سرمایه درگیر معاملات باز',
            '${_sumMargin(_open).toStringAsFixed(2)} USD',
            Icons.account_balance_wallet_outlined,
          ),
          _metric(
            'سود و زیان تحقق‌یافته',
            '${_sumPnl(_closed).toStringAsFixed(2)} USD',
            Icons.show_chart,
          ),
          _metric(
            'سود و زیان شناور',
            '${_floatingPnl().toStringAsFixed(2)} USD',
            Icons.monitor_heart_outlined,
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.tune),
              title: const Text('تنظیمات معامله'),
              subtitle: const Text('مدیریت فیلدهای اختصاصی و چک‌لیست پیش از معامله'),
              trailing: const Icon(Icons.chevron_left),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const TradeSetupPage()),
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'آخرین معاملات',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          if (recentTrades.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(child: Text('هنوز معامله‌ای ثبت نشده است.')),
            )
          else
            ...recentTrades.take(5).map((trade) => _tradeCard(
                  trade,
                  isOpen: trade.tradeStatus == TradeStatus.open,
                )),
        ],
      ),
    );
  }
  Widget _metric(String label,String value,IconData icon)=>Card(child:ListTile(leading:Icon(icon),title:Text(label),trailing:Text(value,style:const TextStyle(fontWeight:FontWeight.bold))));
  Widget _tradeList(List<Trade> trades,{required bool isOpen})=>RefreshIndicator(onRefresh:_load,child:trades.isEmpty?ListView(children:[Padding(padding:const EdgeInsets.all(48),child:Center(child:Text(isOpen?'معامله بازی ثبت نشده است.':'تاریخچه معامله‌ای خالی است.')))]):ListView(padding:const EdgeInsets.all(12),children:trades.map((t)=>_tradeCard(t,isOpen:isOpen)).toList()));
  Widget _tradeCard(Trade t,{required bool isOpen}) {
    final livePrice=_livePrices[t.assetSymbol.toUpperCase()];
    final pnl=isOpen?(livePrice==null?0.0:PnlCalculator.netPnl(t,livePrice)):t.finalPnl;
    return Card(child:ListTile(
      title:Text(t.assetSymbol,style:const TextStyle(fontWeight:FontWeight.bold)),
      subtitle:Text('${t.tradeDirection==TradeDirection.long?'لانگ':'شورت'} • ${t.marginAmount.toStringAsFixed(2)} USD مارجین • ${t.leverageValue}x • ${t.entryPrice?.toStringAsFixed(4)??'—'}'),
      trailing:Column(mainAxisAlignment:MainAxisAlignment.center,crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(isOpen?'باز':'بسته',style:TextStyle(color:isOpen?Colors.blue:Colors.grey)),
        if(isOpen&&livePrice!=null)Text('${pnl.toStringAsFixed(2)} USD',style:TextStyle(color:pnl>=0?Colors.green:Colors.red,fontWeight:FontWeight.bold)),
        if(!isOpen)Text('${pnl.toStringAsFixed(2)} USD',style:TextStyle(color:pnl>=0?Colors.green:Colors.red,fontWeight:FontWeight.bold)),
      ]),
      onTap:()=>_showDetails(t),
      onLongPress:()=>_deleteTrade(t),
    ));
  }
  Future<void> _showDetails(Trade t) async {
    await Navigator.push(context,MaterialPageRoute(builder:(_)=>TradeDetailsPage(
      trade:t,livePrice:_livePrices[t.assetSymbol.toUpperCase()]??0,onChanged:_load,
      onClose:()=>_closeTrade(t),
    )));
    await _load();
  }


}

class _TradeInput {
  final String symbol,timeframe,setup,reason,motivation,scenario,marginMode;
  final TradeDirection direction;final TradeType type;
  final double margin,leverage,entry,fee,dollarRate;final double? stop,target;
  const _TradeInput({required this.symbol,required this.timeframe,required this.setup,required this.reason,required this.motivation,required this.scenario,required this.marginMode,required this.direction,required this.type,required this.margin,required this.leverage,required this.entry,required this.fee,required this.dollarRate,this.stop,this.target});
}
class _TradeFormDialog extends StatefulWidget {
  const _TradeFormDialog();
  @override State<_TradeFormDialog> createState()=>_TradeFormDialogState();
}
class _TradeFormDialogState extends State<_TradeFormDialog> {
  final _symbol=TextEditingController(text:'GOLDUSDT'),_time=TextEditingController(text:'15m'),_margin=TextEditingController(),_lev=TextEditingController(text:'1'),_entry=TextEditingController(),_stop=TextEditingController(),_target=TextEditingController(),_fee=TextEditingController(text:'0'),_rate=TextEditingController(text:'0'),_setup=TextEditingController(),_reason=TextEditingController(),_motivation=TextEditingController(),_scenario=TextEditingController();
  TradeDirection _direction=TradeDirection.long;TradeType _type=TradeType.scalp;String _marginMode='isolated';
  @override void dispose(){for(final c in [_symbol,_time,_margin,_lev,_entry,_stop,_target,_fee,_rate,_setup,_reason,_motivation,_scenario]){c.dispose();}super.dispose();}
  double? _num(TextEditingController c)=>double.tryParse(c.text.trim().replaceAll(',','.'));
  @override Widget build(BuildContext context)=>AlertDialog(
    title:const Text('ثبت معامله جدید'),
    content:SizedBox(width:480,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
      _field(_symbol,'نماد دارایی'),DropdownButtonFormField<TradeDirection>(value:_direction,decoration:const InputDecoration(labelText:'جهت معامله'),items:const[DropdownMenuItem(value:TradeDirection.long,child:Text('لانگ')),DropdownMenuItem(value:TradeDirection.short,child:Text('شورت'))],onChanged:(v)=>setState(()=>_direction=v??TradeDirection.long)),
      DropdownButtonFormField<TradeType>(value:_type,decoration:const InputDecoration(labelText:'نوع معامله'),items:const[DropdownMenuItem(value:TradeType.scalp,child:Text('اسکالپ')),DropdownMenuItem(value:TradeType.day,child:Text('روزانه'))],onChanged:(v)=>setState(()=>_type=v??TradeType.scalp)),
      DropdownButtonFormField<String>(value:_marginMode,decoration:const InputDecoration(labelText:'حالت مارجین'),items:const[DropdownMenuItem(value:'isolated',child:Text('ایزوله')),DropdownMenuItem(value:'cross',child:Text('کراس'))],onChanged:(v)=>setState(()=>_marginMode=v??'isolated')),
      _field(_time,'تایم‌فریم'),_field(_margin,'مارجین (USD)',number:true),_field(_lev,'اهرم',number:true),_field(_entry,'قیمت ورود',number:true),_field(_stop,'حد ضرر (اختیاری)',number:true),_field(_target,'حد سود (اختیاری)',number:true),_field(_fee,'کارمزد به ازای هر ۱۰۰ دلار حجم',number:true),_field(_rate,'نرخ دلار به تومان (اختیاری)',number:true),
      _field(_setup,'ستاپ ورود'),_field(_reason,'دلیل ورود',lines:2),_field(_motivation,'وضعیت ذهنی هنگام ورود',lines:2),_field(_scenario,'سناریوی مورد انتظار',lines:2),
    ]))),
    actions:[TextButton(onPressed:()=>Navigator.pop(context),child:const Text('انصراف')),FilledButton(onPressed:(){
      final m=_num(_margin),l=_num(_lev),e=_num(_entry),f=_num(_fee),r=_num(_rate);
      if(_symbol.text.trim().isEmpty||m==null||m<=0||l==null||l<=0||e==null||e<=0||f==null||f<0||r==null){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('نماد، مارجین، اهرم و قیمت ورود را معتبر وارد کنید.')));return;}
      final stop=_stop.text.trim().isEmpty?null:_num(_stop),target=_target.text.trim().isEmpty?null:_num(_target);
      if((_stop.text.trim().isNotEmpty&&(stop==null||stop<=0))||(_target.text.trim().isNotEmpty&&(target==null||target<=0))){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('حد ضرر و حد سود باید عدد مثبت باشند.')));return;}
      Navigator.pop(context,_TradeInput(symbol:_symbol.text.trim(),timeframe:_time.text.trim(),setup:_setup.text,reason:_reason.text,motivation:_motivation.text,scenario:_scenario.text,marginMode:_marginMode,direction:_direction,type:_type,margin:m,leverage:l,entry:e,fee:f,dollarRate:r,stop:stop,target:target));
    },child:const Text('ثبت معامله'))],
  );
  Widget _field(TextEditingController c,String label,{bool number=false,int lines=1})=>Padding(padding:const EdgeInsets.only(bottom:8),child:TextField(controller:c,maxLines:lines,keyboardType:number?const TextInputType.numberWithOptions(decimal:true):TextInputType.text,inputFormatters:number?[FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))]:null,decoration:InputDecoration(labelText:label,border:const OutlineInputBorder())));
}
