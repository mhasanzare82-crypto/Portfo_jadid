import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'database/app_database.dart';
import 'core/number_formatting/number_format_settings.dart';
import 'core/visual_settings/visual_settings.dart';
import 'core/typography/typography_settings.dart';
import 'features/account_management/screens/account_management_page.dart';
import 'features/market/services/market_data_gateway.dart';
import 'core/market_data/market_data_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb) {
    databaseFactory = databaseFactoryFfiWeb;
  }
  await AppDatabase.instance.database;
  await NumberFormatSettings.instance.load();
  await VisualSettings.instance.load();
  await TypographySettings.instance.load();
  unawaited(MarketDataGateway.instance.initialize());
  unawaited(MarketDataService.instance.initialize());
  runApp(const PortfoAsliApp());
}

class PortfoAsliApp extends StatelessWidget {
  const PortfoAsliApp({super.key});

  ThemeData _classicTheme() => ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF246BFD)),
    useMaterial3: true,
  );

  ThemeData _signalTheme() => ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: const Color(0xFF10151D),
    colorScheme: const ColorScheme.dark(
      primary: Color(0xFF39C6A5),
      onPrimary: Color(0xFF071B17),
      secondary: Color(0xFF39C6A5),
      surface: Color(0xFF1A222E),
      onSurface: Color(0xFFE8EEF5),
      error: Color(0xFFFF6B75),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Color(0xFF10151D),
      foregroundColor: Color(0xFFE8EEF5),
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(color: Color(0xFFE8EEF5), fontSize: 19, fontWeight: FontWeight.w700),
    ),
    cardTheme: CardThemeData(
      color: const Color(0xFF1A222E),
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFF293444)),
      ),
    ),
    listTileTheme: const ListTileThemeData(
      iconColor: Color(0xFF39C6A5),
      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      textColor: Color(0xFFE8EEF5),
    ),
    dividerTheme: const DividerThemeData(color: Color(0xFF293444)),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xFF151D28),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFF354255))),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFF354255))),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFF39C6A5), width: 1.5)),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: Color(0xFF39C6A5), foregroundColor: Color(0xFF071B17)),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating, backgroundColor: Color(0xFF293444)),
  );

  ThemeData _applyTypography(ThemeData base) {
    final settings = TypographySettings.instance;
    final textTheme = base.textTheme.apply(fontFamily: settings.textFontFamily);
    final primaryTextTheme = base.primaryTextTheme.apply(fontFamily: settings.textFontFamily);
    return base.copyWith(
      textTheme: textTheme,
      primaryTextTheme: primaryTextTheme,
      iconTheme: IconThemeData(size: settings.symbolSize, color: base.iconTheme.color),
      primaryIconTheme: IconThemeData(size: settings.symbolSize, color: base.primaryIconTheme.color),
      appBarTheme: base.appBarTheme.copyWith(
        iconTheme: IconThemeData(size: settings.symbolSize, color: base.appBarTheme.foregroundColor),
        titleTextStyle: TextStyle(
          fontFamily: settings.textFontFamily,
          fontSize: 19,
          fontWeight: FontWeight.w700,
          color: base.appBarTheme.foregroundColor,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([VisualSettings.instance, TypographySettings.instance]),
    builder: (context, _) => MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'پورتفو اصلی',
      theme: _applyTypography(VisualSettings.instance.isSignalTrade ? _signalTheme() : _classicTheme()),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(TypographySettings.instance.textSize / 15),
        ),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      home: const AccountManagementPage(),
    ),
  );
}
