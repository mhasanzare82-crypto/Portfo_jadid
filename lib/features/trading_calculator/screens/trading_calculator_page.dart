import 'package:flutter/material.dart';
import '../calculators/trading_calculator.dart';

class TradingCalculatorPage extends StatefulWidget {
  const TradingCalculatorPage({super.key});

  @override
  State<TradingCalculatorPage> createState() => _TradingCalculatorPageState();
}

class _TradingCalculatorPageState extends State<TradingCalculatorPage> {
  final _symbol = TextEditingController(text: 'BTCUSDT');
  final _margin = TextEditingController(text: '100');
  final _leverage = TextEditingController(text: '10');
  final _entry = TextEditingController();
  final _stop = TextEditingController();
  final _target = TextEditingController();
  final _fee = TextEditingController(text: '0.05');
  bool _isLong = true;
  TradingCalculatorResult? _result;
  String? _error;

  @override
  void dispose() {
    for (final controller in [_symbol, _margin, _leverage, _entry, _stop, _target, _fee]) {
      controller.dispose();
    }
    super.dispose();
  }

  double? _value(TextEditingController controller) =>
      double.tryParse(controller.text.trim().replaceAll(',', '.'));

  void _calculate() {
    FocusScope.of(context).unfocus();
    final margin = _value(_margin);
    final leverage = _value(_leverage);
    final entry = _value(_entry);
    final stop = _value(_stop);
    final target = _value(_target);
    final fee = _value(_fee);
    if (margin == null || leverage == null || entry == null || stop == null ||
        target == null || fee == null) {
      setState(() { _result = null; _error = 'لطفاً تمام مقادیر عددی را کامل و صحیح وارد کن.'; });
      return;
    }
    if ((_isLong && (stop >= entry || target <= entry)) ||
        (!_isLong && (stop <= entry || target >= entry))) {
      setState(() {
        _result = null;
        _error = _isLong
            ? 'برای لانگ، حد ضرر باید پایین‌تر و حد سود بالاتر از ورود باشد.'
            : 'برای شورت، حد ضرر باید بالاتر و حد سود پایین‌تر از ورود باشد.';
      });
      return;
    }
    try {
      final result = TradingCalculator.calculate(
        margin: margin,
        leverage: leverage,
        entryPrice: entry,
        stopPrice: stop,
        targetPrice: target,
        feePercent: fee,
      );
      setState(() { _result = result; _error = null; });
    } on ArgumentError catch (e) {
      setState(() { _result = null; _error = e.message?.toString() ?? 'مقادیر واردشده معتبر نیستند.'; });
    }
  }

  Widget _field(TextEditingController controller, String label, {bool numeric = true}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: controller,
          keyboardType: numeric
              ? const TextInputType.numberWithOptions(decimal: true)
              : TextInputType.text,
          decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
          onChanged: (_) { if (_result != null || _error != null) setState(() { _result = null; _error = null; }); },
        ),
      );

  String _format(double value) => value.toStringAsFixed(4);

  Widget _metric(String title, double value, {String suffix = 'USDT'}) => Card(
    child: ListTile(
      title: Text(title),
      trailing: Text('${_format(value)} $suffix',
        style: const TextStyle(fontWeight: FontWeight.w700)),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('ماشین حساب معاملاتی')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _field(_symbol, 'نماد معاملاتی', numeric: false),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: true, label: Text('لانگ'), icon: Icon(Icons.trending_up)),
            ButtonSegment(value: false, label: Text('شورت'), icon: Icon(Icons.trending_down)),
          ],
          selected: {_isLong},
          onSelectionChanged: (values) => setState(() {
            _isLong = values.first;
            _result = null;
            _error = null;
          }),
        ),
        const SizedBox(height: 16),
        _field(_margin, 'مارجین (USDT)'),
        _field(_leverage, 'لوریج (مثلاً 10)'),
        _field(_entry, 'قیمت ورود'),
        _field(_stop, 'قیمت حد ضرر'),
        _field(_target, 'قیمت حد سود'),
        _field(_fee, 'کارمزد هر سمت (%)'),
        const SizedBox(height: 4),
        FilledButton.icon(
          onPressed: _calculate,
          icon: const Icon(Icons.calculate_outlined),
          label: const Text('محاسبه'),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
        if (_result != null) ...[
          const SizedBox(height: 20),
          Text('نتایج محاسبه • ${_symbol.text.trim().toUpperCase()}',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          _metric('ارزش اسمی پوزیشن', _result!.positionValue),
          _metric('حجم دارایی', _result!.quantity, suffix: _symbol.text.trim().toUpperCase()),
          _metric('مارجین موردنیاز', _result!.requiredMargin),
          _metric('مجموع کارمزد رفت‌وبرگشت', _result!.roundTripFee),
          _metric('ریسک تا حد ضرر', _result!.riskAmount),
          _metric('پاداش تا حد سود', _result!.rewardAmount),
          _metric('نسبت ریسک به ریوارد', _result!.riskRewardRatio, suffix: 'R'),
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('محاسبات بر اساس قیمت‌های ورودی و کارمزد یکسان برای ورود و خروج هستند. اسلیپیج، فاندینگ و قوانین حداقل حجم صرافی لحاظ نشده‌اند.',
              style: TextStyle(fontSize: 12, color: Colors.grey)),
          ),
        ],
      ],
    ),
  );
}
