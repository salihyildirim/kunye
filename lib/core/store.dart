/// Bir görevin olay kaydını diskte tutar, yeni olay yazar, başka cihazlardan
/// geleni birleştirir ve anlık durumu ([snap]) günceller.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'clock.dart';
import 'fold.dart';
import 'ids.dart';
import 'model.dart';

/// Bu kadar ileri tarihli kayıt "saati ileride cihaz" uyarısı verir.
const skewWarnMs = 2 * 60 * 1000;

class OpMeta {
  OpMeta({
    required this.id,
    required this.name,
    required this.key,
    required this.created,
    required this.writer,
    this.archived = false,
  });

  final String id;
  String name;

  /// 32 baytlık görev anahtarı. Eşitleme paketleri bununla şifrelenir;
  /// cihaza yalnızca göreve katılırken (yüz yüze QR) verilir.
  final List<int> key;
  final int created;

  /// Bu cihazın bu görevdeki yazar kimliği (olay kimliklerinin ön eki). Görev
  /// silinip yeniden katılınca yenisi üretilir: eski sıra numaraları asla
  /// yeniden kullanılmaz.
  final String writer;
  bool archived;

  Map<String, dynamic> toJson() => {
        'id': id,
        'n': name,
        'k': base64Encode(key),
        'c': created,
        'w': writer,
        if (archived) 'a': true,
      };

  factory OpMeta.fromJson(Map<String, dynamic> j) => OpMeta(
        id: j['id'] as String,
        name: j['n'] as String,
        key: base64Decode(j['k'] as String),
        created: j['c'] as int,
        writer: j['w'] as String,
        archived: j['a'] == true,
      );
}

/// Eşitleme yapılan diğer cihaz hakkında son bilinen bilgi.
class Peer {
  Peer(this.dev, {this.label = '', this.at = 0, this.vec = const {}, this.skew});

  final String dev;
  String label;

  /// Bu cihazla son eşitleme zamanı (yerel saat).
  int at;

  /// O cihazın elindeki olayların özeti; ona yalnızca eksiğini göndermek için.
  Map<String, int> vec;

  /// O cihazın saati bizimkinden kaç ms ileride (ölçülebildiyse).
  int? skew;

  Map<String, dynamic> toJson() =>
      {'d': dev, 'l': label, 'a': at, 'v': vec, if (skew != null) 's': skew};

  factory Peer.fromJson(Map<String, dynamic> j) => Peer(
        j['d'] as String,
        label: j['l'] as String? ?? '',
        at: j['a'] as int? ?? 0,
        vec: intMap(j['v']),
        skew: j['s'] as int?,
      );
}

/// Dışarıdan gelen {cihaz: sıra} özetini hemen ve doğrulayarak çevirir.
Map<String, int> intMap(Object? m) =>
    {for (final en in (m as Map? ?? const {}).entries) en.key as String: en.value as int};

class OpStore extends ChangeNotifier {
  OpStore._(this.dir, this.meta, this._events, this._clock, this.peers, this.corruptLines) {
    for (final e in _events) {
      _ids.add(e.id);
      if (e.dev == dev && e.seq > _seq) _seq = e.seq;
      _checkSkew(e);
    }
    snap = Snapshot.fold(_events);
  }

  final Directory dir;
  final OpMeta meta;
  final List<Ev> _events;
  final Hlc _clock;
  final Map<String, Peer> peers;

  /// Diskte okunamayan satır sayısı (ör. yazılırken pil bitti). 0 değilse uyarı gösterilir.
  final int corruptLines;

  final _ids = <String>{};
  int _seq = 0;
  Future<void> _lock = Future.value();

  /// Yazma yarıda kalıp geri alınamadıysa: sonraki yazım yeni satırla başlar.
  bool _tainted = false;

  String get dev => meta.writer;

  /// Olayları kaydedenin etiketi ("A-1 · Mehmet"); kayıt anında sorulur, böylece
  /// enkaz yeniden adlandırılınca eski ad yazılmaz.
  String Function() labelOf = () => '';

