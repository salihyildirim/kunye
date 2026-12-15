/// Cihaz ayarları, personel listesi, görev listesi ve etkin görev.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../alarm/alarm.dart';
import '../alarm/alarm_service.dart';
import 'bundle.dart';
import 'demo.dart';
import 'fold.dart';
import 'ids.dart';
import 'model.dart';
import 'store.dart';

/// Telefonu kim, ne için kullanıyor. Her rol kendi tek ekranını görür.
enum Role {
  yonetim('Yönetim'),
  kamp('Anakamp güvenliği'),
  enkaz('Enkaz güvenliği'),
  uye('Ekip üyesi');

  const Role(this.label);

  final String label;

  bool get guard => this == kamp || this == enkaz;
}

class DeviceInfo {
  DeviceInfo(
    this.id, {
    this.user = '',
    this.role = Role.yonetim,
    this.site,
    this.op,
    this.dark = false,
    this.awake = true,
    this.alarmOn = true,
    this.listen,
    List<String>? mine,
  }) : mine = mine ?? [];

  /// Kalıcı cihaz kimliği; görev yazar kimliklerinin ön eki.
  final String id;
  String user;
  Role role;
  String? site;
  String? op;

  /// Gece modu (elle seçilir; güneşte açık tema daha okunur).
  bool dark;

  /// Enkaz ekranında ekranı açık tut.
  bool awake;

  /// Bu cihaz telefon alarmı gönderebilsin (Bluetooth).
  bool alarmOn;

  /// Bu telefon bir ekip üyesininse: alarm dinleme kaydı.
  Listen? listen;

  /// Güvenlik telefonu: sorumlu olunan kişiler (yalnız bu cihazın ekranı).
  List<String> mine;

  Map<String, dynamic> toJson() => {
    'm': mine,
    'id': id,
    'u': user,
    'r': role.name,
    'dark': dark,
    'awake': awake,
    'alarm': alarmOn,
    's': ?site,
    'o': ?op,
    'l': ?listen?.toJson(),
  };

  factory DeviceInfo.fromJson(Map<String, dynamic> j) => DeviceInfo(
    j['id'] as String,
    user: j['u'] as String? ?? '',
    role: Role.values.asNameMap()[j['r']] ?? Role.yonetim,
    site: j['s'] as String?,
    op: j['o'] as String?,
    dark: j['dark'] == true,
    awake: j['awake'] != false,
    alarmOn: j['alarm'] != false,
    listen: Listen.tryParse(j['l']),
    mine: (j['m'] as List? ?? const []).cast<String>().toList(),
  );
}

/// Gelen paketin sonucu: kullanıcıya gösterilecek metin; [warn] ise eksik var.
typedef Received = ({String text, bool warn});

class AppState extends ChangeNotifier {
  AppState._(this.root, this.device, this.ops, this.warnings, this._mesh) {
    alarm.onAck = _recordAck;
  }

  final MeshFactory? _mesh;

  /// Telefon alarmı (Bluetooth mesh). Korna sinyalinin yerine geçmez.
  late final alarm = AlarmService(seenFile: File('${root.path}/alarm_seen.json'), mesh: _mesh);

  /// Etkin görevin alarm anahtarları (imza anahtarı türetmek pahalı: bir kez).
  (String, AlarmKeys)? _alarmKeys;

  Future<AlarmKeys> _keysOf(OpStore st) async {
    final had = _alarmKeys;
    if (had != null && had.$1 == st.meta.id) return had.$2;
    final k = await AlarmKeys.fromOpKey(st.meta.key);
    _alarmKeys = (st.meta.id, k);
    return k;
  }

  final Directory root;
  final DeviceInfo device;
  final List<OpMeta> ops;
  OpStore? store;

  /// Açılışta fark edilen sorunlar (bozuk dosya vb.); başlangıç ekranında gösterilir.
  final List<String> warnings;

  bool get ready => device.user.isNotEmpty;

  File get _deviceFile => File('${root.path}/device.json');
  Directory _opDir(String id) => Directory('${root.path}/ops/$id');

