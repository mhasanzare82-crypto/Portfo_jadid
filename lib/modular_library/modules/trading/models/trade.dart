enum TradeDirection { long, short }
enum TradeType { scalp, day }
enum TradeStatus { open, closed }

class Trade {
  final String tradeId, assetSymbol, tradeTimeframe, marginMode;
  final TradeDirection tradeDirection;
  final TradeType tradeType;
  final TradeStatus tradeStatus;
  final double liquidationPrice, maintenanceMarginRatio, budgetCost;
  final double marginAmount, leverageValue, volumeAmount, dollarRate;
  final double feePerHundred, tradeFee;
  final double? entryPrice, exitPrice, stopPrice, targetPrice;
  final double riskDistance, rewardDistance, riskValue, rewardValue, tradeRiskReward;
  final double finalPnl, finalRoiPercent, finalRoiDollar, finalRiskReward;
  final double maxDrawdownPricePercent, maxDrawdownDollar, maxDrawdownMarginPercent;
  final int durationSeconds;
  final String entrySetup, entryReason, entryMotivation, expectedScenario;
  final List<String> imagePaths;
  final DateTime entryTime;
  final DateTime? exitTime;

  const Trade({
    required this.tradeId, required this.assetSymbol,
    required this.tradeDirection, required this.tradeType,
    required this.tradeStatus, required this.tradeTimeframe,
    this.marginMode = 'isolated', this.liquidationPrice = 0,
    this.maintenanceMarginRatio = 0, this.budgetCost = 0,
    this.marginAmount = 0, this.leverageValue = 0, this.volumeAmount = 0,
    this.dollarRate = 0, this.feePerHundred = 0, this.tradeFee = 0,
    this.entryPrice, this.exitPrice, this.stopPrice, this.targetPrice,
    this.riskDistance = 0, this.rewardDistance = 0, this.riskValue = 0,
    this.rewardValue = 0, this.tradeRiskReward = 0, this.finalPnl = 0,
    this.finalRoiPercent = 0, this.finalRoiDollar = 0,
    this.finalRiskReward = 0, this.maxDrawdownPricePercent = 0,
    this.maxDrawdownDollar = 0, this.maxDrawdownMarginPercent = 0,
    this.durationSeconds = 0, this.entrySetup = '', this.entryReason = '',
    this.entryMotivation = '', this.expectedScenario = '',
    this.imagePaths = const [], required this.entryTime, this.exitTime,
  });

  String get id => tradeId;
  String get symbol => assetSymbol;
  TradeDirection get direction => tradeDirection;
  TradeType get type => tradeType;
  TradeStatus get status => tradeStatus;
  String get timeframe => tradeTimeframe;
  double get margin => marginAmount;
  double get leverage => leverageValue;
  double get volume => volumeAmount;

  Trade copyWith({
    String? tradeId, String? assetSymbol, TradeDirection? tradeDirection,
    TradeType? tradeType, TradeStatus? tradeStatus, String? tradeTimeframe,
    String? marginMode, double? liquidationPrice, double? maintenanceMarginRatio,
    double? budgetCost, double? marginAmount, double? leverageValue,
    double? volumeAmount, double? dollarRate, double? feePerHundred,
    double? tradeFee, Object? entryPrice = _unset, Object? exitPrice = _unset,
    Object? stopPrice = _unset, Object? targetPrice = _unset,
    double? riskDistance, double? rewardDistance, double? riskValue,
    double? rewardValue, double? tradeRiskReward, double? finalPnl,
    double? finalRoiPercent, double? finalRoiDollar, double? finalRiskReward,
    double? maxDrawdownPricePercent, double? maxDrawdownDollar,
    double? maxDrawdownMarginPercent, int? durationSeconds, String? entrySetup,
    String? entryReason, String? entryMotivation, String? expectedScenario,
    List<String>? imagePaths, DateTime? entryTime, Object? exitTime = _unset,
  }) => Trade(
    tradeId: tradeId ?? this.tradeId, assetSymbol: assetSymbol ?? this.assetSymbol,
    tradeDirection: tradeDirection ?? this.tradeDirection,
    tradeType: tradeType ?? this.tradeType, tradeStatus: tradeStatus ?? this.tradeStatus,
    tradeTimeframe: tradeTimeframe ?? this.tradeTimeframe,
    marginMode: marginMode ?? this.marginMode,
    liquidationPrice: liquidationPrice ?? this.liquidationPrice,
    maintenanceMarginRatio: maintenanceMarginRatio ?? this.maintenanceMarginRatio,
    budgetCost: budgetCost ?? this.budgetCost, marginAmount: marginAmount ?? this.marginAmount,
    leverageValue: leverageValue ?? this.leverageValue, volumeAmount: volumeAmount ?? this.volumeAmount,
    dollarRate: dollarRate ?? this.dollarRate, feePerHundred: feePerHundred ?? this.feePerHundred,
    tradeFee: tradeFee ?? this.tradeFee,
    entryPrice: identical(entryPrice, _unset) ? this.entryPrice : entryPrice as double?,
    exitPrice: identical(exitPrice, _unset) ? this.exitPrice : exitPrice as double?,
    stopPrice: identical(stopPrice, _unset) ? this.stopPrice : stopPrice as double?,
    targetPrice: identical(targetPrice, _unset) ? this.targetPrice : targetPrice as double?,
    riskDistance: riskDistance ?? this.riskDistance, rewardDistance: rewardDistance ?? this.rewardDistance,
    riskValue: riskValue ?? this.riskValue, rewardValue: rewardValue ?? this.rewardValue,
    tradeRiskReward: tradeRiskReward ?? this.tradeRiskReward, finalPnl: finalPnl ?? this.finalPnl,
    finalRoiPercent: finalRoiPercent ?? this.finalRoiPercent, finalRoiDollar: finalRoiDollar ?? this.finalRoiDollar,
    finalRiskReward: finalRiskReward ?? this.finalRiskReward,
    maxDrawdownPricePercent: maxDrawdownPricePercent ?? this.maxDrawdownPricePercent,
    maxDrawdownDollar: maxDrawdownDollar ?? this.maxDrawdownDollar,
    maxDrawdownMarginPercent: maxDrawdownMarginPercent ?? this.maxDrawdownMarginPercent,
    durationSeconds: durationSeconds ?? this.durationSeconds, entrySetup: entrySetup ?? this.entrySetup,
    entryReason: entryReason ?? this.entryReason, entryMotivation: entryMotivation ?? this.entryMotivation,
    expectedScenario: expectedScenario ?? this.expectedScenario, imagePaths: imagePaths ?? this.imagePaths,
    entryTime: entryTime ?? this.entryTime,
    exitTime: identical(exitTime, _unset) ? this.exitTime : exitTime as DateTime?,
  );