  /// Bu cihazın yetkili olduğu alan: enkaz güvenlik cihazında enkaz kimliği,
  /// anakamp güvenlikte [campId], yönetim/izleyicide null. Taşımalara yazılır.
  String? authority;

  late Snapshot snap;

  /// Saati ileride görünen cihazlar (yazar → kaç ms ileride). Arayüz uyarır.
  final clockWarnings = <String, int>{};

  int get now => _clock.wall;
  List<Ev> get events => List.unmodifiable(_events);
  File get _log => File('${dir.path}/events.jsonl');

  static Future<OpStore> open(Directory dir, OpMeta meta) async {
    final events = <Ev>[];
    final seen = <String>{};
    var bad = 0;
    final f = File('${dir.path}/events.jsonl');
    if (await f.exists()) {
      final text = utf8.decode(await f.readAsBytes(), allowMalformed: true);
      // Yarım kalmış son satır bir sonraki olayı bozmasın.
      if (text.isNotEmpty && !text.endsWith('\n')) {
        await f.writeAsString('\n', mode: FileMode.append, flush: true);
      }
      for (final line in const LineSplitter().convert(text)) {
        if (line.isEmpty) continue;
        try {
          final e = Ev.fromJson(jsonDecode(line) as Map<String, dynamic>);
          if (seen.add(e.id)) events.add(e);
        } catch (_) {
          bad++;
        }
      }
    }
    events.sort();
    final clock = Hlc();
    for (final e in events) {
      clock.observe(e.t);
    }
    final peers = <String, Peer>{};
    final pf = File('${dir.path}/peers.json');
    if (await pf.exists()) {
      try {
        for (final p in jsonDecode(await pf.readAsString()) as List) {
          final peer = Peer.fromJson((p as Map).cast<String, dynamic>());
          peers[peer.dev] = peer;
        }
      } catch (_) {
        // Eşitleme özeti kaybolursa yalnızca bir sonraki paket büyük olur.
      }
    }
    return OpStore._(dir, meta, events, clock, peers, bad);
  }

  /// Yeni görevi diskte oluşturur.
  static Future<OpStore> create(Directory dir, OpMeta meta) async {
    await dir.create(recursive: true);
    await writeJsonAtomic(File('${dir.path}/op.json'), meta.toJson());
    return open(dir, meta);
  }

  void _checkSkew(Ev e) {
    if (e.dev != dev && e.w > _clock.wall + skewWarnMs) clockWarnings[e.dev] = e.w - _clock.wall;
  }

  // ---------------------------------------------------------------- yazma

  /// Yazmalar sırayla: çift dokunuş aynı sıra numarasını iki kez üretmesin.
  Future<T> _serial<T>(Future<T> Function() f) {
    final r = _lock.then((_) => f());
    _lock = r.then<void>((_) {}, onError: (Object _) {});
    return r;
  }

  /// Ya hepsi yazılır ya hiçbiri: hata olursa dosya eski boyuna kesilir.
  Future<void> _append(List<Ev> evs) async {
    final raf = await _log.open(mode: FileMode.append);
    try {
      final start = await raf.length();
      try {
        await raf.writeString(
            '${_tainted ? '\n' : ''}${evs.map((e) => '${jsonEncode(e.toJson())}\n').join()}');
        await raf.flush();
        _tainted = false;
      } catch (_) {
        try {
          await raf.truncate(start);
        } catch (_) {
          _tainted = true;
        }
        rethrow;
      }
    } finally {
      await raf.close();
    }
  }

