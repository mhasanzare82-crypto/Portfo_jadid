import 'dart:convert';

/// A configurable Fibonacci level. Disabled levels are retained in a profile
/// so users can re-enable them without re-entering their values.
class LBankFibonacciLevel {
  const LBankFibonacciLevel({required this.value, this.enabled = true});

  final double value;
  final bool enabled;

  Map<String, Object> toJson() => {'value': value, 'enabled': enabled};

  factory LBankFibonacciLevel.fromJson(Map<String, dynamic> json) {
    final raw = json['value'];
    if (raw is! num || !raw.toDouble().isFinite) {
      throw const FormatException('Invalid Fibonacci level value');
    }
    return LBankFibonacciLevel(
      value: raw.toDouble(),
      enabled: json['enabled'] != false,
    );
  }
}

/// One of exactly five user-managed profile slots (1 through 5).
/// Retracement and trend-based extension settings are independent.
class LBankFibonacciProfile {
  const LBankFibonacciProfile({
    required this.slot,
    required this.retracement,
    required this.extension,
  });

  final int slot;
  final List<LBankFibonacciLevel> retracement;
  final List<LBankFibonacciLevel> extension;

  LBankFibonacciProfile copyWith({
    List<LBankFibonacciLevel>? retracement,
    List<LBankFibonacciLevel>? extension,
  }) => LBankFibonacciProfile(
        slot: slot,
        retracement: retracement ?? this.retracement,
        extension: extension ?? this.extension,
      );

  Map<String, Object> toJson() => {
        'slot': slot,
        'retracement': retracement.map((level) => level.toJson()).toList(),
        'extension': extension.map((level) => level.toJson()).toList(),
      };

  factory LBankFibonacciProfile.fromJson(Map<String, dynamic> json) {
    final slot = json['slot'];
    final retracement = json['retracement'];
    final extension = json['extension'];
    if (slot is! int || slot < 1 || slot > 5 ||
        retracement is! List || extension is! List) {
      throw const FormatException('Invalid Fibonacci profile');
    }
    List<LBankFibonacciLevel> parse(List values) => values
        .map((item) => LBankFibonacciLevel.fromJson(
              Map<String, dynamic>.from(item as Map),
            ))
        .toList(growable: false);
    return LBankFibonacciProfile(
      slot: slot,
      retracement: parse(retracement),
      extension: parse(extension),
    );
  }
}

class LBankFibonacciProfilesCodec {
  static const int schemaVersion = 1;

  static String encode(List<LBankFibonacciProfile> profiles) => jsonEncode({
        'version': schemaVersion,
        'profiles': profiles.map((profile) => profile.toJson()).toList(),
      });

  static List<LBankFibonacciProfile> decode(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! Map<String, dynamic> ||
        decoded['version'] != schemaVersion ||
        decoded['profiles'] is! List) {
      throw const FormatException('Unsupported Fibonacci profile data');
    }
    final profiles = (decoded['profiles'] as List)
        .map((item) => LBankFibonacciProfile.fromJson(
              Map<String, dynamic>.from(item as Map),
            ))
        .toList(growable: false);
    if (profiles.length != 5 ||
        profiles.map((profile) => profile.slot).toSet().length != 5) {
      throw const FormatException('Exactly five unique Fibonacci profiles are required');
    }
    return profiles;
  }

  static List<LBankFibonacciProfile> defaults() {
    const retracement = [0.0, 0.236, 0.382, 0.5, 0.618, 0.786, 1.0];
    const extension = [0.0, 0.618, 1.0, 1.272, 1.618, 2.0, 2.618, 3.618, 4.236];
    return List.generate(
      5,
      (index) => LBankFibonacciProfile(
        slot: index + 1,
        retracement: retracement
            .map((value) => LBankFibonacciLevel(value: value))
            .toList(growable: false),
        extension: extension
            .map((value) => LBankFibonacciLevel(value: value))
            .toList(growable: false),
      ),
      growable: false,
    );
  }
}
