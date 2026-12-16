import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'package:portfo_azar/modular_library/shared/typography/app_numeric_text.dart';
import 'package:portfo_azar/modular_library/shared/typography/typography_settings.dart';

class TypographySettingsPage extends StatefulWidget {
  const TypographySettingsPage({super.key});

  @override
  State<TypographySettingsPage> createState() => _TypographySettingsPageState();
}

class _TypographySettingsPageState extends State<TypographySettingsPage> {
  final _settings = TypographySettings.instance;
  bool _saving = false;
  double? _previewTextSize, _previewNumberSize, _previewSymbolSize;

  Future<void> _update({
    double? textSize,
    double? numberSize,
    double? symbolSize,
  }) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await _settings.update(
        textSize: textSize,
        numberSize: numberSize,
        symbolSize: symbolSize,
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('ذخیره اندازه فونت ناموفق بود: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickFont(String slot, String title) async {
    if (_saving) return;
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['ttf', 'otf'],
        allowMultiple: false,
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.single;
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) {
        throw Exception('خواندن محتوای فایل فونت ممکن نشد.');
      }
      if (bytes.length > 8 * 1024 * 1024) {
        throw Exception('حجم فایل فونت نباید بیشتر از ۸ مگابایت باشد.');
      }

      setState(() => _saving = true);
      await _settings.setCustomFont(
        slot: slot,
        fileName: file.name,
        bytes: bytes,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('فونت $title با موفقیت ذخیره شد.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('افزودن فونت ناموفق بود: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _removeFont(String slot, String title) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await _settings.clearCustomFont(slot);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('فونت $title حذف شد و فونت پیش‌فرض سیستم فعال شد.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('حذف فونت ناموفق بود: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _sizeControl({
    required String title,
    required String description,
    required double value,
    required double min,
    required double max,
    required ValueChanged<double> onCommit,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
              Text('${value.toStringAsFixed(0)} px',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            ]),
            Text(description, style: Theme.of(context).textTheme.bodySmall),
            Slider(
              value: value.clamp(min, max).toDouble(),
              min: min,
              max: max,
              divisions: (max - min).round(),
              label: '${value.toStringAsFixed(0)} px',
              onChanged: _saving
                  ? null
                  : (next) => setState(() {
                        if (title == 'اندازه نوشته‌ها') _previewTextSize = next;
                        if (title == 'اندازه اعداد و ارقام') _previewNumberSize = next;
                        if (title == 'اندازه علائم و نمادها') _previewSymbolSize = next;
                      }),
              onChangeEnd: _saving ? null : onCommit,
            ),
          ],
        ),
      ),
    );
  }

  Widget _fontCard({
    required String title,
    required String description,
    required String? fileName,
    required String slot,
  }) {
    final hasFont = fileName != null && fileName.isNotEmpty;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(description, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 10),
          Row(children: [
            const Icon(Icons.font_download_outlined, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                hasFont ? fileName : 'فونت شخصی انتخاب نشده؛ فونت پیش‌فرض سیستم فعال است.',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
              onPressed: _saving ? null : () => _pickFont(slot, title),
              icon: const Icon(Icons.upload_file),
              label: Text(hasFont ? 'جایگزینی فونت' : 'افزودن فونت شخصی'),
            ),
            if (hasFont)
              TextButton.icon(
                onPressed: _saving ? null : () => _removeFont(slot, title),
                icon: const Icon(Icons.delete_outline),
                label: const Text('حذف فونت'),
              ),
          ]),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('تنظیمات فونت')),
        body: AnimatedBuilder(
          animation: _settings,
          builder: (context, _) {
            final textSize = _previewTextSize ?? _settings.textSize;
            final numberSize = _previewNumberSize ?? _settings.numberSize;
            final symbolSize = _previewSymbolSize ?? _settings.symbolSize;
            return ListView(
              padding: const EdgeInsets.all(12),
              children: [
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('اندازه فونت'),
                  subtitle: Text('اندازه هر گروه مستقل ذخیره می‌شود.'),
                ),
                _sizeControl(
                  title: 'اندازه نوشته‌ها',
                  description: 'عنوان‌ها، توضیحات، برچسب‌ها و متن‌های عمومی',
                  value: textSize,
                  min: 12,
                  max: 24,
                  onCommit: (v) => _update(textSize: v),
                ),
                _sizeControl(
                  title: 'اندازه اعداد و ارقام',
                  description: 'قیمت‌ها، موجودی، حجم، درصد و مقادیر مالی',
                  value: numberSize,
                  min: 12,
                  max: 30,
                  onCommit: (v) => _update(numberSize: v),
                ),
                _sizeControl(
                  title: 'اندازه علائم و نمادها',
                  description: 'آیکون‌ها و نمادهای رابط کاربری',
                  value: symbolSize,
                  min: 12,
                  max: 40,
                  onCommit: (v) => _update(symbolSize: v),
                ),
                const Divider(height: 28),
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('فونت‌های شخصی'),
                  subtitle: Text('فونت آماده‌ای در فهرست وجود ندارد؛ فایل فونت خودتان را انتخاب کنید.'),
                ),
                _fontCard(
                  title: 'فونت فارسی و نوشته‌های عمومی',
                  description: 'برای عنوان‌ها، توضیحات و متن‌های فارسی برنامه',
                  fileName: _settings.textFontName,
                  slot: 'text',
                ),
                _fontCard(
                  title: 'فونت اعداد و ارقام',
                  description: 'فونت مستقل برای قیمت‌ها، موجودی‌ها و مقادیر عددی',
                  fileName: _settings.numberFontName,
                  slot: 'number',
                ),
                _fontCard(
                  title: 'فونت انگلیسی و نمادهای معاملاتی',
                  description: 'برای نمادهایی مانند BTCUSDT، ETHUSDT و نوشته‌های لاتین در بخش مقادیر بازار',
                  fileName: _settings.englishFontName,
                  slot: 'english',
                ),
                const SizedBox(height: 8),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('پیش‌نمایش'),
                        const SizedBox(height: 10),
                        Text(
                          'نمونه نوشته فارسی برای بررسی فونت',
                          style: TextStyle(
                            fontFamily: _settings.textFontFamily,
                            fontSize: textSize,
                          ),
                        ),
                        const SizedBox(height: 8),
                        AppNumericText(
                          '۱۲۳۴۵۶۷۸۹۰٫۱۲',
                          style: TextStyle(fontSize: numberSize),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'BTCUSDT   ETHUSDT   XRPUSDT',
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                            fontFamily: _settings.englishFontFamily,
                            fontSize: numberSize,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(children: [
                          Icon(Icons.trending_up, size: symbolSize),
                          const SizedBox(width: 12),
                          Icon(Icons.account_balance_wallet_outlined, size: symbolSize),
                          const SizedBox(width: 12),
                          Icon(Icons.settings_outlined, size: symbolSize),
                        ]),
                      ],
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _saving
                        ? null
                        : () async {
                            await _settings.reset();
                            if (mounted) {
                              setState(() {
                                _previewTextSize = null;
                                _previewNumberSize = null;
                                _previewSymbolSize = null;
                              });
                            }
                          },
                    icon: const Icon(Icons.restart_alt),
                    label: const Text('بازگردانی تنظیمات پیش‌فرض و حذف فونت‌های شخصی'),
                  ),
                ),
                if (_saving) const LinearProgressIndicator(),
                const SizedBox(height: 20),
              ],
            );
          },
        ),
      );
}