  /// [mesh]: testlerde sahte radyo (birden çok telefon tek süreçte).
  static Future<AppState> load({@visibleForTesting MeshFactory? mesh}) async {
    final root = Directory('${(await getApplicationSupportDirectory()).path}/kunye');
    await Directory('${root.path}/ops').create(recursive: true);
    final warnings = <String>[];

    // Bozuk dosya uygulamayı açılmaz hale getirmesin: kenara alınır, uyarılır.
    Future<T?> readJson<T>(File f, T Function(Object json) parse, String what) async {
      if (!await f.exists()) return null;
      try {
        return parse(jsonDecode(await f.readAsString()) as Object);
      } catch (_) {
        await f.rename('${f.path}.bozuk-${DateTime.now().millisecondsSinceEpoch}');
        warnings.add('$what okunamadı; bozuk dosya kenara alındı.');
        return null;
      }
    }

    final df = File('${root.path}/device.json');
    var device = await readJson(
      df,
      (j) => DeviceInfo.fromJson(j as Map<String, dynamic>),
      'Cihaz ayarları',
    );
    if (device == null) {
      device = DeviceInfo(newId(8));
      await writeJsonAtomic(df, device.toJson());
    }

    final ops = <OpMeta>[];
    await for (final d in Directory('${root.path}/ops').list()) {
      if (d is! Directory) continue;
      final meta = await readJson(
        File('${d.path}/op.json'),
        (j) => OpMeta.fromJson(j as Map<String, dynamic>),
        'Bir görevin başlığı',
      );
      if (meta != null) ops.add(meta);
    }
    ops.sort((a, b) => b.created.compareTo(a.created));

    final s = AppState._(root, device, ops, warnings, mesh);
    s._cleanShares().ignore();
    final active = device.op;
    if (active != null && ops.any((o) => o.id == active)) {
      await s.openOp(active);
    } else {
      s._syncAlarm().ignore(); // görevsiz ekip telefonu da alarm dinler
    }
    return s;
  }

  /// Paylaşım için geçici yazılan CSV/paket dosyaları (kişisel veri) kalmasın.
  static Future<Directory> shareDir() async =>
      Directory('${(await getTemporaryDirectory()).path}/kunye_paylas');

  /// share_plus (Android) paylaşılan dosyanın bir kopyasını önbellekte tutar ve
  /// ancak bir sonraki paylaşımda siler: açılışta ve görev silinirken o da gider.
  /// (Paylaşımdan hemen sonra değil: alan uygulama dosyayı hâlâ okuyor olabilir.)
  Future<void> _cleanShares() async {
    final tmp = (await getTemporaryDirectory()).path;
    for (final d in [await shareDir(), Directory('$tmp/share_plus')]) {
      if (await d.exists()) await d.delete(recursive: true);
    }
  }

  /// Olaylarda "kaydeden" olarak görünen etiket: "A-1 · Mehmet".
  String get label {
    final where = switch (device.role) {
      Role.yonetim => 'Yönetim',
      Role.kamp => 'Anakamp',
      Role.enkaz => 'Enkaz',
      Role.uye => 'Ekip',
    };
    return '$where · ${device.user}';
  }

  /// Bu cihazın yetkili olduğu alan (taşımalara "src" olarak yazılır).
  String? get authority => switch (device.role) {
    Role.enkaz => device.site,
    Role.kamp => campId,
    _ => null,
  };

  /// Ekip üyesinin telefonu kayıt tutmaz, yalnızca alarm dinler.
  bool get readOnly => device.role == Role.uye;

  /// Diske yazılamazsa bellek de eski haline döner ([revert]) ve hata fırlatılır:
  /// ekranda "kayıtlı" görünüp yeniden açılışta kaybolan ayar olmasın.
  Future<void> _saveDevice({void Function()? revert}) async {
    try {
      await writeJsonAtomic(_deviceFile, device.toJson());
    } catch (_) {
      revert?.call();
      rethrow;
    }
    store?.authority = authority;
    notifyListeners();
    _syncAlarm().ignore();
  }

