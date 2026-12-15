/// Eşitleme: altyapı gerektirmeyen yollar. Yüz yüze animasyonlu QR (ağ,
/// Bluetooth, eşleştirme yok; Android ↔ iOS çalışır) ve şifreli dosya.
library;

import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../alarm/alarm.dart';
import '../alarm/background.dart';
import '../core/app_state.dart';
import '../core/fmt.dart';
import '../core/fold.dart';
import '../core/frames.dart';
import '../core/store.dart' show skewWarnMs;
import 'actions.dart';
import 'scope.dart';
import 'theme.dart';
import 'widgets.dart';

class SyncPage extends StatelessWidget {
  const SyncPage({super.key});

  @override
  Widget build(BuildContext context) {
    final store = st;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final peers = store.peers.values.toList()..sort((a, b) => b.at.compareTo(a.at));
        final now = store.now;
        return Scaffold(
          appBar: subBar('Eşitleme'),
          body: ListView(
          padding: clearNav(context, const EdgeInsets.all(16)),
          children: [
            const Text(
              'Cihazlar kayıtlarını birbirine aktarır; internet, şebeke ya da sunucu gerekmez. '
              'Her cihaz kendi başına tam çalışır, eşitleme fırsat buldukça yapılır.',
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(72)),
                    onPressed: () => _sendQr(context),
                    icon: const Icon(Icons.qr_code_2),
                    label: const Text('QR GÖSTER'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(72)),
                    onPressed: () => scanQr(context),
                    icon: const Icon(Icons.qr_code_scanner),
                    label: const Text('QR OKUT'),
                  ),
                ),
              ],
            ),
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text('Yüz yüze: biri gösterir, diğeri okutur; sonra yer değiştirin.'),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Builder(
                    builder: (ctx) => OutlinedButton.icon(
                      onPressed: () => shareSyncFile(ctx),
                      icon: const Icon(Icons.ios_share),
                      label: const Text('Dosya paylaş'),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => importFile(context),
                    icon: const Icon(Icons.file_open_outlined),
                    label: const Text('Dosyadan al'),
                  ),
                ),
              ],
            ),
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'Şebeke varsa WhatsApp, Telegram, AirDrop ya da Quick Share ile '
                'gönderin. Dosya görev anahtarıyla şifrelidir; yalnızca bu göreve katılmış '
                'cihazlar açabilir.',
              ),
            ),
            const Divider(height: 32),
            const Text(
              'Bilinen cihazlar',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
            ),
            if (peers.isEmpty) const Text('Henüz eşitleme yapılmadı.'),
            for (final p in peers)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  (p.skew ?? 0).abs() > 60000 ? Icons.schedule : Icons.smartphone,
                  color: (p.skew ?? 0).abs() > 60000 ? Palette.warn : null,
                ),
                title: Text(p.label.isEmpty ? p.dev : p.label),
                subtitle: Text(
                  'Son eşitleme ${hm(p.at)} (${ago(now - p.at)})'
                  '${(p.skew ?? 0).abs() > 60000 ? ' · SAAT FARKI ${dur(p.skew!.abs())} '
                            '${p.skew! > 0 ? 'ileride' : 'geride'}' : ''}',
                ),
              ),
          ],
        ),
        );
      },
    );
  }

  Future<void> _sendQr(BuildContext context) async {
    final store = st;
    final peers = store.peers.values.toList()..sort((a, b) => b.at.compareTo(a.at));
    String? to;
    if (peers.isNotEmpty) {
      final pick = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        builder: (c) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              const Text(
                'Kime gösteriyorsunuz?',
                style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
              ),
              const Text('Tanıdık cihaza yalnızca eksiği gider: daha az kare, daha hızlı.'),
              // Aynı etiketli iki telefon (ör. yedek cihaz) karışmasın: kısa kimlik de görünür.
              for (final p in peers)
                ListTile(
                  leading: const Icon(Icons.smartphone),
                  title: Text(p.label),
                  subtitle: Text('cihaz ${p.dev} · son eşitleme ${hm(p.at)}'),
                  onTap: () => Navigator.pop(c, p.dev),
                ),
              ListTile(
                leading: const Icon(Icons.devices_other),
                title: const Text('Başka cihaz (tüm kayıtlar)'),
                onTap: () => Navigator.pop(c, ''),
              ),
            ],
          ),
        ),
      );
      if (pick == null) return;
      to = pick.isEmpty ? null : pick;
    }
    final bytes = await app.syncPacket(to: to);
    if (!context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => QrShowPage(data: bytes, title: 'Kayıtları gönder'),
      ),
    );
  }
}

