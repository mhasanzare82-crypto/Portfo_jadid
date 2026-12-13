import 'package:flutter/material.dart';
import '../calculators/trading_calculator.dart';

class TradingCalculatorPage extends StatefulWidget {
  const TradingCalculatorPage({super.key});

  @override
  State<TradingCalculatorPage> createState() => _TradingCalculatorPageState();
}

class _TradingCalculatorPageState extends State<TradingCalculatorPage> {
  // Palette and component geometry follow Portfo_asli's AppColors/theme.
  static const Color _background = Color(0xFF0D1117);
  static const Color _mainFrame = Color(0xFF0B1F3A);
  static const Color _boxBackground = Color(0xFF172033);
  static const Color _text = Colors.white;
  static const Color _secondaryText = Color(0xFFB0B8C4);
  static const Color _border = Color(0xFF374151);
  static const Color _blue = Color(0xFF2196F3);
  static const Color _green = Color(0xFF00C853);
  static const Color _red = Color(0xFFF44336);
  static const Color _orange = Color(0xFFFF9800);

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
    for (final controller in [
      _symbol, _margin, _leverage, _entry, _stop, _target, _fee,
    ]) {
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

    if (margin == null || leverage == null || entry == null ||
        stop == null || target == null || fee == null) {
      setState(() {
        _result = null;
        _error = 'لطفاً تمام مقادیر عددی را کامل و صحیح وارد کن.';
      });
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
      setState(() {
        _result = result;
        _error = null;
      });
    } on ArgumentError catch (error) {
      setState(() {
        _result = null;
        _error = error.message?.toString() ?? 'مقادیر واردشده معتبر نیستند.';
      });
    }
  }

  void _clearResult() {
    if (_result != null || _error != null) {
      setState(() {
        _result = null;
        _error = null;
      });
    }
  }

  String _format(double value) => value.toStringAsFixed(4);

  Widget _sectionCard({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) => Card(
    color: _mainFrame,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    margin: const EdgeInsets.only(bottom: 14),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: const BorderSide(color: _border),
    ),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, color: _blue, size: 21),
              const SizedBox(width: 9),
              Text(
                title,
                style: const TextStyle(
                  color: _text,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    ),
  );