  /// Alarm servisini cihazın durumuna uydurur (aynı ayarla tekrar çağrı bedava):
  /// görevi açık bir görevli cihazı alarm gönderir; ekip üyesinin telefonu dinler.
  Future<void> _syncAlarm() async {
    final st = store;
    final l = device.listen;
    if (st != null && device.alarmOn && !readOnly) {
      final keys = await _keysOf(st);
      final mine = l != null && listEquals(l.public, keys.public);
      await alarm.configure(keys: keys, me: mine ? l.me : null);
    } else if (l != null) {
      await alarm.configure(keys: await l.keys(), me: l.me);
    } else {
      await alarm.configure();
    }
  }

  /// Alarm yanıtını, alarmı bu cihaz gönderdiyse kayda geçirir (tek kayıt).
  Future<void> _recordAck(AlarmMsg a) async {
    final st = store, me = a.me, state = a.state;
    if (st == null || me == null || state == null) return;
    final info = st.snap.alarms[a.id];
    if (info == null || info.ev.dev != st.dev) return;
    // Okuma anahtarı olan herkes yanıt üretebilir: en azından yalnızca alarmın
    // hedefi ve kadrodan biri adına yanıt sayılır.
    if (!st.snap.members.containsKey(me)) return;
    if (info.to.isNotEmpty && !info.to.contains(me)) return;
    final prev = info.acks[me]?.$1;
    if (prev != null && prev.index >= state.index) return;
    try {
      await st.record(K.alarmAck, {'id': a.id, 'p': me, 'st': state.name});
    } catch (e) {
      debugPrint('Alarm yanıtı kaydedilemedi: $e'); // ekranda "yanıt yok" kalır: temkinli taraf
    }
  }

  /// Seçilen kişilerin telefonlarına alarm gönderir. Hata metni döner (null = gitti).
  /// [find]: bulma sinyali ("Bul" ekranı): deneme gibi çalar, ekranında
  /// "SİZİ ARIYORLAR" yazar; kayıtta da öyle görünür.
  Future<String?> sendAlarm(
    String area,
    List<String> to, {
    bool test = false,
    bool find = false,
  }) async {
    final drill = test || find;
    final st = store;
    // Boş liste protokolde "kayıtlı herkes" demek: kimse seçilmeden herkes çalmasın.
    if (to.isEmpty) return 'Alarm için kimse seçilmedi';
    if (st == null || !alarm.canSend) return 'Telefon alarmı çalışmıyor: ${alarm.status}';
    final id = newId(6);
    // Önce kayıt: telefonların yanıtı gönderim bitmeden gelir ve bu kayda bağlanır.
    // Kayıt yazılamasa da alarm gider: can güvenliği kayıttan önce gelir.
    Ev? ev;
    Object? recordError;
    try {
      ev = await st.record(K.alarm, {
        'id': id,
        'a': area,
        'p': to,
        if (drill) 't': true,
        if (find) 'f': true,
      });
    } catch (e) {
      recordError = e;
    }
    final ok = await alarm.send(
      AlarmMsg(
        kind: AlarmKind.alarm,
        id: id,
        to: to,
        site: st.snap.areas[area]?.code ?? '',
        test: drill,
        by: label,
        find: find,
      ),
    );
    if (!ok) {
      // Gitmeyen alarm kayıtta "gönderildi" görünmesin.
      if (ev != null) await st.undo(ev).then<void>((_) {}, onError: (Object _) {});
      return 'Alarm gönderilemedi: ${alarm.status}';
    }
    return recordError == null
        ? null
        : 'Alarm GİTTİ ama kayda geçirilemedi (yanıtlar görünmeyecek): $recordError';
  }

  /// [area]'da hâlâ çalıyor olabilecek alarmlar: son [alarmMaxAge] içinde
  /// gönderilmiş, uzaktan susturulmamış olanlar (eskiden yeniye). Telefon
  /// bundan eski alarmı zaten çalmaz.
  List<AlarmInfo> liveAlarms(String area) {
    final st = store;
    if (st == null) return const [];
    final from = st.now - alarmMaxAge.inMilliseconds;
    return [
      for (final a in st.snap.alarms.values)
        if (a.area == area && a.off == null && a.ev.w >= from) a,
    ]..sort((a, b) => a.ev.compareTo(b.ev));
  }

