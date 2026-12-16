import 'package:flutter/material.dart';
import 'typography_settings.dart';

/// Text widget for prices, balances, percentages and market symbols.
/// Latin tickers such as BTCUSDT use the independent English font slot.
class AppNumericText extends StatelessWidget {
  final String data;
  final TextStyle? style;
  final TextAlign? textAlign;
  final TextDirection? textDirection;
  final int? maxLines;
  final TextOverflow? overflow;

  const AppNumericText(
    this.data, {
    super.key,
    this.style,
    this.textAlign,
    this.textDirection,
    this.maxLines,
    this.overflow,
  });

  static final RegExp _latinLetters = RegExp(r'[A-Za-z]');

  @override
  Widget build(BuildContext context) {
    final settings = TypographySettings.instance;
    final containsLatin = _latinLetters.hasMatch(data);
    final family = containsLatin
        ? (settings.englishFontFamily ?? settings.numberFontFamily)
        : settings.numberFontFamily;
    final size = settings.numberSize;

    return Text(
      data,
      textAlign: textAlign,
      textDirection: textDirection,
      textScaler: TextScaler.noScaling,
      maxLines: maxLines,
      overflow: overflow,
      style: TextStyle(fontFamily: family, fontSize: size).merge(style),
    );
  }
}


/// Renders Latin labels and market symbols with the independent English font.
class AppEnglishText extends StatelessWidget {
  final String data;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  const AppEnglishText(
    this.data, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
  });

  @override
  Widget build(BuildContext context) {
    final settings = TypographySettings.instance;
    return Text(
      data,
      textDirection: TextDirection.ltr,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
      textScaler: TextScaler.noScaling,
      style: TextStyle(
        fontFamily: settings.englishFontFamily,
        fontSize: settings.numberSize,
      ).merge(style),
    );
  }
}
