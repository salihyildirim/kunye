/// Olay kaydından anlık durumu (ve geçmişteki herhangi bir anın durumunu) üretir.
library;

import 'model.dart';

/// Varsayılan "içeride kalma" uyarı süresi (dk). INSARAG dakika sınırı vermez;
/// bu bir ekip ayarıdır ve görev ayarlarından değiştirilir (0 = kapalı).
const defaultLimitMin = 45;

class Loc {
  const Loc(this.area, this.zone, this.since, this.ev);

  final String area;
  final Zone zone;

  /// Bu konuma giriş zamanı (kaydeden cihazın saati). Aynı konuma tekrar
  /// taşıma (ör. telsizle gelen mükerrer kayıt) içeride kalma süresini sıfırlamaz.
  final int since;

  /// Bu konumu en son teyit eden olay: kim kaydetti, ne zaman, hangi cihaz.
  final Ev ev;
}

class Move {
  const Move(this.ev, this.person, this.from, this.to);

  final Ev ev;
  final String person;
  final Loc? from;
  final Loc to;
}

/// Enkazın kendi güvenlik cihazına göre İÇERİDE olan, ama başka bir kayıt
/// yüzünden başka yerde görünen kişi. Otomatik çözülmez: kişi o enkazın
/// içeride listesinde kırmızı kalır ve tahliye sayımına girer.
class Conflict {
  const Conflict(this.person, this.site, this.claim, this.loc);

  final String person;
  final String site;

  /// Enkaz cihazının kişiyi içeri aldığı olay.
  final Ev claim;

  /// Çelişen güncel konum.
  final Loc? loc;
}

/// Sayım ya da tahliye. Başladığı anda alandaki herkes "beklenen"dir; sayım
/// açık kaldıkça alana sonradan giren (ya da eşitlemeyle gelen) de eklenir
/// (bkz. [Snapshot.expectedOf]).
class RollCall {
  RollCall(this.id, this.area, this.evac, this.expected, this.start);

  final String id;
  final String area;
  final bool evac;
  final List<String> expected;
  final Ev start;
  final seen = <String, Ev>{};
  Ev? end;

  bool get open => end == null;
}

/// Gönderilmiş bir telefon alarmı ve gelen yanıtlar.
class AlarmInfo {
  AlarmInfo(this.id, this.area, this.to, this.test, this.ev, {this.find = false});

  final String id;
  final String area;
  final List<String> to;
  final bool test;
  final Ev ev;

  /// Bulma sinyali ("Bul" ekranı): kişiyi bulmak için çalar, tahliye demez;
  /// yanıtı tahliye sayımında "aldı" sayılmaz.
  final bool find;

  /// kişi → en iyi yanıt (ALDI > çalıyor > ses çıkmadı) ve onun olayı.
  final acks = <String, (AckState, Ev)>{};

  /// Uzaktan susturulduysa o kayıt.
  Ev? off;
}

class Snapshot {
  Snapshot._(this.until);

  /// null = şu an; değilse bu saate (duvar saati) kadarki olaylarla kurulmuş geçmiş görünüm.
  final int? until;

  String name = 'Görev';
  int limitMin = defaultLimitMin;
  final members = <String, Member>{};
  final areas = <String, Area>{for (final a in builtinAreas) a.id: a};
  final loc = <String, Loc>{};
  final moves = <Move>[];
  final rollCalls = <String, RollCall>{};
  final voided = <String>{};
  final notes = <Ev>[];
  final short = <String, String>{};

  /// kişi → (enkaz → o enkaz cihazının "içeri aldı" olayı).
  final claims = <String, Map<String, Ev>>{};

  /// Enkaz → o enkazın kendi cihazından gelen son kayıt (yönetimde tazelik göstergesi).
  final lastFromSite = <String, Ev>{};

  /// Alan → en son verilen sinyal.
  final lastSignal = <String, Ev>{};

  /// Telefon alarmları (kimlik → bilgi).
  final alarms = <String, AlarmInfo>{};

  /// Uygulanamayan (bozuk ya da başka sürümden gelmiş) olay sayısı. Tek bir
  /// bozuk olay görevi açılmaz hale getirmesin; atlanır ve uyarı gösterilir.
  int bad = 0;

