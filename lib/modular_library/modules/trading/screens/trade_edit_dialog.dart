import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/trade.dart';
import '../calculators/pnl_calculator.dart';

class TradeEditDialog extends StatefulWidget {
  final Trade trade;
  const TradeEditDialog({super.key,required this.trade});
  @override State<TradeEditDialog> createState()=>_TradeEditDialogState();
}
class _TradeEditDialogState extends State<TradeEditDialog>{
  late final _symbol=TextEditingController(text:widget.trade.assetSymbol);
  late final _time=TextEditingController(text:widget.trade.tradeTimeframe);
  late final _margin=TextEditingController(text:widget.trade.marginAmount.toString());
  late final _lev=TextEditingController(text:widget.trade.leverageValue.toString());
  late final _entry=TextEditingController(text:widget.trade.entryPrice?.toString()??'');
  late final _stop=TextEditingController(text:widget.trade.stopPrice?.toString()??'');
  late final _target=TextEditingController(text:widget.trade.targetPrice?.toString()??'');
  late final _fee=TextEditingController(text:widget.trade.feePerHundred.toString());
  late final _reason=TextEditingController(text:widget.trade.entryReason);
  double? _parse(TextEditingController c)=>double.tryParse(c.text.trim().replaceAll(',','.'));
  @override void dispose(){for(final c in [_symbol,_time,_margin,_lev,_entry,_stop,_target,_fee,_reason]){c.dispose();}super.dispose();}
  @override Widget build(BuildContext context)=>AlertDialog(
    title:const Text('ویرایش معامله'),
    content:SizedBox(width:460,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
      _field(_symbol,'نماد'),_field(_time,'تایم‌فریم'),_field(_margin,'مارجین',numeric:true),_field(_lev,'اهرم',numeric:true),_field(_entry,'قیمت ورود',numeric:true),_field(_stop,'حد ضرر',numeric:true),_field(_target,'حد سود',numeric:true),_field(_fee,'کارمزد به ازای هر ۱۰۰ دلار حجم',numeric:true),_field(_reason,'دلیل ورود',lines:3),
    ]))),
    actions:[TextButton(onPressed:()=>Navigator.pop(context),child:const Text('انصراف')),FilledButton(onPressed:(){
      final m=_parse(_margin),l=_parse(_lev),e=_parse(_entry),f=_parse(_fee);
      final stop=_stop.text.trim().isEmpty?null:_parse(_stop),target=_target.text.trim().isEmpty?null:_parse(_target);
      if(_symbol.text.trim().isEmpty||m==null||m<=0||l==null||l<=0||e==null||e<=0||f==null||f<0||
        (_stop.text.trim().isNotEmpty&&(stop==null||stop<=0))||(_target.text.trim().isNotEmpty&&(target==null||target<=0))){
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('مقادیر معامله را بررسی کنید.')));return;
      }
      final old=widget.trade;
      final draft=old.copyWith(assetSymbol:_symbol.text.trim().toUpperCase(),tradeTimeframe:_time.text.trim(),
        marginAmount:m,leverageValue:l,volumeAmount:m*l,entryPrice:e,stopPrice:stop,targetPrice:target,
        feePerHundred:f,tradeFee:m*l*f/100,entryReason:_reason.text,
        riskDistance:stop==null?0:(e-stop).abs(),rewardDistance:target==null?0:(target-e).abs());
      Navigator.pop(context,draft.copyWith(riskValue:PnlCalculator.riskValue(draft),
        rewardValue:PnlCalculator.rewardValue(draft),tradeRiskReward:PnlCalculator.riskReward(draft)));
    },child:const Text('ذخیره تغییرات'))],
  );
  Widget _field(TextEditingController c,String label,{bool numeric=false,int lines=1})=>Padding(padding:const EdgeInsets.only(bottom:8),child:TextField(controller:c,maxLines:lines,keyboardType:numeric?const TextInputType.numberWithOptions(decimal:true):TextInputType.text,inputFormatters:numeric?[FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))]:null,decoration:InputDecoration(labelText:label,border:const OutlineInputBorder())));
}
