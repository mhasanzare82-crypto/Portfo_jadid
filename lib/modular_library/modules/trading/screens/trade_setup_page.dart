import 'package:flutter/material.dart';
import '../models/custom_field.dart';
import '../repositories/custom_field_repository.dart';
import '../repositories/pre_trade_repository.dart';

class TradeSetupPage extends StatefulWidget {
  const TradeSetupPage({super.key});
  @override State<TradeSetupPage> createState()=>_TradeSetupPageState();
}
class _TradeSetupPageState extends State<TradeSetupPage> with SingleTickerProviderStateMixin{
  final _custom=CustomFieldRepository(),_pre=PreTradeRepository();
  late final _tabs=TabController(length:2,vsync:this);
  List<CustomField> _fields=[];List<Map<String,dynamic>> _items=[];bool _loading=true;
  @override void initState(){super.initState();_load();}
  @override void dispose(){_tabs.dispose();super.dispose();}
  Future<void> _load() async{
    setState(()=>_loading=true);
    try{final r=await Future.wait([_custom.getAllFields(),_pre.getAllItems()]);if(!mounted)return;setState(() { _fields=r[0] as List<CustomField>; _items=r[1] as List<Map<String,dynamic>>; _loading=false; });}
    catch(e){if(mounted)setState(()=>_loading=false);_msg('بارگذاری تنظیمات ناموفق بود: $e',true);}
  }
  void _msg(String s,[bool err=false])=>ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s),backgroundColor:err?Colors.red:null));
  Future<void> _editField([CustomField? old]) async{
    final name=TextEditingController(text:old?.fieldName??''),category=TextEditingController(text:old?.category??'عمومی'),options=TextEditingController(text:old?.options.join(', ')??'');
    var type=old?.fieldType??CustomFieldType.text,isRequired=old?.isRequired??false;
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,setD)=>AlertDialog(title:Text(old==null?'فیلد اختصاصی جدید':'ویرایش فیلد'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
      TextField(controller:name,decoration:const InputDecoration(labelText:'نام فیلد')),
      TextField(controller:category,decoration:const InputDecoration(labelText:'دسته‌بندی')),
      DropdownButtonFormField<CustomFieldType>(initialValue:type,decoration:const InputDecoration(labelText:'نوع داده'),items:CustomFieldType.values.map((t)=>DropdownMenuItem(value:t,child:Text(t.name))).toList(),onChanged:(v)=>setD(()=>type=v??CustomFieldType.text)),
      if(type==CustomFieldType.dropdown)TextField(controller:options,decoration:const InputDecoration(labelText:'گزینه‌ها با کاما جدا شوند')),
      SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('الزامی'),value:isRequired,onChanged:(v)=>setD(()=>isRequired=v)),
    ])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('ذخیره'))])));
    if(ok==true&&name.text.trim().isNotEmpty){
      try{final field=CustomField(fieldId:old?.fieldId,fieldName:name.text.trim(),fieldType:type,category:category.text.trim(),isRequired:isRequired,isEnabled:old?.isEnabled??true,fieldOrder:old?.fieldOrder??_fields.length,options:options.text.split(',').map((x)=>x.trim()).where((x)=>x.isNotEmpty).toList(),createdAt:old?.createdAt??DateTime.now());
        if(old==null){await _custom.createField(field);}else{await _custom.updateField(field);}await _load();}
      catch(e){_msg('ذخیره فیلد ناموفق بود: $e',true);}
    }
    name.dispose();category.dispose();options.dispose();
  }
  Future<void> _editItem([Map<String,dynamic>? old]) async{
    final title=TextEditingController(text:old?['item_title']?.toString()??''),category=TextEditingController(text:old?['category']?.toString()??'عمومی'),folder=TextEditingController(text:old?['folder_name']?.toString()??'');
    var type=old?['item_type']?.toString()??'checkbox',isRequired=(old?['is_required'] as int? ??0)==1;
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,setD)=>AlertDialog(title:Text(old==null?'مورد چک‌لیست جدید':'ویرایش مورد'),content:Column(mainAxisSize:MainAxisSize.min,children:[
      TextField(controller:title,decoration:const InputDecoration(labelText:'عنوان')),
      TextField(controller:category,decoration:const InputDecoration(labelText:'دسته‌بندی')),
      TextField(controller:folder,decoration:const InputDecoration(labelText:'پوشه (اختیاری)')),
      DropdownButtonFormField<String>(initialValue:type,decoration:const InputDecoration(labelText:'نوع پاسخ'),items:const[DropdownMenuItem(value:'checkbox',child:Text('تأیید / عدم تأیید')),DropdownMenuItem(value:'text',child:Text('متن')),DropdownMenuItem(value:'number',child:Text('عدد'))],onChanged:(v)=>setD(()=>type=v??'checkbox')),
      SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('الزامی'),value:isRequired,onChanged:(v)=>setD(()=>isRequired=v)),
    ]),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('ذخیره'))])));
    if(ok==true&&title.text.trim().isNotEmpty){
      try{if(old==null){await _pre.createItem(title:title.text,category:category.text,itemType:type,isRequired:isRequired,folderName:folder.text);}
        else{await _pre.updateItem(itemId:old['item_id'] as int,title:title.text,category:category.text,itemType:type,isRequired:isRequired,folderName:folder.text);}await _load();}
      catch(e){_msg('ذخیره مورد ناموفق بود: $e',true);}
    }
    title.dispose();category.dispose();folder.dispose();
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('تنظیمات مدیریت معاملات'),bottom:TabBar(controller:_tabs,tabs:const[Tab(text:'فیلدهای اختصاصی'),Tab(text:'چک‌لیست پیش از معامله')])),body:_loading?const Center(child:CircularProgressIndicator()):TabBarView(controller:_tabs,children:[
    _fieldList(),_itemList(),
  ]));
  Widget _fieldList()=>ListView(padding:const EdgeInsets.all(12),children:[
    Align(alignment:Alignment.centerRight,child:FilledButton.icon(onPressed:()=>_editField(),icon:const Icon(Icons.add),label:const Text('افزودن فیلد'))),
    ..._fields.map((f)=>Card(child:ListTile(title:Text(f.fieldName),subtitle:Text('${f.category} • ${f.typeName}${f.isRequired?' • الزامی':''}'),leading:Icon(f.isEnabled?Icons.check_circle_outline:Icons.pause_circle_outline),onTap:()=>_editField(f),trailing:PopupMenuButton<String>(onSelected:(v)async{if(f.fieldId==null)return;if(v=='toggle')await _custom.setFieldEnabled(f.fieldId!,!f.isEnabled);if(v=='delete')await _custom.deleteField(f.fieldId!);await _load();},itemBuilder:(_)=>[PopupMenuItem(value:'toggle',child:Text(f.isEnabled?'غیرفعال کردن':'فعال کردن')),const PopupMenuItem(value:'delete',child:Text('بایگانی'))])))),
  ]);
  Widget _itemList()=>ListView(padding:const EdgeInsets.all(12),children:[
    Align(alignment:Alignment.centerRight,child:FilledButton.icon(onPressed:()=>_editItem(),icon:const Icon(Icons.add),label:const Text('افزودن مورد چک‌لیست'))),
    ..._items.map((item)=>Card(child:ListTile(title:Text(item['item_title'].toString()),subtitle:Text('${item['category']} • ${item['item_type']}'),leading:Icon((item['is_enabled'] as int? ??1)==1?Icons.check_circle_outline:Icons.pause_circle_outline),onTap:()=>_editItem(item),trailing:PopupMenuButton<String>(onSelected:(v)async{final id=item['item_id'] as int;if(v=='toggle')await _pre.setEnabled(id,(item['is_enabled'] as int? ??1)==0);if(v=='up')await _pre.moveItemUp(id);if(v=='down')await _pre.moveItemDown(id);if(v=='delete')await _pre.deleteItem(id);await _load();},itemBuilder:(_)=>const[PopupMenuItem(value:'toggle',child:Text('فعال/غیرفعال')),PopupMenuItem(value:'up',child:Text('انتقال به بالا')),PopupMenuItem(value:'down',child:Text('انتقال به پایین')),PopupMenuItem(value:'delete',child:Text('حذف'))])))),
  ]);
}
