import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kunye/core/bundle.dart';
import 'package:kunye/core/clock.dart';
import 'package:kunye/core/demo.dart';
import 'package:kunye/core/export.dart';
import 'package:kunye/core/fold.dart';
import 'package:kunye/core/frames.dart';
import 'package:kunye/core/ids.dart';
import 'package:kunye/core/model.dart';
import 'package:kunye/core/store.dart';

Ev ev(String id, int t, String kind, Map<String, dynamic> d, {int? w}) =>
    Ev(id, t, 'test', kind, d, w: w);

Ev mv(String id, int t, List<String> p, String a, [Zone z = Zone.none]) =>
    ev(id, t, K.move, {'p': p, 'a': a, 'z': z.index});

Ev mvs(String id, int t, List<String> p, String a, Zone z, {String? src, List<String>? ok}) =>
    ev(id, t, K.move, {'p': p, 'a': a, 'z': z.index, 'src': ?src, 'ok': ?ok});

List<Ev> base() => [
      ev('a:1', 1, K.member, const Member(id: 'm1', name: 'Ahmet Yılmaz').toJson()),
      ev('a:2', 2, K.member, const Member(id: 'm2', name: 'Ayşe Demir').toJson()),
      ev('a:3', 3, K.area, {'id': 's1', 'n': 'A-1'}),
    ];