/// Güvenlik telefonuna ekip listesini (ve görev anahtarını) yüz yüze verir.
Future<void> showJoinQr(BuildContext context) => Navigator.push(
  context,
  MaterialPageRoute(
    builder: (_) => QrShowPage(
      data: app.joinPacket(),
      title: 'Ekip listesini ver',
      warning:
          'Güvenlik telefonu Künye\'de "QR OKUT" ile bunu okutur. Yalnızca ekip '
          'telefonlarına, yüz yüze okutun; fotoğrafını çekip paylaşmayın.',
    ),
  ),
);

/// Ekip üyelerinin telefonları bunu okutup kendi adını seçer ve alarm dinler.
Future<void> showEnrollQr(BuildContext context) async {
  final e = await app.enrollment();
  if (!context.mounted) return;
  await Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => QrShowPage(
        data: e.encode(),
        title: 'Ekip telefonlarını alarma kaydet',
        warning:
            'Ekip üyesi kendi telefonunda Künye\'yi "Ekip üyesi" olarak açıp bunu okutur '
            've adını seçer. Fotoğrafını çekip paylaşmayın.',
      ),
    ),
  );
}

/// QR okutur ve gelen paketi uygular; sonucu ekrana yazar. (Katılımda ekran
/// görev panosuna geçer; mesaj kaybolmasın diye kalıcı messenger kullanılır.)
Future<void> scanQr(BuildContext context) async {
  final m = ScaffoldMessenger.of(context);
  final r = await Navigator.push<Object>(
    context,
    MaterialPageRoute(builder: (_) => const QrScanPage()),
  );
  if (r is Received) showReceived(m, r);
}

/// Ekip üyesinin telefonu: kayıt QR'ını okut, listeden kendi adını seç, alarm dinle.
Future<void> enrollPhone(BuildContext context) async {
  final m = ScaffoldMessenger.of(context);
  final r = await Navigator.push<Object>(
    context,
    MaterialPageRoute(builder: (_) => const QrScanPage(enroll: true)),
  );
  if (r is! (Enrollment, int?) || !context.mounted) return;
  final (e, skew) = r;
  final me = await showModalBottomSheet<(String, String)>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => FractionallySizedBox(heightFactor: 0.9, child: _PickSelf(e)),
  );
  if (me == null) return;
  try {
    await app.enroll(e, me.$1, me.$2);
  } catch (err) {
    if (context.mounted) showError(context, err);
    return;
  }
  m.showSnackBar(
    SnackBar(
      backgroundColor: Palette.ok,
      content: Text(
        'Bu telefon ${me.$2} için tahliye alarmı dinliyor.',
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ),
    ),
  );
  // Alarm, gönderilme saati 1 saatten fazla tutmayan telefonda çalmaz (eski
  // alarmın tekrar oynatılmasına karşı): saat farkı burada, kayıtta söylenir.
  if (skew != null && skew.abs() > skewWarnMs && context.mounted) {
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        icon: const Icon(Icons.schedule, color: Palette.warn, size: 40),
        title: const Text('Telefonun saati farklı'),
        content: Text(
          'Bu telefonun saati görevli cihazından ${dur(skew.abs())} '
          '${skew > 0 ? 'geride' : 'ileride'}. Fark 1 saati geçerse alarm bu telefonda '
          'ÇALMAZ. Saati otomatik yapın ($clockSettings) ya da elle düzeltin.',
          style: const TextStyle(fontSize: 17),
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Tamam'))],
      ),
    );
  }
}

