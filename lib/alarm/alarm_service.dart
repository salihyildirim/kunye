/// Telefon alarmı taşıyıcısı: Salih'in flutter_mesh_network paketi (Bluetooth
/// mesh; ara telefonlar mesajı aktarır, ulaşamayana 10 dk yeniden denenir).
/// Protokol, imza ve şifre alarm.dart'ta; burası bağlantı, tekrar koruması ve siren.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_mesh_network/flutter_mesh_network.dart';

import '../core/fmt.dart';
import '../core/ids.dart';
import '../core/model.dart';
import '../core/store.dart' show writeJsonAtomic;
import 'alarm.dart';
import 'background.dart';
import 'siren.dart';

/// Mesh'i kuran işlev: uygulamada gerçek Bluetooth, testlerde sahte radyo.
typedef MeshFactory = MeshNetwork Function(MeshConfig config);

/// Görevli cihazından bakınca bir kişinin telefonuna alarm ulaşır mı.
enum Reach {
  /// Telefon şu an doğrudan Bluetooth menzilinde (yayını ya da bağlantısı görülüyor).
  near,

  /// Telefon başka telefonlar üzerinden duyuluyor: alarm aktarmayla ulaşır.
  relay,

  /// Telefon bir süredir duyulmuyor: alarm ulaşmayabilir.
  lost,

  /// Telefon hiç duyulmadı: alarma kayıtlı değil, kapalı ya da hep menzil dışında.
  unknown,
}

class PhoneReach {
  const PhoneReach(this.state, {this.age, this.rssi});

  final Reach state;

  /// Son kanıttan bu yana geçen süre.
  final Duration? age;

  /// Son doğrudan görülmedeki sinyal gücü (dBm); bilinmiyorsa null.
  final int? rssi;
}

/// Bu kadar içinde doğrudan görülen telefon "menzilde" sayılır: tarama 30 sn'de
/// bir pencere açar, bir pencerenin kaçırılması "menzil dışı" demek değildir.
const reachNearWithin = Duration(seconds: 90);

/// "Buradayım" 4 dk'da bir gelir; bu kadar içinde duyulan telefon aktarmayla
/// ulaşılabilir sayılır.
const reachHeardWithin = Duration(minutes: 6);

typedef _Heard = ({String node, DateTime at, int hops});

/// Künye'nin Bluetooth servis ve yazma kimlikleri (rastgele üretildi; değişirse
/// eski sürümle konuşulamaz).
const kunyeServiceUuid = '1191b377-88f5-409b-8612-b5c8ec71d120';
const kunyeTxUuid = 'c1403153-1d89-40c2-b360-6739e7f24609';

class AlarmService extends ChangeNotifier {
  AlarmService({this.seenFile, DateTime Function()? clock, MeshFactory? mesh})
      : _clock = clock ?? DateTime.now,
        _newMesh = mesh ?? ((c) => MeshNetwork(config: c));

  /// İşlenmiş alarm ve susturmaların kaydı: uygulama yeniden açılınca da eski
  /// bir alarmın kopyası (tekrar oynatma) bir daha çalmasın.
  final File? seenFile;
  final DateTime Function() _clock;
  final MeshFactory _newMesh;

  MeshNetwork? _mesh;
  final _subs = <StreamSubscription<Object?>>[];
  AlarmKeys? _keys;
  String? _me;
  String? _node;
  String _config = '';

  /// Kullanıcıya gösterilen durum ("Dinleniyor", "Bluetooth kapalı"...).
  String status = 'Kapalı';

  /// Bluetooth açık ve mesh çalışıyor. (Mesh, Bluetooth kapalıyken de "çalışır"
  /// ve mesajı kuyruğa alır; ekibe "gönderildi" demek yanlış olurdu.)
  bool get running => _mesh?.activeTransports.contains(TransportType.ble) ?? false;

  /// Şu an Bluetooth menzilinde görülen Künye telefonu sayısı.
  int get nearbyCount => _mesh?.neighborCount ?? 0;

  /// Bu cihaz alarm gönderebilir mi (görev anahtarı var ve mesh çalışıyor).
  bool get canSend => running && (_keys?.canSign ?? false) && (_mesh?.bleStatus?.discovering ?? true);

