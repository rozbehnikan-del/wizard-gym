import 'package:flutter/material.dart';

@immutable
class GymColors extends ThemeExtension<GymColors> {
  const GymColors({
    required this.pageBg,
    required this.bg,
    required this.bgRaised,
    required this.bgRaised2,
    required this.border,
    required this.navBg,
    required this.text,
    required this.textSecondary,
    required this.textTertiary,
    required this.ember,
    required this.emberDeep,
    required this.onEmber,
    required this.emberSoft,
    required this.emberShadow,
    required this.accent,
    required this.accentSoft,
    required this.brass,
    required this.sage,
    required this.sageSoft,
    required this.mutedFill,
    required this.heatEmpty,
    required this.info,
    required this.warn,
    required this.danger,
  });

  final Color pageBg;
  final Color bg;
  final Color bgRaised;
  final Color bgRaised2;
  final Color border;
  final Color navBg;
  final Color text;
  final Color textSecondary;
  final Color textTertiary;
  final Color ember;
  final Color emberDeep;
  final Color onEmber;
  final Color emberSoft;
  final Color emberShadow;
  final Color accent;
  final Color accentSoft;
  final Color brass;
  final Color sage;
  final Color sageSoft;
  final Color mutedFill;
  final Color heatEmpty;
  final Color info;
  final Color warn;
  final Color danger;

  static const dark = GymColors(
    pageBg: Color(0xFF070B17),
    bg: Color(0xFF070B17),
    bgRaised: Color(0xFF101829),
    bgRaised2: Color(0xFF172338),
    border: Color(0xFF293952),
    navBg: Color(0xFF172338),
    text: Color(0xFFF5F8FF),
    textSecondary: Color(0xFF9BAAC4),
    textTertiary: Color(0xFF8495B3),
    ember: Color(0xFF00E5FF),
    emberDeep: Color(0xFF00B8E3),
    onEmber: Color(0xFF07121C),
    emberSoft: Color(0x2900E5FF),
    emberShadow: Color(0x4D00B8E3),
    accent: Color(0xFF00E5FF),
    accentSoft: Color(0x2900E5FF),
    brass: Color(0xFFB98F72),
    sage: Color(0xFF4ADE80),
    sageSoft: Color(0x294ADE80),
    mutedFill: Color(0xFF293952),
    heatEmpty: Color(0xFF172338),
    info: Color(0xFF00E5FF),
    warn: Color(0xFFF5B766),
    danger: Color(0xFFFF6B76),
  );

  static const amoled = GymColors(
    pageBg: Color(0xFF000000),
    bg: Color(0xFF000000),
    bgRaised: Color(0xFF11151D),
    bgRaised2: Color(0xFF1C2530),
    border: Color(0xFF293745),
    navBg: Color(0xFF1C2530),
    text: Color(0xFFF5F8FF),
    textSecondary: Color(0xFF9BAAC4),
    textTertiary: Color(0xFF8495B3),
    ember: Color(0xFF00E5FF),
    emberDeep: Color(0xFF00B8E3),
    onEmber: Color(0xFF07121C),
    emberSoft: Color(0x2900E5FF),
    emberShadow: Color(0x4D00B8E3),
    accent: Color(0xFF00E5FF),
    accentSoft: Color(0x2900E5FF),
    brass: Color(0xFFB98F72),
    sage: Color(0xFF4ADE80),
    sageSoft: Color(0x294ADE80),
    mutedFill: Color(0xFF293745),
    heatEmpty: Color(0xFF1C2530),
    info: Color(0xFF00E5FF),
    warn: Color(0xFFF5B766),
    danger: Color(0xFFFF6B76),
  );