  /// Olayları önce diske yazar, sonra duruma uygular. Disk hatası sessizce
  /// yutulmaz: çağırana fırlatılır ve arayüz "kaydedilemedi" der.
  Future<List<Ev>> recordAll(List<(String, Map<String, dynamic>)> items) => _serial(() async {
        var seq = _seq;
        final w = _clock.wall;
        final by = labelOf();
        final evs = [
          for (final (k, d) in items) Ev('$dev:${++seq}', _clock.tick(), by, k, d, w: w),
        ];
        try {
          await _append(evs);
        } catch (_) {
          // Diskte yarım kayıt kalmış olabilirse bu numaralar bir daha kullanılmaz.
          if (_tainted) _seq = seq;
          rethrow;
        }
        _seq = seq;
        _add(evs);
        return evs;
      });

  Future<Ev> record(String kind, Map<String, dynamic> data) async =>
      (await recordAll([(kind, data)])).single;

  /// Başka cihazdan gelen olayları ekler; kaç yeni olay geldiğini döndürür.
  Future<int> merge(Iterable<Ev> incoming) => _serial(() async {
        final fresh = <Ev>[];
        final batch = <String>{};
        for (final e in incoming) {
          if (!_ids.contains(e.id) && batch.add(e.id)) fresh.add(e);
        }
        if (fresh.isEmpty) return 0;
        await _append(fresh);
        for (final e in fresh) {
          _clock.observe(e.t);
          _checkSkew(e);
          if (e.dev == dev && e.seq > _seq) _seq = e.seq;
        }
        _add(fresh);
        return fresh.length;
      });

  void _add(List<Ev> evs) {
    final start = _events.length;
    _events.addAll(evs);
    _ids.addAll(evs.map((e) => e.id));
    for (var i = start == 0 ? 1 : start; i < _events.length; i++) {
      if (_events[i - 1].compareTo(_events[i]) > 0) {
        _events.sort();
        break;
      }
    }
    snap = Snapshot.fold(_events);
    if (snap.name != meta.name) {
      meta.name = snap.name;
      saveMeta().ignore(); // yalnızca listede görünen ad; asıl kaynak olay kaydı
    }
    notifyListeners();
  }

  Future<void> saveMeta() => writeJsonAtomic(File('${dir.path}/op.json'), meta.toJson());

  // ------------------------------------------------------------- komutlar

  /// [ok]: kullanıcının telsizle/yüz yüze teyit ettiği, GÖRDÜĞÜ "içeride"
  /// kayıtlarının kimlikleri. Yalnızca bunlar kapanır.
  Future<Ev> move(List<String> people, String area, Zone zone, {List<String> ok = const []}) =>
      record(K.move, _moveData(people, area, zone, ok: ok));

  Map<String, dynamic> _moveData(List<String> people, String area, Zone zone,
          {List<String> ok = const []}) =>
      {
        'p': people,
        'a': area,
        'z': zone.index,
        'src': ?authority,
        if (ok.isNotEmpty) 'ok': ok,
      };

  Future<Ev> undo(Ev e) => record(K.undo, {'e': e.id});

  Future<List<Ev>> undoAll(List<Ev> evs) =>
      recordAll([for (final e in evs) (K.undo, {'e': e.id})]);

  Future<Ev> putMember(Member m) => record(K.member, m.toJson());

  Future<Ev> putSite(String id, String name, {bool closed = false}) =>
      record(K.area, {'id': id, 'n': name, if (closed) 'x': true});

  Future<Ev> setOp({String? name, int? limitMin}) => record(K.op, {
        'n': name ?? snap.name,
        'lim': limitMin ?? snap.limitMin,
      });

  Future<Ev> signal(String area, Signal s) => record(K.signal, {'a': area, 's': s.name});

  /// Cihazı yeni bir görevli devraldı (ör. enkaz güvenlik sorumlusu değişti).
  Future<Ev> duty(String user, String role) => record(K.duty, {'u': user, 'r': role});