  /// Bu telefonun rolü için Bluetooth'un gereken yönü çalışıyor mu: dinleyen
  /// telefon BULUNABİLMELİ (alarm ona ancak öyle gelir), gönderen telefon
  /// BULABİLMELİ. (Testlerin sahte radyosunda yön bilinmez: çalışıyor yeter.)
  bool get healthy => isHealthy(running: running, listening: listening, ble: _mesh?.bleStatus);

  /// Bu telefon bir ekip üyesi olarak alarm dinliyor mu (kayıt etkin görevle uyumlu).
  bool get listening => _me != null;

  /// iPhone'da alarm ağı açıkken ekran kendiliğinden kilitlenmemeli: kilitli
  /// iPhone Bluetooth'ta Android telefonlara görünmez; dinleyen telefona alarm,
  /// gönderen telefona yanıtlar ancak bağlantı sürerse gelir (bkz. background.dart).
  bool get pocket => Platform.isIOS && (listening || (_mesh != null && (_keys?.canSign ?? false)));

  /// Bu telefonda şu an çalan alarm (tam ekran gösterilir).
  AlarmMsg? ringing;

  /// Bu çalma sürerken gelen öteki alarmlar (yerini yenisine bırakan, ya da
  /// gerçek alarmın altında kalan deneme): "ALDIM" hepsini yanıtlar; aynı
  /// kişiye iki ayrı alarm gittiyse ikisi de "aldı" görünür.
  final _merged = <AlarmMsg>[];

  /// Kilitli ekranda/cepte deneme için kurulmuş zamanlayıcı.
  Timer? _testTimer;

  /// Sirenin gerçekten ses çıkarıp çıkarmadığı (null: henüz bilinmiyor).
  bool? sirenOk;

  /// Son çalmanın siren sonucu; belli olunca tamamlanır.
  Future<bool> _siren = Future.value(false);

  /// Alarmı gönderen cihazda yanıtları kayda geçirmek için.
  void Function(AlarmMsg ack)? onAck;

  /// Kullanıcının bilmesi gereken son olay (ör. saati tutmayan alarm reddedildi).
  String? notice;

  /// "tür/kimlik" → bu telefonda işlendiği an (ms). Diskte de tutulur.
  Map<String, int>? _seen;
  Future<void> _saving = Future.value();
  final _acks = <String>{};

  /// Alarm dinleyen telefonlardan en son duyulan "buradayım": kişi → telefon.
  /// Görev (etiket) değişince silinir.
  final _heard = <String, _Heard>{};
  String? _heardTag;
  Timer? _hereTimer;
  DateTime? _hereSentAt;

  /// "Buradayım" sıklığı ve bir sorguya en erken yeniden yanıt.
  static const _hereEvery = Duration(minutes: 4);
  static const _hereMinGap = Duration(seconds: 30);

  Future<void> _lock = Future.value();

  /// Alarmı ayarlar; aynı ayarla tekrar çağrı bir şey yapmaz. [keys] null ise kapatır.
  /// [me]: bu telefon kimin (alarm dinleyen ekip üyesi); yoksa yalnızca gönderir.
  /// Çağrılar sıraya girer: üst üste gelen rol değişiklikleri mesh'i yarım bırakmasın.
  Future<void> configure({AlarmKeys? keys, String? me}) {
    final r = _lock.then((_) => _configure(keys, me));
    _lock = r.then<void>((_) {}, onError: (Object _) {});
    return r;
  }

