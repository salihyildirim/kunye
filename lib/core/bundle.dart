/// Cihazlar arası taşınan paket. Taşıyıcıdan bağımsızdır: aynı baytlar QR
/// kareleriyle, dosya paylaşımıyla ya da ileride yerel ağ/mesh ile gidebilir.
///
/// - Katılım paketi (KJ1): görev anahtarını da taşır, şifresizdir; yalnızca
///   yüz yüze QR ile verilir.
/// - Eşitleme paketi (KS1): görev anahtarıyla AES-256-GCM ile şifreli ve
///   doğrulanmıştır; başka görevin ya da yabancının paketi içeri alınamaz.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'model.dart';
import 'store.dart' show intMap;

class Bundle {
  const Bundle({
    required this.op,
    required this.from,
    required this.label,
    required this.now,
    required this.vec,
    required this.events,
    this.opName,
    this.key,
  });

  final String op;
  final String from;
  final String label;

  /// Gönderenin paket anındaki saati (saat farkı uyarısı için).
  final int now;

  /// Gönderenin elindeki olayların özeti.
  final Map<String, int> vec;
  final List<Ev> events;

  /// Yalnızca katılım paketinde.
  final String? opName;
  final List<int>? key;

  bool get isJoin => key != null;
}

abstract final class Codec {
  static const _join = 'KJ1';
  static const _sync = 'KS1';
  static final _aes = AesGcm.with256bits();

  static Uint8List join(Bundle b) =>
      Uint8List.fromList([..._join.codeUnits, ...gzip.encode(utf8.encode(jsonEncode(_toJson(b))))]);

  static Future<Uint8List> seal(Bundle b, List<int> key) async {
    final op = utf8.encode(b.op);
    final box = await _aes.encrypt(
      gzip.encode(utf8.encode(jsonEncode(_toJson(b)))),
      secretKey: SecretKey(key),
      aad: op,
    );
    return Uint8List.fromList([
      ..._sync.codeUnits,
      op.length,
      ...op,
      ...box.nonce,
      ...box.mac.bytes,
      ...box.cipherText,
    ]);
  }

  /// [keyOf] görev kimliğinden anahtarı bulur; cihaz o göreve katılmamışsa null.
  static Future<Bundle> open(Uint8List b, List<int>? Function(String op) keyOf) async {
    if (b.length < 4) throw const FormatException('Paket boş ya da eksik.');
    final magic = String.fromCharCodes(b.sublist(0, 3));
    if (magic == _join) return _parse(b.sublist(3));
    if (magic != _sync) throw const FormatException('Bu bir Künye paketi değil.');

    final opEnd = 4 + b[3];
    if (b.length < opEnd + 28) throw const FormatException('Paket eksik.');
    final op = utf8.decode(b.sublist(4, opEnd));
    final key = keyOf(op);
    if (key == null) {
      throw const FormatException(
          'Bu paket bu cihazın katıldığı bir göreve ait değil. Önce göreve katılın.');
    }
    final box = SecretBox(
      b.sublist(opEnd + 28),
      nonce: b.sublist(opEnd, opEnd + 12),
      mac: Mac(b.sublist(opEnd + 12, opEnd + 28)),
    );
    final List<int> plain;
    try {
      plain = await _aes.decrypt(box, secretKey: SecretKey(key), aad: utf8.encode(op));
    } on SecretBoxAuthenticationError {
      throw const FormatException('Paket doğrulanamadı: bozuk ya da başka bir göreve ait.');
    }
    return _parse(plain);
  }

  static Map<String, dynamic> _toJson(Bundle b) => {
        'op': b.op,
        'f': b.from,
        'l': b.label,
        'n': b.now,
        'v': b.vec,
        'e': [for (final e in b.events) e.toJson()],
        if (b.opName != null) 'on': b.opName,
        if (b.key != null) 'k': base64Encode(b.key!),
      };

  static Bundle _parse(List<int> gz) {
    final Bundle b;
    try {
      final j = jsonDecode(utf8.decode(gzip.decode(gz))) as Map<String, dynamic>;
      b = Bundle(
        op: j['op'] as String,
        from: j['f'] as String,
        label: j['l'] as String? ?? '',
        now: j['n'] as int,
        vec: intMap(j['v']),
        events: [
          for (final e in j['e'] as List) Ev.fromJson((e as Map).cast<String, dynamic>()),
        ],
        opName: j['on'] as String?,
        key: j['k'] == null ? null : base64Decode(j['k'] as String),
      );
    } catch (_) {
      throw const FormatException('Paket okunamadı.');
    }
    if (b.key != null && b.key!.length != 32) {
      throw const FormatException('Katılım paketi geçersiz.');
    }
    return b;
  }
}
