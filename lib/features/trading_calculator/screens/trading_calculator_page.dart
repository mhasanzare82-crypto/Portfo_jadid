import 'dart:async';

import 'package:flutter/material.dart';
import '../../../core/market_data/market_data_service.dart';
import '../../account_management/models/asset.dart';
import '../../account_management/repositories/asset_repository.dart';
import '../../market/models/lbank_ticker.dart';
import '../../trade_management/models/trade.dart';
import '../../trade_management/repositories/trade_repository.dart';
import '../calculators/trading_calculator.dart';

class TradingCalculatorPage extends StatefulWidget {
  const TradingCalculatorPage({super.key});

  @override
  State<TradingCalculatorPage> createState() => _TradingCalculatorPageState();
}

class _TradingCalculatorPageState extends State<TradingCalculatorPage> {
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
  final _maintenanceRatio = TextEditingController(text: '0');
  final _budgetCost = TextEditingController(text: '0');
  final _dollarRate = TextEditingController(text: '0');
  final _liquidation = TextEditingController();
  final _riskReward = TextEditingController(text: '2');

  final _assetRepository = AssetRepository();
  final _tradeRepository = TradeRepository();
  List<Asset> _assets = [];
  bool _isLong = true;
  bool _isSaving = false;
  bool _loadingAssets = true;
  String _marginMode = 'isolated';
  int _priceDecimals = 2;
  TradingCalculatorResult? _result;
  String? _error;
  String? _marketError;

  MarketDataService get _market => MarketDataService.instance;
  LBankTicker? get _ticker => _market.tickerFor(_symbol.text);
  double? get _livePrice => _market.priceFor(_symbol.text);

  @override
  void initState() {
    super.initState();
    for (final controller in [
      _symbol, _margin, _leverage, _entry, _stop, _target, _fee,
      _maintenanceRatio, _budgetCost, _dollarRate, _liquidation, _riskReward,
    ]) {
      controller.addListener(_onInputChanged);
    }
    unawaited(_loadAssets());
    unawaited(_initializeMarket());
  }

  Future<void> _initializeMarket() async {
    try {
      await _market.initialize();
      if (mounted) {
        setState(() {
          _marketError = _market.lastError;
          _applyLivePriceIfEntryEmpty();
        });
      }
    } catch (error) {
      if (mounted) setState(() => _marketError = error.toString());
    }
  }

  Future<void> _loadAssets() async {
    try {
      final assets = await _assetRepository.getAllAssets(includeDisabled: false);
      if (!mounted) return;
      setState(() {
        _assets = assets;
        _loadingAssets = false;
      });
    } catch (error) {
      if (mounted) setState(() {
        _loadingAssets = false;
        _error = 'بارگذاری فهرست دارایی‌ها ناموفق بود: $error';
      });
    }
  }

  @override
  void dispose() {
    for (final controller in [
      _symbol, _margin, _leverage, _entry, _stop, _target, _fee,
      _maintenanceRatio, _budgetCost, _dollarRate, _liquidation, _riskReward,
    ]) {
      controller.removeListener(_onInputChanged);
      controller.dispose();
    }
    super.dispose();
  }

  void _onInputChanged() {
    if (!mounted) return;
    setState(() {
      _result = null;
      _error = null;
    });
  }

  double? _value(TextEditingController controller) =>
      double.tryParse(controller.text.trim().replaceAll(',', '.'));

  String _format(double value, {int? decimals}) {
    if (!value.isFinite) return '—';
    return value.toStringAsFixed(decimals ?? _priceDecimals);
  }

  void _applyLivePriceIfEntryEmpty() {
    final price = _livePrice;
    if (price == null || price <= 0 || _entry.text.trim().isNotEmpty) return;
    _entry.text = _format(price);
    _syncLiquidation();
  }