  Future<void> _configure(AlarmKeys? keys, String? me) async {
    final config = keys == null ? '' : '${keys.tag}|${keys.canSign}|$me';
    if (config == _config) return;
    // Başarıyla kurulana kadar "ayarlı" sayılmaz: reddedilen izin ya da geçici
    // hata sonraki çağrıda (uygulamaya dönüş, rol değişimi) yeniden denenir.
    _config = '';
    await _stop();
    _keys = keys;
    _me = me;
    _acks.clear();
    if (keys?.tag != _heardTag) {
      // Başka görevin telefonları bu görevde bir şey söylemez.
      _heard.clear();
      _sighted.clear();
      _sightedRaw.clear();
      _heardTag = keys?.tag;
    }
    if (keys == null) {
      _config = config;
      _setStatus('Kapalı');
      await _background(); // mesh yok: hizmet kapanır
      return;
    }
    await _loadSeen();
    _setStatus('Başlatılıyor…');
    final denied = await _permissions();
    if (denied != null) return _fail(denied);
    if (!await MeshNetwork.isBluetoothOn()) {
      MeshNetwork.requestBluetoothOn().ignore();
    }
    // Mesh anahtarı: Künye dışı cihazlar mesh'e hiç giremez, trafiği okuyamaz
    // (alarm mesajının ayrıca kendi imzası ve şifresi var). Diske hiçbir şey
    // yazılmaz; günlük yalnızca geliştirme sürümünde.
    final MeshNetwork mesh;
    try {
      mesh = _newMesh(MeshConfig(
        serviceName: 'kunye',
        // Künye'ye özgü servis: paketin varsayılanı herkesin kullandığı Nordic
        // UART kimliği; yakındaki seri port cihazları "eş" sanılıp yazılırdı.
        bleServiceUuid: kunyeServiceUuid,
        bleTxCharUuid: kunyeTxUuid,
        networkKey: keys.read,
        maxClockSkew: meshClockSkew,
        persistData: false,
        enableLogging: kDebugMode,
      ));
    } catch (e) {
      return _fail('Alarm başlatılamadı: $e');
    }
    // Bluetooth'ta kişi kimliği dolaşmasın: her açılışta rastgele düğüm kimliği.
    // Ad yalnızca şifreli mesaj içinde gider; yine de anlamsız tutulur.
    final node = newId(12);
    try {
      await mesh.start(userId: node, userName: 'K${newId(6)}');
    } catch (e) {
      await mesh.dispose().catchError((Object _) {}); // yarım kalan kaynak sızmasın
      return _fail('Bluetooth başlatılamadı: alarm gönderilemez/alınamaz');
    }
    _node = node;
    _mesh = mesh;
    _subs
      ..add(mesh.onMessage.listen(_onMessage))
      ..add(mesh.onNodeChanged.listen(_onNode))
      // Bluetooth açıldığı an ağ henüz çalışmaz (birkaç sn sonra kurulur);
      // "dinleniyor"/"kapalı" yazısı ağın gerçek durumunu izler. Radyo
      // durumu yalnızca çalışmıyorken sebebi söyler.
      ..add(mesh.onActiveTransportsChanged.listen((_) => _refreshStatus()))
      // Yayın ya da tarama tek başına düşerse de (izin, konum, yığın hatası).
      ..add(mesh.onBleStatusChanged.listen((_) => _refreshStatus()))
      ..add(MeshNetwork.radioState.listen((s) {
        _radio = s;
        _refreshStatus();
      }));
    _config = config;
    _refreshStatus();
    // İlk "buradayım"/"kim dinliyor?" ağ gerçekten kurulunca gider (_refreshStatus).
    if (me != null) {
      _hereTimer = Timer.periodic(_hereEvery, (_) => unawaited(_announce()));
    }
    await _background();
  }

  /// Ekip telefonu: "alarm dinliyorum". Görevli cihazı kimin telefonuna
  /// alarmın ulaşabileceğini buradan bilir. Menzilde kimse yokken gönderilmez:
  /// duyan olmayan mesaj kuyrukta bekler ve taramayı boşuna açık tutar.
  Future<void> _announce({bool force = false}) async {
    final me = _me, mesh = _mesh;
    if (me == null || mesh == null || !running) return;
    if (!force && mesh.neighborCount == 0) return;
    final last = _hereSentAt;
    if (last != null && _clock().difference(last) < _hereMinGap) return;
    _hereSentAt = _clock();
    await send(AlarmMsg(kind: AlarmKind.here, id: newId(8), me: me));
  }

  /// Görevli cihazı: "kim dinliyor?" (kişisiz "buradayım"); dinleyenler hemen yanıtlar.
  Future<void> _askWhoListens() async {
    if (!running || !(_keys?.canSign ?? false)) return;
    await send(AlarmMsg(kind: AlarmKind.here, id: newId(8)));
  }