  /// Sayım/tahliye başlatır; açık olan uygun sayım varsa onu döndürür.
  /// Tahliye, açık bir yoklamayı keser (tehlike anında yoklama ekranı açılmasın).
  /// O anda alanda bulunan herkes, enkazda çelişkililer dahil, "beklenen" olur.
  Future<String> startRollCall(String area, {required bool evac}) async {
    final open = snap.openRollCall(area);
    if (open != null && (open.evac || !evac)) return open.id;
    final a = snap.areas[area];
    final expected = a != null && a.isSite
        ? [...snap.inside(area), ...snap.outside(area)]
        : snap.people(area);
    final id = newId(6);
    await recordAll([
      if (open != null) (K.rollEnd, {'id': open.id}),
      if (evac) (K.signal, {'a': area, 's': Signal.tahliye.name}),
      (K.rollCall, {
        'id': id,
        'a': area,
        'ev': evac,
        'p': [for (final m in expected) m.id],
      }),
    ]);
    return id;
  }

  /// Sayımda kişiyi "görüldü" işaretler. Tahliyede enkazın kendi cihazı
  /// işaretlerse kişi aynı anda dışarı alınır: toplanma noktasında yüz yüze
  /// görülmek çıkışın teyididir. Başka cihaz yalnızca görüldü yazar.
  Future<List<Ev>> check(RollCall rc, String person) {
    final l = snap.loc[person];
    final inside = (l != null && l.area == rc.area && l.zone == Zone.inside) ||
        snap.conflictOf(person, rc.area) != null;
    return recordAll([
      if (rc.evac && inside && authority == rc.area)
        (K.move, _moveData([person], rc.area, Zone.out)),
      (K.check, {'id': rc.id, 'p': person}),
    ]);
  }

  Future<Ev> endRollCall(RollCall rc) => record(K.rollEnd, {'id': rc.id});

  // ------------------------------------------------------------- eşitleme

  /// Her cihazın kesintisiz olarak elimizde bulunan son sıra numarası.
  Map<String, int> vector() {
    final seqs = <String, Set<int>>{};
    for (final e in _events) {
      (seqs[e.dev] ??= <int>{}).add(e.seq);
    }
    return {for (final en in seqs.entries) en.key: _contiguous(en.value)};
  }

  static int _contiguous(Set<int> s) {
    var n = 0;
    while (s.contains(n + 1)) {
      n++;
    }
    return n;
  }

  /// [vec] özetine sahip bir cihazda olmayan olaylar. null = hepsi.
  List<Ev> missingFor(Map<String, int>? vec) =>
      vec == null ? events : [for (final e in _events) if (e.seq > (vec[e.dev] ?? 0)) e];

  /// [skew]: ölçülen saat farkı (karşı cihaz kaç ms ileride).
  void notePeer(String peer, String label, Map<String, int> vec, {int? skew}) {
    if (peer == dev) return;
    final p = peers[peer] ??= Peer(peer);
    p
      ..label = label
      ..at = _clock.wall
      ..vec = vec
      ..skew = skew ?? p.skew;
    // Kaybolursa yalnızca bir sonraki paket büyük olur; akışı durdurmaya değmez.
    writeJsonAtomic(File('${dir.path}/peers.json'), [for (final p in peers.values) p.toJson()])
        .ignore();
    notifyListeners();
  }

  /// Geçmişteki bir anın durumu ("14:32'de içeride kim vardı?").
  Snapshot at(int wallTime) => Snapshot.fold(_events, until: wallTime);
}

final _jsonLocks = <String, Future<void>>{};

/// Önce benzersiz geçici dosyaya yaz, sonra yerine taşı; aynı dosyaya yazımlar
/// sıraya girer. Yarım yazılmış ya da karışmış JSON kalmasın.
Future<void> writeJsonAtomic(File f, Object json) {
  final next = (_jsonLocks[f.path] ?? Future<void>.value()).then((_) async {
    final tmp = File('${f.path}.${newId(5)}.tmp');
    await tmp.writeAsString(jsonEncode(json), flush: true);
    await tmp.rename(f.path);
  });
  _jsonLocks[f.path] = next.then((_) {}, onError: (Object _) {});
  return next;
}
