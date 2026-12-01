/// Künye'nin veri modeli.
///
/// Tek doğruluk kaynağı olay kaydıdır ([Ev]). Pano, kayıt defteri, kişi
/// geçmişi ve "o saatte içeride kim vardı" sorgusu bu kayıttan türetilir
/// (bkz. `fold.dart`). Kayıt yalnızca sona eklenir; hiçbir şey silinmez,
/// hata düzeltmesi bile yeni bir olaydır (`void`).
library;

/// Her görevde hazır bulunan sabit alanlar. Enkazlar görev sırasında eklenir.
const campId = 'camp';
const transitId = 'transit';
const otherId = 'other';

/// Bir kişinin bir alan içindeki durumu. Yalnızca enkazlarda anlamlıdır:
/// [out] = sahada ama enkaz dışında, [inside] = enkazın içinde.
enum Zone { none, out, inside }

enum AreaKind { camp, site, transit, other }

class Area {
  const Area(this.id, this.name, this.kind, {this.closed = false});

  final String id;
  final String name;
  final AreaKind kind;
  final bool closed;

  bool get isSite => kind == AreaKind.site;

  /// Kısa kod: "A-1 · Cumhuriyet Mh. 5 katlı" → "A-1". Satır içi metinlerde
  /// (kayıt defteri, uyarı, düğme) uzun adres tekrar etmesin; başlıklarda tam ad.
  String get code {
    final i = name.indexOf(' · ');
    return i > 0 ? name.substring(0, i) : name;
  }
}

const builtinAreas = [
  Area(campId, 'Anakamp', AreaKind.camp),
  Area(transitId, 'Yolda', AreaKind.transit),
  Area(otherId, 'Diğer', AreaKind.other),
];

/// Uzmanlık. Panoda renk/etiket olarak görünür; INSARAG ekip bileşenlerine göre.
enum Spec {
  kurtarma('Kurtarma', 'KRT'),
  arama('Teknik Arama', 'ARM'),
  k9('Köpekli Arama', 'K9'),
  saglik('Sağlık', 'SAĞ'),
  muhendis('Yapı Mühendisi', 'MÜH'),
  yonetim('Yönetim', 'YÖN'),
  guvenlik('Güvenlik', 'GÜV'),
  lojistik('Lojistik', 'LOJ'),
  haberlesme('Haberleşme', 'HBR'),
  kbrn('KBRN', 'KBRN'),
  diger('Diğer', '—');

  const Spec(this.label, this.code);

  final String label;
  final String code;

  static Spec parse(Object? s) =>
      Spec.values.firstWhere((e) => e.name == s, orElse: () => Spec.diger);
}

/// Kişi. Eşitlenen kayıtta yalnızca görev için gereken en az bilgi bulunur
/// (KVKK: veri en aza indirme). Telefon, kimlik no, kan grubu burada YOK.
class Member {
  const Member({
    required this.id,
    required this.name,
    this.spec = Spec.kurtarma,
    this.tim = '',
    this.org = '',
    this.removed = false,
  });

  final String id;
  final String name;
  final Spec spec;

  /// Tim / grup etiketi ("Tim 1", "K9"...). Tim halinde toplu taşımak için.
  final String tim;

  /// Misafirin kurumu (AFAD, AKUT, yerel gönüllü...). Kendi ekibimizse boş.
  final String org;

  /// Görevden çıkarıldı (geçmişte görünür, panoda görünmez).
  final bool removed;

  bool get guest => org.isNotEmpty;

  Member copyWith({String? name, Spec? spec, String? tim, String? org, bool? removed}) => Member(
        id: id,
        name: name ?? this.name,
        spec: spec ?? this.spec,
        tim: tim ?? this.tim,
        org: org ?? this.org,
        removed: removed ?? this.removed,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'n': name,
        'u': spec.name,
        if (tim.isNotEmpty) 't': tim,
        if (org.isNotEmpty) 'o': org,
        if (removed) 'x': true,
      };

  factory Member.fromJson(Map<String, dynamic> j) => Member(
        id: j['id'] as String,
        name: j['n'] as String,
        spec: Spec.parse(j['u']),
        tim: j['t'] as String? ?? '',
        org: j['o'] as String? ?? '',
        removed: j['x'] == true,
      );
}

