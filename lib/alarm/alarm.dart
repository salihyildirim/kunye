/// Telefon alarmı protokolü: güvenlik görevlisinin telefonundan, altyapısız
/// Bluetooth mesh ile ekip telefonlarına tahliye alarmı; telefonlardan
/// "çalıyor / ses çıkmadı / ALDI" yanıtı.
///
/// KORNA SİNYALİNİN YERİNE GEÇMEZ: Bluetooth beton arkasında birkaç metreye
/// düşer; telefon kapalı, sessiz ya da uzakta olabilir. Ek kanaldır.
///
/// Güvenlik (anahtarların hepsi görev anahtarından türetilir):
/// - İmza (Ed25519): alarmı ve uzaktan susturmayı YALNIZCA görev anahtarı olan
///   görevli cihazı imzalar. Ekip telefonunda yalnızca doğrulama anahtarı var:
///   kayıt QR'ının fotoğrafı ya da kaybolan bir ekip telefonu sahte alarm ya
///   da sahte "sustur" üretemez.
/// - Okuma (AES-256-GCM): içerik (hedef kişiler, gönderen adı) Bluetooth'ta
///   şifreli gider; yanıtlar da bu anahtarla doğrulanır.
/// - Tekrar oynatma: alarm gönderilme anını taşır; [alarmMaxAge]'den eski ya
///   da ileri olan reddedilir, işlenmiş olan bir daha çalmaz (alarm_service).
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../core/model.dart';

enum AlarmKind {
  alarm('a'),
  ack('y'),
  off('o'),

  /// "Bu telefon alarm dinliyor" (kim olduğu şifreli gövdede): görevli
  /// cihazı her kişinin telefonuna alarmın ulaşıp ulaşamayacağını buradan
  /// görür. (3 Ara 2026 öncesi sürümler başka Bluetooth kimliği kullanır, bunu hiç duymaz.)
  here('h');

  const AlarmKind(this.code);

  /// Mesajın açık başlığındaki kısa kod (imza ve şifre bunu da kapsar).
  final String code;

  /// Alarm ve susturma görev anahtarıyla imzalıdır; ekip telefonunun
  /// gönderdikleri (yanıt, buradayım) yalnızca okuma anahtarıyla doğrulanır.
  bool get signed => this == alarm || this == off;
}

/// Bundan eski (ya da gönderen saati bu kadar ileride) alarm çalmaz. Mesh
/// komutları 10 dk yaşar; geri kalanı telefon saatleri arasındaki farka pay.
const alarmMaxAge = Duration(minutes: 60);

/// Mesh katmanının kabul ettiği saat farkı: [alarmMaxAge]'den çok geniş.
/// Alarmın tekrar koruması imzalı gönderilme anı + [alarmMaxAge] + işlenmiş
/// alarm kaydıdır (alarm_service). Mesh de 1 saatte kesseydi saati yanlış
/// telefonun mesajını uygulamadan ÖNCE atardı: telefon "saatiniz yanlış"
/// diyemez, görevli cihazı "SAAT FARKI" yanıtını hiç görmezdi. Saat dilimi
/// yanlış seçilip elle kurulmuş saati de (±26 sa) kapsar.
const meshClockSkew = Duration(hours: 48);

class AlarmMsg {
  const AlarmMsg({
    required this.kind,
    required this.id,
    this.to = const [],
    this.site = '',
    this.test = false,
    this.by = '',
    this.sent = 0,
    this.me,
    this.state,
    this.local = false,
    this.find = false,
  });

  final AlarmKind kind;
  final String id;

  /// Hedef kişi kimlikleri; boş = alarma kayıtlı herkes.
  final List<String> to;

  /// Ekranda gösterilecek enkaz kodu ("A-1").
  final String site;

  /// Deneme/tatbikat alarmı.
  final bool test;

  /// Gönderen etiketi ("A-1 · Mehmet").
  final String by;

  /// Gönderenin saatiyle gönderilme anı (ms). Alarm ve susturmada zorunlu.
  final int sent;

  /// Yanıtta: yanıtlayan kişi ve telefonun gerçek durumu.
  final String? me;
  final AckState? state;

  /// Bu telefonda başlatılmış deneme (kimseye yanıt gönderilmez).
  final bool local;

  /// Bulma sinyali: ekip kişiyi Bluetooth ile arıyor, telefonu sesinden
  /// bulunsun diye çalar (deneme gibi işlenir, tahliye sayımında sayılmaz).
  final bool find;

  bool targets(String member) => to.isEmpty || to.contains(member);