  /// [sorted] sıra saatine (t) göre dizili olmalı. Geri alınan (`void`)
  /// olaylar, geri alma sonradan yapılmış olsa bile hiç olmamış sayılır:
  /// hatalı kayıt geçmişe dönük sorguları da yanıltmasın.
  factory Snapshot.fold(List<Ev> sorted, {int? until}) {
    final s = Snapshot._(until);
    for (final e in sorted) {
      final target = e.data['e'];
      if (e.kind == K.undo && target is String) s.voided.add(target);
    }
    for (final e in sorted) {
      if (until != null && e.w > until) continue;
      if (s.voided.contains(e.id)) continue;
      try {
        s._apply(e);
      } catch (_) {
        s.bad++;
      }
    }
    s._shortNames();
    return s;
  }

  /// Her durum alanı ancak olay doğrulandıktan sonra değişir (yarım uygulama yok).
  void _apply(Ev e) {
    final d = e.data;
    switch (e.kind) {
      case K.op:
        final n = d['n'] as String?, lim = d['lim'] as int?;
        name = n ?? name;
        limitMin = lim ?? limitMin;
      case K.member:
        final m = Member.fromJson(d);
        members[m.id] = m;
      case K.area:
        final id = d['id'] as String;
        areas[id] = Area(id, d['n'] as String, AreaKind.site, closed: d['x'] == true);
      case K.move:
        _move(e, d['a'] as String, Zone.values[d['z'] as int? ?? 0],
            (d['p'] as List).cast<String>().toList());
      case K.rollCall:
        final id = d['id'] as String;
        rollCalls[id] = RollCall(
            id, d['a'] as String, d['ev'] == true, (d['p'] as List).cast<String>().toList(), e);
      case K.check:
        // Son görülme geçerli: sayıldıktan sonra yeniden içeri girip tekrar sayılan kişi için.
        final p = d['p'] as String;
        rollCalls[d['id']]?.seen[p] = e;
      case K.rollEnd:
        rollCalls[d['id']]?.end ??= e;
      case K.signal:
        lastSignal[d['a'] as String] = e;
        notes.add(e);
      case K.note || K.duty:
        notes.add(e);
      case K.alarm:
        final id = d['id'] as String;
        alarms[id] = AlarmInfo(
            id, d['a'] as String, (d['p'] as List).cast<String>().toList(), d['t'] == true, e,
            find: d['f'] == true);
      case K.alarmAck:
        final p = d['p'] as String;
        final st = AckState.values.byName(d['st'] as String);
        final acks = alarms[d['id']]?.acks;
        final prev = acks?[p];
        if (acks != null && (prev == null || prev.$1.index < st.index)) acks[p] = (st, e);
      case K.alarmOff:
        // Eski kayıt tek alarm ('id'), yenisi bir enkazın çalan alarmlarını ('ids') taşır.
        final ids = [
          if (d['id'] != null) d['id'] as String,
          ...(d['ids'] as List? ?? const []).cast<String>(),
        ];
        for (final id in ids) {
          alarms[id]?.off ??= e;
        }
    }
  }

  /// [area]'da [since] (sıra saati) ve sonrasında her kişiye giden EN SON alarm.
  /// Biri topluca, biri tek kişiye çaldırıldıysa her kişi kendi alarmıyla okunur:
  /// tek kişilik alarm ötekilerin "aldım" yanıtını gölgelemez.
  /// Bulma sinyalleri sayılmaz: "SİZİ ARIYORLAR"a basılan ALDIM, tahliye
  /// emrini aldığı anlamına gelmez.
  Map<String, AlarmInfo> alarmByPerson(String area, {Ev? since}) {
    final out = <String, AlarmInfo>{};
    for (final a in alarms.values) {
      if (a.find || a.area != area || (since != null && a.ev.compareTo(since) < 0)) continue;
      for (final p in a.to) {
        final had = out[p];
        if (had == null || a.ev.compareTo(had.ev) > 0) out[p] = a;
      }
    }
    return out;
  }