  /// Yanlış/deneme alarmını uzaktan susturur (telefonlar "ALDIM"a basmadan da
  /// susar). Enkazın çalıyor olabilecek BÜTÜN alarmları: önce herkese, sonra
  /// tek kişiye gönderildiyse "sustur" ikisini de keser.
  Future<String?> silenceAlarms(String area) async {
    final st = store;
    final live = liveAlarms(area);
    if (st == null || live.isEmpty) return 'Susturulacak alarm yok';
    final sent = <String>[];
    String? err;
    for (final a in live) {
      if (!await alarm.send(AlarmMsg(kind: AlarmKind.off, id: a.id))) {
        err = 'Susturma gönderilemedi: ${alarm.status}';
        break;
      }
      sent.add(a.id);
    }
    if (sent.isEmpty) return err;
    // Kim, ne zaman, hangi alarmları susturdu: kayıt defterinde görünsün.
    try {
      await st.record(K.alarmOff, {'ids': sent, 'a': area});
    } catch (e) {
      return 'Susturma GİTTİ ama kayda geçirilemedi: $e';
    }
    return err;
  }

  /// Ekip telefonlarının kendini seçip alarm dinlemesi için kayıt QR'ı.
  Future<Enrollment> enrollment() async {
    final st = store!;
    final keys = await _keysOf(st);
    // Misafirler dahil: enkaza giren herkesin telefonu alarma kaydolabilmeli.
    final people = st.snap.active.toList()..sort((a, b) => trCompare(a.name, b.name));
    return Enrollment(
      opName: st.meta.name,
      public: keys.public,
      read: keys.read,
      roster: [for (final m in people) (m.id, m.name)],
    );
  }

  Future<void> enroll(Enrollment e, String me, String meName) {
    final prev = device.listen;
    device.listen = e.listen(me, meName);
    return _saveDevice(revert: () => device.listen = prev);
  }

  Future<void> unenroll() {
    final prev = device.listen;
    device.listen = null;
    return _saveDevice(revert: () => device.listen = prev);
  }

  Future<void> setAlarmOn(bool on) {
    final prev = device.alarmOn;
    device.alarmOn = on;
    return _saveDevice(revert: () => device.alarmOn = prev);
  }

  /// Uygulama öne gelince: reddedilmiş izin verilmiş ya da Bluetooth açılmış
  /// olabilir; arka planda başlatılamamış alarm hizmeti de yeniden denenir.
  Future<void> onResumed() async {
    await _syncAlarm();
    await alarm.resume();
  }

  /// Ad ya da rol değişirse etkin görevde "görev devri" kaydı düşülür
  /// (INSARAG: güvenlik sorumlusu operasyon sırasında değişebilir).
  Future<void> setUserRole(String user, Role role, {String? site}) async {
    site = role == Role.enkaz ? site ?? enkazId : null;
    final changed = user.trim() != device.user || role != device.role || site != device.site;
    if (role != device.role) device.mine = []; // başka rolün sorumluluk listesi taşınmaz
    device
      ..user = user.trim()
      ..role = role
      ..site = site;
    await _saveDevice();
    if (changed && store != null && !readOnly) await store!.duty(device.user, role.label);
  }

  /// Güvenlik telefonunun sorumlu olduğu kişiler.
  Future<void> setMine(List<String> ids) {
    final prev = device.mine;
    device.mine = ids;
    return _saveDevice(revert: () => device.mine = prev);
  }