  /// Kurulamadı: önceki kurulumdan kalan "dinleniyor" bildirimi yalan olmasın.
  Future<void> _fail(String why) async {
    _setStatus(why);
    await _background(); // mesh yok: hizmet kapanır
  }

  /// Ekran kilitliyken ve Künye arka plandayken de alarm ağı çalışsın. Kalıcı
  /// bildirim durumu dürüstçe söyler.
  Future<void> _background() {
    if (_mesh == null) {
      _bgRunning = null;
      return Background.off.apply();
    }
    _bgRunning = healthy;
    final mode = listening ? Background.listening : Background.sending;
    final what = listening ? 'ALINAMAZ' : 'GÖNDERİLEMEZ';
    return healthy
        ? mode.apply(
            title: listening ? 'Tahliye alarmı dinleniyor' : 'Telefon alarmı açık',
            text: 'Künye\'yi kapatmayın: kapanırsa alarm ${listening ? 'gelmez' : 'gitmez'}.',
          )
        : running
            ? mode.apply(title: 'Bluetooth sorunu: alarm $what', text: status)
            : mode.apply(title: 'Bluetooth kapalı: alarm $what', text: 'Bluetooth\'u açın.');
  }

  /// Bildirimdeki son durum (değişince güncellenir).
  bool? _bgRunning;

  /// Uygulama öne gelince: arka plandayken başlatılamamış hizmet yeniden denenir.
  Future<void> resume() {
    final r = _lock.then((_) => _background());
    _lock = r.then<void>((_) {}, onError: (Object _) {});
    unawaited(_retrySiren());
    return r;
  }

  /// Çalan alarmın sireni başlatılamadıysa (iPhone arka planda/aramadayken)
  /// kişi telefonu açınca yeniden denenir; ses artık çıkıyorsa gönderen
  /// "ses çıkmadı" yerine "çalıyor" görür.
  Future<void> _retrySiren() async {
    final m = ringing;
    if (m == null || sirenOk != false) return;
    final ok = await (_siren = _sirenOn(m));
    if (!identical(ringing, m)) return;
    sirenOk = ok;
    notifyListeners();
    final me = _me;
    if (ok && !m.local && me != null) await send(m.reply(me, AckState.ringing));
  }

  RadioState? _radio;
  bool _wasRunning = false;

  /// Mesh başarıyla kuruldu mu (kurulamadıysa aynı ayarla yeniden denenir).
  @visibleForTesting
  bool get configured => _config.isNotEmpty;

  /// Kullanıcıya ne yapacağını söyleyen durum: izin mi, kapalı mı, yok mu.
  void _refreshStatus() {
    // Ağ (yeniden) kurulduğu an: dinleyen kendini bildirsin, görevli sorsun.
    if (running && !_wasRunning) {
      unawaited(_me != null ? _announce(force: true) : _askWhoListens());
    }
    _wasRunning = running;
    _setStatus(describe(
      running: running,
      listening: listening,
      ble: _mesh?.bleStatus,
      radio: _radio,
      ios: Platform.isIOS,
    ));
    if (_mesh != null && _bgRunning != null && _bgRunning != healthy) unawaited(_background());
  }

