import 'package:flutter/material.dart';

import '../core/model.dart';

/// Renk körlüğünde de ayırt edilen tonlar (Okabe-Ito'dan koyulaştırıldı;
/// beyaz yazıyla en az 4.5:1). Durum hiçbir yerde yalnız renkle verilmez:
/// her zaman ikon + metin de vardır.
abstract final class Palette {
  static const inside = Color(0xFFC2410C);
  static const outside = Color(0xFF0B5FA5);
  static const camp = Color(0xFF256B4A);
  static const transit = Color(0xFF5E4A9C);
  static const other = Color(0xFF55616A);
  static const unplaced = Color(0xFF7A5C00);
  static const danger = Color(0xFFB3261E);
  static const warn = Color(0xFF9A4A00);
  static const ok = Color(0xFF1B7F4B);
}

/// Seçili kart zemini: yüksek karşıtlık temasında `primaryContainer` koyu çıkıp
/// koyu yazıyı okunmaz yapıyordu; açık bir ton + kalın çerçeve iki temada da okunur.
Color selectedFill(ColorScheme cs) => cs.primary.withValues(alpha: 0.14);

class PlaceStyle {
  const PlaceStyle(this.color, this.icon, this.label);

  final Color color;
  final IconData icon;
  final String label;
}

PlaceStyle styleOf(Area? area, Zone zone) {
  if (area == null) {
    return const PlaceStyle(Palette.unplaced, Icons.help_outline, 'Yerleştirilmemiş');
  }
  return switch (area.kind) {
    AreaKind.camp => const PlaceStyle(Palette.camp, Icons.holiday_village_outlined, 'Anakamp'),
    AreaKind.transit => const PlaceStyle(Palette.transit, Icons.local_shipping_outlined, 'Yolda'),
    AreaKind.other => const PlaceStyle(Palette.other, Icons.more_horiz, 'Diğer'),
    AreaKind.site => zone == Zone.inside
        ? const PlaceStyle(Palette.inside, Icons.meeting_room, 'İÇERİDE')
        : const PlaceStyle(Palette.outside, Icons.door_front_door_outlined, 'Dışarıda'),
  };
}

/// Varsayılan "Saha-Gündüz": beyaz zemin, siyah yazı (güneşte en okunur).
/// "Gece" elle seçilir.
ThemeData buildTheme({required bool dark}) {
  final scheme = ColorScheme.fromSeed(
    seedColor: Palette.outside,
    brightness: dark ? Brightness.dark : Brightness.light,
    contrastLevel: 1,
  );
  final base = ThemeData(colorScheme: scheme, useMaterial3: true);
  const big = Size(64, 56);
  return base.copyWith(
    // Önce her stile boyut ver (bazı stillerde boyut tanımsız: debug'da açılışta
    // assert patlatıyordu), sonra sahada okunurluk için %8 büyüt.
    textTheme: Typography.englishLike2021.merge(base.textTheme).apply(fontSizeFactor: 1.08),
    scaffoldBackgroundColor: dark ? const Color(0xFF0E1012) : Colors.white,
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: big,
        textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: big,
        textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
    navigationBarTheme: const NavigationBarThemeData(height: 72),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
  );
}