  /// Ekip listesini kurar (bir kez): enkaz bölgesi açılır, herkes anakampta başlar.
  Future<void> createTeam(List<String> names) async {
    final people = [for (final n in names) Member(id: newId(), name: n)];
    final st = await _newOp('Ekip');
    await st.recordAll([
      (K.op, {'n': 'Ekip', 'lim': defaultLimitMin}),
      (K.area, {'id': enkazId, 'n': 'Enkaz bölgesi'}),
      for (final m in people) (K.member, m.toJson()),
      if (people.isNotEmpty)
        (
          K.move,
          {
            'p': [for (final m in people) m.id],
            'a': campId,
            'z': 0,
          },
        ),
    ]);
  }

  /// Listeye yeni kişi ekler. Yönetimde anakampa yerleşir; güvenlikte
  /// (misafir dahil) doğrudan bu telefonun alanına ve sorumluluk listesine.
  Future<Member> addPerson(String name, {String org = '', bool mine = true}) async {
    final st = store!;
    final m = Member(id: newId(), name: name.trim(), org: org.trim());
    final (area, zone) = switch (device.role) {
      Role.enkaz => (device.site ?? enkazId, Zone.out),
      _ => (campId, Zone.none),
    };
    await st.recordAll([
      (K.member, m.toJson()),
      (
        K.move,
        {
          'p': [m.id],
          'a': area,
          'z': zone.index,
          'src': ?authority,
        },
      ),
    ]);
    if (mine && device.role.guard) await setMine([...device.mine, m.id]);
    return m;
  }

  Future<void> setPrefs({bool? dark, bool? awake}) {
    device
      ..dark = dark ?? device.dark
      ..awake = awake ?? device.awake;
    return _saveDevice();
  }

  // --------------------------------------------------------------- görevler

  Future<void> createOp(String name, List<Member> people, {int limitMin = defaultLimitMin}) async {
    final st = await _newOp(name);
    await st.recordAll([
      (K.op, {'n': name, 'lim': limitMin}),
      for (final m in people) (K.member, m.toJson()),
    ]);
  }

  /// Örnek verili tatbikat görevi (eğitim ve mağaza incelemesi için).
  Future<void> createDemo() async {
    final st = await _newOp('Tatbikat (örnek görev)');
    await st.merge(demoEvents(st.now));
  }

  OpMeta _meta(String id, String name, List<int> key) => OpMeta(
    id: id,
    name: name,
    key: key,
    created: DateTime.now().millisecondsSinceEpoch,
    writer: '${device.id}-${newId(3)}',
  );

  Future<OpStore> _newOp(String name) async {
    final meta = _meta(newId(), name, randomBytes(32));
    final st = await OpStore.create(_opDir(meta.id), meta);
    ops.insert(0, meta);
    await _activate(st);
    return st;
  }

  Future<void> openOp(String id) async {
    final meta = ops.firstWhere((o) => o.id == id);
    await _activate(await OpStore.open(_opDir(id), meta));
  }

  OpStore _wire(OpStore st) => st
    ..labelOf = (() => label)
    ..authority = authority;

  Future<void> _activate(OpStore st) async {
    if (store != st) store?.dispose();
    store = _wire(st);
    device.op = st.meta.id;
    await _saveDevice();
  }

  Future<void> closeOp() async {
    store?.dispose();
    store = null;
    device.op = null;
    await _saveDevice();
  }

  Future<void> archiveOp(OpMeta meta, {bool archived = true}) async {
    meta.archived = archived;
    await writeJsonAtomic(File('${_opDir(meta.id).path}/op.json'), meta.toJson());
    if (archived && store?.meta.id == meta.id) {
      await closeOp();
    } else {
      notifyListeners();
    }
  }

  /// Saklama süresi dolunca görevi bu cihazdan tamamen siler (KVKK).
  Future<void> deleteOp(OpMeta meta) async {
    if (store?.meta.id == meta.id) await closeOp();
    // Bu görevin alarm kaydı da silinsin: anahtarı artık geçersiz (KVKK).
    final l = device.listen;
    if (l != null && listEquals((await AlarmKeys.fromOpKey(meta.key)).public, l.public)) {
      device.listen = null;
      await _saveDevice(revert: () => device.listen = l);
    }
    await _opDir(meta.id).delete(recursive: true);
    await _cleanShares();
    ops.remove(meta);
    notifyListeners();
  }

