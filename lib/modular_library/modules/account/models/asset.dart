class Asset {
  final int? assetId;
  final String assetSymbol;
  final String assetName;
  final bool assetEnabled;
  final DateTime createdAt;
  const Asset({this.assetId, required this.assetSymbol, this.assetName = '', this.assetEnabled = true, required this.createdAt});
  factory Asset.fromMap(Map<String, Object?> map) => Asset(
    assetId: (map['asset_id'] as num?)?.toInt(),
    assetSymbol: map['asset_symbol']?.toString() ?? '',
    assetName: map['asset_name']?.toString() ?? '',
    assetEnabled: (map['asset_enabled'] as num? ?? 1) == 1,
    createdAt: DateTime.tryParse(map['created_at']?.toString() ?? '') ?? DateTime.now(),
  );
  Map<String, Object?> toMap() => {
    if (assetId != null) 'asset_id': assetId,
    'asset_symbol': assetSymbol.trim().toUpperCase(),
    'asset_name': assetName.trim(),
    'asset_enabled': assetEnabled ? 1 : 0,
    'created_at': createdAt.toIso8601String(),
  };
  Asset copyWith({String? assetName, bool? assetEnabled}) => Asset(
    assetId: assetId, assetSymbol: assetSymbol, assetName: assetName ?? this.assetName,
    assetEnabled: assetEnabled ?? this.assetEnabled, createdAt: createdAt);
}
