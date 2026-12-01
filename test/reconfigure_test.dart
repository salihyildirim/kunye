// Alarmın yeniden kurulması, gerçek telefondaki gibi açık bir Bluetooth
// durum akışı altında: rol değişimi, telefonu kaydetme, görev kapatma,
// alarmı kapatıp açma hiçbiri takılmamalı. (Emülatörde bulunan hata: durum
// akışının iptali Bluetooth durumu değişene dek bitmiyor, alarm ilk
// kurulumunda donup kalıyordu.)

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kunye/alarm/alarm.dart';
import 'package:kunye/alarm/alarm_service.dart';
import 'package:kunye/core/app_state.dart';
import 'package:kunye/core/ids.dart';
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

const _limit = Duration(seconds: 5);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(FakeBle.install);

  test('servis: görevli → kendini de kaydeden → yalnız dinleyen → kapalı, hiçbiri takılmaz',
      () async {
    final air = FakeAir();
    final svc = AlarmService(mesh: air.mesh);
    addTearDown(svc.dispose);
    final keys = await AlarmKeys.fromOpKey(randomBytes(32));
    final listen = await AlarmKeys.listener(keys.public, keys.read);

    await svc.configure(keys: keys).timeout(_limit);
    expect([svc.canSend, svc.listening, svc.status], [true, false, 'Dinleniyor']);
    await svc.configure(keys: keys, me: 'm1').timeout(_limit);
    expect([svc.canSend, svc.listening], [true, true]);
    await svc.configure(keys: listen, me: 'm1').timeout(_limit);
    expect([svc.canSend, svc.listening], [false, true]);
    await svc.configure().timeout(_limit);
    expect([svc.running, svc.listening, svc.status], [false, false, 'Kapalı']);
    await svc.configure(keys: keys).timeout(_limit);
    expect(svc.canSend, isTrue, reason: 'kapatılıp yeniden açılabilir');
    expect(air.radios, hasLength(1), reason: 'eski mesh\'ler kapandı, yalnız güncel kaldı');
  });

  test('uygulama: alarmı kapat-aç, telefonu kaydet, görevi kapat — her adım gerçekleşir', () async {
    final air = FakeAir();
    final dir = Directory.systemTemp.createTempSync('kunye_reconf');
    addTearDown(() {
      try {
        dir.deleteSync(recursive: true);
      } catch (_) {}
    });
    PathProviderPlatform.instance = _Paths(dir.path);
    final app = await AppState.load(mesh: air.mesh);
    addTearDown(app.alarm.dispose);
    await app.setUserRole('Ali', Role.enkaz);
    await app.createDemo();
    await until(() => app.alarm.canSend, what: 'görevli');

    await app.setAlarmOn(false);
    await until(() => app.alarm.status == 'Kapalı' && !app.alarm.running,
        what: 'alarm kapatılınca Bluetooth ağı da kapanmalı');
    await app.setAlarmOn(true);
    await until(() => app.alarm.canSend, what: 'yeniden açılmalı');

    // Görevli cihazı kendini de alarm için kaydediyor (aynı görev).
    final e = await app.enrollment();
    await app.enroll(e, 'd00', 'Ahmet Yılmaz');
    await until(() => app.alarm.listening && app.alarm.canSend, what: 'hem gönderir hem dinler');

    // Görev kapanınca yalnızca dinler (kayıt QR'ı anahtarıyla).
    await app.closeOp();
    await until(() => app.alarm.listening && !app.alarm.canSend, what: 'yalnız dinler');

    await app.unenroll();
    await until(() => !app.alarm.listening && app.alarm.status == 'Kapalı', what: 'tamamen kapalı');
  });
}