  // --------------------------------------------------------------- eşitleme

  List<int>? keyOf(String op) {
    for (final o in ops) {
      if (o.id == op) return o.key;
    }
    return null;
  }

  /// Yüz yüze verilen katılım paketi: görev anahtarı + tüm kayıt.
  Uint8List joinPacket() {
    final st = store!;
    return Codec.join(
      Bundle(
        op: st.meta.id,
        from: st.dev,
        label: label,
        now: st.now,
        vec: st.vector(),
        events: st.events,
        opName: st.meta.name,
        key: st.meta.key,
      ),
    );
  }

  /// Şifreli eşitleme paketi. [to] biliniyorsa yalnızca onun eksiği gider.
  Future<Uint8List> syncPacket({String? to}) {
    final st = store!;
    return Codec.seal(
      Bundle(
        op: st.meta.id,
        from: st.dev,
        label: label,
        now: st.now,
        vec: st.vector(),
        events: st.missingFor(to == null ? null : st.peers[to]?.vec),
      ),
      st.meta.key,
    );
  }

  /// Gelen paketi uygular. Katılım paketi (anahtar taşır) yalnızca yüz yüze
  /// QR'dan kabul edilir. Etkin görev asla sessizce değişmez.
  /// [skew]: canlı QR aktarımında ölçülen saat farkı.
  Future<Received> receive(Uint8List bytes, {int? skew, bool fromQr = false}) async {
    final b = await Codec.open(bytes, keyOf);
    final knownKey = keyOf(b.op);
    if (b.isJoin) {
      if (!fromQr) throw const FormatException('Katılım yalnızca yüz yüze QR ile yapılır.');
      if (knownKey != null && !_sameKey(knownKey, b.key!)) {
        throw const FormatException('Bu katılım QR\'ı görevin anahtarıyla uyuşmuyor.');
      }
    }

    final active = store?.meta.id == b.op;
    final OpStore st;
    if (active) {
      st = store!;
    } else if (knownKey != null) {
      st = await OpStore.open(_opDir(b.op), ops.firstWhere((o) => o.id == b.op));
    } else {
      final meta = _meta(b.op, b.opName ?? 'Görev', b.key!);
      st = await OpStore.create(_opDir(b.op), meta);
      ops.insert(0, meta);
    }

    final n = await st.merge(b.events);
    // Dosyada canlı ölçüm yok; ama gelecekten gelen paket gönderen saatinin ileride olduğunu gösterir.
    final ahead = b.now - st.now;
    st.notePeer(b.from, b.label, b.vec, skew: skew ?? (ahead > skewWarnMs ? ahead : null));
    final mine = st.vector();
    final weLack = b.vec.entries.any((e) => (mine[e.key] ?? 0) < e.value);
    final theyLack = st.missingFor(b.vec).length;
    final name = st.meta.name;

    String text;
    if (!active) {
      if (store == null) {
        await _activate(st);
        text = knownKey == null
            ? '"$name" görevine katıldınız ($n kayıt).'
            : '"$name" açıldı: $n yeni kayıt.';
      } else {
        st.dispose();
        notifyListeners();
        text =
            '"$name" görevine $n kayıt eklendi. Açık görev DEĞİŞMEDİ; o göreve '
            'görev listesinden geçebilirsiniz.';
      }
    } else {
      text = '${b.label.isEmpty ? 'Karşı cihaz' : b.label}: $n yeni kayıt.';
    }
    if (weLack) {
      text += ' EKSİK KALDI: karşı cihaz "Başka cihaz (tüm kayıtlar)" seçerek yeniden göstersin.';
    } else if (theyLack > 0) {
      text += ' Karşı cihazda sizin $theyLack kaydınız yok: şimdi siz QR GÖSTERİN.';
    } else if (active) {
      text += ' İki cihaz aynı.';
    }
    return (text: text, warn: weLack || theyLack > 0 || (!active && store?.meta.id != b.op));
  }

  static bool _sameKey(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}