/// Windows'ta virüs tarayıcı yeni yazılmış dosyayı kısa süre tutabilir
/// (errno 32): silme birkaç kez denenir, olmazsa geçici klasör kalır.
Future<void> removeTemp(Directory dir) async {
  for (var i = 0; i < 10; i++) {
    try {
      await dir.delete(recursive: true);
      return;
    } on FileSystemException {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }
}

Future<OpStore> tempStore(String writer, {List<int>? key}) async {
  final dir = await Directory.systemTemp.createTemp('kunye_test');
  addTearDown(() => removeTemp(dir));
  return OpStore.create(
    dir,
    OpMeta(id: 'op1', name: 'Test', key: key ?? randomBytes(32), created: 0, writer: writer),
  );
}

void main() {
  group('fold', () {
    test('taşıma, giriş zamanı ve mükerrer kayıt', () {
      final s = Snapshot.fold([
        ...base(),
        mv('a:4', 10, ['m1', 'm2'], 's1', Zone.out),
        mv('a:5', 20, ['m1'], 's1', Zone.inside),
        mv('b:1', 25, ['m1'], 's1', Zone.inside), // telsizle gelen mükerrer kayıt
      ]);
      expect(s.people('s1', Zone.inside).map((m) => m.id), ['m1']);
      expect(s.people('s1', Zone.out).map((m) => m.id), ['m2']);
      expect(s.loc['m1']!.since, 20, reason: 'mükerrer kayıt süreyi sıfırlamamalı');
      expect(s.loc['m1']!.ev.id, 'b:1', reason: 'son teyit eden olay görünmeli');
      expect(s.moves.where((m) => m.person == 'm1').length, 2);
      expect(s.count('s1'), 2);
    });

    test('enkazda bölge verilmezse dışarıda sayılır, kampta bölge yok sayılır', () {
      final s = Snapshot.fold([
        ...base(),
        mv('a:4', 10, ['m1'], 's1'),
        mv('a:5', 11, ['m2'], campId, Zone.inside),
      ]);
      expect(s.loc['m1']!.zone, Zone.out);
      expect(s.loc['m2']!.zone, Zone.none);
    });

    test('geri alınan olay geçmiş sorgularında da yok sayılır', () {
      final events = [
        ...base(),
        mv('a:4', 10, ['m1'], 's1', Zone.inside),
        ev('a:5', 30, K.undo, {'e': 'a:4'}),
      ];
      expect(Snapshot.fold(events).loc['m1'], isNull);
      expect(Snapshot.fold(events, until: 15).loc['m1'], isNull);
    });

    test('zamanda geri gitme: o anda içeride kim vardı', () {
      final events = [
        ...base(),
        mv('a:4', 10, ['m1', 'm2'], 's1', Zone.inside),
        mv('a:5', 50, ['m2'], 's1', Zone.out),
      ];
      final at30 = Snapshot.fold(events, until: 30);
      expect(at30.people('s1', Zone.inside).length, 2);
      final now = Snapshot.fold(events);
      expect(now.people('s1', Zone.inside).map((m) => m.id), ['m1']);
    });

    test('ekran saati (w) sıra saatinden (t) ayrı: süre ve geçmiş görünüm w ile', () {
      // Başka cihazın ileri saatini benimsemiş bir cihaz: t çok ileride, w gerçek.
      final s = Snapshot.fold([
        ...base(),
        ev('a:4', 5000000, K.move, {'p': ['m1'], 'a': 's1', 'z': 2}, w: 100),
      ]);
      expect(s.loc['m1']!.since, 100);
      final events = [...base(), ev('a:4', 5000000, K.move, {'p': ['m1'], 'a': 's1', 'z': 2}, w: 100)];
      expect(Snapshot.fold(events, until: 150).loc['m1'], isNotNull);
      expect(Snapshot.fold(events, until: 50).loc['m1'], isNull);
    });

    test('içeride geçirilen toplam süre', () {
      final s = Snapshot.fold([
        ...base(),
        mv('a:4', 100, ['m1'], 's1', Zone.inside),
        mv('a:5', 400, ['m1'], 's1', Zone.out),
        mv('a:6', 1000, ['m1'], 's1', Zone.inside),
      ]);
      expect(s.insideTotal('m1', from: 0, to: 1500), 300 + 500);
      expect(s.insideTotal('m1', from: 200, to: 1100), 200 + 100);
    });

    test('kısa adlar ve çakışma', () {
      final s = Snapshot.fold([
        ev('a:1', 1, K.member, const Member(id: 'm1', name: 'Ali Kaya').toJson()),
        ev('a:2', 2, K.member, const Member(id: 'm2', name: 'Ali Koç').toJson()),
        ev('a:3', 3, K.member, const Member(id: 'm3', name: 'Zeynep Şahin').toJson()),
      ]);
      expect(s.short['m1'], 'Ali Kaya');
      expect(s.short['m2'], 'Ali Koç');
      expect(s.short['m3'], 'Zeynep Ş.');
    });

    test('Türkçe sıralama', () {
      final names = ['Şule', 'Zehra', 'Can', 'Çağrı', 'İbrahim', 'Ilgaz', 'Ömer', 'Oya'];
      names.sort(trCompare);
      expect(names, ['Can', 'Çağrı', 'Ilgaz', 'İbrahim', 'Oya', 'Ömer', 'Şule', 'Zehra']);
    });

    test('başka cihazdan gelen bozuk olay görevi düşürmez, atlanıp sayılır', () {
      final s = Snapshot.fold([
        ...base(),
        ev('x:1', 5, K.move, {'p': ['m1', 7], 'a': 's1', 'z': 2}),
        ev('x:2', 6, K.move, {'p': ['m1'], 'a': 's1', 'z': 99}),
        ev('x:3', 7, K.area, {'id': 's9'}),
        ev('x:4', 8, K.undo, {'e': 42}),
        mv('a:4', 10, ['m2'], 's1', Zone.inside),
      ]);
      expect(s.bad, 3);
      expect(s.loc['m1'], isNull, reason: 'yarım uygulama yok');
      expect(s.people('s1', Zone.inside).map((m) => m.id), ['m2']);
      expect(describe(s, ev('x:5', 9, K.move, {'p': 'bozuk'})), startsWith('Okunamayan'));
    });

    test('henüz gelmemiş enkaza atıf alanı kaybetmez', () {
      final s = Snapshot.fold([...base(), mv('b:1', 10, ['m1'], 'yok', Zone.inside)]);
      expect(s.people('yok', Zone.inside).length, 1);
    });

    test('kapatılmış enkazda kişi kaldıysa enkaz listeden düşmez', () {
      final s = Snapshot.fold([
        ...base(),
        mvs('e:1', 10, ['m1'], 's1', Zone.inside, src: 's1'),
        ev('y:1', 20, K.area, {'id': 's1', 'n': 'A-1', 'x': true}),
      ]);
      expect(s.sites.map((a) => a.id), ['s1']);
      expect(Snapshot.fold([...base(), ev('y:1', 20, K.area, {'id': 's1', 'n': 'A-1', 'x': true})])
          .sites, isEmpty);
    });

    test('görevden çıkarılan ama içerideki kişi içeride görünmeye devam eder', () {
      final s = Snapshot.fold([
        ...base(),
        mvs('e:1', 10, ['m1'], 's1', Zone.inside, src: 's1'),
        ev('y:1', 20, K.member, const Member(id: 'm1', name: 'Ahmet Yılmaz', removed: true).toJson()),
      ]);
      expect(s.inside('s1').map((m) => m.id), ['m1']);
      expect(s.active.map((m) => m.id), ['m2']);
    });
  });

  group('saat', () {
    test('tekdüze artar', () {
      var w = 1000;
      final c = Hlc(() => w);
      expect(c.tick(), 1000);
      expect(c.tick(), 1001);
      w = 900; // telefon saati geri alındı
      expect(c.tick(), 1002);
    });

    test('görülen olaydan sonra yazılan hep sonra sıralanır (ileri saat dahil)', () {
      const w = 1000000;
      final c = Hlc(() => w);
      c.observe(w + 3 * 3600 * 1000); // 3 saat ileri cihazın olayı
      expect(c.tick(), w + 3 * 3600 * 1000 + 1);
    });
  });

  group('kayıt deposu', () {
    test('yazar, yeniden açınca aynısını okur, bozuk satırı atlar', () async {
      final s = await tempStore('d1');
      s.labelOf = () => 'Yönetim · Test';
      await s.putMember(const Member(id: 'm1', name: 'Ahmet Yılmaz'));
      await s.move(['m1'], campId, Zone.none);
      await File('${s.dir.path}/events.jsonl').writeAsString('{yarım', mode: FileMode.append);

      final again = await OpStore.open(s.dir, s.meta);
      expect(again.corruptLines, 1);
      expect(again.snap.loc['m1']!.area, campId);
      expect(again.snap.loc['m1']!.ev.by, 'Yönetim · Test');
      final e = await again.move(['m1'], transitId, Zone.none);
      expect(e.id, 'd1:3', reason: 'sıra numarası kaldığı yerden devam etmeli');
      final third = await OpStore.open(s.dir, s.meta);
      expect(third.snap.loc['m1']!.area, transitId, reason: 'yarım satırdan sonraki olay sağlam');
    });

    test('eşzamanlı yazmalar benzersiz kimlik alır', () async {
      final s = await tempStore('d1');
      await Future.wait([for (var i = 0; i < 20; i++) s.signal('s1', Signal.devam)]);
      expect(s.events.map((e) => e.id).toSet().length, 20);
    });

    test('kaydeden etiketi kayıt anında sorulur (enkaz adı değişince eskisi yazılmaz)', () async {
      final s = await tempStore('d1');
      var name = 'A-1';
      s.labelOf = () => '$name · Mehmet';
      final a = await s.signal('s1', Signal.devam);
      name = 'B-3';
      final b = await s.signal('s1', Signal.devam);
      expect([a.by, b.by], ['A-1 · Mehmet', 'B-3 · Mehmet']);
    });

    test('iki cihaz birbirine eksiğini gönderince aynı duruma varır', () async {
      final key = randomBytes(32);
      final a = await tempStore('aa', key: key);
      final b = await tempStore('bb', key: key);
      await a.putMember(const Member(id: 'm1', name: 'Ahmet Yılmaz'));
      await b.merge(a.events);
      await a.move(['m1'], 's1', Zone.out);
      await b.move(['m1'], 's1', Zone.inside);
      await b.signal('s1', Signal.devam);

      expect(await a.merge(b.missingFor(a.vector())), 2);
      expect(await b.merge(a.missingFor(b.vector())), 1);
      expect(await b.merge(a.events), 0, reason: 'tekrar gelen olay eklenmez');
      expect(a.events.map((e) => e.id), b.events.map((e) => e.id));
      expect(a.snap.loc['m1']!.zone, b.snap.loc['m1']!.zone);
    });

    test('ileri saatli cihazın kaydını gördükten sonra yazılan, ondan sonra gelir', () async {
      final s = await tempStore('d1');
      final future = DateTime.now().millisecondsSinceEpoch + 3 * 3600 * 1000;
      await s.merge([
        Ev('x:1', future, 'A-1', K.move, {'p': ['m1'], 'a': 's1', 'z': 1, 'src': 's1'}),
      ]);
      expect(s.clockWarnings.keys, ['x'], reason: 'saati ileride cihaz uyarılır');
      await s.move(['m1'], 's1', Zone.inside);
      expect(s.snap.loc['m1']!.zone, Zone.inside, reason: 'nedensellik korunur');
      expect(s.events.last.w, lessThan(future), reason: 'ekran saati kaymaz');
      final again = await OpStore.open(s.dir, s.meta);
      expect(again.clockWarnings.keys, ['x'], reason: 'uyarı yeniden açılışta da var');
    });

    test('tahliye: enkaz cihazı işaretleyince içerideki kişi dışarı alınır', () async {
      final s = await tempStore('d1');
      s.authority = 's1';
      await s.putMember(const Member(id: 'm1', name: 'Ahmet Yılmaz'));
      await s.putSite('s1', 'A-1');
      await s.move(['m1'], 's1', Zone.inside);
      final id = await s.startRollCall('s1', evac: true);
      final rc = s.snap.rollCalls[id]!;
      expect(s.snap.missingOf(rc), ['m1']);
      expect(s.snap.lastSignal['s1']!.data['s'], Signal.tahliye.name);
      await s.check(rc, 'm1');
      expect(s.snap.loc['m1']!.zone, Zone.out);
      expect(s.snap.missingOf(s.snap.rollCalls[id]!), isEmpty);
    });

    test('başka cihaz tahliyede işaretlerse kişi dışarı alınmaz (yalnızca görüldü)', () async {
      final s = await tempStore('d1');
      s.authority = 's1';
      await s.putMember(const Member(id: 'm1', name: 'Ahmet Yılmaz'));
      await s.putSite('s1', 'A-1');
      await s.move(['m1'], 's1', Zone.inside);
      final id = await s.startRollCall('s1', evac: true);
      s.authority = null; // yönetim cihazı
      await s.check(s.snap.rollCalls[id]!, 'm1');
      expect(s.snap.loc['m1']!.zone, Zone.inside);
    });

    test('tahliye açık yoklamayı keser; sonradan içeri giren eksik sayılır', () async {
      final s = await tempStore('d1');
      s.authority = 's1';
      await s.putMember(const Member(id: 'm1', name: 'Ahmet Yılmaz'));
      await s.putMember(const Member(id: 'm2', name: 'Ayşe Demir'));
      await s.putSite('s1', 'A-1');
      await s.move(['m1'], 's1', Zone.inside);
      final yoklama = await s.startRollCall('s1', evac: false);
      final evac = await s.startRollCall('s1', evac: true);
      expect(evac, isNot(yoklama));
      expect(s.snap.rollCalls[yoklama]!.open, isFalse);

      await s.check(s.snap.rollCalls[evac]!, 'm1');
      await s.move(['m2'], 's1', Zone.inside); // sayım sürerken giren
      expect(s.snap.missingOf(s.snap.rollCalls[evac]!), ['m2']);
      await s.move(['m1'], 's1', Zone.inside); // sayıldıktan sonra geri giren
      expect(s.snap.missingOf(s.snap.rollCalls[evac]!).toSet(), {'m1', 'm2'});
      await s.check(s.snap.rollCalls[evac]!, 'm1');
      expect(s.snap.missingOf(s.snap.rollCalls[evac]!), ['m2'], reason: 'son görülme geçerli');
    });

    test('aynı dosyaya eşzamanlı JSON yazımları dosyayı bozmaz', () async {
      final dir = await Directory.systemTemp.createTemp('kunye_json');
      addTearDown(() => removeTemp(dir));
      final f = File('${dir.path}/x.json');
      await Future.wait([for (var i = 0; i < 25; i++) writeJsonAtomic(f, {'i': i, 'pad': 'x' * (i * 40)})]);
      expect((jsonDecode(await f.readAsString()) as Map)['i'], 24);
    });
  });

  group('enkaz yetkisi ve çelişki', () {
    test('yönetim teyitsiz çıkarırsa kişi enkazda İÇERİDE kalır ve çelişki olur', () {
      final s = Snapshot.fold([
        ...base(),
        mvs('e:1', 10, ['m1'], 's1', Zone.inside, src: 's1'),
        mvs('y:1', 20, ['m1'], campId, Zone.none),
      ]);
      expect(s.loc['m1']!.area, campId, reason: 'son kayıt yine de görünür');
      expect(s.conflicts.single.site, 's1');
      expect(s.inside('s1').map((m) => m.id), ['m1'], reason: 'temkinli sayım');
      expect(s.count('s1'), 1);
    });

    test('teyit ya da enkaz cihazının kendi kaydı çelişkiyi kapatır', () {
      final base2 = [...base(), mvs('e:1', 10, ['m1'], 's1', Zone.inside, src: 's1')];
      expect(
        Snapshot.fold([...base2, mvs('y:1', 20, ['m1'], campId, Zone.none, ok: ['e:1'])]).conflicts,
        isEmpty,
      );
      expect(
        Snapshot.fold([...base2, mvs('e:2', 20, ['m1'], 's1', Zone.out, src: 's1')]).conflicts,
        isEmpty,
      );
    });

    test('teyit, o an GÖRÜLMEMİŞ "içeride" kaydını silmez', () {
      // Yönetim yalnızca A-1 iddiasını gördü; A-2'nin iddiası henüz eşitlenmemişti.
      final s = Snapshot.fold([
        ...base(),
        ev('a:9', 4, K.area, {'id': 's2', 'n': 'A-2'}),
        mvs('e:1', 10, ['m1'], 's1', Zone.inside, src: 's1'),
        mvs('f:1', 15, ['m1'], 's2', Zone.inside, src: 's2'),
        mvs('y:1', 20, ['m1'], campId, Zone.none, ok: ['e:1']),
      ]);
      expect(s.conflicts.map((c) => c.site), ['s2']);
      expect(s.inside('s2').map((m) => m.id), ['m1']);
    });

    test('başka enkaz cihazının kaydı birinci enkazın iddiasını silmez', () {
      final s = Snapshot.fold([
        ...base(),
        ev('a:9', 4, K.area, {'id': 's2', 'n': 'A-2'}),
        mvs('e:1', 10, ['m1'], 's1', Zone.inside, src: 's1'),
        mvs('f:1', 20, ['m1'], 's2', Zone.inside, src: 's2'),
      ]);
      expect(s.conflicts.map((c) => c.site), ['s1']);
      expect(s.inside('s2').map((m) => m.id), ['m1']);
    });

    test('dışarıda görünen ama enkaz cihazına göre içeride olan, dışarıda sayılmaz', () {
      final s = Snapshot.fold([
        ...base(),
        mvs('e:1', 10, ['m1'], 's1', Zone.inside, src: 's1'),
        mvs('y:1', 20, ['m1'], 's1', Zone.out),
      ]);
      expect(s.outside('s1'), isEmpty);
      expect(s.inside('s1').length, 1);
    });

    test('tahliyede enkaz cihazının işaretlemesi çelişkiyi kapatır', () async {
      final s = await tempStore('d1');
      s.authority = 's1';
      await s.putMember(const Member(id: 'm1', name: 'Ahmet Yılmaz'));
      await s.putSite('s1', 'A-1');
      await s.move(['m1'], 's1', Zone.inside);
      s.authority = null; // yönetim cihazı gibi
      await s.move(['m1'], campId, Zone.none);
      expect(s.snap.conflicts, hasLength(1));
      s.authority = 's1';
      final id = await s.startRollCall('s1', evac: true);
      expect(s.snap.rollCalls[id]!.expected, ['m1'], reason: 'çelişkili kişi sayıma girer');
      await s.check(s.snap.rollCalls[id]!, 'm1');
      expect(s.snap.conflicts, isEmpty);
    });
  });

  group('paket', () {
    final key = randomBytes(32);
    Bundle sample({List<int>? k}) => Bundle(
          op: 'op1',
          from: 'd1',
          label: 'A-1 · Mehmet',
          now: 123,
          vec: const {'d1': 2},
          events: [mv('d1:1', 5, ['m1'], 's1', Zone.inside)],
          opName: k == null ? null : 'Tatbikat',
          key: k,
        );

    test('şifreli paket gider-gelir', () async {
      final bytes = await Codec.seal(sample(), key);
      final b = await Codec.open(bytes, (op) => op == 'op1' ? key : null);
      expect(b.label, 'A-1 · Mehmet');
      expect(b.events.single.data['p'], ['m1']);
    });

    test('yanlış anahtar, yabancı görev ve kurcalanmış bayt reddedilir', () async {
      final bytes = await Codec.seal(sample(), key);
      await expectLater(Codec.open(bytes, (_) => randomBytes(32)), throwsFormatException);
      await expectLater(Codec.open(bytes, (_) => null), throwsFormatException);
      final tampered = Uint8List.fromList(bytes)..[bytes.length - 1] ^= 1;
      await expectLater(Codec.open(tampered, (_) => key), throwsFormatException);
      await expectLater(Codec.open(Uint8List.fromList([1, 2, 3, 4, 5]), (_) => key),
          throwsFormatException);
    });

    test('katılım paketi anahtarı taşır; bozuk anahtar reddedilir', () async {
      final b = await Codec.open(Codec.join(sample(k: key)), (_) => null);
      expect(b.isJoin, isTrue);
      expect(b.key, key);
      expect(b.opName, 'Tatbikat');
      await expectLater(
          Codec.open(Codec.join(sample(k: [1, 2, 3])), (_) => null), throwsFormatException);
    });

    test('özet (vec) hemen doğrulanır', () {
      expect(() => intMap({'a': '5'}), throwsA(isA<TypeError>()));
      expect(intMap({'a': 5}), {'a': 5});
    });
  });

  group('QR kareleri', () {
    test('karışık sırayla ve tekrarla okunsa da birleşir; saat farkını ölçer', () {
      final data = Uint8List.fromList(randomBytes(2000));
      final frames = QrFrames(data);
      expect(frames.length, 5);
      final c = FrameCollector();
      expect(c.add('https://baska.qr', 0).ours, isFalse);
      for (final i in [3, 0, 3, 1, 4]) {
        expect(c.add(frames.frame(i, 1000), 1000).done, isNull);
      }
      expect(c.received, 4);
      // Gönderen saati 90 sn ileride.
      expect(c.add(frames.frame(2, 100000), 10000).done, data);
      expect(c.skew, 90000);
    });

    test('yeni gösterim eski parçaları karıştırmaz; aynı oturumda toplam değişemez', () {
      final first = QrFrames(Uint8List.fromList(randomBytes(900)));
      final second = QrFrames(Uint8List.fromList(randomBytes(900)));
      final c = FrameCollector()..add(first.frame(0, 0), 0);
      c.add(second.frame(0, 0), 0);
      expect(c.received, 1);
      final parts = second.frame(1, 0).split('|')..[3] = '9';
      expect(c.add(parts.join('|'), 0).ours, isFalse);
    });

    test('kare telefon ekranında rahat okunan boyutta kalır', () {
      final f = QrFrames(Uint8List.fromList(randomBytes(5000)));
      for (var i = 0; i < f.length; i++) {
        expect(f.frame(i, DateTime.now().millisecondsSinceEpoch).length, lessThan(666));
      }
    });
  });

  test('tatbikat görevi tutarlı: çelişki örneği ve içeridekiler', () {
    final now = DateTime(2026, 11, 4, 12).millisecondsSinceEpoch;
    final events = demoEvents(now)..sort();
    final s = Snapshot.fold(events);
    expect(s.active.length, 25);
    expect(s.conflicts.single.person, 'd01');
    expect(s.inside('a1').length, 5);
    expect(s.inside('a2').length, 2);
    expect(s.bad, 0);
    for (final e in events) {
      expect(describe(s, e), isNot(startsWith('Okunamayan')));
    }
  });

  test('CSV: Excel için BOM, ; ayırıcı, tırnak kaçışı ve çelişki uyarısı', () {
    final s = Snapshot.fold([
      ev('a:1', 1, K.member, const Member(id: 'm1', name: 'Ali "Kaya"; Jr').toJson()),
      ev('a:3', 3, K.area, {'id': 's1', 'n': 'A-1'}),
      mvs('e:1', 5, ['m1'], 's1', Zone.inside, src: 's1'),
      mv('a:2', 6, ['m1'], campId),
    ]);
    final csv = movesCsv(s);
    expect(csv.startsWith('﻿'), isTrue);
    expect(csv, contains('"Ali ""Kaya""; Jr"'));
    expect(statusCsv(s, 10), contains('ÇELİŞKİ: A-1 cihazına göre İÇERİDE'));
  });

  test('Türkçe arama: işaretsiz yazım da bulur', () {
    expect(trFold('Şahin IŞIK Çağrı Öz Ü'), 'sahin isik cagri oz u');
  });

  test('olay JSON gidiş-dönüşü w alanını korur', () {
    final e = Ev('x:1', 10, 'b', K.note, const {'x': 1}, w: 7);
    final back = Ev.fromJson(jsonDecode(jsonEncode(e.toJson())) as Map<String, dynamic>);
    expect([back.t, back.w], [10, 7]);
    expect(Ev('x:2', 10, 'b', K.note, const {}).toJson().containsKey('w'), isFalse);
  });
}
