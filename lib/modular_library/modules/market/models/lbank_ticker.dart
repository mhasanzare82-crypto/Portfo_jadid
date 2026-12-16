class LBankTicker {
  final String symbol;
  final double lastPrice;
  final double? markPrice;
  final double? indexPrice;
  final double? change24h;
  final double? high24h;
  final double? low24h;
  final double? volume24h;
  final double? fundingRate;
  final DateTime updatedAt;

  const LBankTicker({
    required this.symbol,
    required this.lastPrice,
    this.markPrice,
    this.indexPrice,
    this.change24h,
    this.high24h,
    this.low24h,
    this.volume24h,
    this.fundingRate,
    required this.updatedAt,
  });

  static double? _number(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }

  factory LBankTicker.fromRest(Map<String, dynamic> json) {
    // tickers-full uses compact keys (s/t/c/m/i/p/h/l/v/f);
    // the older tickers endpoint used expanded names.
    final rawTime = int.tryParse((json['t'] ?? json['ts'])?.toString() ?? '');
    final timestampMs = rawTime == null
        ? DateTime.now().millisecondsSinceEpoch
        : rawTime >= 1000000000000000000
            ? rawTime ~/ 1000000
            : rawTime >= 1000000000000000
                ? rawTime ~/ 1000
                : rawTime >= 100000000000
                    ? rawTime
                    : rawTime * 1000;
    return LBankTicker(
      symbol: (json['s'] ?? json['symbol'] ?? '').toString().toUpperCase(),
      lastPrice: _number(json['c'] ?? json['lastPrice']) ?? 0,
      markPrice: _number(json['m'] ?? json['markPrice']),
      indexPrice: _number(json['i'] ?? json['indexPrice']),
      change24h: _number(json['p'] ?? json['price24hPcnt']),
      high24h: _number(json['h'] ?? json['highestPrice24']),
      low24h: _number(json['l'] ?? json['lowestPrice24']),
      volume24h: _number(json['v'] ?? json['volume24']),
      fundingRate: _number(json['f'] ?? json['fundingRate']),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(timestampMs, isUtc: true),
    );
  }

  factory LBankTicker.fromWebSocket(Map<String, dynamic> json) {
    final rawTime = int.tryParse(json['t']?.toString() ?? '');
    return LBankTicker(
      symbol: (json['s'] ?? '').toString().toUpperCase(),
      lastPrice: _number(json['p']) ?? 0,
      markPrice: _number(json['m']),
      indexPrice: _number(json['i']),
      change24h: _number(json['c']),
      high24h: _number(json['h']),
      low24h: _number(json['l']),
      volume24h: _number(json['v']),
      fundingRate: _number(json['f']),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        rawTime ?? DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }
}
