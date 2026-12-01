/// Telefon alarmının sesi: INSARAG tahliye sinyali (Manual B §6.4) — 1'er
/// saniyelik 3 kısa sinyal, alan boşalana kadar tekrar. Ses uygulamada
/// üretilir: Android ve iOS'ta birebir aynı, kornayla aynı ritim.
library;

import 'dart:math';
import 'dart:typed_data';

/// Bir tur (ms): ses, ara, ses, ara, ses, uzun ara. Titreşim ve fener de bununla.
const evacPattern = [1000, 600, 1000, 600, 1000, 2000];

/// Telefon hoparlörünün en gür ve kulağın en duyarlı olduğu bölge (~2,7 kHz).
const _hz = 2700.0;

/// Bir turluk 16 bit mono WAV; döngüde çalınır.
Uint8List evacuationWav({int rate = 22050}) {
  final total = evacPattern.fold(0, (a, b) => a + b) * rate ~/ 1000;
  final pcm = Int16List(total);
  var at = 0;
  for (var i = 0; i < evacPattern.length; i++) {
    final n = evacPattern[i] * rate ~/ 1000;
    if (i.isEven) {
      final fade = rate ~/ 100; // 10 ms: tık sesi olmasın
      for (var k = 0; k < n; k++) {
        final env = min(1.0, min(k, n - 1 - k) / fade);
        // Temel ton + hafif üst harmonik: küçük hoparlörde daha "korna" gibi.
        final t = k / rate;
        final v = 0.8 * sin(2 * pi * _hz * t) + 0.2 * sin(2 * pi * _hz * 1.5 * t);
        pcm[at + k] = (v * env * 32000).round();
      }
    }
    at += n;
  }
  final data = pcm.buffer.asUint8List();
  final b = ByteData(44);
  void tag(int o, String s) {
    for (var i = 0; i < 4; i++) {
      b.setUint8(o + i, s.codeUnitAt(i));
    }
  }

  tag(0, 'RIFF');
  b.setUint32(4, 36 + data.length, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  b
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little) // PCM
    ..setUint16(22, 1, Endian.little) // mono
    ..setUint32(24, rate, Endian.little)
    ..setUint32(28, rate * 2, Endian.little)
    ..setUint16(32, 2, Endian.little)
    ..setUint16(34, 16, Endian.little);
  tag(36, 'data');
  b.setUint32(40, data.length, Endian.little);
  return Uint8List.fromList([...b.buffer.asUint8List(), ...data]);
}
