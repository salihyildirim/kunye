/// Büyük paketi art arda gösterilen QR karelerine böler ve karşı tarafta
/// birleştirir. Ağ, Bluetooth ya da eşleştirme gerekmez; Android ↔ iOS çalışır.
///
/// Kare biçimi: `KNY|oturum|sıra|toplam|gönderen-saati|veri`. Gönderen saati
/// her kare çizilirken yazılır; alıcı iki telefon arasındaki saat farkını
/// buradan ölçer (afette şebeke saati olmayabilir).
library;

import 'dart:convert';
import 'dart:typed_data';

import 'ids.dart';

/// Kare başına ham bayt. ~630 karakterlik metin: telefon ekranında rahat
/// okunan QR sürümü (M hata düzeltmesiyle ~v20-22).
const frameBytes = 450;

const _tag = 'KNY';

class QrFrames {
  QrFrames(Uint8List data, {int chunk = frameBytes})
      : sid = newId(4),
        _chunks = [
          for (var i = 0; i < (data.isEmpty ? 1 : (data.length + chunk - 1) ~/ chunk); i++)
            base64Url.encode(data.sublist(
                i * chunk, (i + 1) * chunk > data.length ? data.length : (i + 1) * chunk)),
        ];

  final String sid;
  final List<String> _chunks;

  int get length => _chunks.length;

  String frame(int i, int now) =>
      '$_tag|$sid|${i + 1}|${_chunks.length}|${now.toRadixString(36)}|${_chunks[i]}';
}

class FrameCollector {
  String? _sid;
  int _total = 0;
  final _parts = <int, Uint8List>{};

  /// Son okunan karede gönderenin saati bizimkinden kaç ms ileride.
  int? skew;

  int get received => _parts.length;
  int get total => _total;

  /// Okunan QR metnini ekler. Paket tamamlandıysa baytları döndürür.
  /// Künye'ye ait olmayan QR'lar yok sayılır (`ours: false`).
  ({bool ours, Uint8List? done}) add(String text, int now) {
    final p = text.split('|');
    if (p.length != 6 || p[0] != _tag) return (ours: false, done: null);
    final i = int.tryParse(p[2]);
    final n = int.tryParse(p[3]);
    final sent = int.tryParse(p[4], radix: 36);
    if (i == null || n == null || sent == null || n < 1 || n > 4000 || i < 1 || i > n) {
      return (ours: false, done: null);
    }
    // Aynı gösterimde toplam değişemez; değişmişse kare bozuk/yabancıdır.
    if (p[1] == _sid && n != _total) return (ours: false, done: null);
    final Uint8List bytes;
    try {
      bytes = base64Url.decode(p[5]);
    } on FormatException {
      return (ours: false, done: null);
    }
    if (p[1] != _sid) {
      // Yeni bir gösterim başladı: eski parçaları karıştırma.
      _sid = p[1];
      _total = n;
      _parts.clear();
    }
    skew = sent - now;
    _parts.putIfAbsent(i, () => bytes);
    if (_parts.length < _total) return (ours: true, done: null);
    final b = BytesBuilder(copy: false);
    for (var k = 1; k <= _total; k++) {
      b.add(_parts[k]!);
    }
    return (ours: true, done: b.takeBytes());
  }
}