  Widget _field(
    TextEditingController controller,
    String label, {
    bool numeric = true,
    String? suffix,
  }) => TextField(
    controller: controller,
    keyboardType: numeric
        ? const TextInputType.numberWithOptions(decimal: true)
        : TextInputType.text,
    textDirection: numeric ? TextDirection.ltr : TextDirection.ltr,
    textAlign: TextAlign.left,
    style: const TextStyle(color: _text, fontSize: 14),
    decoration: InputDecoration(
      labelText: label,
      suffixText: suffix,
      filled: true,
      fillColor: _boxBackground,
      labelStyle: const TextStyle(color: _secondaryText, fontSize: 13),
      suffixStyle: const TextStyle(color: _secondaryText),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _blue, width: 2),
      ),
    ),
    onChanged: (_) => _clearResult(),
  );

  Widget _twoFields(Widget first, Widget second) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: first),
      const SizedBox(width: 10),
      Expanded(child: second),
    ],
  );

  Widget _directionSelector() => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: _boxBackground,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: _border),
    ),
    child: Row(
      children: [
        Expanded(
          child: _directionButton(
            label: 'لانگ',
            icon: Icons.trending_up_rounded,
            selected: _isLong,
            color: _green,
            onTap: () => setState(() {
              _isLong = true;
              _result = null;
              _error = null;
            }),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: _directionButton(
            label: 'شورت',
            icon: Icons.trending_down_rounded,
            selected: !_isLong,
            color: _red,
            onTap: () => setState(() {
              _isLong = false;
              _result = null;
              _error = null;
            }),
          ),
        ),
      ],
    ),
  );

  Widget _directionButton({
    required String label,
    required IconData icon,
    required bool selected,
    required Color color,
    required VoidCallback onTap,
  }) => Material(
    color: selected ? color.withValues(alpha: 0.16) : Colors.transparent,
    borderRadius: BorderRadius.circular(8),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: selected ? color : _secondaryText),
            const SizedBox(width: 7),
            Text(
              label,
              style: TextStyle(
                color: selected ? color : _secondaryText,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _metric(String title, double value, {
    String suffix = 'USDT',
    Color? valueColor,
  }) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
    decoration: BoxDecoration(
      color: _boxBackground,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: _border),
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(color: _secondaryText, fontSize: 13),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            '${_format(value)} $suffix',
            textAlign: TextAlign.end,
            style: TextStyle(
              color: valueColor ?? _text,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _background,
    appBar: AppBar(
      title: const Text('ماشین حساب معاملاتی'),
      backgroundColor: _mainFrame,
      foregroundColor: _text,
      elevation: 0,
    ),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 24),
      children: [
        _sectionCard(
          title: 'مشخصات معامله',
          icon: Icons.candlestick_chart_rounded,
          children: [
            _field(_symbol, 'نماد معاملاتی', numeric: false),
            const SizedBox(height: 12),
            _directionSelector(),
          ],
        ),
        _sectionCard(
          title: 'پارامترهای پوزیشن',
          icon: Icons.tune_rounded,
          children: [
            _twoFields(
              _field(_margin, 'مارجین', suffix: 'USDT'),
              _field(_leverage, 'لوریج', suffix: 'X'),
            ),
            const SizedBox(height: 12),
            _field(_entry, 'قیمت ورود'),
          ],
        ),
        _sectionCard(
          title: 'مدیریت ریسک',
          icon: Icons.shield_outlined,
          children: [
            _twoFields(
              _field(_stop, 'حد ضرر (SL)'),
              _field(_target, 'حد سود (TP)'),
            ),
            const SizedBox(height: 12),
            _field(_fee, 'کارمزد هر سمت', suffix: '%'),
          ],
        ),
        SizedBox(
          height: 48,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: _blue,
              foregroundColor: _text,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: _calculate,
            icon: const Icon(Icons.calculate_outlined),
            label: const Text(
              'محاسبه',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _red.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _red.withValues(alpha: 0.6)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.error_outline, color: _red, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _error!,
                    style: const TextStyle(color: _text, height: 1.5),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (_result != null) ...[
          const SizedBox(height: 18),
          _sectionCard(
            title: 'نتایج محاسبه • ${_symbol.text.trim().toUpperCase()}',
            icon: Icons.analytics_outlined,
            children: [
              _metric('ارزش اسمی پوزیشن', _result!.positionValue),
              const SizedBox(height: 8),
              _metric(
                'حجم دارایی',
                _result!.quantity,
                suffix: _symbol.text.trim().toUpperCase(),
              ),
              const SizedBox(height: 8),
              _metric('مارجین موردنیاز', _result!.requiredMargin),
              const SizedBox(height: 8),
              _metric('مجموع کارمزد رفت‌وبرگشت', _result!.roundTripFee),
              const SizedBox(height: 8),
              _metric('ریسک تا حد ضرر', _result!.riskAmount, valueColor: _red),
              const SizedBox(height: 8),
              _metric('پاداش تا حد سود', _result!.rewardAmount, valueColor: _green),
              const SizedBox(height: 8),
              _metric(
                'نسبت ریسک به ریوارد',
                _result!.riskRewardRatio,
                suffix: 'R',
                valueColor: _orange,
              ),
              const SizedBox(height: 12),
              const Text(
                'محاسبات بر اساس قیمت‌های ورودی و کارمزد یکسان برای ورود و خروج هستند. اسلیپیج، فاندینگ و قوانین حداقل حجم صرافی لحاظ نشده‌اند.',
                style: TextStyle(
                  color: _secondaryText,
                  fontSize: 12,
                  height: 1.6,
                ),
              ),
            ],
          ),
        ],
      ],
    ),
  );
}
