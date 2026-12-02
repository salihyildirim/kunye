import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_mesh_network/flutter_mesh_network.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kunye/alarm/alarm.dart';
import 'package:kunye/alarm/alarm_service.dart';
import 'package:kunye/alarm/tone.dart';
import 'package:kunye/core/export.dart';
import 'package:kunye/core/fold.dart';
import 'package:kunye/core/ids.dart';
import 'package:kunye/core/model.dart';

import 'support/fake_air.dart';

/// Gönderilme anı verilmiş alarm (testlerde saat sabit).
AlarmMsg alarm(String id, {List<String> to = const [], bool test = false, int sent = t0}) =>
    AlarmMsg(kind: AlarmKind.alarm, id: id, to: to, test: test, site: 'A-1', by: 'A-1 · Ali', sent: sent);

AlarmMsg off(String id, {int sent = t0}) => AlarmMsg(kind: AlarmKind.off, id: id, sent: sent);

const t0 = 1762250000000; // sabit "şimdi"

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<int> opKey;
  late AlarmKeys officer; // görev anahtarı olan cihaz: imzalar
  late AlarmKeys phone; // kayıt QR'ı ile kaydolmuş ekip telefonu: yalnızca doğrular

  setUp(() async {
    opKey = randomBytes(32);
    officer = await AlarmKeys.fromOpKey(opKey);
    phone = await AlarmKeys.listener(officer.public, officer.read);
  });

  group('alarm anahtarları', () {
    test('aynı görev aynı anahtar/etiket; farklı görev farklı; görev anahtarı verilmez', () async {
      final again = await AlarmKeys.fromOpKey(opKey);
      final other = await AlarmKeys.fromOpKey(randomBytes(32));
      expect(again.public, officer.public);
      expect(again.read, officer.read);
      expect(again.tag, officer.tag);
      expect(phone.tag, officer.tag, reason: 'ekip telefonu aynı görevi tanır');
      expect(other.tag, isNot(officer.tag));
      expect(officer.read, isNot(opKey));
      expect(officer.public, isNot(opKey));
    });

    test('yalnızca görevli cihazı imzalayabilir', () async {
      expect(officer.canSign, isTrue);
      expect(phone.canSign, isFalse);
      await expectLater(AlarmWire.encode(alarm('x'), phone), throwsStateError,
          reason: 'kayıt QR\'ı olan telefon alarm üretemez');
    });
  });

  group('imzalı ve şifreli mesaj', () {
    test('alarm gider-gelir; içerik Bluetooth\'ta açık görünmez', () async {
      // Ayırt edici metinler: base64 çıktısında tesadüfen geçmesin ("A-1" geçebilir).
      const m = AlarmMsg(
        kind: AlarmKind.alarm,
        id: 'a1',
        to: ['uye-ahmet-yilmaz'],
        site: 'ENKAZ-B17',
        by: 'Guvenlik Ali Veli',
        sent: t0,
      );
      final wire = await AlarmWire.encode(m, officer);
      final back = (await AlarmWire.decode(wire, phone))!;
      expect([back.kind, back.id, back.to, back.site, back.by, back.sent],
          [AlarmKind.alarm, 'a1', ['uye-ahmet-yilmaz'], 'ENKAZ-B17', 'Guvenlik Ali Veli', t0]);
      for (final secret in ['Ali Veli', 'uye-ahmet', 'ENKAZ-B17']) {
        expect(wire, isNot(contains(secret)), reason: secret);
      }
    });

    test('kurcalanan gövde, imza ve tür reddedilir', () async {
      final wire = await AlarmWire.encode(alarm('a1'), officer);
      final p = wire.split('|');
      String join(List<String> q) => q.join('|');
      final body = base64Url.decode(p[3])..[20] ^= 1;
      expect(await AlarmWire.decode(join([p[0], p[1], p[2], base64Url.encode(body), p[4]]), phone),
          isNull, reason: 'gövde değişti');
      final sig = base64Url.decode(p[4])..[0] ^= 1;
      expect(await AlarmWire.decode(join([p[0], p[1], p[2], p[3], base64Url.encode(sig)]), phone),
          isNull, reason: 'imza değişti');
      expect(await AlarmWire.decode(join([p[0], p[1], 'o', p[3], p[4]]), phone), isNull,
          reason: 'alarm "sustur"a çevrilemez');
      expect(await AlarmWire.decode(join([p[0], p[1], 'y', p[3], '']), phone), isNull,
          reason: 'imzalı alarm imzasız yanıta çevrilip imza atlatılamaz');
    });

    test('okuma anahtarı olan (kayıt QR\'ının fotoğrafı) sahte alarm ve susturma üretemez', () async {
      // Saldırgan: okuma anahtarıyla doğru şifrelenmiş gövde + rastgele imza.
      final ack = await AlarmWire.encode(
          const AlarmMsg(kind: AlarmKind.ack, id: 'a1', me: 'm1', state: AckState.seen), phone);
      final p = ack.split('|');
      final fakeSig = base64Url.encode(randomBytes(64));
      for (final k in ['a', 'o']) {
        expect(await AlarmWire.decode([p[0], p[1], k, p[3], fakeSig].join('|'), phone), isNull);
      }
    });

    test('yanıt: ekip telefonu üretir, görevli cihazı doğrular; imza alanı dolu yanıt reddedilir',
        () async {
      final wire = await AlarmWire.encode(
          const AlarmMsg(kind: AlarmKind.ack, id: 'a1', me: 'm7', state: AckState.seen), phone);
      final back = (await AlarmWire.decode(wire, officer))!;
      expect([back.kind, back.id, back.me, back.state], [AlarmKind.ack, 'a1', 'm7', AckState.seen]);
      expect(await AlarmWire.decode('${wire}x', officer), isNull);
    });

    test('başka görevin, bozuk, yabancı ve aşırı uzun metin reddedilir; hata fırlatmaz', () async {
      final other = await AlarmKeys.fromOpKey(randomBytes(32));
      final wire = await AlarmWire.encode(alarm('a1'), other);
      expect(await AlarmWire.decode(wire, phone), isNull);
      final tagged = wire.replaceFirst(other.tag, phone.tag);
      expect(await AlarmWire.decode(tagged, phone), isNull, reason: 'etiket taklidi işe yaramaz');
      for (final junk in [
        '',
        'merhaba',
        'KNYA2|${phone.tag}|a|x|y',
        'KNYA2|${phone.tag}|a|||',
        'KNYA2|${phone.tag}|z|AAAA|',
        'KNYA2|${phone.tag}|y|${'A' * 40}|',
        'KNYA2|${phone.tag}|a|${'A' * 9000}|x',
      ]) {
        expect(await AlarmWire.decode(junk, phone), isNull, reason: junk);
      }
    });

    test('hedefleme: boş liste herkes, aksi halde yalnızca listedekiler', () {
      expect(alarm('x').targets('m9'), isTrue);
      final m = alarm('x', to: ['m1']);
      expect(m.targets('m1'), isTrue);
      expect(m.targets('m2'), isFalse);
      final r = m.reply('m1', AckState.seen);
      expect([r.kind, r.id, r.me, r.state], [AlarmKind.ack, 'x', 'm1', AckState.seen]);
    });

    test('gönderilme anı damgalanır; yanıt ve damgalı mesaj değişmez', () {
      final now = DateTime.fromMillisecondsSinceEpoch(t0 + 5);
      expect(const AlarmMsg(kind: AlarmKind.alarm, id: 'x').stamped(now).sent, t0 + 5);
      expect(alarm('x').stamped(now).sent, t0);
      expect(const AlarmMsg(kind: AlarmKind.ack, id: 'x').stamped(now).sent, 0);
    });
  });

  group('alarm kaydı (ekip telefonu)', () {
    test('kayıt QR\'ı gider-gelir; imza anahtarı ve görev kaydı içermez', () async {
      final e = Enrollment(
        opName: 'Tatbikat',
        public: officer.public,
        read: officer.read,
        roster: const [('m1', 'Ahmet Yılmaz'), ('m2', 'Şule Çağlar')],
      );
      final back = Enrollment.tryDecode(e.encode())!;
      expect(back.opName, 'Tatbikat');
      expect(back.roster.last.$2, 'Şule Çağlar');
      final keys = await back.listen('m1', 'Ahmet Yılmaz').keys();
      expect(keys.canSign, isFalse);
      expect(keys.tag, officer.tag);
    });

    test('yabancı ve bozuk QR kayıt sayılmaz', () {
      expect(Enrollment.tryDecode(Uint8List.fromList([1, 2, 3, 4, 5])), isNull);
      expect(Enrollment.tryDecode(Uint8List.fromList('KA2xxxx'.codeUnits)), isNull);
      final shortKey = Enrollment(opName: 'x', public: [1, 2, 3], read: officer.read, roster: const []);
      expect(Enrollment.tryDecode(shortKey.encode()), isNull);
    });

    test('dinleme kaydı gidiş-dönüşü; eski/bozuk kayıt cihaz ayarlarını bozmaz', () {
      final l = Listen(opName: 'Op', public: officer.public, read: officer.read, me: 'm1', meName: 'Ahmet');
      final back = Listen.tryParse(jsonDecode(jsonEncode(l.toJson())))!;
      expect([back.opName, back.me, back.meName], ['Op', 'm1', 'Ahmet']);
      expect(back.public, l.public);
      expect(Listen.tryParse({'o': 'Op', 'k': 'eski', 'm': 'm1', 'n': 'A'}), isNull);
      expect(Listen.tryParse('çöp'), isNull);
      expect(Listen.tryParse(null), isNull);
    });
  });

  group('alarm servisi (Bluetooth\'suz)', () {
    late AlarmService svc;
    late Directory dir;
    var now = t0;

    AlarmService make() => AlarmService(
          seenFile: File('${dir.path}/alarm_seen.json'),
          clock: () => DateTime.fromMillisecondsSinceEpoch(now),
        );

    Future<String> wire(AlarmMsg m) => AlarmWire.encode(m, officer);

    setUp(() async {
      now = t0;
      dir = Directory.systemTemp.createTempSync('kunye_alarm');
      svc = make();
      // Test ortamında Bluetooth yok: mesh başlamaz, ama mesaj işleme sınanabilir.
      await svc.configure(keys: phone, me: 'm1');
    });

    tearDown(() async {
      await svc.flush();
      // Gerçek MeshNetwork'ten aynı anda yalnızca bir tane olabilir: bir
      // sonraki test kurmadan önce bu tamamen kapansın.
      await svc.configure();
      svc.dispose();
      dir.deleteSync(recursive: true);
    });

    test('Bluetooth yokken durum açıkça yazılır; ekip telefonu alarm gönderemez', () {
      expect(svc.running, isFalse);
      expect(svc.canSend, isFalse);
      expect(svc.listening, isTrue, reason: 'mesh olmasa da bu telefon m1 olarak kayıtlı');
      expect(svc.status, isNot('Dinleniyor'));
    });

    test('mesh radyosuz da kurulur ama "çalışıyor" denmez; kapatma temiz', () async {
      expect(svc.configured, isTrue, reason: 'mesh kuruldu (radyo olmadan)');
      expect(svc.running, isFalse);
      await svc.configure(keys: phone, me: 'm1'); // aynı ayar: yeniden kurmaz, hata vermez
      expect(svc.configured, isTrue);
      await svc.configure();
      expect(svc.listening, isFalse);
      expect(svc.configured, isFalse);
      expect(svc.status, 'Kapalı');
    });

    test('bana gelen alarm çalar; ses çıkmazsa bu da bilinir; ALDIM susturur', () async {
      await svc.handleWire(await wire(alarm('a1', to: ['m1'])));
      expect(svc.ringing?.id, 'a1');
      expect(svc.sirenOk, isFalse, reason: 'test ortamında siren yok: "ses çıkmadı" bildirilir');
      await svc.silence();
      expect(svc.ringing, isNull);
    });

    test('başkasına giden alarm çalmaz; aynı alarm iki yoldan gelse bir kez işlenir', () async {
      await svc.handleWire(await wire(alarm('a2', to: ['m2'])));
      expect(svc.ringing, isNull);

      final w = await wire(alarm('a3'));
      await Future.wait([svc.handleWire(w), svc.handleWire(w)]); // aynı anda iki kopya
      expect(svc.ringing?.id, 'a3');
      await svc.silence(answer: false);
      await svc.handleWire(w); // mesh'ten geç gelen kopya
      expect(svc.ringing, isNull, reason: 'susturulan alarm kopyayla yeniden çalmamalı');
    });

    test('tekrar oynatma: uygulama yeniden açılsa da işlenmiş alarm bir daha çalmaz', () async {
      final w = await wire(alarm('a4'));
      await svc.handleWire(w);
      await svc.silence(answer: false);
      await svc.flush(); // kayıt diske yazılsın
      svc.dispose();
      svc = make();
      await svc.configure(keys: phone, me: 'm1');
      now += const Duration(minutes: 20).inMilliseconds;
      await svc.handleWire(w);
      expect(svc.ringing, isNull);
    });

    test('eski ya da ileri tarihli alarm çalmaz ve kullanıcıya söylenir', () async {
      final old = alarm('eski', sent: t0 - const Duration(hours: 2).inMilliseconds);
      await svc.handleWire(await wire(old));
      expect(svc.ringing, isNull);
      expect(svc.notice, contains('saati'));
      final future = alarm('ileri', sent: t0 + const Duration(hours: 2).inMilliseconds);
      await svc.handleWire(await wire(future));
      expect(svc.ringing, isNull);
      await svc.handleWire(await wire(alarm('taze', sent: t0 - 30 * 60000)));
      expect(svc.ringing?.id, 'taze', reason: 'mesh gecikmesi ve saat farkı payı içinde');
    });

    test('uzaktan sus: çalan alarmı durdurur; önce gelirse alarm hiç çalmaz', () async {
      await svc.handleWire(await wire(alarm('a5')));
      await svc.handleWire(await wire(off('baska')));
      expect(svc.ringing?.id, 'a5', reason: 'başka alarmın susturması bunu kesmez');
      await svc.handleWire(await wire(off('a5')));
      expect(svc.ringing, isNull);

      await svc.handleWire(await wire(off('a6')));
      await svc.handleWire(await wire(alarm('a6')));
      expect(svc.ringing, isNull, reason: 'iptal edilmiş alarm sonradan gelince çalmaz');
    });

    test('gerçek alarm çalarken deneme alarmı onun yerine geçmez; tersi geçer', () async {
      await svc.handleWire(await wire(alarm('gercek')));
      await svc.handleWire(await wire(alarm('deneme1', test: true)));
      expect(svc.ringing?.id, 'gercek');
      await svc.silence(answer: false);
      await svc.handleWire(await wire(alarm('deneme2', test: true)));
      await svc.handleWire(await wire(alarm('gercek2')));
      expect(svc.ringing?.id, 'gercek2');
      await svc.selfTest();
      expect(svc.ringing?.id, 'gercek2', reason: 'yerel deneme gerçek alarmı bastırmaz');
    });

    test('yanıtlar bir kez iletilir; başka görevin mesajı yok sayılır', () async {
      final acks = <AlarmMsg>[];
      svc.onAck = acks.add;
      final ack = await AlarmWire.encode(
          const AlarmMsg(kind: AlarmKind.ack, id: 'a1', me: 'm7', state: AckState.seen), phone);
      await svc.handleWire(ack);
      await svc.handleWire(ack);
      final other = await AlarmKeys.fromOpKey(randomBytes(32));
      await svc.handleWire(await AlarmWire.encode(alarm('zz'), other));
      expect(acks.single.me, 'm7');
      expect(svc.ringing, isNull);
    });

    test('gecikmeli deneme: zamanında çalar; uygulama askıdayken kaçırdıysa sonradan çalmaz', () async {
      await svc.selfTest(after: const Duration(milliseconds: 30));
      await until(() => svc.ringing != null, what: 'zamanında çalmalı');
      await svc.silence();

      await svc.selfTest(after: const Duration(milliseconds: 30));
      now += const Duration(hours: 3).inMilliseconds; // kilitli iPhone: zamanlayıcı saatler sonra işler
      await never(() => svc.ringing != null, what: 'bağlamsız deneme sireni', ms: 200);
    });

    test('durum yazısı Bluetooth\'un iki yönünü ayrı söyler; açılış anı hata sayılmaz', () {
      String s({required bool listening, BleStatus? ble, bool running = true}) =>
          AlarmService.describe(running: running, listening: listening, ble: ble);
      const ok = BleStatus(discoverable: true, discovering: true);
      const starting = BleStatus(discoverable: false, discovering: true);
      const advFail = BleStatus(discoverable: false, discovering: true, advertiseFailed: true);
      const scanFail = BleStatus(discoverable: true, discovering: false);
      const noLocation = BleStatus(discoverable: true, discovering: false, locationOff: true);

      expect(s(listening: true, ble: ok), 'Dinleniyor');
      expect(s(listening: true, ble: starting), contains('başlatılıyor'));
      expect(s(listening: true, ble: advFail), contains('ULAŞMAZ'));
      expect(s(listening: false, ble: advFail), contains('yanıtlar gelmeyebilir'));
      expect(s(listening: false, ble: scanFail), contains('yalnızca bağlı telefonlara gider'));
      expect(AlarmService.describe(running: true, listening: true, sending: true, ble: scanFail),
          contains('yalnızca bağlı telefonlara gider'),
          reason: 'görevli cihazı kendi görevine de kayıtlıysa gönderme sorunu da söylenir');
      const unsupported = BleStatus(
          discoverable: false, discovering: true, advertiseFailed: true, advertiseUnsupported: true);
      expect(s(listening: true, ble: unsupported), contains('başka bir telefon kullanın'),
          reason: 'yeniden denemek işe yaramaz: "yeniden deneniyor" yalan olur');
      expect(s(listening: true, ble: unsupported), isNot(contains('yeniden deneniyor')));
      expect(s(listening: true, ble: scanFail), contains('yanıt gitmeyebilir'));
      expect(s(listening: true, ble: noLocation), contains('Konumu açın'));
      expect(s(listening: true, ble: ok, running: false), contains('Bluetooth kapalı'));

      bool h({required bool listening, BleStatus? ble}) =>
          AlarmService.isHealthy(running: true, listening: listening, ble: ble);
      expect(h(listening: true, ble: starting), isTrue, reason: 'açılış anı yalan bildirim üretmesin');
      expect(h(listening: true, ble: advFail), isFalse);
      expect(h(listening: true, ble: scanFail), isTrue, reason: 'dinleyen için asıl olan bulunabilmek');
      expect(h(listening: false, ble: scanFail), isFalse, reason: 'gönderen bulamazsa gönderemez');
      expect(h(listening: false, ble: advFail), isTrue);
      expect(
          AlarmService.isHealthy(running: true, listening: true, sending: true, ble: scanFail), isFalse,
          reason: 'dinleyen görevli cihazı: bulamazsa alarm gönderemez');
    });

    test('bu telefonda deneme: yanıt gönderilmez, ekran DENEME der', () async {
      await svc.selfTest();
      expect(svc.ringing?.test, isTrue);
      expect(svc.ringing?.local, isTrue);
      await svc.handleWire(await wire(off('deneme')));
      expect(svc.ringing, isNotNull, reason: 'uzaktan sus yerel denemeyi kesmez');
      await svc.silence();
      expect(svc.ringing, isNull);
    });

    test('bozuk alarm kaydı dosyası servisi bozmaz', () async {
      await svc.flush();
      svc.dispose();
      File('${dir.path}/alarm_seen.json').writeAsStringSync('{bozuk');
      svc = make();
      await svc.configure(keys: phone, me: 'm1');
      await svc.handleWire(await wire(alarm('a7')));
      expect(svc.ringing?.id, 'a7');
    });
  });

  group('görevli cihazı + ekip telefonu, gerçek mesh çerçeveleriyle (sahte radyo)', () {
    late FakeAir air;
    late Directory dir;
    late AlarmService sender, listener;
    late FakeRadio senderRadio, listenerRadio;
    final acks = <AlarmMsg>[];
    var senderNow = t0, listenerNow = t0;

    AlarmMsg a(String id, {bool test = false}) => AlarmMsg(
        kind: AlarmKind.alarm, id: id, to: const ['m1'], test: test, site: 'A-1', by: 'A-1 · Ali');

    bool acked(String id, AckState s) => acks.any((k) => k.id == id && k.state == s);

    setUp(() async {
      air = FakeAir();
      acks.clear();
      senderNow = listenerNow = t0;
      dir = Directory.systemTemp.createTempSync('kunye_air');
      // Telefonun saati hem uygulamada hem mesh'te aynı kayar (gerçekteki gibi).
      sender = AlarmService(
          mesh: air.meshAt(() => Duration(milliseconds: senderNow - t0)),
          clock: () => DateTime.fromMillisecondsSinceEpoch(senderNow))
        ..onAck = acks.add;
      listener = AlarmService(
        mesh: air.meshAt(() => Duration(milliseconds: listenerNow - t0)),
        seenFile: File('${dir.path}/seen.json'),
        clock: () => DateTime.fromMillisecondsSinceEpoch(listenerNow),
      );
      await sender.configure(keys: officer);
      senderRadio = air.radios.last;
      await listener.configure(keys: phone, me: 'm1');
      listenerRadio = air.radios.last;
      await until(() => sender.canSend && listener.running, what: 'iki cihaz da hazır');
    });

    tearDown(() async {
      await listener.flush();
      sender.dispose();
      listener.dispose();
      dir.deleteSync(recursive: true);
    });

    test('alarm gider, telefon çalar; "ses çıkmadı" ve "ALDI" yanıtları görevliye döner', () async {
      expect(await sender.send(a('x1')), isTrue);
      await until(() => listener.ringing?.id == 'x1', what: 'telefon çalmalı');
      await until(() => acked('x1', AckState.failed), what: 'test ortamında siren yok');
      await listener.silence();
      await until(() => acked('x1', AckState.seen), what: '"aldı" görevliye dönmeli');
    });

    test('30 dk saat farkı: alarm yine çalar', () async {
      listenerNow = t0 - const Duration(minutes: 30).inMilliseconds;
      await sender.send(a('yakin'));
      await until(() => listener.ringing?.id == 'yakin', what: 'pencere içinde: çalmalı');
    });

    // Mesh, saati tutmayan mesajı uygulamadan önce atarsa ne telefon uyarabilir
    // ne de görevli "SAAT FARKI" görür: ikisi de mesh üzerinden gerçekten gelmeli.
    for (final (what, hours) in [
      ('2 sa ileride', 2),
      ('2 sa geride', -2),
      ('saat dilimi yanlış: 20 sa ileride', 20),
      ('saat dilimi yanlış: 20 sa geride', -20),
    ]) {
      test('telefonun saati $what: çalmaz, telefonda uyarı, görevliye "saat farkı" döner',
          () async {
        listenerNow = t0 + Duration(hours: hours).inMilliseconds;
        await sender.send(a('saat'));
        await until(() => acked('saat', AckState.clock), what: 'görevli sebebi görmeli');
        expect(listener.ringing, isNull);
        expect(listener.notice, contains('saat'));
      });
    }

    test('görevli cihazının saati yanlış: telefon reddeder, görevli "saat farkı" görür', () async {
      senderNow = t0 + const Duration(hours: 3).inMilliseconds;
      await sender.send(a('ileri'));
      await until(() => acked('ileri', AckState.clock), what: 'görevli kendi saatini sorgulamalı');
      expect(listener.ringing, isNull);
    });

    test('susturma yalnızca o alarmı keser: sürmekte olan öteki alarmla telefon çalmaya devam eder',
        () async {
      await sender.send(a('ilk'));
      await until(() => listener.ringing?.id == 'ilk');
      await sender.send(a('ikinci'));
      await until(() => listener.ringing?.id == 'ikinci');
      // Yalnızca "ikinci" susturuldu (ör. onu gönderen ikinci görevli cihazı).
      await sender.send(off('ikinci'));
      await until(() => listener.ringing?.id == 'ilk', what: '"ilk" sürüyor: telefon susmamalı');
      await listener.silence();
      await until(() => acked('ilk', AckState.seen));
      await never(() => acked('ikinci', AckState.seen), what: 'susturulan alarm "aldı" sayılmaz');
    });

    test('gerçek alarm susturulunca öne altta kalan deneme değil, sürmekte olan gerçek alarm geçer',
        () async {
      await sender.send(a('gercek1'));
      await until(() => listener.ringing?.id == 'gercek1');
      await sender.send(a('gercek2'));
      await until(() => listener.ringing?.id == 'gercek2');
      await sender.send(a('deneme', test: true));
      await until(() => acked('deneme', AckState.failed), what: 'deneme altta kaldı, yanıtlandı');
      await sender.send(off('gercek2'));
      await until(() => listener.ringing?.id == 'gercek1', what: 'gerçek alarm öne geçer');
      await sender.send(off('gercek1'));
      await until(() => listener.ringing?.id == 'deneme', what: 'susturulmamış deneme sürer');
      await sender.send(off('deneme'));
      await until(() => listener.ringing == null, what: 'hepsi susturuldu');
    });

    test('ALDIM: yerini yenisine bırakan ve gerçek alarmın altında kalan denemeyi de yanıtlar',
        () async {
      await sender.send(a('ilk'));
      await until(() => listener.ringing?.id == 'ilk');
      await sender.send(a('ikinci'));
      await until(() => listener.ringing?.id == 'ikinci', what: 'yeni alarm öne geçer');
      await sender.send(a('deneme', test: true));
      await until(() => acked('deneme', AckState.failed), what: 'altta kalan deneme de yanıtlanır');
      expect(listener.ringing?.id, 'ikinci', reason: 'deneme gerçek alarmı bastırmaz');
      await listener.silence();
      for (final id in ['ilk', 'ikinci', 'deneme']) {
        await until(() => acked(id, AckState.seen), what: '$id için "aldı"');
      }
    });

    test('Bluetooth anlık kapalıyken basılan ALDIM kuyruğa girer, açılınca görevliye gider',
        () async {
      await sender.send(a('kuyruk'));
      await until(() => listener.ringing?.id == 'kuyruk');
      listenerRadio.power(false);
      await until(() => !listener.running);
      await listener.silence();
      await never(() => acked('kuyruk', AckState.seen), what: 'radyo kapalıyken gidemez');
      listenerRadio.power(true);
      await until(() => acked('kuyruk', AckState.seen), what: 'açılınca gitmeli');
    });

    test('Bluetooth kapanıp açılınca durum yazısı ve kalıcı bildirim kendiliğinden düzelir',
        () async {
      final titles = <String>[];
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const channel = MethodChannel('kunye/alarm');
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'keepAlive') titles.add((call.arguments as Map)['title'] as String);
        return false;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      expect(listener.status, 'Dinleniyor');
      listenerRadio.power(false);
      await until(() => listener.status != 'Dinleniyor', what: 'kapalıyken "dinleniyor" yazmaz');
      await until(() => titles.lastOrNull?.contains('ALINAMAZ') ?? false,
          what: 'kilit ekranındaki bildirim de söyler');
      // Ağ, radyodan ayrı olarak birkaç sn sonra geri gelir (gerçekte reklam
      // ve tarama yeniden kurulur): yazı o an kendiliğinden düzelmeli.
      listenerRadio.power(true);
      await until(() => listener.status == 'Dinleniyor', what: 'ağ geri gelince düzelir');
      await until(() => titles.lastOrNull == 'Tahliye alarmı dinleniyor');
    });

    test('arka planda çalamayan siren, telefon açılınca yeniden denenir; gönderen "çalıyor" görür',
        () async {
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const channel = MethodChannel('kunye/alarm');
      var audible = false; // iPhone arka planda: ses oturumu açılamadı
      messenger.setMockMethodCallHandler(channel, (call) async => call.method == 'on' ? audible : null);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      await sender.send(a('arka'));
      await until(() => listener.ringing?.id == 'arka' && listener.sirenOk == false);
      await until(() => acked('arka', AckState.failed), what: 'önce "ses çıkmadı"');

      audible = true; // kişi telefonu açtı: Künye öne geldi
      await listener.resume();
      await until(() => listener.sirenOk == true, what: 'siren yeniden denenmeli');
      await until(() => acked('arka', AckState.ringing), what: 'gönderen artık "çalıyor" görür');
    });

    test('mesaj öncelikleri: alarm ve susturma en önde, "buradayım" en arkada ve kısa menzilli',
        () async {
      await sender.send(a('oncelik'));
      await until(() => listener.ringing?.id == 'oncelik');
      await listener.silence();
      await until(() => acked('oncelik', AckState.seen));
      await sender.send(off('oncelik'));
      final fromSender = senderRadio.sent.where((m) => m.hopCount == 0).toList();
      final fromListener = listenerRadio.sent.where((m) => m.hopCount == 0).toList();
      Future<AlarmKind?> kindOf(MeshMessage m, AlarmKeys k) async =>
          (await AlarmWire.decode(m.payload, k))?.kind;
      final senderKinds = <AlarmKind?>{};
      for (final m in fromSender) {
        final kind = await kindOf(m, officer);
        senderKinds.add(kind);
        if (kind == AlarmKind.alarm || kind == AlarmKind.off) {
          expect(m.priority, MessagePriority.critical, reason: '$kind en önde gitmeli');
        }
        if (kind == AlarmKind.here) expect([m.priority, m.maxHops], [MessagePriority.low, 2]);
      }
      expect(senderKinds, containsAll([AlarmKind.alarm, AlarmKind.off]));
      final kinds = <AlarmKind?>{};
      for (final m in fromListener) {
        final kind = await kindOf(m, phone);
        kinds.add(kind);
        if (kind == AlarmKind.ack) expect(m.priority, MessagePriority.high);
        if (kind == AlarmKind.here) {
          expect([m.priority, m.maxHops], [MessagePriority.low, 2]);
          expect(m.expiresAt.difference(m.createdAt), const Duration(minutes: 3));
        }
      }
      expect(kinds, containsAll([AlarmKind.ack, AlarmKind.here]));
      expect(fromSender.any((m) => m.priority == MessagePriority.critical), isTrue);
    });

    test('görevli cihazında Bluetooth kapalıyken alarm "gönderildi" sayılmaz', () async {
      senderRadio.power(false);
      await until(() => !sender.canSend);
      expect(await sender.send(a('yok')), isFalse);
      await never(() => listener.ringing != null);
    });

    test('ekip telefonu alarm ve susturma gönderemez (imza anahtarı yok)', () async {
      expect(listener.canSend, isFalse);
      expect(await listener.send(a('sahte')), isFalse);
      expect(await listener.send(off('sahte')), isFalse);
    });
  });

  group('kimin telefonu menzilde ("buradayım")', () {
    late FakeAir air;
    late Directory dir;
    final services = <AlarmService>[];
    var now = t0;

    /// Uygulama ve mesh AYNI saati kullanır (gerçek telefondaki gibi);
    /// [behind]: bu telefonun saati o kadar geride.
    AlarmService make({Duration behind = Duration.zero}) {
      DateTime clock() => DateTime.fromMillisecondsSinceEpoch(now).subtract(behind);
      final s = AlarmService(
        mesh: air.meshWith(clock),
        seenFile: File('${dir.path}/seen${services.length}.json'),
        clock: clock,
      );
      services.add(s);
      return s;
    }

    Future<(AlarmService, FakeRadio)> officerUp({String? me}) async {
      final o = make();
      await o.configure(keys: officer, me: me);
      final r = air.radios.last;
      await until(() => o.canSend, what: 'görevli hazır');
      return (o, r);
    }

    Future<(AlarmService, FakeRadio)> phoneUp(String me, {Duration behind = Duration.zero}) async {
      final p = make(behind: behind);
      await p.configure(keys: phone, me: me);
      final r = air.radios.last;
      await until(() => p.running, what: '$me dinliyor');
      return (p, r);
    }

    void advance(Duration d) => now += d.inMilliseconds;

    setUp(() {
      air = FakeAir();
      now = t0;
      dir = Directory.systemTemp.createTempSync('kunye_reach');
    });

    tearDown(() async {
      for (final s in services) {
        await s.flush();
        s.dispose();
      }
      services.clear();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      dir.deleteSync(recursive: true);
    });

    test('dinleyen telefon kendini bildirir: görevli onu menzilde görür, kaydolmayanı "duyulmadı"',
        () async {
      final (o, _) = await officerUp();
      await phoneUp('m1');
      await until(() => o.reach('m1').state == Reach.near, what: 'm1 menzilde görünmeli');
      expect(o.reach('m1').age, Duration.zero);
      expect(o.reach('m9').state, Reach.unknown, reason: 'm9 hiç duyulmadı');
    });

    test('bir süredir görülmeyen telefon önce "duyuldu, görülmüyor", sonra "duyulmuyor"; '
        'yeniden görülünce "menzilde"', () async {
      final (o, oR) = await officerUp();
      final (_, r1) = await phoneUp('m1');
      await until(() => o.reach('m1').state == Reach.near);

      advance(const Duration(minutes: 2)); // tarama 2 dk boyunca m1'i görmedi
      expect(o.reach('m1').state, Reach.heard, reason: 'az önce doğrudan duyuldu: "kayıp" değil');
      expect(o.reach('m1').age, const Duration(minutes: 2));
      advance(reachHeardWithin);
      expect(o.reach('m1').state, Reach.lost);

      air.join(oR, r1); // yeniden görüldü (yayın)
      await until(() => o.reach('m1').state == Reach.near, what: 'yeniden görülünce menzilde');
    });

    test('bağlantı ile görülme eski sinyali "şimdi" göstermez', () async {
      final (o, oR) = await officerUp();
      final (_, r1) = await phoneUp('m1');
      await until(() => o.reach('m1').state == Reach.near);
      r1.rssi = -55;
      air.join(oR, r1); // yayını ölçüldü
      await until(() => o.reach('m1').rssi == -55, what: 'ölçülen sinyal');
      advance(const Duration(minutes: 2));
      oR.sightWithoutSignal(r1); // yalnız bağlantı: telefon orada ama sinyal ölçülmedi
      await until(() => o.reach('m1').state == Reach.near, what: 'bağlantı varlık kanıtıdır');
      expect(o.reach('m1').rssi, isNull, reason: '2 dk önceki sinyal şimdiki gibi yazılmasın');
    });

    test('saati geride telefon aktarmayla duyulunca "kayıp" görünmez', () async {
      final (o, oR) = await officerUp();
      await phoneUp('m1');
      final (p2, r2) = await phoneUp('m2', behind: const Duration(minutes: 10));
      await until(() => o.reach('m2').state == Reach.near);

      air.cut(oR, r2); // m2 derine indi: yalnız m1'i duyuyor
      advance(const Duration(minutes: 2));
      await p2.announce();
      await until(() => o.reach('m2').state == Reach.relay,
          what: 'gönderme anı m2\'nin saatiyle değil, kalan ömürden bulunmalı');
      expect(o.reach('m2').age! < const Duration(minutes: 1), isTrue);
    });

    test('kendi görevine de kayıtlı görevli cihazı açılınca sorar: dinleyenleri hemen öğrenir',
        () async {
      await phoneUp('m1');
      advance(const Duration(minutes: 11)); // m1'in ilk "buradayım"ı mesh'te çoktan süresi doldu
      final (o, _) = await officerUp(me: 'm0');
      await until(() => o.reach('m1').state == Reach.near, what: '"kim dinliyor?" yanıtlanmalı');
    });

    test('görevliyi doğrudan duymayan telefon aktarmayla duyulur; görülünce "menzilde"', () async {
      final (o, oR) = await officerUp();
      await phoneUp('m1');
      final (p2, r2) = await phoneUp('m2');
      await until(() => o.reach('m2').state == Reach.near);

      air.cut(oR, r2); // m2 derine indi: yalnız m1'i duyuyor
      advance(const Duration(minutes: 2));
      await p2.announce();
      await until(() => o.reach('m2').state == Reach.relay, what: 'm1 üzerinden duyulmalı');

      air.join(oR, r2);
      await until(() => o.reach('m2').state == Reach.near);
    });

    test('görevli sonradan açılırsa sorar; eski bildirimi kaçırmış olsa da dinleyeni öğrenir',
        () async {
      await phoneUp('m1');
      advance(const Duration(minutes: 11)); // m1'in ilk "buradayım"ı mesh'te çoktan süresi doldu
      final (o, _) = await officerUp();
      await until(() => o.reach('m1').state == Reach.near, what: '"kim dinliyor?" yanıtlanmalı');
    });

    test('başka görevin telefonu bu görevin listesine girmez', () async {
      final (o, _) = await officerUp();
      final stranger = make();
      final otherOp = await AlarmKeys.fromOpKey(randomBytes(32));
      await stranger.configure(keys: await AlarmKeys.listener(otherOp.public, otherOp.read), me: 'm1');
      await until(() => stranger.running);
      await never(() => o.reach('m1').state != Reach.unknown, what: 'yabancı görev duyulmamalı');
    });
  });

  group('tahliye sesi (INSARAG: 1\'er sn 3 kısa)', () {
    const rate = 8000;
    final wav = evacuationWav(rate: rate);
    final bytes = ByteData.sublistView(wav);

    test('WAV başlığı ve süre', () {
      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
      expect(bytes.getUint32(24, Endian.little), rate);
      final samples = (wav.length - 44) ~/ 2;
      expect(samples, evacPattern.reduce((a, b) => a + b) * rate ~/ 1000);
    });

    test('ses bölümleri gür, aralar sessiz, başlangıçta tık yok', () {
      double rms(int fromMs, int toMs) {
        var sum = 0.0;
        final a = fromMs * rate ~/ 1000, b = toMs * rate ~/ 1000;
        for (var i = a; i < b; i++) {
          final v = bytes.getInt16(44 + i * 2, Endian.little) / 32768;
          sum += v * v;
        }
        return sum / (b - a);
      }

      var at = 0;
      for (var i = 0; i < evacPattern.length; i++) {
        final end = at + evacPattern[i];
        if (i.isEven) {
          expect(rms(at + 100, end - 100), greaterThan(0.2), reason: 'ses $i');
          expect(bytes.getInt16(44 + at * rate ~/ 1000 * 2, Endian.little).abs(), lessThan(200),
              reason: 'yumuşak başlangıç');
        } else {
          expect(rms(at, end), 0, reason: 'ara $i');
        }
        at = end;
      }
      expect(evacPattern.where((ms) => ms == 1000).length, 3, reason: '1\'er saniyelik 3 sinyal');
    });
  });

  group('alarm kaydı (olay)', () {
    Ev ev(String id, int t, String k, Map<String, dynamic> d) => Ev(id, t, 'A-1 · Ali', k, d);

    test('en iyi yanıt korunur; sayım başlangıcından sonraki son alarm bulunur', () {
      final s = Snapshot.fold([
        ev('a:1', 1, K.member, const Member(id: 'm1', name: 'Ahmet Yılmaz').toJson()),
        ev('a:2', 2, K.area, {'id': 's1', 'n': 'A-1'}),
        ev('a:3', 5, K.alarm, {'id': 'x1', 'a': 's1', 'p': ['m1']}),
        ev('a:4', 6, K.rollCall, {'id': 'r1', 'a': 's1', 'ev': true, 'p': ['m1']}),
        ev('a:5', 7, K.alarm, {'id': 'x2', 'a': 's1', 'p': ['m1']}),
        ev('a:6', 8, K.alarmAck, {'id': 'x2', 'p': 'm1', 'st': 'seen'}),
        ev('a:7', 9, K.alarmAck, {'id': 'x2', 'p': 'm1', 'st': 'ringing'}), // geç gelen
      ]);
      final rc = s.rollCalls['r1']!;
      final last = s.alarmByPerson('s1', since: rc.start)['m1']!;
      expect(last.id, 'x2', reason: 'sayımdan önceki x1 sayılmaz');
      expect(last.acks['m1']!.$1, AckState.seen, reason: '"aldı" sonradan "çalıyor"a düşmez');
      expect(describe(s, s.alarms['x2']!.ev), contains('TELEFON ALARMI'));
    });

    test('karışık: önce herkese, sonra tek kişiye — kimsenin "aldım"ı kaybolmaz', () {
      final s = Snapshot.fold([
        for (final (i, m) in ['m1', 'm2', 'm3'].indexed)
          ev('a:${i + 1}', i + 1, K.member, Member(id: m, name: 'Kişi $m').toJson()),
        ev('a:4', 4, K.area, {'id': 's1', 'n': 'A-1'}),
        ev('a:5', 5, K.alarm, {'id': 'hepsi', 'a': 's1', 'p': ['m1', 'm2', 'm3']}),
        ev('a:6', 6, K.alarmAck, {'id': 'hepsi', 'p': 'm1', 'st': 'seen'}),
        ev('a:7', 7, K.alarmAck, {'id': 'hepsi', 'p': 'm2', 'st': 'ringing'}),
        ev('a:8', 8, K.alarm, {'id': 'tek', 'a': 's1', 'p': ['m2']}),
        ev('a:9', 9, K.alarm, {'id': 'baska-enkaz', 'a': 's2', 'p': ['m1']}),
      ]);
      final by = s.alarmByPerson('s1');
      expect(by['m1']!.id, 'hepsi', reason: 'tek kişilik alarm m1\'in "aldım"ını gölgelemez');
      expect(by['m1']!.acks['m1']!.$1, AckState.seen);
      expect(by['m2']!.id, 'tek', reason: 'm2 kendisine giden son alarmla okunur');
      expect(by['m3']!.id, 'hepsi');
      // Yoklama ekranındaki "Yanıtsızlara telefon alarmı" ile aynı kural.
      final quiet = [
        for (final p in ['m1', 'm2', 'm3'])
          if (by[p]?.acks[p]?.$1 != AckState.seen) p,
      ];
      expect(quiet, ['m2', 'm3'], reason: '"aldım" diyen yeniden çaldırılmaz');
      expect(s.alarmByPerson('s1', since: s.alarms['tek']!.ev).keys, ['m2']);
    });

    test('uzaktan susturma: eski (tek) ve yeni (liste) kayıt; ikinci susturma ilkini ezmez', () {
      final s = Snapshot.fold([
        ev('a:1', 1, K.area, {'id': 's1', 'n': 'A-1'}),
        ev('a:2', 2, K.alarm, {'id': 'x1', 'a': 's1', 'p': ['m1']}),
        ev('a:3', 3, K.alarm, {'id': 'x2', 'a': 's1', 'p': ['m2']}),
        ev('a:4', 4, K.alarm, {'id': 'x3', 'a': 's1', 'p': ['m3']}),
        ev('a:5', 5, K.alarmOff, {'id': 'x1', 'a': 's1'}),
        ev('a:6', 6, K.alarmOff, {'ids': ['x1', 'x2'], 'a': 's1'}),
      ]);
      expect(s.alarms['x1']!.off!.id, 'a:5');
      expect(s.alarms['x2']!.off!.id, 'a:6');
      expect(s.alarms['x3']!.off, isNull);
      expect(s.bad, 0);
      expect(describe(s, s.alarms['x2']!.off!), contains('(2 alarm)'));
      expect(describe(s, s.alarms['x1']!.off!), isNot(contains('alarm)')));
    });

    test('"saati yanlış" yanıtı sonradan gelen "aldı"yı silmez, tersi de geçerli', () {
      final s = Snapshot.fold([
        ev('a:1', 1, K.member, const Member(id: 'm1', name: 'Ahmet Yılmaz').toJson()),
        ev('a:2', 2, K.area, {'id': 's1', 'n': 'A-1'}),
        ev('a:3', 5, K.alarm, {'id': 'x1', 'a': 's1', 'p': ['m1']}),
        ev('a:4', 6, K.alarmAck, {'id': 'x1', 'p': 'm1', 'st': 'seen'}),
        ev('a:5', 7, K.alarmAck, {'id': 'x1', 'p': 'm1', 'st': 'clock'}),
        ev('a:6', 8, K.alarmOff, {'id': 'x1', 'a': 's1'}),
      ]);
      expect(s.alarms['x1']!.acks['m1']!.$1, AckState.seen);
      expect(s.bad, 0, reason: 'susturma olayı kaydı bozmaz');
      expect(describe(s, Ev('a:6', 8, 'x', K.alarmOff, {'id': 'x1', 'a': 's1'})),
          contains('SUSTURULDU'));
      expect(AckState.values.first, AckState.clock, reason: 'en düşük dereceli yanıt');
    });

    test('bulma sinyalinin "ALDIM"ı tahliye alarmının yanıtı sayılmaz', () {
      final s = Snapshot.fold([
        ev('a:1', 1, K.member, const Member(id: 'm1', name: 'Ahmet Yılmaz').toJson()),
        ev('a:2', 2, K.area, {'id': 's1', 'n': 'A-1'}),
        ev('a:3', 5, K.alarm, {'id': 'tahliye', 'a': 's1', 'p': ['m1']}), // yanıt gelmedi
        ev('a:4', 6, K.alarm, {'id': 'bul', 'a': 's1', 'p': ['m1'], 't': true, 'f': true}),
        ev('a:5', 7, K.alarmAck, {'id': 'bul', 'p': 'm1', 'st': 'seen'}),
      ]);
      expect(s.alarms['bul']!.find, isTrue);
      final by = s.alarmByPerson('s1');
      expect(by['m1']!.id, 'tahliye', reason: '"SİZİ ARIYORLAR"a basılan ALDIM tahliye emri değil');
      expect(by['m1']!.acks['m1'], isNull, reason: 'm1 "Yanıtsızlara telefon alarmı"nda kalır');
    });

    test('gönderilemeyen alarm geri alınınca kayıtta alarm olarak görünmez', () {
      final s = Snapshot.fold([
        ev('a:1', 1, K.area, {'id': 's1', 'n': 'A-1'}),
        ev('a:2', 2, K.alarm, {'id': 'x1', 'a': 's1', 'p': <String>[]}),
        ev('a:3', 3, K.undo, {'e': 'a:2'}),
      ]);
      expect(s.alarms, isEmpty);
      expect(s.alarmByPerson('s1'), isEmpty);
    });
  });
}