  void _useLivePrice() {
    final price = _livePrice;
    if (price == null || price <= 0) {
      setState(() => _error = 'قیمت زنده برای این نماد در دسترس نیست.');
      return;
    }
    _entry.text = _format(price);
    _syncLiquidation();
    _calculate();
  }

  void _syncLiquidation() {
    final entry = _value(_entry);
    final leverage = _value(_leverage);
    final maintenance = _value(_maintenanceRatio) ?? 0;
    if (entry == null || entry <= 0 || leverage == null || leverage <= 0) return;
    final distance = (1 / leverage) - (maintenance / 100);
    final price = _isLong ? entry * (1 - distance) : entry * (1 + distance);
    _liquidation.text = price > 0 ? _format(price) : '';
  }

  void _setDirection(bool long) {
    setState(() {
      _isLong = long;
      _result = null;
      _error = null;
    });
    _syncLiquidation();
  }

  void _changeMargin(double delta) {
    final current = _value(_margin) ?? 0;
    _margin.text = _format((current + delta).clamp(0, double.infinity).toDouble(), decimals: 2);
  }

  void _changeLeverage(double delta) {
    final current = _value(_leverage) ?? 1;
    _leverage.text = _format((current + delta).clamp(1, 125).toDouble(), decimals: 2);
    _syncLiquidation();
  }

  void _autoCalculateTarget() {
    final entry = _value(_entry);
    final stop = _value(_stop);
    final rr = _value(_riskReward);
    if (entry == null || stop == null || rr == null || entry <= 0 || rr <= 0) {
      setState(() => _error = 'برای محاسبه خودکار تارگت، ورود، حد ضرر و نسبت R/R معتبر لازم است.');
      return;
    }
    final distance = (entry - stop).abs() * rr;
    final target = _isLong ? entry + distance : entry - distance;
    if (target <= 0) {
      setState(() => _error = 'تارگت محاسبه‌شده معتبر نیست.');
      return;
    }
    _target.text = _format(target);
    _calculate();
  }

