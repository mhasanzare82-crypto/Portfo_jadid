import 'package:flutter/material.dart';
import '../data/project_address_book_data.dart';
import '../repositories/project_address_book_repository.dart';

class ProjectAddressBookPage extends StatefulWidget {
  const ProjectAddressBookPage({super.key});
  @override
  State<ProjectAddressBookPage> createState() => _ProjectAddressBookPageState();
}
class _ProjectAddressBookPageState extends State<ProjectAddressBookPage> {
  final _repository = ProjectAddressBookRepository();
  final _search = TextEditingController();
  List<ProjectAddressBookEntry> _entries = const [];
  bool _loading = true;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
    _search.addListener(() {
      if (mounted) setState(() => _query = _search.text.trim().toLowerCase());
    });
  }
  @override
  void dispose() { _search.dispose(); super.dispose(); }

  Future<void> _load() async {
    if (mounted) setState(() => _loading = true);
    try {
      final entries = await _repository.getEntries();
      if (!mounted) return;
      setState(() { _entries = entries; _loading = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('بارگذاری دفترچه آدرس ناموفق بود: $e')));
    }
  }
  List<ProjectAddressBookEntry> get _filtered {
    if (_query.isEmpty) return _entries;
    return _entries.where((entry) => [entry.branch,entry.feature,entry.status,entry.description,...entry.files].join(' ').toLowerCase().contains(_query)).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filtered;
    return Scaffold(
      appBar: AppBar(title: const Text('دفترچه آدرس'), actions: [IconButton(tooltip:'به‌روزرسانی فهرست',onPressed:_load,icon:const Icon(Icons.refresh))]),
      body: _loading ? const Center(child:CircularProgressIndicator()) : Column(children:[
        Padding(padding:const EdgeInsets.fromLTRB(16,12,16,8),child:TextField(controller:_search,decoration:InputDecoration(hintText:'جست‌وجوی قابلیت، شاخه یا نام فایل',prefixIcon:const Icon(Icons.search),suffixIcon:_query.isEmpty?null:IconButton(onPressed:_search.clear,icon:const Icon(Icons.clear)),border:const OutlineInputBorder()))),
        Padding(padding:const EdgeInsets.symmetric(horizontal:16,vertical:6),child:Row(children:[Text('شاخه‌ها: ' + _entries.length.toString()),const Spacer(),Text('نتیجه: ' + filtered.length.toString())])),
        Expanded(child:filtered.isEmpty?const Center(child:Text('موردی پیدا نشد.')):ListView.builder(padding:const EdgeInsets.fromLTRB(12,4,12,16),itemCount:filtered.length,itemBuilder:(context,index){
          final entry=filtered[index];
          return Card(margin:const EdgeInsets.only(bottom:10),child:ExpansionTile(
            leading:Icon(entry.branch=='main'?Icons.home_outlined:Icons.account_tree_outlined),
            title:Text(entry.branch,textDirection:TextDirection.ltr,textAlign:TextAlign.right,style:const TextStyle(fontWeight:FontWeight.w600)),
            subtitle:Text(entry.feature + '\n' + entry.status),
            childrenPadding:const EdgeInsets.fromLTRB(16,0,16,14),
            expandedCrossAxisAlignment:CrossAxisAlignment.start,
            children:[
              Align(alignment:Alignment.centerRight,child:Text(entry.description)),
              const SizedBox(height:10),
              const Align(alignment:Alignment.centerRight,child:Text('فایل‌های مرتبط',style:TextStyle(fontWeight:FontWeight.bold))),
              const SizedBox(height:4),
              if(entry.files.isEmpty) const Align(alignment:Alignment.centerRight,child:Text('مسیر فایلی ثبت نشده است.'))
              else ...entry.files.map((path)=>Align(alignment:Alignment.centerRight,child:Padding(padding:const EdgeInsets.symmetric(vertical:3),child:SelectableText(path,textDirection:TextDirection.ltr,textAlign:TextAlign.right,style:Theme.of(context).textTheme.bodySmall)))),
            ],
          ));
        })),
      ]),
    );
  }
}