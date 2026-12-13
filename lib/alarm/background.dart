/// Künye ekranda değilken de alarm ağı çalışsın: kilitli ekran, cep, başka
/// uygulama. Bluetooth işi Flutter motorunda yürür; burası yalnızca işletim
/// sisteminin uygulamayı dondurmasını ya da kapatmasını önler.
///
/// - Android: ön plan hizmeti (MainActivity.kt / KeepAliveService.kt).
///   Bildirimde "Tahliye alarmı dinleniyor" görünür; uygulama dondurulmaz.
/// - iOS: kilitli iPhone, Bluetooth yayınında Android telefonlara GÖRÜNMEZ
///   (Apple kuralı); ona ancak kendi tuttuğu bağlantıdan yazılabilir (paket:
///   iPhone yakındaki iki telefonla bağlantı tutar). En güvenilir yol Künye'nin
///   önde kalması: dinlerken ekran kendiliğinden kilitlenmez, yakınlık sensörü
///   cepte ekranı karartır. Künye 2 dk önde değilse "arka planda" bildirimi
///   düşer; arka planda gelen alarm kilit ekranına bildirim olur (AppDelegate.swift).
library;

import 'dart:io';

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

/// Alarmın telefon ekranda değilken de duyulması/görünmesi için gereken
/// telefon ayarları (Android: MainActivity.kt, iOS: AppDelegate.swift).
enum Readiness {
  notifications(critical: true),
  fullScreen(critical: true),
  battery(critical: false),

  /// iPhone'un ses düzeyi: iOS uygulamaya sesi açtırmaz (Android açar).
  volume(critical: false);

  const Readiness({required this.critical});

  /// Eksikse alarm ekranda değilken görünmez/çalmaz (pil ve ses ise risk).
  final bool critical;

  String get text => switch (this) {
        notifications => Platform.isIOS
            ? 'Bildirim izni yok: Künye arka plandayken gelen alarm ekranda görünmez, '
                '"Künye ekranda değil" uyarısı da gelmez.'
            : 'Bildirim izni yok: kilitli ekranda alarm ekranı açılamaz.',
        fullScreen => 'Tam ekran bildirim izni yok: kilitli ekranda alarm ekranı açılamaz.',
        battery => 'Pil tasarrufu Künye\'yi kapatabilir: pil kısıtlamasını kaldırın.',
        volume => 'iPhone\'un ses düzeyi düşük: Künye sesi kendisi açamaz. "Bu telefonda dene" '
            'ile siren çalarken ses tuşlarıyla sonuna kadar açın (ya da Denetim Merkezi\'ndeki '
            'ses çubuğunu en üste çekin).',
      };

  /// Düğme metni; boşsa düğme yok (kullanıcı kendisi yapar).
  String get action => switch (this) {
        notifications || battery => 'İzin ver',
        fullScreen => 'Ayarla',
        volume => '',
      };
}