  static const light = GymColors(
    pageBg: Color(0xFFF5F8FC),
    bg: Color(0xFFF5F8FC),
    bgRaised: Color(0xFFFFFFFF),
    bgRaised2: Color(0xFFEAF0F7),
    border: Color(0xFFCFD9E8),
    navBg: Color(0xFFEAF0F7),
    text: Color(0xFF070B17),
    textSecondary: Color(0xFF475569),
    textTertiary: Color(0xFF586A83),
    ember: Color(0xFF00768B),
    emberDeep: Color(0xFF005B6B),
    onEmber: Color(0xFFFFFFFF),
    emberSoft: Color(0x1F00768B),
    emberShadow: Color(0x1F00768B),
    accent: Color(0xFF00768B),
    accentSoft: Color(0x1F00768B),
    brass: Color(0xFF8A6B41),
    sage: Color(0xFF3D7A52),
    sageSoft: Color(0x1F3D7A52),
    mutedFill: Color(0xFFCFD9E8),
    heatEmpty: Color(0xFFEAF0F7),
    info: Color(0xFF3268A0),
    warn: Color(0xFF9A6A12),
    danger: Color(0xFFC0392B),
  );

  @override
  GymColors copyWith({
    Color? pageBg,
    Color? bg,
    Color? bgRaised,
    Color? bgRaised2,
    Color? border,
    Color? navBg,
    Color? text,
    Color? textSecondary,
    Color? textTertiary,
    Color? ember,
    Color? emberDeep,
    Color? onEmber,
    Color? emberSoft,
    Color? emberShadow,
    Color? accent,
    Color? accentSoft,
    Color? brass,
    Color? sage,
    Color? sageSoft,
    Color? mutedFill,
    Color? heatEmpty,
    Color? info,
    Color? warn,
    Color? danger,
  }) {
    return GymColors(
      pageBg: pageBg ?? this.pageBg,
      bg: bg ?? this.bg,
      bgRaised: bgRaised ?? this.bgRaised,
      bgRaised2: bgRaised2 ?? this.bgRaised2,
      border: border ?? this.border,
      navBg: navBg ?? this.navBg,
      text: text ?? this.text,
      textSecondary: textSecondary ?? this.textSecondary,
      textTertiary: textTertiary ?? this.textTertiary,
      ember: ember ?? this.ember,
      emberDeep: emberDeep ?? this.emberDeep,
      onEmber: onEmber ?? this.onEmber,
      emberSoft: emberSoft ?? this.emberSoft,
      emberShadow: emberShadow ?? this.emberShadow,
      accent: accent ?? this.accent,
      accentSoft: accentSoft ?? this.accentSoft,
      brass: brass ?? this.brass,
      sage: sage ?? this.sage,
      sageSoft: sageSoft ?? this.sageSoft,
      mutedFill: mutedFill ?? this.mutedFill,
      heatEmpty: heatEmpty ?? this.heatEmpty,
      info: info ?? this.info,
      warn: warn ?? this.warn,
      danger: danger ?? this.danger,
    );
  }

  @override
  GymColors lerp(GymColors? other, double t) {
    if (other == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return GymColors(
      pageBg: c(pageBg, other.pageBg),
      bg: c(bg, other.bg),
      bgRaised: c(bgRaised, other.bgRaised),
      bgRaised2: c(bgRaised2, other.bgRaised2),
      border: c(border, other.border),
      navBg: c(navBg, other.navBg),
      text: c(text, other.text),
      textSecondary: c(textSecondary, other.textSecondary),
      textTertiary: c(textTertiary, other.textTertiary),
      ember: c(ember, other.ember),
      emberDeep: c(emberDeep, other.emberDeep),
      onEmber: c(onEmber, other.onEmber),
      emberSoft: c(emberSoft, other.emberSoft),
      emberShadow: c(emberShadow, other.emberShadow),
      accent: c(accent, other.accent),
      accentSoft: c(accentSoft, other.accentSoft),
      brass: c(brass, other.brass),
      sage: c(sage, other.sage),
      sageSoft: c(sageSoft, other.sageSoft),
      mutedFill: c(mutedFill, other.mutedFill),
      heatEmpty: c(heatEmpty, other.heatEmpty),
      info: c(info, other.info),
      warn: c(warn, other.warn),
      danger: c(danger, other.danger),
    );
  }
}

extension GymColorsX on BuildContext {
  GymColors get gc => Theme.of(this).extension<GymColors>()!;
}
