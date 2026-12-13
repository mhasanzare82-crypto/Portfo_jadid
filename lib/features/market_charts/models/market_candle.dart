class MarketCandle {
  final DateTime time;
  final double open;
  final double high;
  final double low;
  final double close;
  final double volume;

  const MarketCandle({
    required this.time,
    required this.open,
    required this.high,
    required this.low,
    required this.close,
    required this.volume,
  });

  Map<String, dynamic> toChartJson() => {
    'time': time.toUtc().millisecondsSinceEpoch ~/ 1000,
    'open': open,
    'high': high,
    'low': low,
    'close': close,
    'volume': volume,
  };
}
