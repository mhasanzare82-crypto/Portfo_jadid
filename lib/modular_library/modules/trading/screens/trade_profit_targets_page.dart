import 'package:flutter/material.dart';
import '../models/trade.dart';
import '../repositories/trade_repository.dart';

class TradeProfitTargetsPage extends StatefulWidget {
  const TradeProfitTargetsPage({super.key});
  @override
  State<TradeProfitTargetsPage> createState() => _TradeProfitTargetsPageState();
}

class _TradeProfitTargetsPageState extends State<TradeProfitTargetsPage> {
  final TradeRepository _repository = TradeRepository();
  List<Trade> _trades = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final trades = await _repository.getOpenTrades();
      if (!mounted) return;
      setState(() { _trades = trades; _loading = false; });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      _message('دریافت معاملات باز ناموفق بود: $error', true);
    }
  }

  Future<void> _editTarget(Trade trade) async {
    final controller = TextEditingController(text: trade.targetPrice?.toString() ?? '');
    final result = await showDialog<double?>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('تارگت سود ${trade.assetSymbol}'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(labelText: 'قیمت هدف سود', hintText: 'مثلاً 2500.50'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
          TextButton(onPressed: () => Navigator.pop(context, -1), child: const Text('حذف تارگت')),
          FilledButton(
            onPressed: () {
              final value = double.tryParse(controller.text.trim().replaceAll(',', '.'));
              if (value == null || !value.isFinite || value <= 0) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('قیمت هدف باید عددی مثبت و معتبر باشد.')));
                return;
              }
              Navigator.pop(context, value);
            },
            child: const Text('ذخیره'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result == null) return;
    try {
      final updated = trade.copyWith(targetPrice: result == -1 ? null : result);
      await _repository.updateTrade(updated);
      await _load();
      _message(result == -1 ? 'تارگت حذف شد.' : 'تارگت سود ذخیره شد.');
    } catch (error) {
      _message('ذخیره تارگت ناموفق بود: $error', true);
    }
  }

  void _message(String value, [bool error = false]) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(value),
      backgroundColor: error ? Colors.red : null,
    ));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('مدیریت تارگت‌های سود معاملاتی')),
    body: _loading
      ? const Center(child: CircularProgressIndicator())
      : RefreshIndicator(
          onRefresh: _load,
          child: _trades.isEmpty
            ? ListView(children: const [Padding(padding: EdgeInsets.all(32), child: Center(child: Text('معامله بازی برای تعیین تارگت وجود ندارد.')))])
            : ListView.separated(
                padding: const EdgeInsets.all(12),
                itemCount: _trades.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final trade = _trades[index];
                  return Card(child: ListTile(
                    leading: const Icon(Icons.flag_outlined),
                    title: Text(trade.assetSymbol, style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('ورود: ${trade.entryPrice?.toStringAsFixed(4) ?? '—'} • ${trade.tradeDirection == TradeDirection.long ? 'لانگ' : 'شورت'}'),
                    trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                      const Text('تارگت سود'),
                      Text(trade.targetPrice?.toStringAsFixed(4) ?? 'تنظیم نشده', style: const TextStyle(fontWeight: FontWeight.w600)),
                    ]),
                    onTap: () => _editTarget(trade),
                  ));
                },
              ),
        ),
  );
}