  /// Kullanıcıya gösterilen durum: ne çalışıyor, ne çalışmıyor, ne yapmalı.
  @visibleForTesting
  static String describe({
    required bool running,
    required bool listening,
    BleStatus? ble,
    RadioState? radio,
    bool ios = false,
  }) {
    if (!running) {
      return switch (radio) {
        RadioState.unauthorized => ios
            ? 'Bluetooth izni yok (Ayarlar → Künye → Bluetooth): alarm gönderilemez/alınamaz'
            : 'Bluetooth izni yok (Ayarlar → Uygulamalar → Künye → İzinler → Yakındaki cihazlar): '
                'alarm gönderilemez/alınamaz',
        RadioState.unavailable => 'Bu cihazda Bluetooth yok: alarm gönderilemez/alınamaz',
        RadioState.on => 'Bluetooth başlatılamadı: alarm gönderilemez/alınamaz',
        RadioState.off || null => 'Bluetooth kapalı: alarm gönderilemez/alınamaz',
      };
    }
    return switch (ble) {
      null => 'Dinleniyor',
      BleStatus(advertiseFailed: true) when listening =>
        'Bluetooth yayını açılamadı: alarm bu telefona ULAŞMAZ (yeniden deneniyor). '
            'Düzelmezse Bluetooth\'u kapatıp açın.',
      BleStatus(discovering: false, locationOff: true) =>
        'Konum kapalı: bu telefon Bluetooth\'ta kimseyi bulamaz (Android 11 ve altı). Konumu açın.',
      BleStatus(discovering: false) when !listening =>
        'Bluetooth taraması başlatılamadı: alarm GÖNDERİLEMEZ. Bluetooth\'u kapatıp açın.',
      BleStatus(discovering: false) => 'Dinleniyor (Bluetooth taraması çalışmıyor: yanıt gitmeyebilir)',
      BleStatus(advertiseFailed: true) =>
        'Telefon alarmı açık (Bluetooth yayını açılamadı: yanıtlar gelmeyebilir)',
      BleStatus(discoverable: false) => 'Bluetooth yayını başlatılıyor…',
      _ => 'Dinleniyor',
    };
  }

  /// Rolün gerektirdiği yön çalışıyor mu (bkz. [healthy]).
  @visibleForTesting
  static bool isHealthy({required bool running, required bool listening, BleStatus? ble}) {
    if (!running) return false;
    if (ble == null) return true;
    // Yayın açılışta bir an onaysız: başarısız olana dek sağlıklı sayılır.
    return listening ? !ble.advertiseFailed : ble.discovering;
  }

  void _setStatus(String s) {
    status = s;
    notifyListeners();
  }

  Future<String?> _permissions() async {
    if (!Platform.isAndroid) return null; // iOS izni kendisi sorar
    // Paket, Android sürümüne göre doğru izinleri ister (12+: yakındaki
    // cihazlar; altı: konum, çünkü Bluetooth taraması orada onu ister).
    return await MeshNetwork.requestPermissions()
        ? null
        : 'Bluetooth izni yok (Ayarlar → Uygulamalar → Künye → İzinler → Yakındaki cihazlar)';
  }

  Future<void> _stop() async {
    // Durum akışının iptali alarmın yeniden kurulmasını asla kilitlememeli
    // (eski paket sürümünde Bluetooth durumu değişene dek bitmiyordu).
    for (final s in _subs) {
      // then<void>: cancel()'ın döndürdüğü Future'ın gerçek türü akışa göre
      // değişir (ör. Future<List<void>>); onTimeout türü ona uymazsa TypeError.
      await s.cancel().then<void>((_) {}).timeout(const Duration(seconds: 1), onTimeout: () {});
    }
    _subs.clear();
    _hereTimer?.cancel();
    _hereTimer = null;
    _hereSentAt = null;
    _wasRunning = false;
    final mesh = _mesh;
    _mesh = null;
    _node = null;
    await mesh?.dispose().catchError((Object _) {});
  }

  Future<Map<String, int>> _loadSeen() async {
    final had = _seen;
    if (had != null) return had;
    final seen = <String, int>{};
    final f = seenFile;
    if (f != null && await f.exists()) {
      try {
        (jsonDecode(await f.readAsString()) as Map).forEach((k, v) {
          if (k is String && v is int) seen[k] = v;
        });
      } catch (_) {
        // Bozuk kayıt: boş başla. Zaman penceresi eski alarmı yine keser.
      }
    }
    return _seen ??= seen;
  }

  Future<void> _saveSeen() async {
    final f = seenFile, seen = _seen;
    if (f == null || seen == null) return;
    // Pencerenin dışında kalanlar zaten saatten reddedilir: tutmaya gerek yok.
    final cut = _clock().millisecondsSinceEpoch - 2 * alarmMaxAge.inMilliseconds;
    seen.removeWhere((_, at) => at < cut);
    try {
      await writeJsonAtomic(f, seen);
    } catch (e) {
      debugPrint('Alarm kaydı yazılamadı: $e'); // bellekteki kayıt yine korur
    }
  }

