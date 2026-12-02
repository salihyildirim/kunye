/// "Bul": kişinin telefonunu Bluetooth sinyaliyle arama (görevli cihazı).
///
/// Sinyal güçlendikçe yaklaşılıyor demektir. Telefon göğse yaslanıp yavaşça
/// dönülürse sinyalin en güçlü olduğu yön kişinin yönüdür: gövde arkadan gelen
/// sinyali keser. Metre yazılmaz; Bluetooth sinyalinden mesafe güvenilir
/// çıkarılamaz (aynı uzaklıkta duvar, gövde ve cep sinyali kat kat değiştirir).
/// Son metrelerde kişinin telefonu "bulma sinyali" ile çaldırılır, sesinden bulunur.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../alarm/alarm_service.dart';
import '../core/fmt.dart';
import '../core/fold.dart';
import '../core/model.dart';
import 'actions.dart';
import 'reach.dart';
import 'scope.dart';
import 'theme.dart';
import 'widgets.dart';

/// Son ölçüm bundan eskiyse sinyal "yok" sayılır (takipte saniyede birkaç kez gelir).
const _stale = Duration(seconds: 8);

/// "En güçlü" bu kadar geriye bakar: bir tur dönmek ~15 sn sürer.
const _peakWindow = Duration(seconds: 20);

class FindPage extends StatefulWidget {
  const FindPage({super.key, required this.person, required this.name, this.area});

  final String person;
  final String name;

  /// Bulma sinyalinin gideceği enkaz (kayıt ve telefonda gösterilen kod için).
  final String? area;

  @override
  State<FindPage> createState() => _FindPageState();
}

class _FindPageState extends State<FindPage> {
  Timer? _timer;
  DateTime? _sampleAt;
  double? _fast, _slow;
  final _recent = <(DateTime, double)>[];
  bool _sending = false;

  /// Bu ekrandan gönderilen son bulma sinyali (yanıtı burada gösterilir).
  String? _findId;

  @override
  void initState() {
    super.initState();
    // Yalnız bu kişinin telefonu ölçülür: ötekiler her saniye uyandırılmaz.
    app.alarm.track(true, person: widget.person);
    _timer = Timer.periodic(const Duration(milliseconds: 400), (_) => _tick());
  }

  @override
  void dispose() {
    _timer?.cancel();
    app.alarm.track(false);
    super.dispose();
  }

  void _tick() {
    final s = app.alarm.signalOf(widget.person);
    if (s != null && s.at != _sampleAt) {
      _sampleAt = s.at;
      final v = s.rssi.toDouble();
      // Hızlı ve yavaş ortalama: farkları sinyalin güçlenip zayıfladığını
      // gösterir, tek tek ölçümlerin (±5 dB) titremesini yutar.
      final f = _fast = _fast == null ? v : _fast! + 0.5 * (v - _fast!);
      _slow = _slow == null ? v : _slow! + 0.15 * (v - _slow!);
      _recent.add((s.at, f));
    }
    final now = DateTime.now();
    _recent.removeWhere((e) => now.difference(e.$1) > _peakWindow);
    if (mounted) setState(() {});
  }

  Future<void> _ring() async {
    setState(() => _sending = true);
    final reachable = switch (app.alarm.reach(widget.person).state) {
      Reach.near || Reach.relay => true,
      _ => false,
    };
    final err = await app.sendAlarm(widget.area ?? '', [widget.person], find: true);
    if (!mounted) return;
    if (err == null) {
      final sent = app.store?.snap.alarms.values
          .where((a) => a.find && a.to.contains(widget.person))
          .fold<AlarmInfo?>(null, (a, b) => a == null || b.ev.compareTo(a.ev) > 0 ? b : a);
      _findId = sent?.id;
    }
    setState(() => _sending = false);
    snack(
      context,
      err ??
          (reachable
              ? 'Bulma sinyali gönderildi: telefon alınca çalar, sesine yönelin. '
                  'Ses gelmezse sinyal gücüyle arayın.'
              : 'Bulma sinyali gönderildi ama kişinin telefonu şu an duyulmuyor: menzile girince '
                  'çalar. Sinyal gücüyle arayın.'),
      color: err == null ? (reachable ? Palette.ok : Palette.warn) : Palette.danger,
      seconds: 8,
    );
  }

