import 'dart:convert';

/// Drawing tools supported by the LBank candlestick chart.
enum LBankDrawingType {
  trendLine,
  horizontalLine,
  fibonacciRetracement,
  fibonacciTrendExtension,
  fibonacciChannel,
  longPosition,
  shortPosition,
  datePriceRange,
  text,
  triangle,
}

/// A chart-anchored point. Using candle time + price keeps drawings aligned
/// when the user pans, zooms, changes chart size, or opens full-screen mode.
class LBankChartPoint {
  const LBankChartPoint({required this.timeMs, required this.price});

  final int timeMs;
  final double price;

  Map<String, Object> toJson() => {'timeMs': timeMs, 'price': price};

  factory LBankChartPoint.fromJson(Map<String, dynamic> json) {
    final time = json['timeMs'];
    final price = json['price'];
    if (time is! num || price is! num) {
      throw const FormatException('Invalid LBank chart drawing point');
    }
    return LBankChartPoint(timeMs: time.toInt(), price: price.toDouble());
  }
}

/// Per-object appearance and behavior settings.
class LBankDrawingStyle {
  const LBankDrawingStyle({
    this.colorValue = 0xFFFFB74D,
    this.strokeWidth = 1.8,
    this.dashed = false,
    this.showLabels = true,
    this.extendLeft = false,
    this.extendRight = false,
    this.autoDirectionColor = false,
  });

  final int colorValue;
  final double strokeWidth;
  final bool dashed;
  final bool showLabels;
  final bool extendLeft;
  final bool extendRight;
  final bool autoDirectionColor;

  LBankDrawingStyle copyWith({
    int? colorValue,
    double? strokeWidth,
    bool? dashed,
    bool? showLabels,
    bool? extendLeft,
    bool? extendRight,
    bool? autoDirectionColor,
  }) => LBankDrawingStyle(
        colorValue: colorValue ?? this.colorValue,
        strokeWidth: strokeWidth ?? this.strokeWidth,
        dashed: dashed ?? this.dashed,
        showLabels: showLabels ?? this.showLabels,
        extendLeft: extendLeft ?? this.extendLeft,
        extendRight: extendRight ?? this.extendRight,
        autoDirectionColor: autoDirectionColor ?? this.autoDirectionColor,
      );

  Map<String, Object> toJson() => {
        'colorValue': colorValue,
        'strokeWidth': strokeWidth,
        'dashed': dashed,
        'showLabels': showLabels,
        'extendLeft': extendLeft,
        'extendRight': extendRight,
        'autoDirectionColor': autoDirectionColor,
      };

  factory LBankDrawingStyle.fromJson(Map<String, dynamic> json) {
    return LBankDrawingStyle(
      colorValue: (json['colorValue'] as num?)?.toInt() ?? 0xFFFFB74D,
      strokeWidth: (json['strokeWidth'] as num?)?.toDouble() ?? 1.8,
      dashed: json['dashed'] == true,
      showLabels: json['showLabels'] != false,
      extendLeft: json['extendLeft'] == true,
      extendRight: json['extendRight'] == true,
      autoDirectionColor: json['autoDirectionColor'] == true,
    );
  }
}

/// Persistable drawing object. Anchors are stored in market coordinates,
/// never screen pixels, so drawings survive viewport changes.
class LBankChartDrawing {
  const LBankChartDrawing({
    required this.id,
    required this.type,
    required this.anchors,
    this.style = const LBankDrawingStyle(),
    this.text = '',
    this.fibonacciProfileSlot,
    this.fibonacciLevels = const [],
    this.visible = true,
    this.locked = false,
  });

  final String id;
  final LBankDrawingType type;
  final List<LBankChartPoint> anchors;
  final LBankDrawingStyle style;
  final String text;
  final int? fibonacciProfileSlot;
  final List<double> fibonacciLevels;
  final bool visible;
  final bool locked;

  LBankChartDrawing copyWith({
    List<LBankChartPoint>? anchors,
    LBankDrawingStyle? style,
    String? text,
    int? fibonacciProfileSlot,
    List<double>? fibonacciLevels,
    bool? visible,
    bool? locked,
  }) =>
      LBankChartDrawing(
        id: id,
        type: type,
        anchors: anchors ?? this.anchors,
        style: style ?? this.style,
        text: text ?? this.text,
        fibonacciProfileSlot: fibonacciProfileSlot ?? this.fibonacciProfileSlot,
        fibonacciLevels: fibonacciLevels ?? this.fibonacciLevels,
        visible: visible ?? this.visible,
        locked: locked ?? this.locked,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'type': type.name,
        'anchors': anchors.map((point) => point.toJson()).toList(),
        'style': style.toJson(),
        'text': text,
        'fibonacciProfileSlot': fibonacciProfileSlot,
        'fibonacciLevels': fibonacciLevels,
        'visible': visible,
        'locked': locked,
      };

  factory LBankChartDrawing.fromJson(Map<String, dynamic> json) {
    final typeName = json['type'] as String?;
    final type = LBankDrawingType.values.firstWhere(
      (value) => value.name == typeName,
      orElse: () => throw const FormatException('Unknown chart drawing type'),
    );
    final rawAnchors = json['anchors'];
    final rawStyle = json['style'];
    if (json['id'] is! String || rawAnchors is! List ||
        rawStyle is! Map<String, dynamic>) {
      throw const FormatException('Invalid LBank chart drawing');
    }
    return LBankChartDrawing(
      id: json['id'] as String,
      type: type,
      anchors: rawAnchors
          .map((item) => LBankChartPoint.fromJson(
                Map<String, dynamic>.from(item as Map),
              ))
          .toList(growable: false),
      style: LBankDrawingStyle.fromJson(rawStyle),
      text: json['text'] as String? ?? '',
      fibonacciProfileSlot: (json['fibonacciProfileSlot'] as num?)?.toInt(),
      fibonacciLevels: (json['fibonacciLevels'] as List?)
              ?.whereType<num>().map((value) => value.toDouble()).toList(growable: false) ??
          const [],
      visible: json['visible'] != false,
      locked: json['locked'] == true,
    );
  }
}

/// Versioned JSON codec for SharedPreferences storage.
class LBankChartDrawingCodec {
  static const int schemaVersion = 1;

  static String encode(List<LBankChartDrawing> drawings) => jsonEncode({
        'version': schemaVersion,
        'drawings': drawings.map((drawing) => drawing.toJson()).toList(),
      });

  static List<LBankChartDrawing> decode(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! Map<String, dynamic> ||
        decoded['version'] != schemaVersion ||
        decoded['drawings'] is! List) {
      throw const FormatException('Unsupported LBank drawing data');
    }
    return (decoded['drawings'] as List)
        .map((item) => LBankChartDrawing.fromJson(
              Map<String, dynamic>.from(item as Map),
            ))
        .toList(growable: false);
  }
}
