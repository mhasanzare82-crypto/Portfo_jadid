import 'package:shared_preferences/shared_preferences.dart';

import '../models/lbank_fibonacci_profile.dart';

/// Persists five independent Fibonacci profile slots across app restarts.
class LBankFibonacciProfileStore {
  static const String storageKey = 'lbank_fibonacci_profiles_v1';

  Future<List<LBankFibonacciProfile>> load() async {
    final preferences = await SharedPreferences.getInstance();
    final source = preferences.getString(storageKey);
    if (source == null || source.isEmpty) {
      // Preserve settings created by the earlier single-profile chart version.
      final defaults = LBankFibonacciProfilesCodec.defaults();
      List<LBankFibonacciLevel> legacyLevels(String key, List<LBankFibonacciLevel> fallback) {
        final raw = preferences.getString(key);
        if (raw == null || raw.trim().isEmpty) return fallback;
        final values = raw.split(',').map((part) => double.tryParse(part.trim())).toList();
        if (values.isEmpty || values.any((value) => value == null || !value.isFinite)) {
          return fallback;
        }
        return values.cast<double>()
            .map((value) => LBankFibonacciLevel(value: value))
            .toList(growable: false);
      }
      final first = defaults.first.copyWith(
        retracement: legacyLevels('lbank_fib_levels_retracement_v1', defaults.first.retracement),
        extension: legacyLevels('lbank_fib_levels_extension_v1', defaults.first.extension),
      );
      final migrated = [first, ...defaults.skip(1)];
      await preferences.setString(storageKey, LBankFibonacciProfilesCodec.encode(migrated));
      return migrated;
    }
    try {
      return LBankFibonacciProfilesCodec.decode(source);
    } on FormatException {
      return LBankFibonacciProfilesCodec.defaults();
    } on TypeError {
      return LBankFibonacciProfilesCodec.defaults();
    }
  }

  Future<bool> save(List<LBankFibonacciProfile> profiles) async {
    if (profiles.length != 5 ||
        profiles.map((profile) => profile.slot).toSet().length != 5 ||
        profiles.any((profile) => profile.slot < 1 || profile.slot > 5)) {
      throw ArgumentError('Exactly five unique Fibonacci profiles (1–5) are required.');
    }
    final normalized = [...profiles]..sort((a, b) => a.slot.compareTo(b.slot));
    return (await SharedPreferences.getInstance()).setString(
      storageKey,
      LBankFibonacciProfilesCodec.encode(normalized),
    );
  }
}
