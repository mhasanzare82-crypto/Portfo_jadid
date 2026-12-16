class MarketQuote {
  final String providerId;
  final String providerName;
  final String symbol;
  final String baseAsset;
  final String quoteAsset;
  final double price;
  final String priceKind;
  final DateTime? updatedAt;
  final DateTime receivedAt;
  final double? change1hPct;
  final double? change24hPct;
  final double? high24h;
  final double? low24h;
  final double? volume24h;
  final double? marketCap;
  final double? bid;
  final double? ask;
  final double? markPrice;
  final double? indexPrice;
  final Map<String, dynamic> raw;
  final bool isCalculatedChange;

  const MarketQuote({
    required this.providerId,
    required this.providerName,
    required this.symbol,
    required this.baseAsset,
    required this.quoteAsset,
    required this.price,
    this.priceKind = 'Last',
    this.updatedAt,
    required this.receivedAt,
    this.change1hPct,
    this.change24hPct,
    this.high24h,
    this.low24h,
    this.volume24h,
    this.marketCap,
    this.bid,
    this.ask,
    this.markPrice,
    this.indexPrice,
    this.raw = const {},
    this.isCalculatedChange = false,
  });

  String get key => '$providerId|$symbol';

  factory MarketQuote.fromValues({
    required String providerId,
    required String providerName,
    required String symbol,
    required double price,
    String? quoteAsset,
    String priceKind = 'Last',
    DateTime? updatedAt,
    DateTime? receivedAt,
    double? change1hPct,
    double? change24hPct,
    double? high24h,
    double? low24h,
    double? volume24h,
    double? marketCap,
    double? bid,
    double? ask,
    double? markPrice,
    double? indexPrice,
    Map<String, dynamic> raw = const {},
    bool isCalculatedChange = false,
  }) {
    final normalized = symbol.trim().toUpperCase();
    final quote = (quoteAsset ?? '').toUpperCase();
    final base = quote.isNotEmpty && normalized.endsWith(quote)
        ? normalized.substring(0, normalized.length - quote.length)
        : normalized;
    return MarketQuote(
      providerId: providerId,
      providerName: providerName,
      symbol: normalized,
      baseAsset: base,
      quoteAsset: quote,
      price: price,
      priceKind: priceKind,
      updatedAt: updatedAt,
      receivedAt: receivedAt ?? DateTime.now().toUtc(),
      change1hPct: change1hPct,
      change24hPct: change24hPct,
      high24h: high24h,
      low24h: low24h,
      volume24h: volume24h,
      marketCap: marketCap,
      bid: bid,
      ask: ask,
      markPrice: markPrice,
      indexPrice: indexPrice,
      raw: Map.unmodifiable(raw),
      isCalculatedChange: isCalculatedChange,
    );
  }
}
