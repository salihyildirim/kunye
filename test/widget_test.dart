// Ekranların kendisi: gerçek uygulama, gerçek dosya kaydı. Saha akışları uçtan
// uca: ilk açılış, ekip listesi, yönetimde taşıma, enkaz ve anakamp güvenliği,
// çelişkide teyit penceresi, ekip üyesinin alarm kartı, alarm ekranı.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kunye/core/app_state.dart';
import 'package:kunye/core/model.dart';
import 'package:kunye/main.dart';
import 'package:kunye/ui/log_page.dart';
import 'package:kunye/ui/person_page.dart';
import 'package:kunye/ui/scope.dart';
import 'package:kunye/ui/team_page.dart';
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

/// Koşul sağlanana kadar gerçek zamanı ve sahte saati ilerlet.
Future<void> until(WidgetTester t, bool Function() ok, {int max = 300}) async {
  for (var i = 0; i < max && !ok(); i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
    await t.pump(const Duration(milliseconds: 50));
  }
  expect(ok(), isTrue, reason: 'beklenen durum oluşmadı');
}

const team = ['Ahmet Yılmaz', 'Fatma Kaya', 'Mehmet Demir', 'Zeynep Arslan'];

/// 30 kişilik ekip (gerçek boyut): kalabalık ekranlar taşmamalı.
final bigTeam = [for (var i = 1; i <= 30; i++) 'Kişi$i Soyadıuzunolan$i'];

String idOf(String name) => app.store!.snap.members.values.firstWhere((m) => m.name == name).id;

/// Ortalama bir telefon (Pixel 6). [role] verilirse ekip kurulmuş ve rol
/// seçilmiş açılır; [mine] güvenliğin sorumlu olduğu kişiler.
Future<void> boot(WidgetTester t, {Role? role, List<String> names = team, List<String>? mine}) async {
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
    if (role == null) return;
    await app.setUserRole('Deneme', role);
    await app.createTeam(names);
    if (mine != null) await app.setMine([for (final n in mine) idOf(n)]);
  });
  await t.pumpWidget(const KunyeApp());
  await settle(t);
}

Future<void> tapText(WidgetTester t, String text) async {
  await t.ensureVisible(find.text(text));
  await t.pump();
  await t.tap(find.text(text));
  await settle(t, rounds: 10);
}

