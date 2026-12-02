/// Rapor için CSV: Excel (Türkçe) doğrudan açar — UTF-8 BOM ve ';' ayırıcı.
library;

import 'fmt.dart';
import 'fold.dart';
import 'model.dart';

String _cell(String s) =>
    s.contains(RegExp('[;"\n]')) ? '"${s.replaceAll('"', '""')}"' : s;

String _row(List<String> cells) => '${cells.map(_cell).join(';')}\r\n';

/// Tüm giriş-çıkış hareketleri, kişi başına bir satır.
String movesCsv(Snapshot s) {
  final b = StringBuffer('﻿')
    ..write(_row(['Tarih', 'Saat', 'Kişi', 'Kurum', 'Uzmanlık', 'Nereden', 'Nereye', 'Kaydeden']));
  for (final m in s.moves) {
    final p = s.members[m.person];
    b.write(_row([
      dmy(m.ev.w),
      hms(m.ev.w),
      p?.name ?? m.person,
      p == null || !p.guest ? '' : p.org,
      p?.spec.label ?? '',
      s.placeLabel(m.from),
      s.placeLabel(m.to),
      m.ev.by,
    ]));
  }
  return b.toString();
}

/// Anlık durum listesi: kim nerede, ne zamandan beri. Çelişkili kişi için
/// uyarı sütunu dolar: listede kampta görünse bile enkaza göre içeridedir.
String statusCsv(Snapshot s, int now) {
  final b = StringBuffer('﻿')
    ..write(_row(['Kişi', 'Kurum', 'Uzmanlık', 'Konum', 'Giriş', 'Süre', 'Son kaydeden', 'UYARI']));
  final people = s.active.toList()..sort((a, c) => trCompare(a.name, c.name));
  for (final p in people) {
    final l = s.loc[p.id];
    b.write(_row([
      p.name,
      p.org,
      p.spec.label,
      s.placeLabel(l),
      l == null ? '' : '${dmy(l.since)} ${hm(l.since)}',
      l == null ? '' : dur(now - l.since),
      l?.ev.by ?? '',
      [
        for (final c in s.conflictsOf(p.id))
          'ÇELİŞKİ: ${s.areas[c.site]?.name ?? c.site} cihazına göre İÇERİDE (${hm(c.claim.w)})',
      ].join(' / '),
    ]));
  }
  return b.toString();
}

/// Kayıt defteri satırı için insan dilinde özet. Bozuk olay ekranı düşürmez.
String describe(Snapshot s, Ev e) {
  try {
    return _describe(s, e);
  } catch (_) {
    return 'Okunamayan kayıt (${e.kind})';
  }
}

String _describe(Snapshot s, Ev e) {
  final d = e.data;
  String names(List p) => p.cast<String>().map(s.nameOf).join(', ');
  return switch (e.kind) {
    K.move => '${names(d['p'] as List)} → ${s.spot(d['a'] as String, Zone.values[d['z'] as int? ?? 0])}',
    K.member => d['x'] == true
        ? '${d['n']} görevden çıkarıldı'
        : '${d['n']} kaydedildi${(d['o'] as String?)?.isNotEmpty == true ? ' (misafir: ${d['o']})' : ''}',
    K.area => d['x'] == true ? 'Enkaz kapatıldı: ${d['n']}' : 'Enkaz: ${d['n']}',
    K.op => 'Görev ayarı: ${d['n']} · içeride uyarı ${d['lim']} dk',
    K.rollCall => '${d['ev'] == true ? 'TAHLİYE' : 'Sayım'} başladı: '
        '${s.areas[d['a']]?.code ?? d['a']} (${(d['p'] as List).length} kişi)',
    K.check => 'Sayımda görüldü: ${s.nameOf(d['p'] as String)}',
    K.rollEnd => 'Sayım bitti',
    K.note => 'Not: ${d['x']}',
    K.undo => 'Bir kayıt geri alındı',
    K.signal => 'SİNYAL: ${Signal.values.asNameMap()[d['s']]?.label ?? d['s']} '
        '(${s.areas[d['a']]?.code ?? d['a']})',
    K.duty => 'Görev devri: ${d['u']} (${d['r']}) cihazı devraldı',
    K.alarm => 'TELEFON ALARMI${d['f'] == true ? ' (bulma sinyali)' : d['t'] == true ? ' (deneme)' : ''}: '
        '${s.areas[d['a']]?.code ?? d['a']} · ${(d['p'] as List).length} kişi',
    K.alarmAck => 'Alarm yanıtı: ${s.nameOf(d['p'] as String)} — '
        '${AckState.values.byName(d['st'] as String).label}',
    K.alarmOff => 'Telefon alarmı uzaktan SUSTURULDU: ${s.areas[d['a']]?.code ?? d['a'] ?? ''}'
        '${switch ((d['ids'] as List?)?.length) { final n? when n > 1 => ' ($n alarm)', _ => '' }}',
    _ => e.kind,
  };
}

/// Taşımaya eklenen teyit bilgisi (kaydeden zaten "by" etiketinde yazıyor).
String moveSource(Snapshot s, Ev e) => e.data['ok'] is List ? 'telsiz/yüz yüze teyitli' : '';
