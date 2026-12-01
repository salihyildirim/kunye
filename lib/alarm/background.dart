/// Künye ekranda değilken de alarm ağı çalışsın: kilitli ekran, cep, başka
/// uygulama. Bluetooth işi Flutter motorunda yürür; burası yalnızca işletim
/// sisteminin uygulamayı dondurmasını ya da kapatmasını önler.
///
/// - Android: ön plan hizmeti (MainActivity.kt / KeepAliveService.kt).
///   Bildirimde "Tahliye alarmı dinleniyor" görünür; uygulama dondurulmaz.
/// - iOS: kilitli iPhone, Bluetooth'ta Android telefonlara GÖRÜNMEZ (Apple
///   kuralı). Dinlerken ekran kendiliğinden kilitlenmez; yakınlık sensörü
///   cepte ekranı karartır, uygulama önde kalır (AppDelegate.swift).
library;

import 'package:flutter/services.dart';

enum Background {
  /// Alarm ağı kapalı: hizmet de kapalı.
  off,

  /// Görevli cihazı: alarm gönderir, yanıtları toplar, geç gelene iletir.
  sending,

  /// Ekip telefonu: alarm dinler.
  listening;

  static const _channel = MethodChannel('kunye/alarm');

  /// Hizmeti bu kipe getirir; [title]/[text] kalıcı bildirimin metni (durum
  /// değişince güncellenir: Bluetooth kapalıyken "dinleniyor" yazmaz). Kilit
  /// ekranında görünür: kişi adı yazılmaz. Android'de uygulama arka plandayken
  /// başlatılamaz (false); uygulama öne gelince yeniden denenir.
  Future<bool> apply({String title = '', String text = ''}) async {
    try {
      return await _channel.invokeMethod<bool>(
              'keepAlive', {'mode': name, 'title': title, 'text': text}) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false; // test ortamı
    }
  }

  /// Kilitli ekranda denemede işlemci [d] boyunca uyumasın.
  static Future<void> hold(Duration d) async {
    try {
      await _channel.invokeMethod<void>('hold', {'ms': d.inMilliseconds});
    } on PlatformException {
      // Deneme yine çalışır; yalnızca gecikebilir.
    } on MissingPluginException {
      // Test ortamı.
    }
  }

  /// Alarmın kilitli ekranda gerçekten çalabilmesi için eksik olan telefon
  /// ayarları (boş: hazır). Sessiz kalan bir eksik, sahada çalmayan alarmdır.
  static Future<List<Readiness>> check() async {
    try {
      final m = await _channel.invokeMapMethod<String, bool>('readiness') ?? const {};
      return [
        for (final r in Readiness.values)
          if (m[r.name] == false) r,
      ];
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    }
  }

  /// Eksik ayarın düzeltileceği yeri açar (izin penceresi ya da ayar sayfası).
  static Future<void> fix(Readiness r) async {
    try {
      await _channel.invokeMethod<void>('fix', {'what': r.name});
    } on PlatformException {
      // Açılamadı: kullanıcı Ayarlar'a elle gider (metin yolu söyler).
    } on MissingPluginException {
      // Test ortamı.
    }
  }
}

/// Android'de alarmın kilitli ekranda çalması için gereken telefon ayarları.
enum Readiness {
  notifications(
    'Bildirim izni yok: kilitli ekranda alarm ekranı açılamaz.',
    'İzin ver',
    critical: true,
  ),
  fullScreen(
    'Tam ekran bildirim izni yok: kilitli ekranda alarm ekranı açılamaz.',
    'Ayarla',
    critical: true,
  ),
  battery(
    'Pil tasarrufu Künye\'yi kapatabilir: Pil → Kısıtlamasız seçin.',
    'Ayarla',
    critical: false,
  );

  const Readiness(this.text, this.action, {required this.critical});

  final String text;
  final String action;

  /// Eksikse alarm kilitli ekranda çalmaz (pil ise yalnızca risk).
  final bool critical;
}
