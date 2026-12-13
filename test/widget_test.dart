// Ekranların kendisi: gerçek uygulama, örnek (tatbikat) görev, gerçek dosya
// kaydı. Saha akışları uçtan uca: enkaz panosu, ÇIKTI + geri al, TAHLİYE,
// yönetimde arama ve tim seçimi, çelişkide teyit penceresi, alarm ekranı.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kunye/core/app_state.dart';
import 'package:kunye/core/model.dart';
import 'package:kunye/main.dart';
import 'package:kunye/ui/log_page.dart';
import 'package:kunye/ui/person_page.dart';
import 'package:kunye/ui/registry_page.dart';
import 'package:kunye/ui/scope.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _Paths extends PathProviderPlatform {
  _Paths(this.dir);

  final String dir;

  @override
  Future<String?> getApplicationSupportPath() async => dir;

  @override
  Future<String?> getTemporaryPath() async => dir;
}

/// Dosya G/Ç'si sahte saatte ilerlemez: her kayıt birkaç zincirli dosya işlemi
/// (aç, yaz, flush, kapat) olduğundan gerçek zamanla sahte saati sırayla ilerlet.
Future<void> settle(WidgetTester t, {int rounds = 40}) async {
  for (var i = 0; i < rounds; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
    await t.pump(const Duration(milliseconds: 50));
  }
}

/// Koşul sağlanana kadar gerçek zamanı ve sahte saati ilerlet (makinenin
/// hızından bağımsız; en fazla ~[max] tur).
Future<void> until(WidgetTester t, bool Function() ok, {int max = 300}) async {
  for (var i = 0; i < max && !ok(); i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
    await t.pump(const Duration(milliseconds: 50));
  }
  expect(ok(), isTrue, reason: 'beklenen durum oluşmadı');
}

/// Liste yalnızca görünen kartları kurar: hedefi bul, görünür alanın üstüne getir.
Future<Finder> reveal(WidgetTester t, Finder f) async {
  await t.scrollUntilVisible(f, 250, scrollable: find.byType(Scrollable).first);
  await t.ensureVisible(f);
  await t.pump();
  return f;
}

/// Ortalama bir telefon (Pixel 6) ve örnek görevle uygulamayı açar.
Future<void> boot(WidgetTester t, Role role, {String? site}) async {
  final dir = Directory.systemTemp.createTempSync('kunye_w');
  addTearDown(() {
    try {
      dir.deleteSync(recursive: true);
    } catch (_) {}
  });
  PathProviderPlatform.instance = _Paths(dir.path);
  t.view
    ..physicalSize = const Size(1080, 2400)
    ..devicePixelRatio = 2.625;
  addTearDown(t.view.reset);
  await t.runAsync(() async {
    app = await AppState.load();
    await app.setAlarmOn(false); // test ortamında Bluetooth yok
    await app.setUserRole('Deneme', role);
    await app.createDemo();
    if (site != null) await app.setUserRole('Deneme', role, site: site);
  });
  await t.pumpWidget(const KunyeApp());
  await settle(t);
}

