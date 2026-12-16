import 'package:flutter/material.dart';
import 'package:portfo_azar/modular_library/shared/number_formatting/number_format_settings.dart';
import 'package:portfo_azar/modular_library/shared/typography/app_numeric_text.dart';
import '../models/trade.dart';
import '../models/experience.dart';
import '../models/custom_field.dart';
import '../repositories/experience_repository.dart';
import '../repositories/custom_field_repository.dart';
import '../repositories/pre_trade_repository.dart';
import '../repositories/trade_note_repository.dart';
import '../repositories/trade_pnl_history_repository.dart';
import '../repositories/trade_repository.dart';
import '../calculators/pnl_calculator.dart';
import 'package:portfo_azar/modular_library/shared/market_data/market_data_service.dart';
import 'trade_edit_dialog.dart';

class TradeDetailsPage extends StatefulWidget {
  final Trade trade;
  final Future<void> Function() onChanged;
  final Future<void> Function()? onClose;
  const TradeDetailsPage({super.key,required this.trade,required this.onChanged,this.onClose});
  @override State<TradeDetailsPage> createState()=>_TradeDetailsPageState();
}

class _TradeDetailsPageState extends State<TradeDetailsPage> {
  final _experiences=ExperienceRepository();
  final _custom=CustomFieldRepository();
  final _preTrade=PreTradeRepository();
  final _notes=TradeNoteRepository.instance;
  final _history=TradePnlHistoryRepository.instance;
  List<Experience> _experienceItems=[];
  List<CustomField> _fields=[];
  List<Map<String,dynamic>> _preItems=[],_notesItems=[];
  List<TradePnlHistoryPoint> _points=[];
  final Map<int,String> _customValues={},_preValues={};
  final Map<int,TextEditingController> _customControllers={},_preControllers={};
  bool _loading=true;
  final _tradeRepo=TradeRepository();
  @override void initState(){super.initState();_load();}
  @override void dispose(){for(final c in [..._customControllers.values,..._preControllers.values]){c.dispose();}super.dispose();}
  Future<void> _load() async {
    setState(()=>_loading=true);
    try{
      final results=await Future.wait([
        _experiences.getExperiencesForTrade(widget.trade.tradeId),
        _custom.getEnabledFields(),
        _preTrade.getAllItems(enabledOnly:true),
        _custom.getTradeValues(widget.trade.tradeId),
        _preTrade.getTradeValues(widget.trade.tradeId),
        _notes.getNotesByAsset(widget.trade.assetSymbol),
        _history.getHistory(widget.trade.tradeId),
      ]);
      if(!mounted)return;
      _experienceItems=results[0] as List<Experience>;
      _fields=results[1] as List<CustomField>;
      _preItems=results[2] as List<Map<String,dynamic>>;
      _customValues.addAll(results[3] as Map<int,String>);
      _preValues.addAll(results[4] as Map<int,String>);
      _notesItems=results[5] as List<Map<String,dynamic>>;
      _points=results[6] as List<TradePnlHistoryPoint>;
      for(final f in _fields){final id=f.fieldId;if(id!=null)_customControllers.putIfAbsent(id,()=>TextEditingController(text:_customValues[id]??''));}
      for(final item in _preItems){final id=item['item_id'] as int;_preControllers.putIfAbsent(id,()=>TextEditingController(text:_preValues[id]??''));}
      setState(()=>_loading=false);
    }catch(e){if(mounted)setState(()=>_loading=false);_message('بارگذاری جزئیات ناموفق بود: $e',true);}
  }
  void _message(String s,[bool error=false])=>ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s),backgroundColor:error?Colors.red:null));
  Future<void> _editTrade() async {
    final updated=await showDialog<Trade>(context:context,builder:(_)=>TradeEditDialog(trade:widget.trade));
    if(updated==null)return;
    try{await _tradeRepo.updateTrade(updated);await widget.onChanged();if(mounted)Navigator.pop(context);}
    catch(e){_message('ویرایش معامله ناموفق بود: $e',true);}
  }
  Future<void> _saveValues() async {
    try{
      final cv={for(final e in _customControllers.entries)e.key:e.value.text};
      final pv={for(final e in _preControllers.entries)e.key:e.value.text};
      await _custom.saveTradeValues(widget.trade.tradeId,cv);
      await _preTrade.saveTradeValues(widget.trade.tradeId,pv);
      _message('فیلدهای اختصاصی و چک‌لیست ذخیره شدند.');
    }catch(e){_message('ذخیره اطلاعات ناموفق بود: $e',true);}
  }
  Future<void> _addExperience() async {
    final title=TextEditingController(),body=TextEditingController();
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('ثبت تجربه معامله'),content:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:title,decoration:const InputDecoration(labelText:'عنوان تجربه')),
        TextField(controller:body,minLines:3,maxLines:6,decoration:const InputDecoration(labelText:'شرح تجربه')),
      ]),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('ذخیره'))],
    ));
    if(ok==true){
      try{await _experiences.createExperience(Experience(experienceId:DateTime.now().microsecondsSinceEpoch.toString(),tradeId:widget.trade.tradeId,experienceTitle:title.text.trim(),experienceDescription:body.text.trim(),experienceCreatedAt:DateTime.now()));await _load();}
      catch(e){_message('ثبت تجربه ناموفق بود: $e',true);}
    }
    title.dispose();body.dispose();
  }
  Future<void> _deleteExperience(Experience e) async {
    await _experiences.deleteExperience(e.experienceId);await _load();
  }
  Future<void> _addNote() async {
    final title=TextEditingController(),body=TextEditingController();
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('یادداشت مرتبط با دارایی'),content:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:title,decoration:const InputDecoration(labelText:'عنوان')),
        TextField(controller:body,minLines:3,maxLines:6,decoration:const InputDecoration(labelText:'متن یادداشت')),
      ]),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('ذخیره'))],
    ));
    if(ok==true&&title.text.trim().isNotEmpty){
      try{await _notes.createNote(title:title.text,content:body.text,assetSymbol:widget.trade.assetSymbol,noteType:'یادداشت معامله');await _load();}
      catch(e){_message('ثبت یادداشت ناموفق بود: $e',true);}
    }
    title.dispose();body.dispose();
  }
  @override Widget build(BuildContext context){
    final t=widget.trade;
    return Scaffold(appBar:AppBar(title:Text('جزئیات ${t.assetSymbol}'),actions:[IconButton(onPressed:_editTrade,icon:const Icon(Icons.edit_outlined),tooltip:'ویرایش معامله'),IconButton(onPressed:_load,icon:const Icon(Icons.refresh))]),
      body:_loading?const Center(child:CircularProgressIndicator()):AnimatedBuilder(
        animation: MarketDataService.instance,
        builder: (context, _) {
          final candidatePrice = t.tradeStatus == TradeStatus.open
              ? MarketDataService.instance.priceFor(t.assetSymbol)
              : null;
          final updatedAt = t.tradeStatus == TradeStatus.open
              ? MarketDataService.instance.updatedAtFor(t.assetSymbol)
              : null;
          final livePrice = candidatePrice != null && candidatePrice > 0 &&
                  updatedAt != null &&
                  DateTime.now().difference(updatedAt) <= const Duration(minutes: 2)
              ? candidatePrice
              : null;
          final livePnl = livePrice == null ? null : PnlCalculator.netPnl(t, livePrice);
          final liveRoi = livePnl == null || t.marginAmount <= 0
              ? null
              : livePnl / t.marginAmount * 100;
          return ListView(padding:const EdgeInsets.all(14),children:[
        _section('مشخصات معامله',[
          _row('وضعیت',t.tradeStatus==TradeStatus.open?'باز':'بسته'),
          _row('جهت',t.tradeDirection==TradeDirection.long?'لانگ':'شورت'),
          _row('نوع',t.tradeType==TradeType.scalp?'اسکالپ':'روزانه'),
          _row('قیمت ورود',_n(t.entryPrice),numeric:true),_row('قیمت خروج',t.tradeStatus==TradeStatus.closed?_n(t.exitPrice):'هنوز ثبت نشده',numeric:t.tradeStatus==TradeStatus.closed),
          _row('مارجین','${t.marginAmount} USD',numeric:true),_row('اهرم','${t.leverageValue}x',numeric:true),
          _row('حجم','${t.volumeAmount} USD',numeric:true),_row('حد ضرر',_n(t.stopPrice),numeric:true),_row('حد سود',_n(t.targetPrice),numeric:true),
          _row('کارمزد','${t.tradeFee} USD',numeric:true),
          if(t.tradeStatus==TradeStatus.open) _row('قیمت لحظه‌ای',livePrice == null ? 'قیمت در دسترس نیست' : NumberFormatSettings.instance.formatNumber(livePrice),numeric:livePrice!=null),
          _row('سود/زیان',t.tradeStatus==TradeStatus.closed
              ? '${NumberFormatSettings.instance.formatNumber(t.finalPnl)} USD'
              : livePnl == null ? 'در انتظار قیمت معتبر' : '${NumberFormatSettings.instance.formatNumber(livePnl)} USD',numeric:t.tradeStatus==TradeStatus.closed||livePnl!=null),
          if(t.tradeStatus==TradeStatus.open) _row('بازده مارجین',liveRoi == null ? '—' : '${NumberFormatSettings.instance.formatNumber(liveRoi)}%',numeric:liveRoi!=null),
          _row('نسبت ریسک به بازده',t.tradeRiskReward.toStringAsFixed(2),numeric:true),
          _row('زمان ورود',t.entryTime.toLocal().toString()),
        ]),
        if(t.tradeStatus==TradeStatus.open && widget.onClose!=null) Padding(padding:const EdgeInsets.only(bottom:12),child:FilledButton.icon(onPressed:widget.onClose,icon:const Icon(Icons.check_circle_outline),label:const Text('بستن معامله'))),
        _section('تاریخچه سود و زیان',_points.isEmpty?[const Text('هنوز داده‌ای ثبت نشده است.')]:_points.map((p)=>_row('${p.recordedAt.toLocal()}', '${p.marketPrice} • ${p.pnlUsdt.toStringAsFixed(2)} USD • ${p.roiPercent.toStringAsFixed(2)}%',numeric:true)).toList()),
        _section('چک‌لیست پیش از معامله',[
          if(_preItems.isEmpty)const Text('موردی در چک‌لیست تعریف نشده است.'),
          ..._preItems.map((item){final id=item['item_id'] as int;final type=(item['item_type']??'text').toString().toLowerCase();if(type=='checkbox'||type=='boolean'||type=='check')return CheckboxListTile(contentPadding:EdgeInsets.zero,title:Text(item['item_title'].toString()),value:_preValues[id]=='true',onChanged:(v)=>setState(()=>_preControllers[id]!.text=(v??false).toString()));return Padding(padding:const EdgeInsets.only(bottom:8),child:TextField(controller:_preControllers[id],decoration:InputDecoration(labelText:item['item_title'].toString(),border:const OutlineInputBorder())));}),
        ]),
        _section('فیلدهای اختصاصی معامله',[
          if(_fields.isEmpty)const Text('فیلد اختصاصی فعالی تعریف نشده است.'),
          ..._fields.map((f){final id=f.fieldId;if(id==null)return const SizedBox.shrink();return Padding(padding:const EdgeInsets.only(bottom:8),child:TextField(controller:_customControllers[id],decoration:InputDecoration(labelText:'${f.fieldName} • ${f.category}',border:const OutlineInputBorder())));}),
          Align(alignment:Alignment.centerRight,child:FilledButton.icon(onPressed:_saveValues,icon:const Icon(Icons.save),label:const Text('ذخیره چک‌لیست و فیلدها'))),
        ]),
        _section('تجربه‌های ثبت‌شده',[
          Align(alignment:Alignment.centerRight,child:TextButton.icon(onPressed:_addExperience,icon:const Icon(Icons.add),label:const Text('افزودن تجربه'))),
          if(_experienceItems.isEmpty)const Text('تجربه‌ای ثبت نشده است.'),
          ..._experienceItems.map((e)=>Card(child:ListTile(title:Text(e.experienceTitle.isEmpty?'بدون عنوان':e.experienceTitle),subtitle:Text(e.experienceDescription),trailing:IconButton(onPressed:()=>_deleteExperience(e),icon:const Icon(Icons.delete_outline))))),
        ]),
        _section('یادداشت‌های مرتبط با دارایی',[
          Align(alignment:Alignment.centerRight,child:TextButton.icon(onPressed:_addNote,icon:const Icon(Icons.add),label:const Text('افزودن یادداشت'))),
          if(_notesItems.isEmpty)const Text('یادداشتی برای این نماد ثبت نشده است.'),
          ..._notesItems.map((n)=>Card(child:ListTile(title:Text(n['title']?.toString()??''),subtitle:Text(n['content']?.toString()??'',maxLines:3,overflow:TextOverflow.ellipsis)))),
        ]),
      ]);
        },
      ),
    );
  }
  String _n(double? v)=>v==null?'—':v.toString();
  Widget _section(String title,List<Widget> children)=>Card(margin:const EdgeInsets.only(bottom:14),child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[Text(title,style:Theme.of(context).textTheme.titleMedium),const Divider(),...children])));
  Widget _row(String a,String b,{bool numeric=false})=>Padding(padding:const EdgeInsets.symmetric(vertical:4),child:Row(children:[Expanded(child:Text(a)),Flexible(child:numeric?AppNumericText(b,textAlign:TextAlign.start):Text(b,textAlign:TextAlign.start))]));
}