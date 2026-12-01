// Ölçek: 80 kişilik ekip, 4 enkaz, 7 günlük görev. Durum hesabı hızlı mı,
// eşitleme paketi ve QR kare sayısı sahada kabul edilebilir mi?
// ignore_for_file: avoid_print

import 'package:flutter_test/flutter_test.dart';
import 'package:kunye/core/bundle.dart';
import 'package:kunye/core/fold.dart';
import 'package:kunye/core/frames.dart';
import 'package:kunye/core/ids.dart';
import 'package:kunye/core/model.dart';

/// Gerçekçi bir görev: 11 tim (7'şer) + yönetim/sağlık/lojistik. Her gün timler
/// vardiyayla enkaza gider, içeride 40 dk çalışıp dinlenir, akşam kampa döner.
List<Ev> operation({required int people, required int days, int sites = 4}) {
  final out = <Ev>[];
  final seq = <String, int>{};
  var t = DateTime(2026, 11, 4, 6).millisecondsSinceEpoch;
  void add(String dev, String by, String kind, Map<String, dynamic> d) {
    final s = (seq[dev] ?? 0) + 1;
    seq[dev] = s;
    t += 1000;
    out.add(Ev('$dev:$s', t, by, kind, d));
  }

  const y = 'Yönetim · Serkan';
  for (var i = 0; i < people; i++) {
    add('yon-abc', y, K.member,
        Member(id: 'p$i', name: 'Kişi Soyadı$i', tim: 'Tim ${i ~/ 7 + 1}').toJson());
  }
  for (var s = 0; s < sites; s++) {
    add('yon-abc', y, K.area, {'id': 's$s', 'n': 'A-${s + 1} · Mahalle sokak no ${s + 3}'});
  }
  add('yon-abc', y, K.move, {'p': [for (var i = 0; i < people; i++) 'p$i'], 'a': campId, 'z': 0});

  final tims = (people / 7).floor();
  for (var day = 0; day < days; day++) {
    for (var tim = 0; tim < tims; tim++) {
      final site = 's${tim % sites}';
      final dev = 'enk${tim % sites}-x1';
      final by = 'A-${tim % sites + 1} · Güvenlik';
      final members = [for (var k = 0; k < 7; k++) 'p${tim * 7 + k}'];
      add('kmp-q2', 'Anakamp · Ali', K.move, {'p': members, 'a': transitId, 'z': 0, 'src': campId});
      add(dev, by, K.move, {'p': members, 'a': site, 'z': 1, 'src': site});
      // 8 saatlik vardiya: ikişer kişilik ekipler 40 dk içeride, sonra dinlenme.
      for (var round = 0; round < 12; round++) {
        final pair = [members[round % 7], members[(round + 1) % 7]];
        add(dev, by, K.move, {'p': pair, 'a': site, 'z': 2, 'src': site});
        t += 40 * 60000;
        add(dev, by, K.move, {'p': pair, 'a': site, 'z': 1, 'src': site});
      }
      add('kmp-q2', 'Anakamp · Ali', K.move, {'p': members, 'a': campId, 'z': 0, 'src': campId});
    }
  }
  return out;
}

void main() {
  test('80 kişi, 7 gün: hesap hızlı, paket ve QR kareleri ölçülü', () async {
    final events = operation(people: 80, days: 7)..sort();
    final sw = Stopwatch()..start();
    final s = Snapshot.fold(events);
    final foldMs = sw.elapsedMilliseconds;
    expect(s.active.length, 80);
    expect(s.bad, 0);
    expect(s.people(campId).length, 80, reason: 'gün sonunda herkes kampta');

    final key = randomBytes(32);
    Future<int> size(List<Ev> evs) async => (await Codec.seal(
          Bundle(op: 'op', from: 'yon-abc', label: 'Yönetim', now: 0, vec: const {}, events: evs),
          key,
        ))
            .length;

    final full = await size(events);
    final lastDay = await size(events.sublist(events.length * 6 ~/ 7));
    final hour = await size(events.sublist(events.length - 30));
    int frames(int bytes) => (bytes + frameBytes - 1) ~/ frameBytes;

    print('olay: ${events.length} · fold: $foldMs ms');
    print('tam paket: ${(full / 1024).toStringAsFixed(1)} KB = ${frames(full)} kare');
    print('son gün: ${(lastDay / 1024).toStringAsFixed(1)} KB = ${frames(lastDay)} kare');
    print('son ~1 saat (30 olay): $hour B = ${frames(hour)} kare');

    // Sahada kabul sınırları: dokunuşta takılma yok; günlük eşitleme ~10 sn'lik QR.
    expect(foldMs, lessThan(400));
    expect(frames(lastDay), lessThan(40));
    expect(frames(hour), lessThanOrEqualTo(3));
  });

  test('QR kareleri gerçek paketle uçtan uca birleşir', () async {
    final events = operation(people: 80, days: 1)..sort();
    final key = randomBytes(32);
    final bytes = await Codec.seal(
      Bundle(op: 'op', from: 'yon-abc', label: 'Yönetim', now: 0, vec: const {}, events: events),
      key,
    );
    final q = QrFrames(bytes);
    final c = FrameCollector();
    // Okuyucu kareleri ters sırayla ve bazılarını iki kez görür.
    for (var i = q.length - 1; i >= 0; i--) {
      c.add(q.frame(i, 0), 0);
      if (i.isEven) c.add(q.frame(i, 0), 0);
    }
    final back = await Codec.open(c.add(q.frame(0, 0), 0).done!, (_) => key);
    expect(back.events.length, events.length);
  });
}