void main() {
  testWidgets('ilk açılış: yönetim seçilir, liste bir kez yazılır, herkes anakampta', (t) async {
    await boot(t);
    expect(find.text('Bu telefonu kim kullanacak?'), findsOneWidget);
    await tapText(t, 'Yönetim');
    await t.enterText(find.byType(TextField), 'Selin');
    await tapText(t, 'Devam');
    expect(find.text('Ekip listesi'), findsOneWidget);
    await t.enterText(find.byType(TextField), '1. Ahmet Yılmaz\n\nFatma Kaya\nahmet yılmaz\n');
    await t.pump();
    await tapText(t, 'EKİBİ KAYDET (2 kişi)');
    await until(t, () => app.store?.snap.members.length == 2);
    await settle(t, rounds: 10);
    expect(find.text('ANAKAMP'), findsOneWidget);
    expect(find.text('Ahmet Y.'), findsOneWidget);
    expect(find.text('Fatma K.'), findsOneWidget);
    expect(app.store!.snap.people(campId).length, 2);
  });

  testWidgets('güvenlik, yönetim yoksa listeyi kendisi yazabilir', (t) async {
    await boot(t);
    await tapText(t, 'Güvenlik');
    await tapText(t, 'Enkaz');
    await t.enterText(find.byType(TextField), 'Ali');
    await tapText(t, 'Devam');
    expect(find.text('QR OKUT'), findsOneWidget);
    await tapText(t, 'Yönetim telefonu yok: listeyi bu telefona yazacağım');
    await t.enterText(find.byType(TextField), 'Ahmet Yılmaz\nFatma Kaya');
    await t.pump();
    await tapText(t, 'EKİBİ KAYDET (2 kişi)');
    await until(t, () => find.text('Sorumlu kişiler').evaluate().isNotEmpty);
  });

  testWidgets('yönetim: dokun-seç, ikisini birlikte enkaza gönder, geri al', (t) async {
    await boot(t, role: Role.yonetim);
    expect(find.text('Kişiyi yana sürükleyin ya da dokunup alttaki düğmeye basın.'), findsOneWidget);
    await t.tap(find.text('Ahmet Y.'));
    await t.tap(find.text('Fatma K.'));
    await t.pump();
    await tapText(t, 'ENKAZA GÖNDER (2)');
    final ahmet = idOf('Ahmet Yılmaz'), fatma = idOf('Fatma Kaya');
    await until(t, () => app.store!.snap.loc[ahmet]!.area == enkazId);
    expect(app.store!.snap.loc[fatma]!.area, enkazId);
    expect(app.store!.snap.loc[ahmet]!.zone, Zone.out, reason: 'yönetim içeri sokmaz');
    await t.pump(const Duration(milliseconds: 600));
    await t.tap(find.text('GERİ AL'));
    await until(t, () => app.store!.snap.loc[ahmet]!.area == campId);
  });

  testWidgets('yönetim: yana sürükle-bırak basılı tutmadan taşır, dikey sürükleme kaydırır',
      (t) async {
    await boot(t, role: Role.yonetim, names: bigTeam);
    final first = idOf(bigTeam.first);
    // Yana sürükleme hemen taşır (basılı tutma yok).
    final g = await t.startGesture(t.getCenter(find.text('Kişi1 S.')));
    await g.moveBy(const Offset(40, 0));
    await t.pump();
    await g.moveTo(t.getCenter(find.text('ENKAZ')) + const Offset(0, 200));
    await t.pump();
    await g.up();
    await until(t, () => app.store!.snap.loc[first]!.area == enkazId);
    // Dikey sürükleme listeyi kaydırır, kimseyi taşımaz.
    await t.drag(find.text('Kişi10 S.'), const Offset(0, -300));
    await settle(t, rounds: 10);
    expect(app.store!.snap.people(campId).length, 29);
  });

  testWidgets('ekip listesi: Kişi ekle tek kişi ekler, aynı adı iki kez eklemez', (t) async {
    await boot(t, role: Role.yonetim);
    await t.tap(find.byType(PopupMenuButton<VoidCallback>));
    await t.pumpAndSettle();
    await tapText(t, 'Ekip listesi');
    await settle(t);
    await t.tap(find.text('Kişi ekle'));
    await settle(t);
    final field = t.widget<TextField>(find.byType(TextField));
    expect(field.maxLines, 1);
    await t.enterText(find.byType(TextField), 'Yeni Kişi');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await settle(t);
    expect(app.store!.snap.active.where((m) => m.name == 'Yeni Kişi').length, 1);
    await t.tap(find.text('Kişi ekle'));
    await settle(t);
    await t.enterText(find.byType(TextField), 'yeni kişi');
    await t.tap(find.text('Ekle'));
    await settle(t);
    expect(find.text('yeni kişi zaten listede.'), findsOneWidget);
    expect(app.store!.snap.active.where((m) => m.name.toLowerCase() == 'yeni kişi').length, 1);
  });
  testWidgets('geri: her ana ekrandan bir önceki adıma dönülür (düğme ve telefonun geri hareketi)',
      (t) async {
    await boot(t, role: Role.yonetim);
    expect(find.text('Kim nerede'), findsOneWidget);
    await t.tap(find.byTooltip('Önceki adım: rol seçimi'));
    await settle(t);
    expect(find.text('Bu telefonu kim kullanacak?'), findsOneWidget);
    await t.tap(find.text('Ana sayfa'));
    await settle(t);
    expect(find.text('Kim nerede'), findsOneWidget);
    await t.binding.handlePopRoute(); // telefonun geri hareketi
    await settle(t);
    expect(find.text('Bu telefonu kim kullanacak?'), findsOneWidget);
  });

  testWidgets('geri: güvenlik ekranı sorumlu kişilere döner, oradan Ana sayfa', (t) async {
    await boot(t, role: Role.enkaz, mine: team.take(3).toList());
    expect(find.text('DIŞARIDA'), findsOneWidget);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.text('Sorumlu kişiler'), findsOneWidget);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.text('DIŞARIDA'), findsOneWidget);
    await t.tap(find.byTooltip('Önceki adım: sorumlu kişiler'));
    await settle(t);
    expect(find.text('Sorumlu kişiler'), findsOneWidget);
    await t.tap(find.text('Ana sayfa'));
    await settle(t);
    expect(find.text('DIŞARIDA'), findsOneWidget);
  });
  testWidgets('kayıtlar: ekip kurulurken yerleşme yazılmaz; alt sayfadan Ana sayfaya dönülür',
      (t) async {
    await boot(t, role: Role.yonetim);
    await t.tap(find.byTooltip('Giriş-çıkış kayıtları'));
    await settle(t, rounds: 10);
    expect(find.text('Henüz kayıt yok'), findsOneWidget);
    await tapText(t, 'Ana sayfa');
    await t.pumpAndSettle();
    expect(find.text('Kim nerede'), findsOneWidget);
  });

  testWidgets('alarm denemesi yüksek ses için onay ister; Vazgeç çalmaz', (t) async {
    await boot(t, role: Role.yonetim);
    await t.tap(find.byType(PopupMenuButton<VoidCallback>));
    await t.pumpAndSettle();
    await tapText(t, 'Ayarlar');
    await t.pumpAndSettle();
    await tapText(t, 'Alarmı bu telefonda dene');
    expect(find.textContaining('YÜKSEK SESLE'), findsOneWidget);
    await tapText(t, 'Vazgeç');
    expect(app.alarm.ringing, isNull);
    await tapText(t, 'Alarmı bu telefonda dene');
    await tapText(t, 'Evet, dene');
    await until(t, () => find.text('DENEME ALARMI').evaluate().isNotEmpty);
    await t.tap(find.text('ALDIM · SUSTUR'));
    await settle(t);
  });
  testWidgets('enkaz güvenliği: kişileri seçip başlar, GİRDİ/ÇIKTI kayda düşer', (t) async {
    await boot(t, role: Role.enkaz);
    expect(find.text('Sorumlu kişiler'), findsOneWidget);
    await t.tap(find.text('Ahmet Yılmaz'));
    await t.tap(find.text('Fatma Kaya'));
    await t.pump();
    await tapText(t, 'BAŞLAT (2 kişi)');
    await until(t, () => find.text('DIŞARIDA').evaluate().isNotEmpty);
    final ahmet = idOf('Ahmet Yılmaz');
    expect(app.store!.snap.loc[ahmet]!.area, enkazId, reason: 'seçilen enkaza gelmiş sayılır');
    expect(find.text('Mehmet D.'), findsNothing, reason: 'sorumlu olunmayan görünmez');

    await t.tap(find.text('Ahmet Y.'));
    await t.pump();
    await tapText(t, 'İÇERİ GİRDİ (1)');
    await until(t, () => app.store!.snap.loc[ahmet]!.zone == Zone.inside);
    expect(find.textContaining('GİRDİ ·'), findsOneWidget);

    await t.tap(find.byTooltip('Giriş-çıkış kayıtları'));
    await settle(t, rounds: 10);
    expect(find.text('ENKAZA GİRDİ · Enkaz · Deneme'), findsOneWidget);
  });

  testWidgets('anakamp güvenliği: kamptakiler seçili gelir, misafir eklenir, çıkış kaydı',
      (t) async {
    await boot(t, role: Role.kamp);
    await tapText(t, 'BAŞLAT (4 kişi)');
    await until(t, () => find.text('KAMPTA').evaluate().isNotEmpty);

    await t.tap(find.byTooltip('Misafir ekle'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Ad Soyad'), 'Vali Bey');
    await t.enterText(find.widgetWithText(TextField, 'Kurumu (isteğe bağlı)'), 'Valilik');
    await tapText(t, 'Ekle');
    await until(t, () => find.text('Valilik').evaluate().isNotEmpty);
    final vali = idOf('Vali Bey');
    expect(app.store!.snap.loc[vali]!.area, campId);

    await t.tap(find.text('Vali B.'));
    await t.pump();
    await tapText(t, 'KAMPTAN ÇIKTI (1)');
    await until(t, () => app.store!.snap.loc[vali]!.area == transitId);
    await t.tap(find.byTooltip('Giriş-çıkış kayıtları'));
    await settle(t, rounds: 10);
    expect(find.text('ANAKAMPTAN ÇIKTI · Anakamp · Deneme'), findsOneWidget);
  });

  testWidgets('yönetim, enkaza göre içerideki kişiyi taşırsa sorulur; Vazgeç taşımaz', (t) async {
    await boot(t, role: Role.yonetim);
    final ahmet = idOf('Ahmet Yılmaz');
    await t.runAsync(() async {
      // Enkaz güvenliğinin telefonundan eşitlemeyle gelmiş "içeri girdi" kaydı.
      await app.store!.record(K.move, {
        'p': [ahmet],
        'a': enkazId,
        'z': Zone.inside.index,
        'src': enkazId,
      });
    });
    await settle(t, rounds: 10);
    expect(find.text('İÇERİDE'), findsOneWidget);
    await t.tap(find.text('Ahmet Y.'));
    await t.pump();
    await t.tap(find.text('ANAKAMPA AL (1)'));
    await t.pumpAndSettle();
    expect(find.text('Enkaz kaydına göre İÇERİDE'), findsOneWidget);
    await t.tap(find.text('Vazgeç'));
    await settle(t, rounds: 20);
    expect(app.store!.snap.loc[ahmet]!.zone, Zone.inside);
  });

  testWidgets('ekip üyesi: önce QR okutması istenir', (t) async {
    await boot(t);
    await tapText(t, 'Ekip üyesi');
    await tapText(t, 'Devam');
    expect(find.text('Alarm kaydı'), findsOneWidget);
    expect(find.text('QR OKUT'), findsOneWidget);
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
    await boot(t, role: Role.yonetim);
    await t.runAsync(() async {
      await app.enroll(await app.enrollment(), idOf('Ahmet Yılmaz'), 'Ahmet Yılmaz');
      await app.setUserRole('Ekip üyesi', Role.uye); // bu telefon Ahmet'in
    });
    await settle(t);

    expect(find.textContaining('Bildirim izni yok'), findsOneWidget);
    expect(find.textContaining('Pil tasarrufu'), findsOneWidget);
    expect(find.textContaining('Tam ekran'), findsNothing, reason: 'izin varsa uyarı yok');
    expect(find.textContaining('son uygulamalardan kaydırıp KAPATMAYIN'), findsOneWidget);

    await t.tap(find.text('İzin ver').first);
    await t.pump();
    expect(calls.lastWhere((c) => c.method == 'fix').arguments, {'what': 'notifications'});
    await t.tap(find.text('İzin ver').last);
    await t.pump();
    expect(calls.lastWhere((c) => c.method == 'fix').arguments, {'what': 'battery'});
    final keep = calls.lastWhere((c) => c.method == 'keepAlive').arguments as Map;
    expect(keep['mode'], 'listening');
    expect(keep['title'], contains('ALINAMAZ'));
  });

  testWidgets('alarm ekranı her şeyin üstünde; ses yoksa söyler; ALDIM susturur', (t) async {
    await boot(t, role: Role.uye);
    await t.runAsync(app.alarm.selfTest);
    await t.pump();
    expect(find.text('DENEME ALARMI'), findsOneWidget);
    expect(find.textContaining('ses çıkaramadı'), findsOneWidget);
    await t.tap(find.text('ALDIM · SUSTUR'));
    await settle(t);
    expect(find.text('DENEME ALARMI'), findsNothing);
  });

  // Büyük yazı (erişilebilirlik): taşan satır Flutter'da hata olarak raporlanır
  // ve testi düşürür. 1,3 Samsung'un "büyük" ayarı; 2,0 Android'in en büyüğü.
  for (final scale in [1.3, 2.0]) {
    testWidgets('büyük yazı ×$scale: 30 kişilik yönetim ekranı ve menüleri taşmaz', (t) async {
      t.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await boot(t, role: Role.yonetim, names: bigTeam);
      await t.tap(find.text('Kişi1 S.'));
      await t.pump();
      expect(find.textContaining('ENKAZA GÖNDER (1)'), findsOneWidget);
      await t.tap(find.byTooltip('Giriş-çıkış kayıtları'));
      await settle(t, rounds: 6);
      Navigator.of(t.element(find.byType(LogPage))).pop();
      await t.pumpAndSettle();
      await t.tap(find.byType(PopupMenuButton<VoidCallback>));
      await settle(t, rounds: 6);
      await t.tap(find.text('Ayarlar'));
      await settle(t, rounds: 6);
    });

    testWidgets('büyük yazı ×$scale: enkaz güvenliği, alarm penceresi, alarm ekranı taşmaz',
        (t) async {
      t.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await boot(t, role: Role.enkaz, names: bigTeam, mine: bigTeam.take(18).toList());
      await t.runAsync(() => app.store!.move(
          [for (final n in bigTeam.take(9)) idOf(n)], enkazId, Zone.inside));
      await settle(t, rounds: 10);
      expect(find.text('İÇERİDE'), findsOneWidget);
      await t.tap(find.byType(PopupMenuButton<VoidCallback>));
      await settle(t, rounds: 6);
      await t.tap(find.text('Telefon alarmı gönder'));
      await settle(t, rounds: 6);
      expect(find.textContaining('Telefon alarmı ·'), findsOneWidget);
      final screen = t.view.physicalSize.height / t.view.devicePixelRatio;
      expect(t.getRect(find.textContaining('ALARMI GÖNDER')).bottom, lessThanOrEqualTo(screen),
          reason: 'GÖNDER düğmesi her yazı boyunda ekranda');
      t.state<NavigatorState>(find.byType(Navigator).first).pop();
      await settle(t, rounds: 10);

      await t.runAsync(app.alarm.selfTest);
      await t.pump();
      await t.tap(find.text('ALDIM · SUSTUR'));
      await settle(t);
    });
  }

  testWidgets('Android 15+ kenardan kenara: gezinme çubuğu listelerin sonunu örtmez', (t) async {
    await boot(t, role: Role.yonetim);
    const bar = 48.0; // Samsung'da varsayılan üç düğmeli gezinme çubuğu
    t.view
      ..padding = const FakeViewPadding(bottom: bar * 2.625)
      ..viewPadding = const FakeViewPadding(bottom: bar * 2.625);
    await t.pump();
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

    final pages = <String, (Widget, double)>{
      'kayıtlar': (const LogPage(), 0),
      'kişi': (PersonPage(id: idOf('Ahmet Yılmaz')), 16),
      'ekip listesi': (const TeamPage(), 96),
    };
    for (final MapEntry(key: name, value: (page, own)) in pages.entries) {
      final nav = t.state<NavigatorState>(find.byType(Navigator).first);
      nav.push(MaterialPageRoute<void>(builder: (_) => page)).ignore();
      await settle(t, rounds: 10);
      if (name == 'kayıtlar') {
        await t.runAsync(() => app.store!.move([idOf('Ahmet Yılmaz')], enkazId, Zone.out));
        await settle(t, rounds: 10);
      }
      expect(listBottom(find.byWidget(page)), own + bar, reason: name);
      nav.pop();
      await settle(t, rounds: 10);
    }
  });
}