  AlarmMsg reply(String member, AckState s) =>
      AlarmMsg(kind: AlarmKind.ack, id: id, me: member, state: s);

  /// Alarm ve susturma gönderilme anını taşır (alıcı eskiyi bundan anlar).
  AlarmMsg stamped(DateTime now) => !kind.signed || sent != 0
      ? this
      : AlarmMsg(
          kind: kind,
          id: id,
          to: to,
          site: site,
          test: test,
          by: by,
          sent: now.millisecondsSinceEpoch,
          find: find,
        );

  Map<String, dynamic> toJson() => {
        'i': id,
        if (to.isNotEmpty) 'to': to,
        if (site.isNotEmpty) 'a': site,
        if (test) 't': true,
        if (find) 'f': true,
        if (by.isNotEmpty) 'b': by,
        if (sent != 0) 's': sent,
        'me': ?me,
        'st': ?state?.name,
      };

  factory AlarmMsg.fromJson(AlarmKind kind, Map<String, dynamic> j) => AlarmMsg(
        kind: kind,
        id: j['i'] as String,
        to: [for (final x in j['to'] as List? ?? const []) x as String],
        site: j['a'] as String? ?? '',
        test: j['t'] == true,
        find: j['f'] == true,
        by: j['b'] as String? ?? '',
        sent: (j['s'] as num?)?.toInt() ?? 0,
        me: j['me'] as String?,
        state: j['st'] == null ? null : AckState.values.byName(j['st'] as String),
      );
}

final _hmac = Hmac.sha256();
final _ed = Ed25519();
final _gcm = AesGcm.with256bits();

/// Bir görevin alarm anahtarları.
class AlarmKeys {
  AlarmKeys._(this.public, this.read, this.tag, this._signer);

  /// Doğrulama anahtarı (Ed25519, 32 bayt). Kayıt QR'ı ile ekip telefonuna gider.
  final List<int> public;

  /// İçerik anahtarı (AES-256-GCM, 32 bayt). Kayıt QR'ı ile ekip telefonuna gider.
  final List<int> read;

  /// Açıkta giden kısa görev etiketi: farklı görevlerin alarmı karışmasın.
  final String tag;

  final SimpleKeyPair? _signer;

  /// Alarm ve susturma gönderebilir mi (yalnızca görev anahtarı olan cihaz).
  bool get canSign => _signer != null;

  /// Görevli cihazı: görev anahtarından imza dahil hepsi.
  static Future<AlarmKeys> fromOpKey(List<int> opKey) async {
    final pair = await _ed.newKeyPairFromSeed(await _derive(opKey, 'kunye-alarm-imza-v2'));
    final pub = (await pair.extractPublicKey()).bytes;
    return AlarmKeys._(pub, await _derive(opKey, 'kunye-alarm-okuma-v2'), await _tagOf(pub), pair);
  }

  /// Ekip telefonu: doğrular ve okur; alarm imzalayamaz.
  static Future<AlarmKeys> listener(List<int> public, List<int> read) async =>
      AlarmKeys._(public, read, await _tagOf(public), null);

  static Future<List<int>> _derive(List<int> key, String label) async =>
      (await _hmac.calculateMac(utf8.encode(label), secretKey: SecretKey(key))).bytes;

  static Future<String> _tagOf(List<int> pub) async =>
      base64Url.encode((await Sha256().hash(pub)).bytes.sublist(0, 6));
}

/// Mesh üzerinden giden metin: `KNYA2|etiket|tür|şifreli-gövde|imza`.
/// Alarm ve susturma Ed25519 ile imzalı; yanıtın imza alanı boştur (gövdesi
/// okuma anahtarıyla doğrulanmış şifreli metindir). Tutmayan her şey yok sayılır.
abstract final class AlarmWire {
  static const _p = 'KNYA2';

  /// Bundan uzun metin kriptoya sokulmadan atılır (Bluetooth'tan çöp yağmuru).
  static const maxLength = 8192;

  static Future<String> encode(AlarmMsg m, AlarmKeys k) async {
    final head = '$_p|${k.tag}|${m.kind.code}';
    final box = await _gcm.encrypt(
      utf8.encode(jsonEncode(m.toJson())),
      secretKey: SecretKey(k.read),
      aad: utf8.encode(head),
    );
    final body = base64Url.encode(box.concatenation());
    if (!m.kind.signed) return '$head|$body|';
    final signer = k._signer;
    if (signer == null) throw StateError('Bu cihaz alarm imzalayamaz (görev anahtarı yok)');
    final sig = await _ed.sign(utf8.encode('$head|$body'), keyPair: signer);
    return '$head|$body|${base64Url.encode(sig.bytes)}';
  }