  /// Bulma sinyalinin telefondan gelen yanıtı.
  (String, Color)? _answer() {
    final id = _findId;
    if (id == null) return null;
    final ack = app.store?.snap.alarms[id]?.acks[widget.person];
    return switch (ack?.$1) {
      AckState.seen => ('Telefon: "ALDIM" dedi ${hm(ack!.$2.w)}', Palette.ok),
      AckState.ringing => ('Telefon: ÇALIYOR, sesine yönelin', Palette.ok),
      AckState.failed => ('Telefon: SES ÇIKMADI. Sinyal gücüyle arayın', Palette.danger),
      AckState.clock => ('Telefon: SAAT FARKI, sinyali reddetti', Palette.danger),
      null => ('Bulma sinyali gönderildi, telefondan yanıt bekleniyor', Palette.warn),
    };
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final s = app.alarm.signalOf(widget.person);
    final fast = _fast;
    final live = s != null && fast != null && DateTime.now().difference(s.at) <= _stale;
    final near = app.alarm.reach(widget.person).state == Reach.near;
    // -100 dBm (yok gibi) … -40 dBm (yanı başında) → 0 … 1
    double level(double dbm) => ((dbm + 100) / 60).clamp(0.0, 1.0);
    final peak = _recent.isEmpty ? null : _recent.map((e) => e.$2).reduce((a, b) => a > b ? a : b);
    final diff = live ? fast - (_slow ?? fast) : 0.0;
    // Ölçülen şey söylenir (sinyal), hareket değil: arayan yerinde dönerken de değişir.
    final (trend, trendIcon, trendColor) = !live
        ? near
            ? ('ÖLÇÜLEMİYOR', Icons.bluetooth_connected, Palette.warn)
            : ('YOK', Icons.signal_cellular_off, Palette.danger)
        : diff >= 2.5
            ? ('GÜÇLENİYOR', Icons.arrow_upward, Palette.ok)
            : diff <= -2.5
                ? ('ZAYIFLIYOR', Icons.arrow_downward, Palette.danger)
                : ('SABİT', Icons.drag_handle, cs.onSurfaceVariant);
    final answer = _answer();

    return Scaffold(
      appBar: AppBar(title: Text('Bul: ${widget.name}')),
      body: ListView(
        padding: clearNav(context, const EdgeInsets.all(16)),
        children: [
          ReachRow(widget.person),
          const SizedBox(height: 16),
          Row(children: [
            Icon(trendIcon, size: 48, color: trendColor),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Sinyal', style: TextStyle(fontSize: 15, color: cs.onSurfaceVariant)),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(trend,
                      style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: trendColor)),
                ),
              ]),
            ),
          ]),
          const SizedBox(height: 12),
          LayoutBuilder(builder: (context, c) {
            final w = c.maxWidth;
            return SizedBox(
              height: 56,
              child: Stack(children: [
                Container(
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                if (fast != null)
                  Container(
                    width: w * level(fast),
                    decoration: BoxDecoration(
                      color: live ? Palette.ok : cs.outline,
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                if (peak != null && live)
                  Positioned(
                    left: (w * level(peak) - 3).clamp(0.0, w - 6),
                    top: 0,
                    bottom: 0,
                    child: Container(width: 6, color: cs.onSurface),
                  ),
              ]),
            );
          }),
          const SizedBox(height: 6),
          Text(
            fast == null
                ? 'Sinyal bekleniyor…'
                : [
                    'Sinyal ${signalWord(fast.round())} (${fast.round()} dBm)',
                    if (peak != null && live) 'son 20 sn\'nin en güçlüsü: ${peak.round()} dBm (dikey çizgi)',
                    if (!live && s != null) 'son ölçüm ${DateTime.now().difference(s.at).inSeconds} sn önce',
                  ].join(' · '),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          const Notice(
            'Yön bulmak için: telefonu göğsünüze yaslayın ve yavaşça kendi etrafınızda bir tur '
            'dönün. Sinyalin en güçlü olduğu yön kişinin yönüdür (gövdeniz arkadan gelen sinyali '
            'keser). O yöne birkaç adım atıp tekrarlayın. Enkazda sinyal boşluklardan sekerek '
            'gelir: güçlü yön çoğu zaman sinyalin geçtiği açıklıktır.',
            icon: Icons.explore_outlined,
          ),
          if (!live && near)
            const Notice(
              'Telefon yakında görülüyor ama sinyali şu an ölçülemiyor. Telefonunu çaldırıp '
              'sesinden bulun.',
              color: Palette.warn,
              icon: Icons.info_outline,
            )
          else if (!live)
            Notice(
              'Sinyal yoksa: kişinin telefonu kapalı, Bluetooth\'u kapalı ya da menzil dışında '
              'olabilir.${Platform.isIOS ? '' : ' Kilitli iPhone, Android telefona Bluetooth\'ta görünmeyebilir.'}',
              color: Palette.warn,
              icon: Icons.info_outline,
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(64)),
            onPressed: _sending || !app.alarm.canSend ? null : _ring,
            icon: const Icon(Icons.volume_up),
            label: const Text('TELEFONUNU ÇALDIR (bulma sinyali)'),
          ),
          if (answer != null) ...[
            const SizedBox(height: 8),
            Text(answer.$1, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: answer.$2)),
          ],
          const SizedBox(height: 8),
          Text(
            'Kişinin telefonu siren, fener ve titreşimle çalar; ekranında "SİZİ ARIYORLAR" yazar. '
            'Kişi ALDIM\'a basınca susar.',
            style: TextStyle(color: cs.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
