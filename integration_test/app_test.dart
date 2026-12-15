/// Gerçek telefonda/simülatörde uçtan uca açılış testi: Flutter motoru, eklenti
/// kaydı, `kunye/alarm` kanalı ve siren yerel kodu (Android: MainActivity.kt,
/// iOS: AppDelegate.swift) gerçekten çalışıyor mu. Bluetooth gerekmez; iOS
/// simülatöründe Bluetooth hiç yoktur, alarm ağı da bunu dürüstçe söylemelidir.
///
/// Çalıştırma: `flutter test integration_test -d CIHAZ`
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kunye/alarm/alarm.dart';
import 'package:kunye/main.dart' as entry;
import 'package:kunye/ui/scope.dart';
import 'package:stack_trace/stack_trace.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  /// pumpAndSettle saniyelik sayaçlar yüzünden hiç durulmayabilir: koşul
  /// sağlanana dek kare kare ilerle.
  Future<void> until(WidgetTester t, bool Function() ok, {int seconds = 20}) async {
    for (var i = 0; i < seconds * 10 && !ok(); i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(ok(), isTrue, reason: 'beklenen durum $seconds sn içinde gelmedi');
  }

  testWidgets('açılır; yerel alarm siren yerel koduyla çalar, ALDIM susturur', (t) async {
    await entry.main();
    await t.pump(const Duration(seconds: 1));

    unawaited(app.alarm.selfTest());
    await until(t, () => find.text('ALDIM · SUSTUR').evaluate().isNotEmpty);
    // Yerel kod yanıt verdi (ses gerçekten çıkıyor mu: true/false, ama asla asılı kalmaz).
    await until(t, () => app.alarm.sirenOk != null);
    expect(app.alarm.ringing?.test, isTrue);

    await t.tap(find.text('ALDIM · SUSTUR'));
    await until(t, () => app.alarm.ringing == null);
    await until(t, () => find.text('ALDIM · SUSTUR').evaluate().isEmpty, seconds: 5);
  });

  testWidgets('alarm ağı kurulur ya da neden kurulamadığını söyler (çökmez, asılı kalmaz)',
      (t) async {
    // Hata olursa async zincirin tamamı yazdırılır (çerçeveler dart:async'te kalmasın).
    final done = Completer<void>();
    Chain.capture(() async {
      await t.pump(const Duration(seconds: 1));
      final keys = await AlarmKeys.fromOpKey(List<int>.generate(32, (i) => i));
      await app.alarm.configure(keys: keys).timeout(const Duration(seconds: 30));
      expect(app.alarm.status, isNot(anyOf('Kapalı', 'Başlatılıyor…')));
      // Gerçek Bluetooth yığınında yayın ve tarama ayrı ayrı onaylanır (raporda görünür).
      await t.pump(const Duration(seconds: 3));
      debugPrint('ALARM DURUMU: ${app.alarm.status} · sağlıklı: ${app.alarm.healthy}');
      await app.alarm.configure().timeout(const Duration(seconds: 30));
      expect(app.alarm.status, 'Kapalı');
      expect(app.alarm.running, isFalse);
      if (!done.isCompleted) done.complete();
    }, onError: (e, chain) {
      debugPrint('ZINCIR: $e\n$chain');
      if (!done.isCompleted) done.completeError(e, chain);
    });
    await done.future;
  });
}
