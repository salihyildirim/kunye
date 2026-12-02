// Paketin gerçek Bluetooth katmanı (BleTransport) sahte yığın üzerinde: yayın
// ya da tarama tek başına düşünce Künye'nin durum yazısı, "sağlıklı" bilgisi,
// alarm gönderebilmesi ve kalıcı bildirimi buna göre değişmeli. Sahte radyolu
// testler bunu göremez (onlarda Bluetooth durumu yoktur).

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_blue_plus_platform_interface/flutter_blue_plus_platform_interface.dart';
import 'package:flutter_mesh_network/flutter_mesh_network.dart';
// Paketin iç sınıfları: uygulamada MeshNetwork bunları kendisi kurar.
// ignore: implementation_imports
import 'package:flutter_mesh_network/src/protocol/peer_token.dart';
// ignore: implementation_imports
import 'package:flutter_mesh_network/src/transport/ble_transport.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kunye/alarm/alarm.dart';
import 'package:kunye/alarm/alarm_service.dart';
import 'package:kunye/core/ids.dart';

import 'support/fake_air.dart' show until;
import 'support/fake_ble.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const ble = MethodChannel('flutter_mesh_network/ble');
  const alarm = MethodChannel('kunye/alarm');

  late FakeBle stack;
  late Directory dir;
  late AlarmKeys officer, phone;
  final notices = <Map<Object?, Object?>>[];
  final services = <AlarmService>[];

  setUp(() async {
    stack = FakeBle();
    FlutterBluePlusPlatform.instance = stack;
    notices.clear();
    messenger.setMockMethodCallHandler(ble, (call) async => call.method == 'start' ? true : null);
    messenger.setMockMethodCallHandler(alarm, (call) async {
      if (call.method == 'keepAlive') notices.add(call.arguments as Map<Object?, Object?>);
      return true;
    });
    dir = Directory.systemTemp.createTempSync('kunye_ble');
    officer = await AlarmKeys.fromOpKey(randomBytes(32));
    phone = await AlarmKeys.listener(officer.public, officer.read);
  });

  tearDown(() async {
    for (final s in services) {
      await s.configure(); // mesh kapanır, taşıyıcı durur
      s.dispose();
    }
    services.clear();
    dir.deleteSync(recursive: true);
  });

  AlarmService service() {
    final s = AlarmService(
      seenFile: File('${dir.path}/seen${services.length}.json'),
      mesh: (config) => MeshNetwork.custom(
        config: config,
        transports: [BleTransport(config, MeshCodec(config), PeerTokens(config.networkKey))],
      ),
    );
    services.add(s);
    return s;
  }

  /// Paketin yerel (Kotlin/Swift) tarafının bildirdiği yayın durumu.
  Future<void> peripheral({required bool advertising, int? error}) =>
      messenger.handlePlatformMessage(
          ble.name,
          const StandardMethodCodec().encodeMethodCall(MethodCall('onPeripheralState',
              {'advertising': advertising, 'serving': true, 'error': ?error})),
          (_) {});

  test('dinleyen telefonda yayın düşerse: "ULAŞMAZ", sağlıksız, bildirim de söyler', () async {
    final s = service();
    await s.configure(keys: phone, me: 'm1');
    await peripheral(advertising: true);
    await until(() => s.healthy && s.status == 'Dinleniyor', what: 'yayın açıldı');
    expect(notices.last['title'], 'Tahliye alarmı dinleniyor');

    await peripheral(advertising: false, error: 2); // başka uygulamalar yayın yuvalarını almış
    await until(() => !s.healthy, what: 'yayın düşünce dinleyen sağlıksız');
    expect(s.status, contains('ULAŞMAZ'));
    await until(() => notices.last['title'] == 'Bluetooth sorunu: alarm ALINAMAZ',
        what: 'kalıcı bildirim de söylemeli');
    expect(notices.last['text'], s.status);

    stack.setAdapter(on: false); // sorun sürerken sebebi değişti
    await until(() => notices.last['title'] == 'Bluetooth kapalı: alarm ALINAMAZ',
        what: 'bildirim eski sebebi söylemeye devam etmemeli');
    stack.setAdapter(on: true);

    await peripheral(advertising: true); // yeniden denendi, açıldı
    await until(() => s.healthy && notices.last['title'] == 'Tahliye alarmı dinleniyor');
  });

  test('yayını hiç yapamayan telefon: denemenin faydası yok, başka telefon önerilir', () async {
    final s = service();
    await s.configure(keys: phone, me: 'm1');
    await peripheral(advertising: false, error: 5);
    await until(() => s.status.contains('başka bir telefon kullanın'));
    expect(s.healthy, isFalse);
  });

  test('görevli cihazında tarama başlamazsa: alarm yine gönderilebilir, durum sorunu söyler',
      () async {
    stack.scanError = 'scan failed';
    final s = service();
    await s.configure(keys: officer);
    await peripheral(advertising: true);
    await until(() => s.running, what: 'yayın açık: ağ çalışıyor');
    expect(s.canSend, isTrue, reason: 'açık bağlantılardan gider; susturmak alarmı sessizce düşürürdü');
    expect(s.healthy, isFalse);
    expect(s.status, contains('yalnızca bağlı telefonlara gider'));
    await until(() => notices.last['title'] == 'Bluetooth sorunu: alarm GÖNDERİLEMEZ');
  });
}
