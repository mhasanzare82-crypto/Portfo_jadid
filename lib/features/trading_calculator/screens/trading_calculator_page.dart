import 'dart:async';
import 'dart:math' as math;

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
  final _volumeDisplay = TextEditingController(text: '1000');
  final FocusNode _symbolFocusNode = FocusNode();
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
  double _stopTargetStepPercent = 0.1;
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
    _syncVolumeDisplay();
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
    _volumeDisplay.dispose();
    _symbolFocusNode.dispose();
    super.dispose();
  }

  void _onInputChanged() {
    if (!mounted) return;
    setState(() {
      _result = null;
      _error = null;
      _syncVolumeDisplay();
    });
  }

  void _syncVolumeDisplay() {
    final margin = _value(_margin) ?? 0;
    final leverage = _value(_leverage) ?? 0;
    final next = (margin * leverage).toStringAsFixed(2);
    if (_volumeDisplay.text != next) _volumeDisplay.text = next;
  }

  void _changePrice(TextEditingController controller, double direction) {
    final current = _value(controller);
    if (current == null || current <= 0) return;
    final next = current * (1 + direction * _stopTargetStepPercent / 100);
    if (next > 0) controller.text = _format(next);
  }

  double? _value(TextEditingController controller) =>
      double.tryParse(controller.text.trim().replaceAll(',', '.'));

  String _format(double value, {int? decimals}) {
    if (!value.isFinite) return '—';
    return value.toStringAsFixed(decimals ?? _priceDecimals);
  }

  void _applyLivePriceIfEntryEmpty() {
    final price = _livePrice;
    if (price == null || price <= 0 || _entry.text.trim().isNotEmpty) {
      return;
    }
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



  void _changeDollarRate(double delta) {
    final current = _value(_dollarRate) ?? 0;
    _dollarRate.text = _format(
      (current + delta).clamp(0, double.infinity).toDouble(),
      decimals: 0,
    );
  }

  String _metricValue(double? value, {int decimals = 2, String suffix = ''}) {
    if (value == null || !value.isFinite) return '—';
    return _format(value, decimals: decimals) + suffix;
  }

  Widget _buildQuickSummarySection() {
    final entry = _value(_entry);
    final stop = _value(_stop);
    final target = _value(_target);
    final margin = _value(_margin);
    final leverage = _value(_leverage);
    final live = _livePrice;
    final quantity = entry != null && entry > 0 && margin != null && leverage != null
        ? margin * leverage / entry
        : null;
    final liquidation = _value(_liquidation);
    final stopDistance = entry != null && entry > 0 && stop != null
        ? (entry - stop).abs() / entry * 100
        : null;
    final targetDistance = entry != null && entry > 0 && target != null
        ? (target - entry).abs() / entry * 100
        : null;
    final liquidationDistance = entry != null && entry > 0 && liquidation != null
        ? (entry - liquidation).abs() / entry * 100
        : null;
    final loss = quantity != null && entry != null && stop != null
        ? (entry - stop).abs() * quantity
        : null;
    final profit = quantity != null && entry != null && target != null
        ? (target - entry).abs() * quantity
        : null;
    final rr = loss != null && loss > 0 && profit != null ? profit / loss : null;
    final livePnl = live != null && live > 0 && entry != null && entry > 0 && quantity != null
        ? (live - entry) * quantity * (_isLong ? 1 : -1)
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          const Icon(Icons.calculate_outlined, color: _blue, size: 21),
          const SizedBox(width: 8),
          const Expanded(child: Text(
            'ماشین حساب معاملاتی',
            style: TextStyle(color: _text, fontSize: 16, fontWeight: FontWeight.bold),
          )),
        ]),
        const SizedBox(height: 12),
        _threeColumns([
          _metricBox('درصد لیکوئید', _metricValue(liquidationDistance, suffix: '%')),
          _metricBox('فاصله تا حد ضرر', _metricValue(stopDistance, suffix: '%')),
          _metricBox('فاصله تا حد سود', _metricValue(targetDistance, suffix: '%')),
        ]),
        const SizedBox(height: 5),
        _threeColumns([
          _metricBox('قیمت لیکوئید', _metricValue(liquidation, decimals: _priceDecimals)),
          _metricBox('ضرر معامله', _metricValue(loss, suffix: ' USD'), valueColor: _red),
          _metricBox('سود معامله', _metricValue(profit, suffix: ' USD'), valueColor: _green),
        ]),
        const SizedBox(height: 5),
        _threeColumns([
          _metricBox('حجم پوزیشن', _metricValue(
            margin != null && leverage != null ? margin * leverage : null,
          )),
          _metricBox('ریسک / ریوارد', _metricValue(rr, decimals: 4)),
          _metricBox('PNL لحظه‌ای', _metricValue(livePnl, suffix: ' USD'),
            valueColor: livePnl == null ? _secondaryText : (livePnl >= 0 ? _green : _red)),
        ]),
      ],
    );
  }

  Widget _buildDollarRateAndFeeSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _compactField(_dollarRate, 'قیمت هر دلار به تومان (USD / Toman)', suffix: 'تومان'),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(child: _compactStepButton(label: '+5', onPressed: () => _changeDollarRate(5))),
          const SizedBox(width: 4),
          Expanded(child: _compactStepButton(label: '+10', onPressed: () => _changeDollarRate(10))),
          const SizedBox(width: 8),
          Expanded(child: _compactStepButton(label: '+5', onPressed: () => _changeDollarRate(5))),
          const SizedBox(width: 4),
          Expanded(child: _compactStepButton(label: '+10', onPressed: () => _changeDollarRate(10))),
        ]),
        const SizedBox(height: 5),
        Row(children: [
          Expanded(child: _compactStepButton(label: 'RES', onPressed: () => _dollarRate.text = '0')),
          const SizedBox(width: 4),
          const Expanded(child: SizedBox()),
          const SizedBox(width: 8),
          Expanded(child: _compactStepButton(label: 'RES', onPressed: () => _dollarRate.text = '0')),
          const SizedBox(width: 4),
          Expanded(child: Align(
            alignment: Alignment.centerRight,
            child: SizedBox(width: 105, child: _compactField(_fee, 'کارمزد', suffix: '%')),
          )),
        ]),
      ],
    );
  }

  Widget _buildPricePositionSection() {
    final stop = _value(_stop);
    final entry = _value(_entry);
    final target = _value(_target);
    final current = _livePrice;

    if (stop == null || entry == null || target == null ||
        stop <= 0 || entry <= 0 || target <= 0) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('موقعیت قیمت (Price Position)',
            style: TextStyle(color: _text, fontSize: 15, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          Container(height: 12, decoration: BoxDecoration(
            color: _boxBackground, borderRadius: BorderRadius.circular(12))),
          const SizedBox(height: 6),
          const Text('برای نمایش موقعیت قیمت، ورود، حد ضرر و حد سود را وارد کن.',
            style: TextStyle(color: _secondaryText, fontSize: 10)),
        ],
      );
    }

    final low = math.min(stop, math.min(entry, target));
    final high = math.max(stop, math.max(entry, target));
    final span = high - low;
    final currentPosition = current == null || span <= 0
        ? null
        : ((current - low) / span).clamp(0.0, 1.0).toDouble();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('موقعیت قیمت (Price Position)',
          style: TextStyle(color: _text, fontSize: 15, fontWeight: FontWeight.bold)),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: Text(
            _isLong ? 'حد ضرر (Stop Loss)' : 'حد سود (Take Profit)',
            style: const TextStyle(color: _red, fontSize: 11, fontWeight: FontWeight.bold))),
          Expanded(child: const Text('ورود (Entry)', textAlign: TextAlign.center,
            style: TextStyle(color: _blue, fontSize: 11, fontWeight: FontWeight.bold))),
          Expanded(child: Text(
            _isLong ? 'حد سود (Take Profit)' : 'حد ضرر (Stop Loss)',
            textAlign: TextAlign.end,
            style: const TextStyle(color: _orange, fontSize: 11, fontWeight: FontWeight.bold))),
        ]),
        const SizedBox(height: 12),
        SizedBox(height: 22, child: LayoutBuilder(builder: (context, constraints) {
          final width = constraints.maxWidth;
          return Stack(clipBehavior: Clip.none, children: [
            Positioned(left: 0, right: 0, top: 5, child: Container(
              height: 12,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                gradient: LinearGradient(
                  colors: _isLong
                      ? const [_red, _blue, _orange]
                      : const [_orange, _blue, _red],
                ),
              ),
            )),
            if (currentPosition != null)
              Positioned(
                left: (currentPosition * width - 1.5).clamp(0.0, width - 3),
                top: 0,
                child: Container(width: 3, height: 22,
                  decoration: BoxDecoration(color: Colors.white,
                    borderRadius: BorderRadius.circular(2),
                    boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 3)])),
              ),
          ]);
        })),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(_format(low), style: const TextStyle(color: _secondaryText, fontSize: 10)),
          Text('قیمت فعلی: ' + (current == null ? '—' : _format(current)),
            style: const TextStyle(color: _text, fontSize: 11, fontWeight: FontWeight.w600)),
          Text(_format(high), style: const TextStyle(color: _secondaryText, fontSize: 10)),
        ]),
      ],
    );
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


  InputDecoration _compactDecoration(String label, {String? suffix}) => InputDecoration(
    labelText: label, suffixText: suffix, filled: true, fillColor: _boxBackground,
    labelStyle: const TextStyle(color: _secondaryText, fontSize: 11),
    floatingLabelStyle: const TextStyle(color: _secondaryText, fontSize: 10),
    suffixStyle: const TextStyle(color: _secondaryText, fontSize: 11),
    contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
    border: InputBorder.none, enabledBorder: InputBorder.none,
    focusedBorder: const UnderlineInputBorder(borderSide: BorderSide(color: _blue, width: 2)),
  );

  Widget _compactField(TextEditingController controller, String label, {
    String? suffix, bool numeric = true, bool readOnly = false,
  }) => TextField(
    controller: controller, readOnly: readOnly,
    keyboardType: numeric ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
    textCapitalization: numeric ? TextCapitalization.none : TextCapitalization.characters,
    textDirection: TextDirection.ltr, textAlign: TextAlign.left,
    style: const TextStyle(color: _text, fontSize: 13),
    decoration: _compactDecoration(label, suffix: suffix),
  );

  Widget _symbolAutocomplete() => RawAutocomplete<String>(
    textEditingController: _symbol, focusNode: _symbolFocusNode,
    displayStringForOption: (option) => option,
    optionsBuilder: (value) {
      final query = value.text.trim().toUpperCase();
      if (query.isEmpty) return _assetOptions.take(30);
      return _assetOptions.where((s) => s.contains(query)).take(50);
    },
    onSelected: _selectAsset,
    fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) => TextField(
      controller: controller, focusNode: focusNode, keyboardType: TextInputType.text,
      textCapitalization: TextCapitalization.characters, textInputAction: TextInputAction.search,
      textDirection: TextDirection.ltr, style: const TextStyle(color: _text, fontSize: 12),
      decoration: _compactDecoration(_loadingAssets ? 'در حال بارگذاری دارایی‌ها...' : 'دارایی')
          .copyWith(hintText: 'جست‌وجوی نماد'),
      onSubmitted: (_) => onFieldSubmitted(),
    ),
    optionsViewBuilder: (context, onSelected, options) => Align(
      alignment: Alignment.topLeft,
      child: Material(
        elevation: 6, color: _mainFrame, borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 220, minWidth: 150, maxWidth: 240),
          child: ListView.builder(
            padding: EdgeInsets.zero, shrinkWrap: true, itemCount: options.length,
            itemBuilder: (context, index) {
              final option = options.elementAt(index);
              return ListTile(
                dense: true, visualDensity: VisualDensity.compact,
                title: Text(option, style: const TextStyle(color: _text, fontSize: 12)),
                onTap: () => onSelected(option),
              );
            },
          ),
        ),
      ),
    ),
  );

  Widget _compactStepButton({required String label, required VoidCallback onPressed}) => OutlinedButton(
    onPressed: onPressed,
    style: OutlinedButton.styleFrom(
      minimumSize: const Size(0, 31), maximumSize: const Size.fromHeight(31),
      padding: const EdgeInsets.symmetric(horizontal: 2),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap, visualDensity: VisualDensity.compact,
      foregroundColor: _text, side: const BorderSide(color: _border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
    ),
    child: Text(label, style: const TextStyle(fontSize: 11)),
  );

  Widget _buildSection({required String title, required IconData icon, required List<Widget> children}) {
    final hasTitle = title.trim().isNotEmpty;
    return Padding(
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (hasTitle) ...[
          Row(children: [
            Icon(icon, size: 21, color: _blue), const SizedBox(width: 8),
            Expanded(child: Text(title, style: const TextStyle(
              color: _text, fontSize: 16, fontWeight: FontWeight.bold,
            ))),
          ]),
          const SizedBox(height: 14),
        ],
        ...children,
      ]),
    );
  }

  Widget _directionSelector() => SizedBox(
    height: 34, width: double.infinity,
    child: SegmentedButton<bool>(
      segments: const [
        ButtonSegment<bool>(value: true, label: Text('لانگ', style: TextStyle(fontSize: 10))),
        ButtonSegment<bool>(value: false, label: Text('شورت', style: TextStyle(fontSize: 10))),
      ],
      selected: {_isLong}, onSelectionChanged: (v) => _setDirection(v.first),
      showSelectedIcon: false,
      style: SegmentedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 4), minimumSize: const Size(0, 32),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap, visualDensity: VisualDensity.compact,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
      ),
    ),
  );

  Widget _threeColumns(List<Widget> boxes) => Directionality(
    textDirection: TextDirection.ltr,
    child: Row(children: [
      for (var i = 0; i < boxes.length; i++) ...[
        if (i > 0) const SizedBox(width: 5), Expanded(child: boxes[i]),
      ],
    ]),
  );

  Widget _metricBox(String title, String value, {Color? valueColor, String? secondary}) => Container(
    constraints: const BoxConstraints(minHeight: 62),
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 7),
    decoration: BoxDecoration(color: _boxBackground, borderRadius: BorderRadius.circular(8)),
    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Text(title, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 9, color: _secondaryText)),
      const SizedBox(height: 5),
      Text(value, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: valueColor ?? _text)),
      if (secondary != null) ...[
        const SizedBox(height: 3),
        Text(secondary, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: _secondaryText)),
      ],
    ]),
  );

  Widget _buildPriceSection() => _buildSection(
    title: '', icon: Icons.show_chart,
    children: [
      const Divider(height: 1, thickness: 1, color: _border),
      const SizedBox(height: 12),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Column(children: [
          _compactField(_stop, 'حد ضرر'),
          const SizedBox(height: 5),
          Row(children: [
            Expanded(child: _compactStepButton(
              label: '−\${_format(_stopTargetStepPercent, decimals: 1)}%',
              onPressed: () => _changePrice(_stop, -1))),
            const SizedBox(width: 3),
            Expanded(child: _compactStepButton(
              label: '+\${_format(_stopTargetStepPercent, decimals: 1)}%',
              onPressed: () => _changePrice(_stop, 1))),
          ]),
          const SizedBox(height: 8),
          SizedBox(width: double.infinity, height: 32, child: SegmentedButton<double>(
            segments: const [
              ButtonSegment<double>(value: 0.1, label: Text('0.1%', style: TextStyle(fontSize: 9))),
              ButtonSegment<double>(value: 0.5, label: Text('0.5%', style: TextStyle(fontSize: 9))),
            ],
            selected: {_stopTargetStepPercent},
            onSelectionChanged: (v) => setState(() => _stopTargetStepPercent = v.first),
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 2), minimumSize: const Size(0, 30),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap, visualDensity: VisualDensity.compact,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
            ),
          )),
        ])),
        const SizedBox(width: 5),
        Expanded(child: Column(children: [
          _compactField(_entry, 'قیمت ورود'),
          const SizedBox(height: 8),
          _symbolAutocomplete(),
        ])),
        const SizedBox(width: 5),
        Expanded(child: Column(children: [
          _compactField(_target, 'حد سود'),
          const SizedBox(height: 5),
          Row(children: [
            Expanded(child: _compactStepButton(
              label: '−\${_format(_stopTargetStepPercent, decimals: 1)}%',
              onPressed: () => _changePrice(_target, -1))),
            const SizedBox(width: 3),
            Expanded(child: _compactStepButton(
              label: '+\${_format(_stopTargetStepPercent, decimals: 1)}%',
              onPressed: () => _changePrice(_target, 1))),
          ]),
          const SizedBox(height: 8),
          _directionSelector(),
        ])),
      ]),
      const SizedBox(height: 10),
      _livePricePanel(),
      if (_marketError != null && !_market.isLive) ...[
        const SizedBox(height: 6),
        Text('وضعیت اتصال: $_marketError', style: const TextStyle(color: _orange, fontSize: 11)),
      ],
    ],
  );

  Widget _buildCapitalSection() => _buildSection(
    title: '', icon: Icons.account_balance_wallet_outlined,
    children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: _compactField(_margin, 'مارجین', suffix: 'USDT')),
        const SizedBox(width: 5),
        Expanded(child: _compactField(_volumeDisplay, 'حجم', suffix: 'USDT', readOnly: true)),
        const SizedBox(width: 5),
        Expanded(child: _compactField(_leverage, 'اهرم', suffix: 'x')),
      ]),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: _compactStepButton(label: '+5', onPressed: () => _changeMargin(5))),
        const SizedBox(width: 4),
        Expanded(child: _compactStepButton(label: '+10', onPressed: () => _changeMargin(10))),
        const SizedBox(width: 6),
        const Expanded(child: SizedBox()),
        const SizedBox(width: 4),
        const Expanded(child: SizedBox()),
        const SizedBox(width: 6),
        Expanded(child: _compactStepButton(label: '+5', onPressed: () => _changeLeverage(5))),
        const SizedBox(width: 4),
        Expanded(child: _compactStepButton(label: '+10', onPressed: () => _changeLeverage(10))),
      ]),
      const SizedBox(height: 5),
      Row(children: [
        Expanded(child: _compactStepButton(label: '+100', onPressed: () => _changeMargin(100))),
        const SizedBox(width: 4),
        Expanded(child: _compactStepButton(label: 'RES', onPressed: () => _changeMargin(-(_value(_margin) ?? 0)))),
        const SizedBox(width: 6),
        const Expanded(child: SizedBox()),
        const SizedBox(width: 4),
        const Expanded(child: SizedBox()),
        const SizedBox(width: 6),
        Expanded(child: _compactStepButton(label: 'RES', onPressed: () => _changeLeverage(1 - (_value(_leverage) ?? 1)))),
        const SizedBox(width: 4),
        const Expanded(child: SizedBox()),
      ]),
      const SizedBox(height: 8),
    ],
  );

  Widget _buildRiskSection() => _buildSection(
    title: 'مدیریت ریسک و هزینه‌ها', icon: Icons.shield_outlined,
    children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: _compactField(_fee, 'کارمزد هر سمت', suffix: '%')),
        const SizedBox(width: 5),
        Expanded(child: _compactField(_maintenanceRatio, 'مارجین نگهداری', suffix: '%')),
      ]),
      const SizedBox(height: 8),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: _compactField(_budgetCost, 'هزینه بودجه', suffix: 'USDT')),
        const SizedBox(width: 5),
        Expanded(child: _compactField(_dollarRate, 'نرخ دلار')),
      ]),
      const SizedBox(height: 8),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: _compactField(_riskReward, 'نسبت ریسک به ریوارد', suffix: 'R')),
        const SizedBox(width: 5),
        Expanded(child: SizedBox(height: 40, child: OutlinedButton.icon(
          onPressed: _autoCalculateTarget,
          icon: const Icon(Icons.auto_fix_high, size: 15),
          label: const Text('محاسبه خودکار تارگت', style: TextStyle(fontSize: 10)),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap, visualDensity: VisualDensity.compact,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
          ),
        ))),
      ]),
      const SizedBox(height: 6),
      Row(children: [
        const Text('دقت اعشار قیمت', style: TextStyle(color: _secondaryText, fontSize: 11)),
        const Spacer(),
        DropdownButton<int>(
          value: _priceDecimals, dropdownColor: _boxBackground,
          style: const TextStyle(color: _text, fontSize: 12),
          items: List.generate(9, (i) => DropdownMenuItem(value: i, child: Text('$i رقم'))),
          onChanged: (v) { if (v != null) setState(() => _priceDecimals = v); },
        ),
      ]),
      const SizedBox(height: 4),
      const Text('حالت مارجین', style: TextStyle(color: _secondaryText, fontSize: 11)),
      const SizedBox(height: 6),
      SegmentedButton<String>(
        segments: const [
          ButtonSegment<String>(value: 'isolated', label: Text('ایزوله')),
          ButtonSegment<String>(value: 'cross', label: Text('کراس')),
        ],
        selected: {_marginMode}, showSelectedIcon: false,
        onSelectionChanged: (v) => setState(() => _marginMode = v.first),
        style: SegmentedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 4), minimumSize: const Size(0, 32),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap, visualDensity: VisualDensity.compact,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
        ),
      ),
      const SizedBox(height: 8),
      _compactField(_liquidation, 'قیمت لیکوئید محاسباتی', readOnly: true),
    ],
  );

  Widget _buildResultSection() {
    final r = _result!;
    final symbol = _symbol.text.trim().toUpperCase();
    return _buildSection(
      title: 'خلاصه معامله • $symbol', icon: Icons.analytics_outlined,
      children: [
        _threeColumns([
          _metricBox('ارزش اسمی پوزیشن', _format(r.positionValue, decimals: 2)),
          _metricBox('حجم دارایی', _format(r.quantity, decimals: 6), secondary: symbol),
          _metricBox('مارجین موردنیاز', _format(r.requiredMargin, decimals: 2)),
        ]),
        const SizedBox(height: 5),
        _threeColumns([
          _metricBox('کارمزد رفت‌وبرگشت', _format(r.roundTripFee, decimals: 4)),
          _metricBox('ریسک تا حد ضرر', _format(r.riskAmount, decimals: 2), valueColor: _red),
          _metricBox('پاداش تا حد سود', _format(r.rewardAmount, decimals: 2), valueColor: _green),
        ]),
        const SizedBox(height: 5),
        _threeColumns([
          _metricBox('نسبت ریسک به ریوارد', _format(r.riskRewardRatio, decimals: 2), secondary: 'R', valueColor: _orange),
          _metricBox('مارجین نگهداری', _format(r.maintenanceMargin, decimals: 2)),
          _metricBox('بودجه با هزینه‌ها', _format(r.budgetCost, decimals: 2)),
        ]),
        const SizedBox(height: 5),
        _threeColumns([
          _metricBox('قیمت لیکوئید محاسباتی', _format(r.liquidationPrice), secondary: symbol),
          const SizedBox.shrink(), const SizedBox.shrink(),
        ]),
        const SizedBox(height: 10),
        const Text(
          'این محاسبه تخمینی است. قیمت لیکوئید واقعی به سطح مارجین، ریسک‌لیمیت، کارمزد، فاندینگ و قواعد قرارداد صرافی وابسته است.',
          style: TextStyle(color: _secondaryText, fontSize: 11, height: 1.5),
        ),
      ],
    );
  }

  Widget _livePricePanel() => AnimatedBuilder(
    animation: _market,
    builder: (context, _) {
      final price = _ticker?.lastPrice;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        decoration: BoxDecoration(color: _boxBackground, borderRadius: BorderRadius.circular(8)),
        child: Row(children: [
          Icon(Icons.wifi_tethering, color: _market.isLive ? _green : _orange, size: 17),
          const SizedBox(width: 6),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('قیمت لحظه‌ای LBank', style: TextStyle(color: _secondaryText, fontSize: 10)),
            Text(
              price == null ? 'در انتظار دریافت قیمت' : _format(price, decimals: _priceDecimals),
              style: const TextStyle(color: _text, fontWeight: FontWeight.bold, fontSize: 13),
            ),
          ])),
          TextButton(
            onPressed: price == null ? null : _useLivePrice,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              minimumSize: const Size(0, 30), tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('اعمال قیمت', style: TextStyle(fontSize: 11)),
          ),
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
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 26),
          children: [
            _buildQuickSummarySection(),
            const Divider(height: 22, thickness: 1, color: _border),
            _buildPriceSection(),
            const Divider(height: 18, thickness: 1, color: _border),
            _buildCapitalSection(),
            const SizedBox(height: 8),
            _buildDollarRateAndFeeSection(),
            const SizedBox(height: 18),
            _buildPricePositionSection(),
            const Divider(height: 20, thickness: 1, color: _border),
            _buildRiskSection(),
            const SizedBox(height: 12),
            SizedBox(
              height: 46,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: _blue,
                  foregroundColor: _text,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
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
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _red.withValues(alpha: 0.6)),
                ),
                child: Text(_error!,
                  style: const TextStyle(color: _text, height: 1.5, fontSize: 12)),
              ),
            ],
            if (_result != null) ...[
              const SizedBox(height: 14),
              _buildResultSection(),
              const SizedBox(height: 8),
              SizedBox(
                height: 48,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: _green,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
                  ),
                  onPressed: _isSaving ? null : _saveTrade,
                  icon: _isSaving
                      ? const SizedBox(width: 17, height: 17,
                          child: CircularProgressIndicator(strokeWidth: 2))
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
    ),
  );
}
