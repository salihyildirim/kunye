import 'package:flutter/services.dart';

import 'tone.dart';

/// Yerel alarm: INSARAG tahliye ritminde ses (alarm kanalında, en yüksek
/// seviyede) + aynı ritimde titreşim ve fener (Android: MainActivity.kt,
/// iOS: AppDelegate.swift). GEA Mesh'teki konum bulucu sireninden türetildi.
abstract final class Siren {
  static const _channel = MethodChannel('kunye/alarm');

  static Uint8List? _wav;

  /// Ses GERÇEKTEN duyulur durumdaysa true. Sessiz/rahatsız etme modu ya da
  /// ses kısıksa false: ekibe "ses çıkmadı" diye bildirilir; duyulmayan bir
  /// alarm asla çalışıyor sanılmamalı.
  /// [title]/[text]: kilitli ekranda alarm ekranını açan bildirimin metni
  /// (Android). Kilit ekranında görünür: kişi adı yazılmaz.
  static Future<bool> on({required String title, required String text}) async {
    try {
      return await _channel.invokeMethod<bool>('on', {
            'wav': _wav ??= evacuationWav(),
            'pattern': evacPattern,
            'title': title,
            'text': text,
          }) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<void> off() async {
    try {
      await _channel.invokeMethod<void>('off');
    } on PlatformException {
      // Zaten kapalı.
    } on MissingPluginException {
      // Test ortamı.
    }
  }

  /// Telefonun bu uygulamaya ait izin/ayar sayfasını açar (izin reddedildiyse).
  static Future<void> openSettings() async {
    try {
      await _channel.invokeMethod<void>('settings');
    } on PlatformException {
      // Açılamadı: kullanıcı Ayarlar'a elle gider.
    } on MissingPluginException {
      // Test ortamı.
    }
  }
}
