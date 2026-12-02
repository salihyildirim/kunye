import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/app_state.dart';
import 'ui/alarm_screen.dart';
import 'ui/home_page.dart';
import 'ui/scope.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    app = await AppState.load();
  } catch (e) {
    // Açılış hatası sessiz bir donmaya dönüşmesin: ne olduğunu ekrana yaz.
    runApp(MaterialApp(
      home: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Künye açılamadı:\n\n$e', style: const TextStyle(fontSize: 18)),
          ),
        ),
      ),
    ));
    return;
  }
  runApp(const KunyeApp());
}

class KunyeApp extends StatefulWidget {
  const KunyeApp({super.key});

  @override
  State<KunyeApp> createState() => _KunyeAppState();
}

class _KunyeAppState extends State<KunyeApp> with WidgetsBindingObserver {
  bool? _pocket;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    app.alarm.addListener(_onAlarm);
    _onAlarm();
  }

  @override
  void dispose() {
    app.alarm.removeListener(_onAlarm);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// iPhone alarm dinlemeye başlayınca/bırakınca ekranın kendiliğinden
  /// kilitlenip kilitlenmeyeceği değişir (kilitli iPhone alarmı alamaz).
  void _onAlarm() {
    final p = app.alarm.pocket;
    if (p == _pocket) return;
    _pocket = p;
    applyWakelock();
  }

  /// Öne gelince: reddedilmiş Bluetooth izni verilmiş ya da Bluetooth açılmış
  /// olabilir; alarm yeniden kurulmayı dener.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    // İşletim sistemi ekran kilidi iznini kendiliğinden bırakabilir
    // (wakelock_plus belgesi): öne her gelişte yeniden istenir.
    applyWakelock();
    app.onResumed().ignore();
  }

  /// Çalan alarm geri tuşuyla kapanmaz, uygulama arka plana düşmez: "ALDIM ·
  /// SUSTUR" tek çıkış. (Android 16+ geri hareketini MainActivity yutar.)
  @override
  Future<bool> didPopRoute() async => app.alarm.ringing != null;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app,
        builder: (context, _) => MaterialApp(
          title: 'Künye',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(dark: app.device.dark),
          locale: const Locale('tr'),
          supportedLocales: const [Locale('tr'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const Root(),
          // Çalan alarm ve alarm uyarıları hangi ekran açık olursa olsun üstte.
          builder: (context, child) => ListenableBuilder(
            listenable: app.alarm,
            builder: (context, _) {
              final ringing = app.alarm.ringing;
              final notice = app.alarm.notice;
              return Stack(children: [
                child!,
                if (notice != null) _NoticeBar(notice),
                if (ringing != null) Positioned.fill(child: AlarmScreen(msg: ringing)),
              ]);
            },
          ),
        ),
      );
}

/// Reddedilen alarm gibi kullanıcının mutlaka görmesi gereken uyarı: ekranın
/// üstünde, "Tamam" denene kadar durur.
class _NoticeBar extends StatelessWidget {
  const _NoticeBar(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Positioned(
        left: 0,
        right: 0,
        top: 0,
        child: Material(
          color: Palette.danger,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
              child: Row(children: [
                const Icon(Icons.warning_amber_rounded, color: Colors.white, size: 30),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(text,
                      style: const TextStyle(
                          color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
                ),
                TextButton(
                  onPressed: app.alarm.clearNotice,
                  child: const Text('Tamam', style: TextStyle(color: Colors.white)),
                ),
              ]),
            ),
          ),
        ),
      );
}