class _PickSelf extends StatefulWidget {
  const _PickSelf(this.e);

  final Enrollment e;

  @override
  State<_PickSelf> createState() => _PickSelfState();
}

class _PickSelfState extends State<_PickSelf> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = trFold(_q);
    final list = [
      for (final r in widget.e.roster)
        if (q.isEmpty || trFold(r.$2).contains(q)) r,
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${widget.e.opName} · Bu telefon kimin?',
            style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
          ),
          const Text('Kendi adınızı seçin: alarm yalnızca size gönderildiğinde çalar.'),
          const SizedBox(height: 8),
          TextField(
            autofocus: true,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Adınızı yazın',
            ),
            onChanged: (v) => setState(() => _q = v),
          ),
          Expanded(
            child: ListView(
              children: [
                for (final (id, name) in list)
                  ListTile(
                    minTileHeight: 64,
                    title: Text(
                      name,
                      style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      // 80 kişilik listede yanlış ada dokunmak başkasının yerine
                      // "aldım" yanıtı demek: bir kez sorulur.
                      final yes = await confirm(
                        context,
                        title: 'Bu telefon $name için mi?',
                        body:
                            'Alarm yalnızca bu kişiye gönderildiğinde çalar ve yanıtlar '
                            'bu kişinin adına kaydedilir.',
                        yes: 'Evet, benim',
                      );
                      if (yes == true && context.mounted) Navigator.pop(context, (id, name));
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Alarm dinleyen ekip telefonunun durum kartı (görev listesi ve ayarlar).
/// Telefonda alarmı kilitli ekranda susturacak bir eksik varsa burada görünür.
class ListenCard extends StatefulWidget {
  const ListenCard({super.key});

  @override
  State<ListenCard> createState() => _ListenCardState();
}

class _ListenCardState extends State<ListenCard> with WidgetsBindingObserver {
  List<Readiness> _missing = const [];

  /// Kart görünürken ayarlar yeniden okunur: ses tuşu uygulamadan çıkmadan
  /// değişir (iPhone ses düzeyi), uyarı kendiliğinden kalksın.
  Timer? _recheck;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
    _recheck = Timer.periodic(const Duration(seconds: 3), (_) => _check());
  }

  @override
  void dispose() {
    _recheck?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Ayarlardan dönünce (izin verildi mi?) yeniden bakılır.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final m = await Background.check();
    if (mounted && !listEquals(m, _missing)) setState(() => _missing = m);
  }

  Future<void> _lockedTest(BuildContext context) async {
    final m = ScaffoldMessenger.of(context);
    if (!await confirmLoud(context)) return;
    await app.alarm.selfTest(after: const Duration(seconds: 10));
    m.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 9),
        content: Text(
          Platform.isIOS
              ? '10 saniye sonra çalacak: telefonu KİLİTLEMEDEN cebinize koyun.'
              : '10 saniye sonra çalacak: şimdi telefonu kilitleyin (yan tuş).',
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([app, app.alarm]),
      builder: (context, _) {
        final l = app.device.listen;
        if (l == null) return const SizedBox.shrink();
        // Bu cihazda başka bir görev açıksa mesh o görevin anahtarıyla çalışır ve
        // bu kayıt DEVRE DIŞI kalır: yeşil "Dinleniyor" yalanı olmasın.
        final active = app.alarm.listening;
        final critical = _missing.any((r) => r.critical);
        final ok = app.alarm.healthy && active && !critical;
        final other = active ? null : app.store?.snap.name;
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: ok ? Palette.ok : Palette.danger, width: 2),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    ok ? Icons.notifications_active : Icons.notifications_off,
                    color: ok ? Palette.ok : Palette.danger,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Tahliye alarmı dinleniyor',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
              Text('${l.meName} · ${l.opName}', style: const TextStyle(fontSize: 16)),
              Text(
                other == null
                    ? 'Durum: ${app.alarm.status}'
                    : 'DEVRE DIŞI: bu cihazda "$other" görevi açık; "${l.opName}" alarmı bu '
                          'telefonda çalmaz. Almak için görevi kapatın ya da telefonu o göreve '
                          'de kaydettirin.',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: ok ? Palette.ok : Palette.danger,
                ),
              ),
              if (app.alarm.notice case final n?)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    n,
                    style: const TextStyle(color: Palette.danger, fontWeight: FontWeight.w700),
                  ),
                ),
              for (final r in _missing)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        color: r.critical ? Palette.danger : Palette.warn,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          r.text,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: r.critical ? Palette.danger : null,
                          ),
                        ),
                      ),
                      if (r.action.isNotEmpty)
                        TextButton(onPressed: () => Background.fix(r), child: Text(r.action)),
                    ],
                  ),
                ),
              const SizedBox(height: 4),
              Text(
                Platform.isIOS
                    ? 'iPhone: Künye açıkken dinler; ekran kendiliğinden kilitlenmez, cebe koyunca '
                          'kararır. Künye\'den çıkarsanız ya da yan tuşla kilitlerseniz alarm ancak '
                          'yakındaki bir telefonla Bluetooth bağlantısı sürüyorsa gelir (Apple kuralı): '
                          'Künye\'yi açık bırakın. Künye\'yi uygulama değiştiricide yukarı kaydırıp '
                          'KAPATIRSANIZ alarm hiç gelmez. Sessiz modda da çalar, ama iPhone\'un sesini '
                          'Künye açamaz: sesi sonuna kadar açın. Telefon kapalıysa ya da menzil dışındaysa ulaşmaz.'
                    : 'Kilitli ekranda ve başka uygulamadayken de dinler (bildirimde "Tahliye alarmı '
                          'dinleniyor" görünür). Künye\'yi son uygulamalardan kaydırıp KAPATMAYIN. '
                          'Sessiz modda da çalar; telefon kapalıysa ya da menzil dışındaysa ulaşmaz.',
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => loudSelfTest(context),
                    icon: const Icon(Icons.volume_up),
                    label: const Text('Bu telefonda dene'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _lockedTest(context),
                    icon: Icon(Platform.isIOS ? Icons.phone_iphone : Icons.lock_clock),
                    label: Text(
                      Platform.isIOS ? 'Cepteyken dene (10 sn)' : 'Kilitliyken dene (10 sn)',
                    ),
                  ),
                  TextButton(
                    onPressed: () async {
                      final yes = await confirm(
                        context,
                        title: 'Alarm kaydı kaldırılsın mı?',
                        body: 'Bu telefon artık tahliye alarmı almaz.',
                        yes: 'Kaldır',
                        color: Palette.danger,
                      );
                      if (yes != true) return;
                      try {
                        await app.unenroll();
                      } catch (e) {
                        if (context.mounted) showError(context, e);
                      }
                    },
                    child: const Text('Kaydı kaldır'),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class QrShowPage extends StatefulWidget {
  const QrShowPage({super.key, required this.data, required this.title, this.warning});

  final Uint8List data;
  final String title;
  final String? warning;

  @override
  State<QrShowPage> createState() => _QrShowPageState();
}

class _QrShowPageState extends State<QrShowPage> {
  late final _frames = QrFrames(widget.data);
  int _i = 0;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    keepScreenOn(true);
    // Tek kare de her turda yeniden çizilir: içindeki saat alıcıya saat farkını ölçtürür.
    _t = Timer.periodic(const Duration(milliseconds: 280), (_) {
      setState(() => _i = (_i + 1) % _frames.length);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    keepScreenOn(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: subBar(widget.title),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final size = min(box.maxWidth - 32, box.maxHeight * 0.62);
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (widget.warning != null)
                  Notice(widget.warning!, color: Palette.warn, icon: Icons.key),
                Center(
                  child: QrImageView(
                    data: _frames.frame(_i, DateTime.now().millisecondsSinceEpoch),
                    size: size,
                    padding: const EdgeInsets.all(14),
                    backgroundColor: Colors.white,
                    errorCorrectionLevel: QrErrorCorrectLevel.M,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  _frames.length > 1
                      ? 'Kare ${_i + 1} / ${_frames.length} · kendiliğinden döner'
                      : 'Tek kare',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Karşı telefonda Eşitle → QR OKUT\'u açın, kamerayı bu ekrana tutun. '
                  'Parlaklığı artırın; tüm kareler okununca kendiliğinden biter.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Kapat')),
              ],
            );
          },
        ),
      ),
    );
  }
}