  /// Bu göreve ait, imzası/şifresi tutan mesaj; değilse null. Hiçbir girdide
  /// hata fırlatmaz (Bluetooth'tan gelen her şey güvenilmezdir).
  static Future<AlarmMsg?> decode(String wire, AlarmKeys k) async {
    try {
      if (wire.length > maxLength) return null;
      final p = wire.split('|');
      if (p.length != 5 || p[0] != _p || p[1] != k.tag) return null;
      final kind = AlarmKind.values.where((x) => x.code == p[2]).firstOrNull;
      if (kind == null) return null;
      final head = '${p[0]}|${p[1]}|${p[2]}';
      if (!kind.signed) {
        if (p[4].isNotEmpty) return null;
      } else {
        final sig = base64Url.decode(p[4]);
        if (sig.length != 64) return null;
        final ok = await _ed.verify(
          utf8.encode('$head|${p[3]}'),
          signature: Signature(sig, publicKey: SimplePublicKey(k.public, type: KeyPairType.ed25519)),
        );
        if (!ok) return null;
      }
      final clear = await _gcm.decrypt(
        SecretBox.fromConcatenation(base64Url.decode(p[3]), nonceLength: 12, macLength: 16),
        secretKey: SecretKey(k.read),
        aad: utf8.encode(head),
      );
      return AlarmMsg.fromJson(kind, jsonDecode(utf8.decode(clear)) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }
}

List<int> _key32(Object? b64) {
  final k = base64Decode(b64 as String);
  if (k.length != 32) throw const FormatException('alarm anahtarı');
  return k;
}

/// Alarm dinleyen telefonun kaydı: hangi görev, telefon kimin.
class Listen {
  const Listen({
    required this.opName,
    required this.public,
    required this.read,
    required this.me,
    required this.meName,
  });

  final String opName;
  final List<int> public;
  final List<int> read;
  final String me;
  final String meName;

  Future<AlarmKeys> keys() => AlarmKeys.listener(public, read);

  Map<String, dynamic> toJson() => {
        'o': opName,
        'p': base64Encode(public),
        'r': base64Encode(read),
        'm': me,
        'n': meName,
      };

  /// Eski sürümün ya da bozuk kaydın yüzünden cihaz ayarlarının tamamı
  /// kaybolmasın: okunamayan kayıt yok sayılır (telefon yeniden kaydedilir).
  static Listen? tryParse(Object? j) {
    if (j is! Map) return null;
    try {
      return Listen(
        opName: j['o'] as String,
        public: _key32(j['p']),
        read: _key32(j['r']),
        me: j['m'] as String,
        meName: j['n'] as String,
      );
    } catch (_) {
      return null;
    }
  }
}

/// "Ekip telefonlarını alarma kaydet" QR'ı: doğrulama ve okuma anahtarı +
/// görev adı + kişinin kendini seçeceği kadro (ad ve kimlik). Görev kaydını
/// ve imza anahtarını İÇERMEZ.
class Enrollment {
  const Enrollment({
    required this.opName,
    required this.public,
    required this.read,
    required this.roster,
  });

  final String opName;
  final List<int> public;
  final List<int> read;
  final List<(String id, String name)> roster;

  static const _magic = 'KA2';

  Listen listen(String me, String meName) =>
      Listen(opName: opName, public: public, read: read, me: me, meName: meName);

  Uint8List encode() => Uint8List.fromList([
        ..._magic.codeUnits,
        ...gzip.encode(utf8.encode(jsonEncode({
          'n': opName,
          'p': base64Encode(public),
          'r': base64Encode(read),
          'm': [
            for (final (id, name) in roster) [id, name],
          ],
        }))),
      ]);

  /// Künye alarm kaydı değilse null.
  static Enrollment? tryDecode(Uint8List b) {
    if (b.length < 4 || String.fromCharCodes(b.sublist(0, 3)) != _magic) return null;
    try {
      final j = jsonDecode(utf8.decode(gzip.decode(b.sublist(3)))) as Map<String, dynamic>;
      return Enrollment(
        opName: j['n'] as String,
        public: _key32(j['p']),
        read: _key32(j['r']),
        roster: [
          for (final r in j['m'] as List) ((r as List)[0] as String, r[1] as String),
        ],
      );
    } catch (_) {
      return null;
    }
  }
}
