// Uçtan uca telefon alarmı: gerçek uygulama durumu (AppState), gerçek görev
// kaydı ve kayıt QR'ı, gerçek şifreli mesh çerçeveleri; yalnızca Bluetooth
// yerine sahte radyo. Bir görevli cihazı (A-1 enkaz güvenlik) ve kayıt QR'ıyla
// kaydolmuş ekip telefonları aynı süreçte konuşur.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kunye/core/app_state.dart';
import 'package:kunye/core/fold.dart';
import 'package:kunye/core/model.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import 'support/fake_air.dart';
import 'support/fake_ble.dart';

class _Paths extends PathProviderPlatform {
  _Paths(this.dir);

  final String dir;

  @override
  Future<String?> getApplicationSupportPath() async => dir;

  @override
  Future<String?> getTemporaryPath() async => dir;
}

/// Örnek görevde A-1'de içeride olanlar: Ahmet, Fatma, Emre.
const ahmet = 'd00', fatma = 'd03', emre = 'd04';
const site = 'a1';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(FakeBle.install); // gerçek telefondaki gibi: Bluetooth açık, durum akışı canlı

  late FakeAir air;
  late Directory root;
  final apps = <AppState>[];

  setUp(() {
    air = FakeAir();
    root = Directory.systemTemp.createTempSync('kunye_e2e');
  });

  tearDown(() async {
    for (final a in apps) {
      await a.alarm.flush();
      a.alarm.dispose();
      a.store?.dispose();
    }
    apps.clear();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    try {
      root.deleteSync(recursive: true);
    } catch (_) {}
  });

  /// Bir cihaz: kendi klasörü, kendi uygulama durumu, ortak sahte hava.
  Future<(AppState, FakeRadio)> device(String name, Future<void> Function(AppState) setup) async {
    final dir = Directory('${root.path}/$name')..createSync(recursive: true);
    PathProviderPlatform.instance = _Paths(dir.path);
    final a = await AppState.load(mesh: air.mesh);
    apps.add(a);
    final before = {...air.radios};
    await setup(a);
    await until(() => a.alarm.running, what: '$name Bluetooth ağı');
    return (a, air.radios.firstWhere((r) => !before.contains(r)));
  }

  /// A-1 enkaz güvenlik cihazı: örnek görev, alarm gönderir.
  Future<(AppState, FakeRadio)> officer([String name = 'gorevli']) => device(name, (a) async {
        await a.setUserRole('Ali', Role.enkaz);
        await a.createDemo();
        await a.setUserRole('Ali', Role.enkaz, site: site);
        await until(() => a.alarm.canSend, what: 'görevli alarm gönderebilmeli');
      });

  /// Kayıt QR'ıyla kaydolmuş ekip telefonu (görev kaydı yok, yalnızca dinler).
  Future<(AppState, FakeRadio)> phone(AppState o, String member) async {
    final e = await o.enrollment();
    final name = o.store!.snap.nameOf(member);
    return device('tel-$member', (a) async {
      await a.setUserRole(name, Role.izleyici);
      await a.enroll(e, member, name);
      await until(() => a.alarm.listening, what: '$name dinlemeli');
    });
  }

  Snapshot snap(AppState o) => o.store!.snap;

  /// Görevlinin kaydında [member]'ın, ona giden son alarma yanıtı.
  AckState? ackOf(AppState o, String member) =>
      snap(o).alarmByPerson(site)[member]?.acks[member]?.$1;

  AlarmInfo newest(AppState o) =>
      snap(o).alarms.values.reduce((a, b) => a.ev.compareTo(b.ev) > 0 ? a : b);

  test('tek kişiye alarm: yalnız o telefon çalar, yanıtı görev kaydına düşer', () async {
    final (o, _) = await officer();
    final (p1, _) = await phone(o, ahmet);
    final (p2, _) = await phone(o, fatma);
    final (p3, _) = await phone(o, emre);

    expect(await o.sendAlarm(site, [ahmet]), isNull);
    await until(() => p1.alarm.ringing != null, what: 'Ahmet\'in telefonu çalmalı');
    await never(() => p2.alarm.ringing != null || p3.alarm.ringing != null,
        what: 'başkasının telefonu çalmamalı');
    expect(p1.alarm.ringing!.site, 'A-1');
    expect(p1.alarm.ringing!.test, isFalse);

    await until(() => ackOf(o, ahmet) == AckState.failed, what: '"ses çıkmadı" (testte siren yok)');
    await p1.alarm.silence();
    await until(() => ackOf(o, ahmet) == AckState.seen, what: '"aldı" kayda geçmeli');
    expect(ackOf(o, fatma), isNull);
    expect(snap(o).alarms, hasLength(1));
  });

  test('toplu alarm: hepsi çalar, her yanıt ayrı ayrı kayda geçer', () async {
    final (o, _) = await officer();
    final phones = [
      for (final m in [ahmet, fatma, emre]) (await phone(o, m)).$1,
    ];
    expect(await o.sendAlarm(site, [ahmet, fatma, emre]), isNull);
    for (final p in phones) {
      await until(() => p.alarm.ringing != null);
    }
    await phones[0].alarm.silence();
    await phones[2].alarm.silence();
    await until(() => ackOf(o, ahmet) == AckState.seen && ackOf(o, emre) == AckState.seen);
    expect(ackOf(o, fatma), AckState.failed, reason: 'Fatma henüz "aldım" demedi');
  });

  test('karışık: herkese, sonra tek kişiye — "aldım"lar kaybolmaz, yanıtsızlar doğru', () async {
    final (o, _) = await officer();
    final (p1, _) = await phone(o, ahmet);
    final (p2, _) = await phone(o, fatma);
    final (p3, _) = await phone(o, emre);

    await o.sendAlarm(site, [ahmet, fatma, emre]);
    final all = newest(o).id;
    for (final p in [p1, p2, p3]) {
      await until(() => p.alarm.ringing != null);
    }
    await p1.alarm.silence();
    await until(() => ackOf(o, ahmet) == AckState.seen);

    // Fatma'ya tek kişilik alarm (o hâlâ ilkiyle çalıyor).
    await o.sendAlarm(site, [fatma]);
    final single = newest(o).id;
    await until(() => p2.alarm.ringing?.id == single);
    await p2.alarm.silence();
    await until(() => ackOf(o, fatma) == AckState.seen);

    final by = snap(o).alarmByPerson(site);
    expect(by[ahmet]!.id, all, reason: 'Ahmet\'in "aldım"ı tek kişilik alarmla kaybolmaz');
    expect(by[fatma]!.id, single);
    expect(snap(o).alarms[all]!.acks[fatma]!.$1, AckState.seen,
        reason: 'Fatma\'nın ALDIM\'ı yerini yenisine bırakan ilk alarmı da yanıtladı');
    final quiet = [
      for (final p in [ahmet, fatma, emre])
        if (by[p]?.acks[p]?.$1 != AckState.seen) p,
    ];
    expect(quiet, [emre], reason: 'yalnızca "aldım" demeyen yeniden çaldırılır');
  });

  test('uzaktan sustur: tek kişilik ve toplu alarmların hepsi susar; kayda tek satır', () async {
    final (o, _) = await officer();
    final (p1, _) = await phone(o, ahmet);
    final (p2, _) = await phone(o, fatma);
    final (p3, _) = await phone(o, emre);

    await o.sendAlarm(site, [ahmet, fatma], test: true);
    await o.sendAlarm(site, [emre]);
    for (final p in [p1, p2, p3]) {
      await until(() => p.alarm.ringing != null);
    }
    expect(o.liveAlarms(site), hasLength(2));

    expect(await o.silenceAlarms(site), isNull);
    for (final p in [p1, p2, p3]) {
      await until(() => p.alarm.ringing == null, what: 'uzaktan susmalı');
    }
    final logged = o.store!.events.where((e) => e.kind == K.alarmOff).toList();
    expect(logged, hasLength(1), reason: 'iki alarm, tek kayıt satırı');
    expect((logged.single.data['ids'] as List), hasLength(2));
    expect(o.liveAlarms(site), isEmpty);
    expect(await o.silenceAlarms(site), 'Susturulacak alarm yok');
    await never(() => ackOf(o, emre) == AckState.seen, what: 'uzaktan susan "aldı" demez');
  });

  test('menzil dışındaki telefon menzile girince alarmı alır; yanıtı da döner', () async {
    final (o, oRadio) = await officer();
    final (p1, _) = await phone(o, ahmet);
    final (p3, r3) = await phone(o, emre);
    air.isolate(r3);

    await o.sendAlarm(site, [ahmet, emre]);
    await until(() => p1.alarm.ringing != null);
    await never(() => p3.alarm.ringing != null, what: 'menzil dışında');

    air.join(r3, oRadio);
    await until(() => p3.alarm.ringing != null, what: 'menzile girince çalmalı', ms: 6000);
    await p3.alarm.silence();
    await until(() => ackOf(o, emre) == AckState.seen);
  });

  test('aradaki telefon iletir: görevliyi duymayan telefona ulaşır, "aldı" geri gelir', () async {
    final (o, oRadio) = await officer();
    final (p1, _) = await phone(o, ahmet);
    final (p3, r3) = await phone(o, emre);
    air.cut(oRadio, r3); // Emre derinde: yalnız Ahmet'in telefonunu duyuyor

    await o.sendAlarm(site, [emre]);
    await until(() => p3.alarm.ringing != null, what: 'Ahmet\'in telefonu iletmeli');
    await never(() => p1.alarm.ringing != null, what: 'ileten telefon çalmaz');
    await p3.alarm.silence();
    await until(() => ackOf(o, emre) == AckState.seen, what: 'yanıt da Ahmet üzerinden dönmeli');
  });

  test('Bluetooth\'u kapalı telefon açınca alır', () async {
    final (o, _) = await officer();
    final (p2, r2) = await phone(o, fatma);
    r2.power(false);
    await until(() => !p2.alarm.running);

    await o.sendAlarm(site, [fatma]);
    await never(() => p2.alarm.ringing != null);
    r2.power(true);
    await until(() => p2.alarm.ringing != null, what: 'Bluetooth açılınca çalmalı', ms: 6000);
  });

  test('kayıtsız telefon ve başka göreve kayıtlı telefon çalmaz', () async {
    final (o, _) = await officer();
    final (other, _) = await officer('baska-gorev');
    final (foreign, _) = await phone(other, ahmet); // aynı kişi kimliği, başka görev
    final (mine, _) = await phone(o, ahmet);

    await o.sendAlarm(site, [ahmet]);
    await until(() => mine.alarm.ringing != null);
    await never(() => foreign.alarm.ringing != null, what: 'başka görevin anahtarı okuyamaz');
    expect(other.store!.snap.alarms, isEmpty, reason: 'öteki görevin kaydına hiçbir şey düşmez');
  });

  test('deneme gerçeği bastırmaz; arka arkaya 5 alarmda ALDIM hepsini yanıtlar', () async {
    final (o, _) = await officer();
    final (p1, _) = await phone(o, ahmet);

    await o.sendAlarm(site, [ahmet]);
    final real = newest(o).id;
    await until(() => p1.alarm.ringing?.id == real);
    await o.sendAlarm(site, [ahmet], test: true);
    final drill = newest(o).id;
    await until(() => snap(o).alarms[drill]!.acks[ahmet] != null, what: 'deneme de yanıtlanır');
    expect(p1.alarm.ringing!.id, real, reason: 'deneme gerçek alarmın yerine geçmez');

    final burst = <String>[];
    for (var i = 0; i < 5; i++) {
      await o.sendAlarm(site, [ahmet]);
      burst.add(newest(o).id);
    }
    await until(() => p1.alarm.ringing?.id == burst.last, what: 'en son alarm gösterilir');
    await p1.alarm.silence();
    for (final id in [real, drill, ...burst]) {
      await until(() => snap(o).alarms[id]!.acks[ahmet]?.$1 == AckState.seen,
          what: '$id "aldı" olmalı');
    }
    expect(ackOf(o, ahmet), AckState.seen);
  });

  test('boş hedef reddedilir; Bluetooth kapalıyken alarm kayıtta "gönderildi" görünmez', () async {
    final (o, oRadio) = await officer();
    final (p1, _) = await phone(o, ahmet);

    expect(await o.sendAlarm(site, const []), 'Alarm için kimse seçilmedi');
    await never(() => p1.alarm.ringing != null, what: 'boş liste "herkes" demek: kimse çalmamalı');

    oRadio.power(false);
    await until(() => !o.alarm.canSend);
    expect(await o.sendAlarm(site, [ahmet]), startsWith('Telefon alarmı çalışmıyor'));
    expect(snap(o).alarms, isEmpty, reason: 'gitmeyen alarm kayıtta yok');
    expect(await o.silenceAlarms(site), 'Susturulacak alarm yok');
  });

  test('iki görevli cihazı: her biri yalnızca kendi alarmının yanıtını kaydeder', () async {
    final (o1, _) = await officer();
    final (o2, _) = await device('yonetim', (a) async {
      await a.setUserRole('Selin', Role.yonetim);
      await a.receive(o1.joinPacket(), fromQr: true); // yüz yüze katılım
      await until(() => a.alarm.canSend);
    });
    final (p1, _) = await phone(o1, ahmet);

    await o1.sendAlarm(site, [ahmet]);
    final first = newest(o1).id;
    await until(() => p1.alarm.ringing?.id == first);
    await o2.sendAlarm(site, [ahmet]);
    final second = newest(o2).id;
    await until(() => p1.alarm.ringing?.id == second);
    await p1.alarm.silence();

    await until(() => snap(o1).alarms[first]!.acks[ahmet]?.$1 == AckState.seen);
    await until(() => snap(o2).alarms[second]!.acks[ahmet]?.$1 == AckState.seen);
    expect(snap(o1).alarms.containsKey(second), isFalse);
    expect(snap(o2).alarms.containsKey(first), isFalse);
  });

  test('kaydı kaldırılan telefon artık çalmaz; uygulama yeniden açılınca dinlemeye devam eder',
      () async {
    final (o, _) = await officer();
    final (p1, _) = await phone(o, ahmet);
    final (p2, _) = await phone(o, fatma);

    await p1.unenroll();
    await until(() => !p1.alarm.listening, what: 'kayıt kalkınca dinleme durmalı');

    // Fatma'nın uygulaması kapanıp açılıyor: kayıt diskten okunur, dinleme sürer.
    final dir = p2.root.parent.path;
    p2.alarm.dispose();
    apps.remove(p2);
    PathProviderPlatform.instance = _Paths(dir);
    final again = await AppState.load(mesh: air.mesh);
    apps.add(again);
    await until(() => again.alarm.listening && again.alarm.running, what: 'yeniden dinlemeli');

    await o.sendAlarm(site, [ahmet, fatma]);
    await until(() => again.alarm.ringing != null);
    await never(() => p1.alarm.ringing != null, what: 'kaydı kaldırılan çalmaz');
  });
}