void main() {
  testWidgets('enkaz panosu: sayılar, süre aşımı ve çelişki görünür', (t) async {
    await boot(t, Role.enkaz, site: 'a1');
    expect(find.text('A-1 · Cumhuriyet Mh. 5 katlı'), findsWidgets);
    final s = app.store!.snap;
    expect(s.inside('a1').length, 5);
    expect(find.textContaining('SÜRE AŞILDI'), findsWidgets);
    expect(find.textContaining('ÇELİŞKİ: Mehmet K.'), findsOneWidget);
  });

  testWidgets('ÇIKTI: kişi dışarı geçer, geri al sahadaki dille yazar', (t) async {
    await boot(t, Role.enkaz, site: 'a1');
    final first = app.store!.snap.inside('a1').first; // en uzun süredir içerideki
    await t.tap(await reveal(t, find.widgetWithText(FilledButton, 'ÇIKTI').first));
    await until(t, () => app.store!.snap.loc[first.id]!.zone == Zone.out);
    expect(find.textContaining('ÇIKTI ·'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 600)); // bildirim çubuğu yerine otursun
    await t.tap(find.text('GERİ AL'));
    await until(t, () => app.store!.snap.loc[first.id]!.zone == Zone.inside);
  });

  testWidgets('TAHLİYE basılı tutulunca sayım açılır; içeridekiler hesapta değil', (t) async {
    await boot(t, Role.enkaz, site: 'a1');
    final hold = find.text('TAHLİYE');
    final g = await t.startGesture(t.getCenter(hold));
    for (var i = 0; i < 18; i++) {
      await t.pump(const Duration(milliseconds: 100)); // basılı tutma çubuğu dolar
    }
    await g.up();
    await until(t, () => app.store!.snap.rollCalls.isNotEmpty);
    await until(t, () => find.text('HESAPTA OLMAYAN').evaluate().isNotEmpty);
    expect(find.text('10 / 10'), findsOneWidget, reason: '5 içeride (çelişkili dahil) + 5 dışarıda');
    expect(find.textContaining('İÇERİDEYDİ'), findsWidgets);
  });

  testWidgets('tahliye listesi: herkese + tek kişiye alarmda her satır kendi yanıtını gösterir',
      (t) async {
    await boot(t, Role.enkaz, site: 'a1');
    t.view.physicalSize = const Size(1080, 7000); // bütün satırlar ekranda
    final hold = find.text('TAHLİYE');
    final g = await t.startGesture(t.getCenter(hold));
    for (var i = 0; i < 18; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    await g.up();
    await until(t, () => find.text('HESAPTA OLMAYAN').evaluate().isNotEmpty);
    // İçeride: Ahmet d00, Mehmet d01 (çelişkili), Fatma d03, Emre d04, Can d05.
    await t.runAsync(() async {
      final st = app.store!;
      await st.record(K.alarm, {'id': 'hepsi', 'a': 'a1', 'p': ['d00', 'd01', 'd03', 'd04', 'd05']});
      await st.record(K.alarmAck, {'id': 'hepsi', 'p': 'd00', 'st': 'seen'});
      await st.record(K.alarmAck, {'id': 'hepsi', 'p': 'd03', 'st': 'ringing'});
      await st.record(K.alarmAck, {'id': 'hepsi', 'p': 'd04', 'st': 'clock'});
      await st.record(K.alarmAck, {'id': 'hepsi', 'p': 'd05', 'st': 'clock'});
      await st.record(K.alarm, {'id': 'tek', 'a': 'a1', 'p': ['d03']}); // yalnız Fatma'ya
    });
    await settle(t);
    expect(find.textContaining('Telefon "aldım" dedi'), findsOneWidget,
        reason: 'tek kişilik alarm Ahmet\'in "aldım"ını gölgelememeli');
    expect(find.text('Telefon: alarm gitti, yanıt yok'), findsNWidgets(2),
        reason: 'Mehmet (toplu) ve Fatma (kendi son alarmı)');
    expect(find.text('Telefon: SAAT FARKI, alarmı reddetti'), findsNWidgets(2));
    expect(find.textContaining('Birden çok telefon SAAT FARKI'), findsOneWidget);
  });

  testWidgets('kısa dokunuş TAHLİYE başlatmaz, nasıl yapılacağını söyler', (t) async {
    await boot(t, Role.enkaz, site: 'a1');
    await t.tap(find.text('TAHLİYE'));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('1,5 sn basılı tutun'), findsOneWidget);
    expect(app.store!.snap.rollCalls, isEmpty);
    await t.pump(const Duration(seconds: 4));
  });

  testWidgets('yönetim: arama süzer, tim seçimi bütün timi seçer', (t) async {
    await boot(t, Role.yonetim);
    expect(find.text('TOPLAM'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, 'zeynep');
    await t.pump();
    expect(await reveal(t, find.text('Zeynep A.')), findsOneWidget);
    expect(find.text('Ahmet Y.', skipOffstage: false), findsNothing, reason: 'süzülen gizlenir');
    await t.drag(find.byType(Scrollable).first, const Offset(0, 3000));
    await t.pump();
    await t.enterText(find.byType(TextField).first, '');
    await t.pump();
    await t.tap(await reveal(t, find.text('Tim 2 (7)')));
    await t.pump();
    expect(find.text('7 kişi seçili · nereye?'), findsOneWidget);
  });

  testWidgets('yönetim, enkaza göre içerideki kişiyi taşırsa sorulur; Vazgeç taşımaz', (t) async {
    await boot(t, Role.yonetim);
    final ahmet = app.store!.snap.members.values.firstWhere((m) => m.name == 'Ahmet Yılmaz');
    await t.tap(await reveal(t, find.text('Ahmet Y.')));
    await t.pump();
    await t.tap(find.widgetWithText(FilledButton, 'ANAKAMP'));
    await t.pumpAndSettle();
    expect(find.text('Enkaz kaydına göre İÇERİDE'), findsOneWidget);
    await t.tap(find.text('Vazgeç'));
    await settle(t, rounds: 20);
    expect(app.store!.snap.loc[ahmet.id]!.zone, Zone.inside);
    expect(app.store!.snap.conflicts.length, 1, reason: 'kayıt değişmedi');
  });

  testWidgets('alarm kartı: eksik telefon ayarı görünür, düğmesi düzeltmeye götürür; '
      'Bluetooth yokken bildirim "dinleniyor" demez', (t) async {
    const channel = MethodChannel('kunye/alarm');
    final calls = <MethodCall>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (c) async {
      calls.add(c);
      return switch (c.method) {
        'readiness' => {'notifications': false, 'fullScreen': true, 'battery': false},
        'keepAlive' => true,
        _ => null,
      };
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    await boot(t, Role.enkaz, site: 'a1');
    await t.runAsync(() async {
      await app.enroll(await app.enrollment(), 'd00', 'Ahmet Yılmaz'); // bu telefon Ahmet'in
    });
    await settle(t);
    await t.tap(find.text('Ayarlar'));
    await settle(t);

    expect(await reveal(t, find.textContaining('Bildirim izni yok')), findsOneWidget);
    expect(find.textContaining('Pil tasarrufu'), findsOneWidget);
    expect(find.textContaining('Tam ekran'), findsNothing, reason: 'izin varsa uyarı yok');
    expect(find.textContaining('son uygulamalardan kaydırıp KAPATMAYIN'), findsOneWidget);
    expect(find.text('Kilitliyken dene (10 sn)'), findsWidgets);

    await t.tap(find.text('İzin ver').first);
    await t.pump();
    expect(calls.lastWhere((c) => c.method == 'fix').arguments, {'what': 'notifications'});
    await t.tap(find.text('İzin ver').last);
    await t.pump();
    expect(calls.lastWhere((c) => c.method == 'fix').arguments, {'what': 'battery'});
    // Test ortamında Bluetooth yok: kalıcı bildirim durumu dürüstçe söyler.
    final keep = calls.lastWhere((c) => c.method == 'keepAlive').arguments as Map;
    expect(keep['mode'], 'listening');
    expect(keep['title'], contains('ALINAMAZ'));
  });

  testWidgets('alarm ekranı her şeyin üstünde; ses yoksa söyler; ALDIM susturur', (t) async {
    await boot(t, Role.izleyici);
    await t.runAsync(app.alarm.selfTest);
    await t.pump();
    expect(find.text('DENEME ALARMI'), findsOneWidget);
    expect(find.textContaining('ses çıkaramadı'), findsOneWidget);
    await t.tap(find.text('ALDIM · SUSTUR'));
    await settle(t);
    expect(find.text('DENEME ALARMI'), findsNothing);
  });

  // Büyük yazı (erişilebilirlik): taşan satır Flutter'da hata olarak raporlanır
  // ve testi düşürür. 1,3 Samsung'un "büyük" ayarı; 2,0 Android'in en büyüğü
  // (cihazda büyük başlıklar daha az büyür, burada doğrusal: daha sert).
  for (final scale in [1.3, 2.0]) {
    testWidgets('büyük yazı ×$scale: yönetim panosu ve sekmeler taşmaz', (t) async {
      t.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await boot(t, Role.yonetim);
      for (final tab in ['Kayıt', 'Eşitle', 'Ayarlar', 'Pano']) {
        await t.tap(find.text(tab));
        await settle(t, rounds: 6);
      }
    });

    testWidgets('büyük yazı ×$scale: enkaz panosu, alarm, tahliye, alarm ekranı taşmaz',
        (t) async {
      t.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await boot(t, Role.enkaz, site: 'a1');
      await t.tap(await reveal(t, find.text('Alarm')));
      await settle(t, rounds: 6);
      expect(find.textContaining('Telefon alarmı ·'), findsOneWidget);
      final screen = t.view.physicalSize.height / t.view.devicePixelRatio;
      expect(t.getRect(find.textContaining('ALARMI GÖNDER')).bottom, lessThanOrEqualTo(screen),
          reason: 'GÖNDER düğmesi her yazı boyunda ekranda');
      t.state<NavigatorState>(find.byType(Navigator).first).pop(); // alt sayfayı kapat
      await settle(t, rounds: 10);

      await t.drag(find.byType(Scrollable).first, const Offset(0, 5000)); // panonun başına
      await t.pump();
      final g = await t.startGesture(t.getCenter(await reveal(t, find.text('TAHLİYE'))));
      for (var i = 0; i < 18; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      await g.up();
      await until(t, () => find.text('HESAPTA OLMAYAN').evaluate().isNotEmpty);

      await t.runAsync(app.alarm.selfTest);
      await t.pump();
      expect(find.text('ALDIM · SUSTUR'), findsOneWidget);
      await t.tap(find.text('ALDIM · SUSTUR'));
      await settle(t);
    });
  }

  testWidgets('Android 15+ kenardan kenara: gezinme çubuğu ayrı sayfalarda listenin sonunu örtmez',
      (t) async {
    await boot(t, Role.yonetim);
    const bar = 48.0; // Samsung'da varsayılan üç düğmeli gezinme çubuğu
    t.view
      ..padding = const FakeViewPadding(bottom: bar * 2.625)
      ..viewPadding = const FakeViewPadding(bottom: bar * 2.625);
    await t.pump();
    // Alttaki sayfa da ağaçta kalır: listeyi o sayfanın içinde ara.
    double listBottom(Finder page) => t
        .widget<ListView>(find
            .descendant(
              of: page,
              matching: find.byWidgetPredicate(
                  (w) => w is ListView && w.scrollDirection == Axis.vertical),
            )
            .first)
        .padding!
        .resolve(TextDirection.ltr)
        .bottom;

    // Alt sekme çubuğu olan ana ekranda payı Scaffold zaten verir: eklenmez.
    expect(listBottom(find.byType(Scaffold).first), 24);

    // Personel listesi boşsa liste yerine "Liste boş." çıkar: kadroyla doldur.
    await t.runAsync(() => app.saveRegistry(app.store!.snap.members.values.toList()));
    final pages = <String, (Widget, double)>{
      'geçmişe dön': (TimeTravelPage(at: app.store!.now), 24),
      'kişi': (PersonPage(id: app.store!.snap.inside('a1').first.id), 16),
      'personel listesi': (const RegistryPage(), 96),
    };
    for (final MapEntry(key: name, value: (page, own)) in pages.entries) {
      final nav = t.state<NavigatorState>(find.byType(Navigator).first);
      nav.push(MaterialPageRoute<void>(builder: (_) => page)).ignore();
      await settle(t, rounds: 10);
      expect(listBottom(find.byWidget(page)), own + bar, reason: name);
      nav.pop();
      await settle(t, rounds: 10);
    }
  });
}