  Map<String, dynamic> toMap() => {
    'trade_id': tradeId, 'asset_symbol': assetSymbol,
    'trade_direction': tradeDirection.name, 'trade_type': tradeType.name,
    'trade_status': tradeStatus.name, 'trade_timeframe': tradeTimeframe,
    'margin_mode': marginMode, 'liquidation_price': liquidationPrice,
    'maintenance_margin_ratio': maintenanceMarginRatio, 'budget_cost': budgetCost,
    'margin_amount': marginAmount, 'leverage_value': leverageValue,
    'volume_amount': volumeAmount, 'dollar_rate': dollarRate,
    'fee_per_hundred': feePerHundred, 'trade_fee': tradeFee,
    'entry_price': entryPrice, 'exit_price': exitPrice, 'stop_price': stopPrice,
    'target_price': targetPrice, 'risk_distance': riskDistance,
    'reward_distance': rewardDistance, 'risk_value': riskValue,
    'reward_value': rewardValue, 'trade_risk_reward': tradeRiskReward,
    'final_pnl': finalPnl, 'final_roi_percent': finalRoiPercent,
    'final_roi_dollar': finalRoiDollar, 'final_risk_reward': finalRiskReward,
    'max_drawdown_price_percent': maxDrawdownPricePercent,
    'max_drawdown_dollar': maxDrawdownDollar,
    'max_drawdown_margin_percent': maxDrawdownMarginPercent,
    'duration_seconds': durationSeconds, 'entry_setup': entrySetup,
    'entry_reason': entryReason, 'entry_motivation': entryMotivation,
    'expected_scenario': expectedScenario, 'entry_time': entryTime.toIso8601String(),
    'exit_time': exitTime?.toIso8601String(),
  };

  factory Trade.fromMap(Map<String, dynamic> m, {List<String> imagePaths = const []}) {
    double d(String k) => (m[k] as num?)?.toDouble() ?? double.tryParse('${m[k]}') ?? 0;
    double? nd(String k) => m[k] == null ? null : (m[k] as num?)?.toDouble() ?? double.tryParse('${m[k]}');
    int i(String k) => (m[k] as num?)?.toInt() ?? int.tryParse('${m[k]}') ?? 0;
    DateTime? date(String k) => DateTime.tryParse(m[k]?.toString() ?? '');
    return Trade(
      tradeId: m['trade_id']?.toString() ?? '', assetSymbol: m['asset_symbol']?.toString() ?? '',
      tradeDirection: m['trade_direction'] == 'short' ? TradeDirection.short : TradeDirection.long,
      tradeType: m['trade_type'] == 'day' ? TradeType.day : TradeType.scalp,
      tradeStatus: m['trade_status'] == 'closed' ? TradeStatus.closed : TradeStatus.open,
      tradeTimeframe: m['trade_timeframe']?.toString() ?? '',
      marginMode: m['margin_mode']?.toString() == 'cross' ? 'cross' : 'isolated',
      liquidationPrice: d('liquidation_price'), maintenanceMarginRatio: d('maintenance_margin_ratio'),
      budgetCost: d('budget_cost'), marginAmount: d('margin_amount'), leverageValue: d('leverage_value'),
      volumeAmount: d('volume_amount'), dollarRate: d('dollar_rate'), feePerHundred: d('fee_per_hundred'),
      tradeFee: d('trade_fee'), entryPrice: nd('entry_price'), exitPrice: nd('exit_price'),
      stopPrice: nd('stop_price'), targetPrice: nd('target_price'), riskDistance: d('risk_distance'),
      rewardDistance: d('reward_distance'), riskValue: d('risk_value'), rewardValue: d('reward_value'),
      tradeRiskReward: d('trade_risk_reward'), finalPnl: d('final_pnl'),
      finalRoiPercent: d('final_roi_percent'), finalRoiDollar: d('final_roi_dollar'),
      finalRiskReward: d('final_risk_reward'), maxDrawdownPricePercent: d('max_drawdown_price_percent'),
      maxDrawdownDollar: d('max_drawdown_dollar'), maxDrawdownMarginPercent: d('max_drawdown_margin_percent'),
      durationSeconds: i('duration_seconds'), entrySetup: m['entry_setup']?.toString() ?? '',
      entryReason: m['entry_reason']?.toString() ?? '', entryMotivation: m['entry_motivation']?.toString() ?? '',
      expectedScenario: m['expected_scenario']?.toString() ?? '', imagePaths: imagePaths,
      entryTime: date('entry_time') ?? DateTime.now(), exitTime: date('exit_time'),
    );
  }
}
const Object _unset = Object();