  void _move(Ev e, String area, Zone zone, List<String> people) {
    final src = e.data['src'] as String?;
    // Teyit, yalnızca kullanıcının teyit anında GÖRDÜĞÜ iddiaları kapatır;
    // o an henüz eşitlenmemiş bir "içeride" kaydı asla sessizce silinmez.
    final ok = (e.data['ok'] as List? ?? const []).cast<String>().toSet();
    // Henüz gelmemiş bir enkaz olayına atıf varsa (eksik eşitleme) alanı kaybetme.
    final a = areas.putIfAbsent(area, () => Area(area, 'Alan $area', AreaKind.site));
    final z = a.isSite ? (zone == Zone.none ? Zone.out : zone) : Zone.none;
    if (src != null && src == area) lastFromSite[src] = e;
    for (final p in people) {
      final prev = loc[p];
      final same = prev != null && prev.area == area && prev.zone == z;
      final to = Loc(area, z, same ? prev.since : e.w, e);
      loc[p] = to;
      if (!same) moves.add(Move(e, p, prev, to));

      // Yetki kuralı: enkazın içi/dışı bilgisini o enkazın cihazı yazar.
      final c = claims[p];
      if (ok.isNotEmpty) c?.removeWhere((_, claim) => ok.contains(claim.id));
      if (src != null && src != campId) {
        if (area == src && z == Zone.inside) {
          (claims[p] ??= {})[src] = e;
        } else {
          c?.remove(src);
        }
      }
    }
  }

  void _shortNames() {
    String abbr(Member m) {
      final parts = m.name.trim().split(RegExp(r'\s+'));
      return parts.length < 2 ? parts.first : '${parts.first} ${parts.last[0]}.';
    }

    final seen = <String, int>{};
    for (final m in members.values) {
      final a = abbr(m);
      seen[a] = (seen[a] ?? 0) + 1;
    }
    for (final m in members.values) {
      final a = abbr(m);
      short[m.id] = seen[a]! > 1 ? m.name : a;
    }
  }

  Iterable<Member> get active => members.values.where((m) => !m.removed);

  /// Açık enkazlar ve kapatılmış olsa da içinde hâlâ kişi görünenler.
  Iterable<Area> get sites =>
      areas.values.where((a) => a.isSite && (!a.closed || count(a.id) > 0));

  String nameOf(String id) => short[id] ?? '?';

  late final List<Conflict> conflicts = [
    for (final en in claims.entries)
      if (members.containsKey(en.key))
        for (final c in en.value.entries)
          if (!(loc[en.key]?.area == c.key && loc[en.key]?.zone == Zone.inside))
            Conflict(en.key, c.key, c.value, loc[en.key]),
  ];

  List<Conflict> conflictsOf(String person) => [
        for (final c in conflicts)
          if (c.person == person) c,
      ];

  /// Görevden çıkarılmış olsa da içeride ya da çelişkili olan kişi panodan
  /// düşmez: içeride kimse "kaybolmamalı".
  bool _visible(Member m) =>
      !m.removed || loc[m.id]?.zone == Zone.inside || (claims[m.id]?.isNotEmpty ?? false);

  late final Map<String, List<Member>> _place = () {
    final r = <String, List<Member>>{};
    for (final m in members.values) {
      if (!_visible(m)) continue;
      final l = loc[m.id];
      (r[l == null ? '' : '${l.area}/${l.zone.index}'] ??= []).add(m);
    }
    for (final e in r.entries) {
      e.value.sort(e.key.endsWith('/${Zone.inside.index}')
          // İçeridekiler: en uzun süredir içeride olan en üstte.
          ? (a, b) => loc[a.id]!.since.compareTo(loc[b.id]!.since)
          : (a, b) => trCompare(nameOf(a.id), nameOf(b.id)));
    }
    return r;
  }();

  List<Member> people(String area, [Zone zone = Zone.none]) =>
      _place['$area/${zone.index}'] ?? const [];

  /// Enkazın İÇERİDE listesi, temkinli: çelişkili kişiler de içeride sayılır.
  List<Member> inside(String site) => [
        ...people(site, Zone.inside),
        for (final c in conflicts)
          if (c.site == site) members[c.person]!,
      ];

  /// Enkazın DIŞARIDA listesi (o enkaza göre içeride olan çelişkililer hariç).
  List<Member> outside(String site) =>
      [for (final m in people(site, Zone.out)) if (conflictOf(m.id, site) == null) m];

  Conflict? conflictOf(String person, String site) {
    for (final c in conflicts) {
      if (c.person == person && c.site == site) return c;
    }
    return null;
  }

  /// Görevde olup henüz hiçbir yere yerleştirilmemiş kişiler.
  List<Member> get unplaced => _place[''] ?? const [];

  int count(String area) {
    final a = areas[area];
    if (a == null) return 0;
    return a.isSite ? outside(area).length + inside(area).length : people(area).length;
  }