class QrScanPage extends StatefulWidget {
  const QrScanPage({super.key, this.enroll = false});

  /// Alarm kaydı modu: yalnızca "ekip telefonlarını alarma kaydet" QR'ı kabul edilir.
  final bool enroll;

  @override
  State<QrScanPage> createState() => _QrScanPageState();
}

class _QrScanPageState extends State<QrScanPage> {
  final _ctrl = MobileScannerController(
    detectionTimeoutMs: 100,
    formats: const [BarcodeFormat.qrCode],
  );
  var _col = FrameCollector();
  bool _busy = false;
  String? _hint;

  Future<void> _onDetect(BarcodeCapture cap) async {
    if (_busy) return;
    for (final b in cap.barcodes) {
      final text = b.rawValue;
      if (text == null) continue;
      final r = _col.add(text, DateTime.now().millisecondsSinceEpoch);
      if (!r.ours) {
        setState(() => _hint = 'Bu QR bir Künye kodu değil.');
        continue;
      }
      final done = r.done;
      setState(() => _hint = null);
      if (done == null) continue;
      _busy = true;
      HapticFeedback.mediumImpact();
      final enrollment = Enrollment.tryDecode(done);
      if (!mounted) return;
      if (widget.enroll || enrollment != null) {
        if (widget.enroll && enrollment != null) {
          Navigator.pop(context, (enrollment, _col.skew));
        } else {
          setState(
            () => _hint = widget.enroll
                ? 'Bu QR alarm kaydı değil. Görevli cihazında: Eşitle → "Ekip telefonlarını '
                      'alarma kaydet".'
                : 'Bu bir alarm kayıt QR\'ı: görev listesindeki "Alarm için bu telefonu kaydet" '
                      'düğmesini kullanın.',
          );
        }
        return;
      }
      try {
        final r = await app.receive(done, skew: _col.skew, fromQr: true);
        if (mounted) Navigator.pop(context, r);
      } on FormatException catch (e) {
        if (mounted) setState(() => _hint = e.message);
      } catch (e) {
        if (mounted) setState(() => _hint = 'KAYDEDİLEMEDİ: $e');
      }
      return;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = _col.total;
    return Scaffold(
      appBar: subBar('QR okut'),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _ctrl,
            onDetect: _onDetect,
            errorBuilder: (context, error) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Kamera açılamadı (${error.errorCode.name}). Telefon ayarlarından '
                  'Künye\'ye kamera izni verin.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 18),
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: double.infinity,
              color: Colors.black.withValues(alpha: 0.7),
              padding: clearNav(context, const EdgeInsets.fromLTRB(16, 14, 16, 28)),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LinearProgressIndicator(
                    value: total == 0 ? null : _col.received / total,
                    minHeight: 10,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    total == 0
                        ? 'Kamerayı karşı telefondaki QR\'a tutun'
                        : 'Okunan kare: ${_col.received} / $total',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (_hint != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      _hint!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.amberAccent, fontSize: 16),
                    ),
                  ],
                  if (_busy && _hint != null)
                    TextButton(
                      onPressed: () => setState(() {
                        _col = FrameCollector();
                        _busy = false;
                        _hint = null;
                      }),
                      child: const Text('Tekrar dene', style: TextStyle(color: Colors.white)),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