  void _calculate() {
    FocusScope.of(context).unfocus();
    final margin = _value(_margin);
    final leverage = _value(_leverage);
    final entry = _value(_entry);
    final stop = _value(_stop);
    final target = _value(_target);
    final fee = _value(_fee);
    final maintenance = _value(_maintenanceRatio) ?? 0;
    final budget = _value(_budgetCost) ?? 0;

    if (margin == null || leverage == null || entry == null ||
        stop == null || target == null || fee == null) {
      setState(() {
        _result = null;
        _error = 'لطفاً نماد، مارجین، اهرم، قیمت ورود، حد ضرر، حد سود و کارمزد را کامل کن.';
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
        isLong: _isLong,
        maintenanceMarginRatio: maintenance,
        budgetCost: budget,
      );
      _syncLiquidation();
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

  Future<void> _selectAsset(String? symbol) async {
    if (symbol == null || symbol.trim().isEmpty) return;
    _symbol.text = symbol.toUpperCase();
    _entry.clear();
    _stop.clear();
    _target.clear();
    _liquidation.clear();
    await _market.initialize();
    _applyLivePriceIfEntryEmpty();
  }

  List<String> get _assetOptions {
    final values = <String>{
      ..._assets.map((asset) => asset.assetSymbol.trim().toUpperCase()),
      ..._market.symbols,
      if (_symbol.text.trim().isNotEmpty) _symbol.text.trim().toUpperCase(),
    };
    values.removeWhere((value) => value.isEmpty);
    return values.toList()..sort();
  }

  Future<void> _saveTrade() async {
    if (_isSaving) return;
    final symbol = _market.normalizeSymbol(_symbol.text);
    final entry = _value(_entry);
    final margin = _value(_margin);
    final leverage = _value(_leverage);
    final stop = _value(_stop);
    final target = _value(_target);
    final fee = _value(_fee);
    final maintenance = _value(_maintenanceRatio) ?? 0;
    final budget = _value(_budgetCost) ?? 0;
    final dollarRate = _value(_dollarRate) ?? 0;
    final liquidation = _value(_liquidation);

    if (symbol.isEmpty || !_assetOptions.contains(symbol)) {
      setState(() => _error = 'ابتدا یک دارایی معتبر از فهرست انتخاب کن.');
      return;
    }
    if (entry == null || entry <= 0 || margin == null || margin <= 0 ||
        leverage == null || leverage <= 0 || stop == null || target == null ||
        fee == null || fee < 0 || maintenance < 0 || budget < 0) {
      setState(() => _error = 'قیمت ورود، مارجین، اهرم، حد سود و حد ضرر باید معتبر باشند.');
      return;
    }
    if (_isLong ? (stop >= entry || target <= entry)
        : (stop <= entry || target >= entry)) {
      setState(() => _error = 'جایگاه حد سود و حد ضرر با جهت معامله هم‌خوانی ندارد.');
      return;
    }

    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      final calculation = TradingCalculator.calculate(
        margin: margin,
        leverage: leverage,
        entryPrice: entry,
        stopPrice: stop,
        targetPrice: target,
        feePercent: fee,
        isLong: _isLong,
        maintenanceMarginRatio: maintenance,
        budgetCost: budget,
      );

      final knownAssets = await _assetRepository.getAllAssets();
      final alreadyExists = knownAssets.any(
        (asset) => asset.assetSymbol.trim().toUpperCase() == symbol,
      );
      if (!alreadyExists) {
        await _assetRepository.createAsset(Asset(
          assetSymbol: symbol,
          assetName: symbol,
          assetEnabled: true,
          createdAt: DateTime.now(),
        ));
      }

      final now = DateTime.now();
      final trade = Trade(
        tradeId: now.toUtc().microsecondsSinceEpoch.toString(),
        assetSymbol: symbol,
        tradeDirection: _isLong ? TradeDirection.long : TradeDirection.short,
        tradeType: TradeType.scalp,
        tradeStatus: TradeStatus.open,
        tradeTimeframe: '',
        marginMode: _marginMode,
        liquidationPrice: liquidation != null && liquidation > 0
            ? liquidation : calculation.liquidationPrice,
        maintenanceMarginRatio: maintenance,
        budgetCost: calculation.budgetCost,
        marginAmount: margin,
        leverageValue: leverage,
        volumeAmount: calculation.positionValue,
        dollarRate: dollarRate,
        feePerHundred: fee * 2,
        tradeFee: calculation.roundTripFee / 2,
        entryPrice: entry,
        exitPrice: null,
        stopPrice: stop,
        targetPrice: target,
        riskDistance: (entry - stop).abs(),
        rewardDistance: (target - entry).abs(),
        riskValue: calculation.riskAmount,
        rewardValue: calculation.rewardAmount,
        tradeRiskReward: calculation.riskRewardRatio,
        entryTime: now,
      );
      await _tradeRepository.createTrade(trade);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('معامله $symbol در فهرست معاملات باز ثبت شد.')),
      );
      Navigator.of(context).pop();
    } catch (error) {
      if (mounted) setState(() => _error = 'ثبت معامله ناموفق بود: $error');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Widget _sectionCard({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) => Card(
    color: _mainFrame,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    margin: const EdgeInsets.only(bottom: 12),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: const BorderSide(color: _border),
    ),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Icon(icon, color: _blue, size: 20),
            const SizedBox(width: 8),
            Text(title, style: const TextStyle(
              color: _text, fontSize: 14, fontWeight: FontWeight.w700,
            )),
          ]),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    ),
  );

  Widget _field(
    TextEditingController controller,
    String label, {
    String? suffix,
    bool numeric = true,
    bool readOnly = false,
    VoidCallback? onTap,
    int? decimals,
  }) => TextField(
    controller: controller,
    readOnly: readOnly,
    onTap: onTap,
    keyboardType: numeric
        ? const TextInputType.numberWithOptions(decimal: true)
        : TextInputType.text,
    textDirection: TextDirection.ltr,
    textAlign: TextAlign.left,
    style: const TextStyle(color: _text, fontSize: 13),
    decoration: InputDecoration(
      labelText: label,
      suffixText: suffix,
      filled: true,
      fillColor: _boxBackground,
      labelStyle: const TextStyle(color: _secondaryText, fontSize: 12),
      suffixStyle: const TextStyle(color: _secondaryText, fontSize: 11),
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(9),
        borderSide: const BorderSide(color: _border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(9),
        borderSide: const BorderSide(color: _blue, width: 1.5),
      ),
    ),
  );

  Widget _twoFields(Widget first, Widget second) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: first),
      const SizedBox(width: 8),
      Expanded(child: second),
    ],
  );

  Widget _stepperField(
    String label,
    TextEditingController controller, {
    required String suffix,
    required VoidCallback decrease,
    required VoidCallback increase,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(label, style: const TextStyle(color: _secondaryText, fontSize: 11)),
      const SizedBox(height: 5),
      Row(children: [
        _stepButton(Icons.remove, decrease),
        const SizedBox(width: 5),
        Expanded(child: _field(controller, label, suffix: suffix)),
        const SizedBox(width: 5),
        _stepButton(Icons.add, increase),
      ]),
    ],
  );

  Widget _stepButton(IconData icon, VoidCallback onPressed) => SizedBox(
    width: 32,
    height: 44,
    child: IconButton(
      onPressed: onPressed,
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      icon: Icon(icon, color: _blue, size: 18),
      style: IconButton.styleFrom(
        backgroundColor: _boxBackground,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: const BorderSide(color: _border),
        ),
      ),
    ),
  );

  Widget _directionSelector() => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: _boxBackground,
      borderRadius: BorderRadius.circular(9),
      border: Border.all(color: _border),
    ),
    child: Row(children: [
      Expanded(child: _directionButton('لانگ / Long', _isLong, _green, () => _setDirection(true))),
      const SizedBox(width: 5),
      Expanded(child: _directionButton('شورت / Short', !_isLong, _red, () => _setDirection(false))),
    ]),
  );

  Widget _directionButton(String label, bool selected, Color color, VoidCallback onTap) =>
      Material(
        color: selected ? color.withValues(alpha: 0.15) : Colors.transparent,
        borderRadius: BorderRadius.circular(7),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(7),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Center(child: Text(label, style: TextStyle(
              color: selected ? color : _secondaryText,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ))),
          ),
        ),
      );

  Widget _metric(String title, double value, {
    String suffix = 'USDT',
    Color? valueColor,
    int? decimals,
  }) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
    decoration: BoxDecoration(
      color: _boxBackground,
      borderRadius: BorderRadius.circular(9),
      border: Border.all(color: _border),
    ),
    child: Row(children: [
      Expanded(child: Text(title, style: const TextStyle(color: _secondaryText, fontSize: 12))),
      const SizedBox(width: 8),
      Flexible(child: Text(
        '${_format(value, decimals: decimals)} $suffix',
        textAlign: TextAlign.end,
        style: TextStyle(color: valueColor ?? _text, fontSize: 13, fontWeight: FontWeight.w700),
      )),
    ]),
  );

  Widget _livePricePanel() => AnimatedBuilder(
    animation: _market,
    builder: (context, _) {
      final ticker = _ticker;
      final price = ticker?.lastPrice;
      return Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: _boxBackground,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: _border),
        ),
        child: Row(children: [
          Icon(Icons.wifi_tethering, color: _market.isLive ? _green : _orange, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('قیمت لحظه‌ای LBank', style: TextStyle(color: _secondaryText, fontSize: 11)),
              Text(price == null ? 'در انتظار دریافت قیمت' : _format(price, decimals: _priceDecimals),
                style: const TextStyle(color: _text, fontWeight: FontWeight.bold, fontSize: 15)),
            ],
          )),
          TextButton(onPressed: price == null ? null : _useLivePrice, child: const Text('اعمال قیمت')),
        ]),
      );
    },
  );

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _market,
    builder: (context, _) => Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        title: const Text('ماشین حساب معاملاتی'),
        backgroundColor: _mainFrame,
        foregroundColor: _text,
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'به‌روزرسانی قیمت‌ها',
            onPressed: () async {
              try {
                await _market.refresh();
                if (mounted) setState(() => _marketError = _market.lastError);
              } catch (error) {
                if (mounted) setState(() => _marketError = error.toString());
              }
            },
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 14, 12, 24),
        children: [
          _sectionCard(
            title: 'مشخصات معامله',
            icon: Icons.candlestick_chart_rounded,
            children: [
              _field(_symbol, 'نماد معاملاتی', numeric: false),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: _assetOptions.contains(_symbol.text.trim().toUpperCase())
                    ? _symbol.text.trim().toUpperCase() : null,
                isExpanded: true,
                dropdownColor: _boxBackground,
                style: const TextStyle(color: _text, fontSize: 13),
                decoration: InputDecoration(
                  labelText: _loadingAssets ? 'در حال بارگذاری دارایی‌ها...' : 'انتخاب دارایی',
                  filled: true,
                  fillColor: _boxBackground,
                  labelStyle: const TextStyle(color: _secondaryText, fontSize: 12),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: const BorderSide(color: _border)),
                ),
                items: _assetOptions.map((symbol) => DropdownMenuItem(
                  value: symbol, child: Text(symbol, overflow: TextOverflow.ellipsis),
                )).toList(),
                onChanged: _selectAsset,
              ),
              const SizedBox(height: 10),
              _directionSelector(),
              const SizedBox(height: 10),
              _livePricePanel(),
              if (_marketError != null && !_market.isLive) ...[
                const SizedBox(height: 6),
                Text('وضعیت اتصال: $_marketError', style: const TextStyle(color: _orange, fontSize: 11)),
              ],
            ],
          ),
          _sectionCard(
            title: 'پارامترهای پوزیشن',
            icon: Icons.tune_rounded,
            children: [
              _twoFields(
                _stepperField('مارجین', _margin, suffix: 'USDT',
                  decrease: () => _changeMargin(-10), increase: () => _changeMargin(10)),
                _stepperField('اهرم', _leverage, suffix: 'X',
                  decrease: () => _changeLeverage(-1), increase: () => _changeLeverage(1)),
              ),
              const SizedBox(height: 10),
              _twoFields(
                _field(_entry, 'قیمت ورود'),
                _field(_liquidation, 'قیمت لیکوئید', readOnly: true),
              ),
              const SizedBox(height: 10),
              Row(children: [
                const Text('دقت اعشار قیمت', style: TextStyle(color: _secondaryText, fontSize: 12)),
                const Spacer(),
                DropdownButton<int>(
                  value: _priceDecimals,
                  dropdownColor: _boxBackground,
                  style: const TextStyle(color: _text),
                  items: List.generate(9, (index) => DropdownMenuItem(value: index, child: Text('$index رقم'))),
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() => _priceDecimals = value);
                  },
                ),
              ]),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'isolated', label: Text('ایزوله')),
                  ButtonSegment(value: 'cross', label: Text('کراس')),
                ],
                selected: {_marginMode},
                showSelectedIcon: false,
                onSelectionChanged: (value) => setState(() => _marginMode = value.first),
              ),
            ],
          ),
          _sectionCard(
            title: 'مدیریت ریسک و کارمزد',
            icon: Icons.shield_outlined,
            children: [
              _twoFields(_field(_stop, 'حد ضرر (SL)'), _field(_target, 'حد سود (TP)')),
              const SizedBox(height: 10),
              _twoFields(_field(_fee, 'کارمزد هر سمت', suffix: '%'),
                _field(_maintenanceRatio, 'مارجین نگهداری', suffix: '%')),
              const SizedBox(height: 10),
              _twoFields(_field(_budgetCost, 'هزینه بودجه', suffix: 'USDT'),
                _field(_dollarRate, 'نرخ دلار', suffix: '')),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: _field(_riskReward, 'نسبت ریسک به ریوارد', suffix: 'R')),
                const SizedBox(width: 8),
                Expanded(child: SizedBox(
                  height: 48,
                  child: OutlinedButton.icon(
                    onPressed: _autoCalculateTarget,
                    icon: const Icon(Icons.auto_fix_high, size: 17),
                    label: const Text('محاسبه خودکار تارگت', style: TextStyle(fontSize: 11)),
                  ),
                )),
              ]),
            ],
          ),
          SizedBox(
            height: 46,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: _blue,
                foregroundColor: _text,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
              ),
              onPressed: _calculate,
              icon: const Icon(Icons.calculate_outlined),
              label: const Text('محاسبه', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: _red.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: _red.withValues(alpha: 0.6)),
              ),
              child: Text(_error!, style: const TextStyle(color: _text, height: 1.5, fontSize: 12)),
            ),
          ],
          if (_result != null) ...[
            const SizedBox(height: 14),
            _sectionCard(
              title: 'خلاصه معامله • ${_symbol.text.trim().toUpperCase()}',
              icon: Icons.analytics_outlined,
              children: [
                _metric('ارزش اسمی پوزیشن', _result!.positionValue),
                const SizedBox(height: 7),
                _metric('حجم دارایی', _result!.quantity, suffix: _symbol.text.trim().toUpperCase()),
                const SizedBox(height: 7),
                _metric('مارجین موردنیاز', _result!.requiredMargin),
                const SizedBox(height: 7),
                _metric('کارمزد رفت‌وبرگشت', _result!.roundTripFee),
                const SizedBox(height: 7),
                _metric('ریسک تا حد ضرر', _result!.riskAmount, valueColor: _red),
                const SizedBox(height: 7),
                _metric('پاداش تا حد سود', _result!.rewardAmount, valueColor: _green),
                const SizedBox(height: 7),
                _metric('نسبت ریسک به ریوارد', _result!.riskRewardRatio, suffix: 'R', valueColor: _orange),
                const SizedBox(height: 7),
                _metric('مارجین نگهداری', _result!.maintenanceMargin),
                const SizedBox(height: 7),
                _metric('بودجه موردنیاز با هزینه‌ها', _result!.budgetCost),
                const SizedBox(height: 7),
                _metric('قیمت لیکوئید محاسباتی', _result!.liquidationPrice, suffix: _symbol.text.trim().toUpperCase()),
                const SizedBox(height: 10),
                const Text(
                  'این محاسبه تخمینی است. قیمت لیکوئید واقعی به سطح مارجین، ریسک‌لیمیت، کارمزد، فاندینگ و قواعد قرارداد صرافی وابسته است.',
                  style: TextStyle(color: _secondaryText, fontSize: 11, height: 1.5),
                ),
              ],
            ),
            SizedBox(
              height: 48,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: _green,
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                ),
                onPressed: _isSaving ? null : _saveTrade,
                icon: _isSaving
                    ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.save_alt),
                label: Text(_isSaving ? 'در حال ثبت...' : 'ثبت معامله در معاملات باز',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          ],
          const SizedBox(height: 12),
          const Text(
            'محاسبات بر اساس قیمت‌های واردشده و کارمزد یکسان برای ورود و خروج انجام می‌شود؛ اسلیپیج و فاندینگ در محاسبه لحاظ نشده‌اند.',
            style: TextStyle(color: _secondaryText, fontSize: 11, height: 1.5),
          ),
        ],
      ),
    ),
  );
}