  RollCall? openRollCall(String area) {
    for (final r in rollCalls.values) {
      if (r.area == area && r.open) return r;
    }
    return null;
  }

  /// Açık sayımda beklenenler: başlangıç listesi + şu an alanda görünen herkes
  /// (sayım başladıktan sonra içeri giren ya da eşitlemeyle gelen dahil).
  List<String> expectedOf(RollCall rc) {
    if (!rc.open) return rc.expected;
    final a = areas[rc.area];
    final here = a != null && a.isSite
        ? [...inside(rc.area), ...outside(rc.area)]
        : people(rc.area);
    return {...rc.expected, for (final m in here) m.id}.toList();
  }

  /// Henüz sayılmamışlar. Tahliyede sayıldıktan SONRA yeniden içeri kaydedilen
  /// kişi tekrar eksik sayılır.
  List<String> missingOf(RollCall rc) => [
        for (final p in expectedOf(rc))
          if (!_counted(rc, p)) p,
      ];

  bool _counted(RollCall rc, String p) {
    final seen = rc.seen[p];
    if (seen == null) return false;
    if (!rc.evac || !rc.open) return true;
    final l = loc[p];
    final claim = claims[p]?[rc.area];
    final backInside = (l != null &&
            l.area == rc.area &&
            l.zone == Zone.inside &&
            l.ev.compareTo(seen) > 0) ||
        (claim != null && claim.compareTo(seen) > 0);
    return !backInside;
  }

  String placeLabel(Loc? l) => l == null ? 'Yerleştirilmemiş' : spot(l.area, l.zone);

  String spot(String area, Zone zone) {
    final a = areas[area];
    final name = a?.code ?? area;
    final z = (a?.isSite ?? true) ? (zone == Zone.none ? Zone.out : zone) : Zone.none;
    return switch (z) {
      Zone.inside => '$name · İÇERİDE',
      Zone.out => '$name · dışarıda',
      Zone.none => name,
    };
  }

  /// Kişinin [from]–[to] aralığında enkaz içinde geçirdiği toplam süre (ms).
  int insideTotal(String person, {required int from, required int to}) {
    var total = 0;
    int? enteredAt;
    for (final m in moves) {
      if (m.person != person) continue;
      if (m.to.zone == Zone.inside) {
        enteredAt ??= m.ev.w;
      } else if (enteredAt != null) {
        total += _overlap(enteredAt, m.ev.w, from, to);
        enteredAt = null;
      }
    }
    if (enteredAt != null) total += _overlap(enteredAt, to, from, to);
    return total;
  }

  static int _overlap(int a, int b, int from, int to) {
    final s = a > from ? a : from;
    final e = b < to ? b : to;
    return e > s ? e - s : 0;
  }
}

/// Arama için: büyük/küçük harf, İ/ı ve Türkçe işaretleri yok sayar
/// (eldivenle ya da Türkçe klavyesi olmayan telefonda "sahin" → "Şahin").
String trFold(String s) {
  final b = StringBuffer();
  for (final c in s.runes) {
    final ch = String.fromCharCode(c);
    b.write(switch (ch) {
      'I' || 'ı' || 'İ' || 'î' || 'Î' => 'i',
      'Ç' || 'ç' => 'c',
      'Ğ' || 'ğ' => 'g',
      'Ö' || 'ö' => 'o',
      'Ş' || 'ş' => 's',
      'Ü' || 'ü' || 'û' || 'Û' => 'u',
      'â' || 'Â' => 'a',
      _ => ch.toLowerCase(),
    });
  }
  return b.toString();
}

/// Türkçe alfabetik sıralama (Ç, Ğ, İ, Ö, Ş, Ü doğru yerde).
int trCompare(String a, String b) {
  final n = a.length < b.length ? a.length : b.length;
  for (var i = 0; i < n; i++) {
    final d = _trKey(a.codeUnitAt(i)) - _trKey(b.codeUnitAt(i));
    if (d != 0) return d;
  }
  return a.length - b.length;
}

const _trOrder = 'abcçdefgğhıijklmnoöprsştuüvyzqwx';

int _trKey(int c) {
  final lower = switch (c) {
    0x49 => 'ı', // I
    0x130 => 'i', // İ
    _ => String.fromCharCode(c).toLowerCase(),
  };
  final i = _trOrder.indexOf(lower);
  return i >= 0 ? i : 1000 + c;
}