/// INSARAG (Manual B §6.4) acil durum sinyalleri. Telefon korna yerine geçmez;
/// uygulama yalnızca verilen sinyali kayda geçirir ve deseni hatırlatır.
enum Signal {
  tahliye('TAHLİYE', '3 kısa sinyal (1\'er sn), alan boşalana kadar tekrar'),
  sessizlik('ÇALIŞMAYI DURDUR · SESSİZLİK', '1 uzun sinyal (3 sn)'),
  devam('ÇALIŞMAYA DEVAM', '1 uzun + 1 kısa sinyal');

  const Signal(this.label, this.pattern);

  final String label;
  final String pattern;
}

/// Olay türleri. Kısa tutuldu: her olay QR ile de taşınabilsin.
abstract final class K {
  static const op = 'op'; // görev adı / içeride süre sınırı
  static const member = 'mem'; // kişi ekle/düzenle/çıkar
  static const area = 'area'; // enkaz ekle/düzenle/kapat
  static const move = 'mv'; // kişileri bir yere taşı
  static const undo = 'void'; // hatalı bir olayı geçersiz say
  static const rollCall = 'rc'; // sayım/tahliye başladı
  static const check = 'rck'; // sayımda kişi görüldü
  static const rollEnd = 'rce'; // sayım bitti
  static const note = 'note'; // serbest not
  static const signal = 'sig'; // INSARAG sinyali verildi
  static const duty = 'duty'; // cihazı devralan görevli (güvenlik sorumlusu değişimi)
  static const alarm = 'alrm'; // telefon alarmı gönderildi (Bluetooth, ek kanal)
  static const alarmAck = 'alrmok'; // alarm yanıtı: çalıyor / ses çıkmadı / aldı
  static const alarmOff = 'alrmoff'; // alarm uzaktan susturuldu (kim, ne zaman)
}

/// Telefon alarmının hedef telefondaki GERÇEK sonucu (varsayılan başarı yok).
enum AckState {
  /// Telefon alarmı reddetti: saati görevli cihazınınkinden 1 saatten fazla
  /// farklı. Hangisinin yanlış olduğunu telefon bilemez.
  clock('saat farkı: alarm reddedildi (iki cihazın saatini kontrol edin)'),
  failed('telefonda ses çıkmadı'),
  ringing('çalıyor'),
  seen('ALDI');

  const AckState(this.label);

  final String label;
}

/// Kayıttaki tek bir olay. Kimliği "yazar:sıra" biçimindedir; bu sayede
/// eşitlemede tekrar gelen olay kendiliğinden ayıklanır.
class Ev implements Comparable<Ev> {
  Ev(this.id, this.t, this.by, this.kind, this.data, {int? w})
      : w = w ?? t,
        dev = id.substring(0, id.lastIndexOf(':')),
        seq = int.parse(id.substring(id.lastIndexOf(':') + 1));

  final String id;

  /// Yalnızca SIRALAMA için hibrit mantıksal saat (ms): başka cihazın bir
  /// olayını gördükten sonra yazılan olay, o cihazın saati ileride olsa bile
  /// hep ondan sonra gelir.
  final int t;

  /// Kaydeden cihazın o anki duvar saati: ekranda/raporda görünen saat ve
  /// süre hesapları bununla yapılır (yanlış saatli bir cihaz herkesin
  /// saatini kaydırmasın).
  final int w;

  /// Kaydeden: "A-1 · Mehmet" gibi; kayıt defterinde aynen görünür.
  final String by;
  final String kind;
  final Map<String, dynamic> data;
  final String dev;
  final int seq;

  @override
  int compareTo(Ev o) {
    if (t != o.t) return t.compareTo(o.t);
    final d = dev.compareTo(o.dev);
    return d != 0 ? d : seq.compareTo(o.seq);
  }

  Map<String, dynamic> toJson() =>
      {'i': id, 't': t, if (w != t) 'w': w, 'b': by, 'k': kind, 'd': data};

  factory Ev.fromJson(Map<String, dynamic> j) => Ev(
        j['i'] as String,
        j['t'] as int,
        j['b'] as String? ?? '',
        j['k'] as String,
        Map<String, dynamic>.from(j['d'] as Map),
        w: j['w'] as int?,
      );
}
