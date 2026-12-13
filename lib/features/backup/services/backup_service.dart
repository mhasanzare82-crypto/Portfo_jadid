import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:sqflite/sqflite.dart';
import '../../../database/app_database.dart';

class BackupService {
  Future<Map<String, List<Map<String, Object?>>>> _readTables() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.rawQuery("SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' ORDER BY name");
    final result = <String, List<Map<String, Object?>>>{};
    for (final row in rows) {
      final name = row['name'] as String;
      final data = await db.query(name);
      result[name] = data.map((item) => Map<String, Object?>.from(item)).toList();
    }
    return result;
  }

  Future<void> exportFullBackup() async {
    final payload = <String, Object?>{
      'format': 'portfo_full_backup', 'version': 1,
      'created_at': DateTime.now().toIso8601String(),
      'database_version': 7, 'tables': await _readTables(),
    };
    final bytes = Uint8List.fromList(utf8.encode(const JsonEncoder.withIndent('  ').convert(payload)));
    await FilePicker.platform.saveFile(
      fileName: 'portfo_backup_${DateTime.now().millisecondsSinceEpoch}.json', bytes: bytes);
  }

  Future<void> restoreFullBackup() async {
    final picked = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['json'], withData: true);
    if (picked == null || picked.files.isEmpty) return;
    final bytes = picked.files.single.bytes;
    if (bytes == null) throw StateError('خواندن فایل انتخاب‌شده ممکن نشد.');
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map || decoded['format'] != 'portfo_full_backup' || decoded['version'] != 1 || decoded['tables'] is! Map) {
      throw const FormatException('ساختار فایل پشتیبان معتبر نیست.');
    }
    final source = decoded['tables'] as Map;
    final db = await AppDatabase.instance.database;
    final schema = await db.rawQuery("SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' ORDER BY name");
    final known = schema.map((e) => e['name'] as String).toList();
    for (final name in known) {
      if (!source.containsKey(name) || source[name] is! List) throw FormatException('فایل پشتیبان ناقص است؛ جدول $name وجود ندارد.');
      for (final row in source[name] as List) {
        if (row is! Map || row.keys.any((key) => key is! String)) throw FormatException('ساختار رکوردهای جدول $name معتبر نیست.');
      }
    }
    for (final name in source.keys) {
      if (name is! String || !known.contains(name)) throw FormatException('جدول ناشناخته در فایل پشتیبان: $name');
    }
    await db.transaction((tx) async {
      await tx.execute('PRAGMA defer_foreign_keys = ON');
      for (final table in known.reversed) { await tx.delete(table); }
      for (final table in known) {
        for (final row in source[table] as List) {
          await tx.insert(table, Map<String, Object?>.from(row as Map), conflictAlgorithm: ConflictAlgorithm.abort);
        }
      }
    });
  }

  Future<List<Map<String, Object?>>> _closedTrades() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('trades', where: 'trade_status = ?', whereArgs: ['closed'], orderBy: 'exit_time DESC');
    return rows.map((row) => Map<String, Object?>.from(row)).toList();
  }

  List<(String, String)> _columns() => const [
    ('trade_id','شناسه'),('asset_symbol','نماد'),('trade_direction','جهت'),('trade_type','نوع'),
    ('trade_timeframe','تایم‌فریم'),('entry_time','زمان ورود'),('exit_time','زمان خروج'),
    ('entry_price','قیمت ورود'),('exit_price','قیمت خروج'),('stop_price','حد ضرر'),
    ('target_price','حد سود'),('margin_amount','مارجین'),('leverage_value','اهرم'),
    ('volume_amount','حجم'),('trade_fee','کارمزد'),('final_pnl','سود و زیان نهایی'),
    ('final_roi_percent','بازده درصدی'),('final_roi_dollar','بازده دلاری'),
    ('final_risk_reward','ریسک به بازده'),('duration_seconds','مدت معامله (ثانیه)'),
    ('entry_setup','ستاپ ورود'),('entry_reason','دلیل ورود'),
    ('entry_motivation','وضعیت ذهنی'),('expected_scenario','سناریوی مورد انتظار'),
  ];

  Future<void> exportClosedTradesExcel() async {
    final rows = await _closedTrades();
    final book = Excel.createExcel();
    final sheet = book['معاملات بسته'];
    final cols = _columns();
    sheet.appendRow(cols.map((c) => TextCellValue(c.$2)).toList());
    for (final row in rows) {
      sheet.appendRow(cols.map((c) => TextCellValue(row[c.$1]?.toString() ?? '')).toList());
    }
    final bytes = book.encode();
    if (bytes == null) throw StateError('ساخت فایل Excel ناموفق بود.');
    await FilePicker.platform.saveFile(fileName: 'closed_trades_${DateTime.now().millisecondsSinceEpoch}.xlsx', bytes: Uint8List.fromList(bytes));
  }

  Future<void> exportClosedTradesDocx() async {
    final rows = await _closedTrades();
    final lines = <String>['گزارش معاملات بسته‌شده','تعداد معاملات: ${rows.length}',''];
    for (var i = 0; i < rows.length; i++) {
      lines.add('معامله ${i + 1}');
      for (final col in _columns()) { lines.add('${col.$2}: ${rows[i][col.$1] ?? ''}'); }
      lines.add('');
    }
    await _saveDocx('closed_trades', lines);
  }

  Future<Map<String, Object?>> _performance() async {
    final db = await AppDatabase.instance.database;
    final rows = await _closedTrades();
    final account = await db.query('account_info', limit: 1);
    final pnl = rows.fold<double>(0, (sum, row) => sum + ((row['final_pnl'] as num?)?.toDouble() ?? 0));
    return {
      'تاریخ تهیه گزارش': DateTime.now().toIso8601String(),
      'تعداد معاملات بسته': rows.length,
      'سود و زیان تحقق‌یافته (USD)': pnl,
      'سرمایه اولیه': account.isEmpty ? 0 : account.first['initial_balance'] ?? 0,
      'معاملات سودده': rows.where((r) => ((r['final_pnl'] as num?)?.toDouble() ?? 0) > 0).length,
      'معاملات زیان‌ده': rows.where((r) => ((r['final_pnl'] as num?)?.toDouble() ?? 0) < 0).length,
      'معاملات سربه‌سر': rows.where((r) => ((r['final_pnl'] as num?)?.toDouble() ?? 0) == 0).length,
    };
  }

  Future<void> exportPerformanceExcel() async {
    final data = await _performance();
    final book = Excel.createExcel();
    final sheet = book['گزارش عملکرد'];
    sheet.appendRow([TextCellValue('شاخص'), TextCellValue('مقدار')]);
    for (final item in data.entries) {
      sheet.appendRow([TextCellValue(item.key), TextCellValue(item.value.toString())]);
    }
    final bytes = book.encode();
    if (bytes == null) throw StateError('ساخت فایل Excel ناموفق بود.');
    await FilePicker.platform.saveFile(fileName: 'performance_${DateTime.now().millisecondsSinceEpoch}.xlsx', bytes: Uint8List.fromList(bytes));
  }

  Future<void> exportPerformanceDocx() async {
    final data = await _performance();
    await _saveDocx('performance', [
      'گزارش عملکرد پرتفوی',
      ...data.entries.map((e) => '${e.key}: ${e.value}'),
      '',
      'این گزارش بر اساس معاملات بسته‌شده و سود/زیان تحقق‌یافته تهیه شده است؛ سود شناور معاملات باز در آن محاسبه نشده است.',
    ]);
  }

  Future<void> _saveDocx(String prefix, List<String> paragraphs) async {
    String xml(String value) => value.replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;');
    final body = paragraphs.map((line) => '<w:p><w:r><w:t xml:space="preserve">${xml(line)}</w:t></w:r></w:p>').join();
    final document = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>$body<w:sectPr/></w:body></w:document>';
    final archive = Archive();
    void add(String name, String content) {
      final data = utf8.encode(content);
      archive.addFile(ArchiveFile(name, data.length, data));
    }
    add('[Content_Types].xml', '<?xml version="1.0" encoding="UTF-8"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>');
    add('_rels/.rels', '<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>');
    add('word/document.xml', document);
    final bytes = ZipEncoder().encode(archive);
    if (bytes == null) throw StateError('ساخت فایل Word ناموفق بود.');
    await FilePicker.platform.saveFile(fileName: '${prefix}_${DateTime.now().millisecondsSinceEpoch}.docx', bytes: Uint8List.fromList(bytes));
  }
}