  /// Alarmı ya da susturmayı imzalayıp yollar; yanıtı da yollar.
  /// Alarm ve susturma yalnızca Bluetooth gerçekten açıkken gider ("gönderildi"
  /// yalanı olmasın); bu cihaz imzalayamıyorsa da false. Yanıt ise Bluetooth
  /// anlık kapalıyken de kuyruğa girer, açılınca gider.
  Future<bool> send(AlarmMsg m) async {
    final mesh = _mesh, keys = _keys;
    if (mesh == null || keys == null) return false;
    if (m.kind.signed && (!running || !keys.canSign)) return false;
    // Bayat "buradayım" kuyrukta beklemesin: yalnızca ağ çalışırken.
    if (m.kind == AlarmKind.here && !running) return false;
    try {
      final wire = await AlarmWire.encode(m.stamped(_clock()), keys);
      // Telsiz işi önceliğe göre yürür: alarm ve susturma kuyruktaki her şeyin
      // önüne geçer; "buradayım" en arkada, en çok iki aktarma ve kısa ömürlü.
      await switch (m.kind) {
        AlarmKind.alarm || AlarmKind.off => mesh.sendCommand(wire, priority: MessagePriority.critical),
        AlarmKind.ack => mesh.sendCommand(wire, priority: MessagePriority.high),
        AlarmKind.here => mesh.sendCommand(wire,
            priority: MessagePriority.low, maxHops: 2, ttl: const Duration(minutes: 3)),
      };
      // Mesh kendi mesajını geri vermez: bu telefon da hedefse çalsın; kendi
      // yanıtı da (görevli cihazı aynı zamanda kayıtlıysa) kayda geçsin.
      switch (m.kind) {
        case AlarmKind.ack:
          onAck?.call(m);
        case AlarmKind.here:
          break; // kendini duymaya gerek yok
        case AlarmKind.alarm || AlarmKind.off:
          unawaited(handleWire(wire));
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _onMessage(MeshMessage msg) async {
    if (msg.type != MessageType.command || msg.senderId == _node) return;
    await handleWire(msg.payload, from: msg);
  }

  /// Mesh'ten gelen metni işler (Bluetooth'suz test edilebilsin diye ayrı).
  /// [from]: metni taşıyan mesh mesajı (hangi telefondan, kaç aktarmayla).
  @visibleForTesting
  Future<void> handleWire(String wire, {MeshMessage? from}) async {
    final keys = _keys;
    if (keys == null) return;
    final m = await AlarmWire.decode(wire, keys);
    if (m == null || !identical(keys, _keys)) return;
    if (m.kind == AlarmKind.ack) {
      // Mesh aynı yanıtı birkaç yoldan getirebilir; her biri bir kez işlenir.
      if (_acks.add('${m.id}/${m.me}/${m.state?.name}')) onAck?.call(m);
      return;
    }
    if (m.kind == AlarmKind.here) {
      final who = m.me;
      if (who == null) {
        unawaited(_announce(force: true)); // "kim dinliyor?" sorusu
      } else if (from != null) {
        _hearFrom(who, from);
      }
      return;
    }
    final seen = await _loadSeen();
    final key = '${m.kind.code}/${m.id}';
    // Kontrol ve kayıt arasında bekleme yok: aynı anda gelen iki kopya iki kez çalmaz.
    if (seen.containsKey(key)) return;
    final now = _clock().millisecondsSinceEpoch;
    if ((now - m.sent).abs() > alarmMaxAge.inMilliseconds) {
      final me = _me;
      if (m.kind == AlarmKind.alarm && me != null && m.targets(me)) {
        // Görevli cihazı "yanıt yok" yerine sebebini görsün.
        unawaited(send(m.reply(me, AckState.clock)));
        notice = 'Gönderilme saati tutmayan bir alarm yok sayıldı (gönderen saatiyle '
            '${dmy(m.sent)} ${hm(m.sent)}). Telefonunuzun saati yanlışsa düzeltin: '
            '$clockSettings.';
        notifyListeners();
      }
      return;
    }
    seen[key] = now;
    _saving = _saving.then((_) => _saveSeen()); // çalmayı bekletmez
    switch (m.kind) {
      case AlarmKind.alarm:
        final me = _me;
        if (me == null || !m.targets(me)) return;
        // Susturma alarmdan önce geldiyse (mesh sırası) alarm hiç çalmaz.
        if (seen.containsKey('${AlarmKind.off.code}/${m.id}')) return;
        // Gerçek alarm çalarken deneme alarmı onun yerine geçmez; ama telefon
        // zaten çalıyor: o da yanıtlanır, "ALDIM" onu da kapsar.
        final cur = ringing;
        if (cur != null && !cur.test && m.test) {
          _merged.add(m);
          // Yanıt sirenin gerçek sonucunu bekler (henüz belli olmayabilir).
          unawaited(_siren.then((ok) => send(m.reply(me, ok ? AckState.ringing : AckState.failed))));
          return;
        }
        await _ring(m);
      case AlarmKind.off:
        // Susturma YALNIZCA o alarmı keser: başka bir alarm (ör. ikinci
        // görevli cihazının gerçek alarmı) sürüyorsa telefon onunla çalar.
        _merged.removeWhere((a) => a.id == m.id);
        final cur = ringing;
        if (cur == null || cur.id != m.id || cur.local) return;
        final next = _merged.where((a) => !a.test).lastOrNull ?? _merged.lastOrNull;
        if (next == null) return silence(answer: false);
        _merged.remove(next);
        ringing = next;
        sirenOk = null;
        notifyListeners();
        final ok = await (_siren = _sirenOn(next)); // bildirim metni de değişir
        if (identical(ringing, next)) {
          sirenOk = ok;
          notifyListeners();
        }
      case AlarmKind.ack || AlarmKind.here:
        break; // yukarıda
    }
  }

  /// Telefon (mesh düğümü) → bu cihazın saatiyle son doğrudan görülmesi ve
  /// sinyali. Mesh'in kendi damgasıyla değil, bu servisin saatiyle tutulur.
  final _sighted = <String, ({DateTime at, int rssi})>{};
  final _sightedRaw = <String, DateTime>{};

  void _onNode(MeshNode n) {
    final s = n.lastSighted;
    if (s == null) return;
    final prev = _sightedRaw[n.id];
    if (prev != null && !s.isAfter(prev)) return; // yeni bir görülme değil
    _sightedRaw[n.id] = s;
    _sighted[n.id] = (at: _clock(), rssi: n.signalStrength);
  }

  /// Ekip telefonu "buradayım"ı hemen yollasın (testler için).
  @visibleForTesting
  Future<void> announce() => _announce(force: true);

  void _hearFrom(String person, MeshMessage msg) {
    final now = _clock();
    // Aktarılarak gelen kopya telefonun ŞU AN orada olduğunu söylemez (kuyrukta
    // bekleyip geç gelmiş olabilir): gönderildiği anla (gönderen saatiyle)
    // sayılır; o an ileride görünüyorsa geliş anıyla.
    final at = msg.hopCount == 0 || msg.createdAt.isAfter(now) ? now : msg.createdAt;
    final prev = _heard[person];
    if (prev != null && prev.at.isAfter(at)) return;
    _heard[person] = (node: msg.senderId, at: at, hops: msg.hopCount);
    notifyListeners();
  }

  /// [person]'ın telefonuna alarm ulaşır mı (görevli cihazının gördüğü kadarıyla).
  PhoneReach reach(String person) {
    final h = _heard[person];
    if (h == null) return const PhoneReach(Reach.unknown);
    final now = _clock();
    final sighted = _sighted[h.node];
    // Doğrudan kanıt: telefonun kendi yayını/bağlantısı ya da aktarmasız mesajı.
    DateTime? direct = h.hops == 0 ? h.at : null;
    if (sighted != null && (direct == null || sighted.at.isAfter(direct))) direct = sighted.at;
    if (direct != null && now.difference(direct) <= reachNearWithin) {
      final rssi = sighted?.rssi;
      return PhoneReach(Reach.near,
          age: _nonNegative(now.difference(direct)), rssi: rssi == null || rssi == 0 ? null : rssi);
    }
    // Aktarmayla yakın zamanda duyulduysa alarm da aynı yoldan gider.
    if (h.hops > 0 && now.difference(h.at) <= reachHeardWithin) {
      return PhoneReach(Reach.relay, age: _nonNegative(now.difference(h.at)));
    }
    final last = direct != null && direct.isAfter(h.at) ? direct : h.at;
    return PhoneReach(Reach.lost, age: _nonNegative(now.difference(last)));
  }

  static Duration _nonNegative(Duration d) => d.isNegative ? Duration.zero : d;

  /// "Bul" ekranı açıkken Bluetooth taraması durmadan sürer (sinyal adım adım güncellenir).
  void track(bool on) {
    final mesh = _mesh;
    if (mesh == null) return;
    on ? mesh.startPeerTracking() : mesh.stopPeerTracking();
  }

  Future<void> _ring(AlarmMsg m) async {
    final prev = ringing;
    if (prev != null && !prev.local && prev.id != m.id) _merged.add(prev);
    ringing = m;
    sirenOk = null;
    notifyListeners();
    final ok = await (_siren = _sirenOn(m));
    if (!identical(ringing, m)) return; // bu arada susturuldu ya da yenisi geldi
    sirenOk = ok;
    notifyListeners();
    final me = _me;
    if (!m.local && me != null) {
      await send(m.reply(me, ok ? AckState.ringing : AckState.failed));
    }
  }

  /// Siren (çalıyorsa sürer) ve kilit ekranındaki alarm bildirimi [m] için.
  Future<bool> _sirenOn(AlarmMsg m) => Siren.on(
        title: [
          m.find
              ? 'SİZİ ARIYORLAR'
              : m.test
                  ? 'DENEME ALARMI'
                  : 'TAHLİYE ALARMI',
          if (m.site.isNotEmpty) m.site,
        ].join(' · '),
        text: m.find
            ? 'Ekibiniz sizi arıyor. Bulununca "ALDIM"a dokunun.'
            : m.test
                ? 'Deneme. "ALDIM" için dokunun.'
                : 'Enkazdan HEMEN çıkın. "ALDIM" için dokunun.',
      ).catchError((Object _) => false);

  /// [person]'ın telefonunun son doğrudan görülmesi ve sinyali ("Bul" ekranı).
  ({DateTime at, int rssi})? signalOf(String person) {
    final node = _heard[person]?.node;
    return node == null ? null : _sighted[node];
  }

  /// "ALDIM · SUSTUR": siren durur, gönderene "aldı" gider (bu çalma sırasında
  /// yerini yenisine bırakmış alarmlar dahil).
  Future<void> silence({bool answer = true}) async {
    final all = [..._merged, ?ringing];
    _merged.clear();
    ringing = null;
    sirenOk = null;
    notifyListeners();
    await Siren.off();
    final me = _me;
    if (!answer || me == null) return;
    for (final m in all) {
      if (!m.local) await send(m.reply(me, AckState.seen));
    }
  }

  /// Bluetooth'suz deneme: alarm ekranı ve siren yalnızca bu telefonda.
  /// [after] verilirse o kadar sonra çalar: telefon kilitliyken (Android) ya
  /// da cepteyken (iPhone) gerçekten çaldığı sınanır. Gerçek bir alarm
  /// çalarken bir şey yapmaz.
  Future<void> selfTest({Duration after = Duration.zero}) async {
    _testTimer?.cancel();
    if (after > Duration.zero) {
      await Background.hold(after + const Duration(seconds: 15)); // işlemci uyumasın
      final due = _clock().add(after);
      _testTimer = Timer(after, () {
        // Askıya alınmış uygulamada (kilitli iPhone) zamanlayıcı geç işler:
        // saatler sonra bağlamsız bir deneme sireni çalmasın.
        if (_clock().difference(due) > const Duration(seconds: 5)) return;
        unawaited(selfTest());
      });
      return;
    }
    if (ringing != null) return;
    await _ring(AlarmMsg(
      kind: AlarmKind.alarm,
      id: 'deneme',
      test: true,
      local: true,
      sent: _clock().millisecondsSinceEpoch,
    ));
  }

  /// Bekleyen kayıt yazımı bitsin (testler ve kapanış için).
  @visibleForTesting
  Future<void> flush() => _saving;

  void clearNotice() {
    notice = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _testTimer?.cancel();
    _stop().ignore();
    Background.off.apply().ignore();
    super.dispose();
  }
}
