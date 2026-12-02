/// Tahliye / yoklama ekranı: alanda görünen herkes listelenir (sayım açıkken
/// sonradan gelen de eklenir), toplanma noktasında görülen işaretlenir;
/// "hesapta olmayan" sayısı dev puntoyla.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/fmt.dart';
import '../core/fold.dart';
import '../core/model.dart';
import 'actions.dart';
import 'scope.dart';
import 'theme.dart';
import 'widgets.dart';

class RollCallPage extends StatefulWidget {
  const RollCallPage({super.key, required this.id});

  final String id;

  @override
  State<RollCallPage> createState() => _RollCallPageState();
}

class _RollCallPageState extends State<RollCallPage> {
  /// İşaretlemeden hemen sonra satırlar kayar; eldivenle ikinci dokunuş alttaki
  /// kişiyi yanlışlıkla "çıktı" yapmasın.
  bool _cooldown = false;

  /// Kalabalık sayımda (kamp, 50+ kişi) toplanma noktasında ismi hızlı bulmak için.
  String _q = '';

  @override
  void initState() {
    super.initState();
    keepScreenOn(true); // sayım sürerken ekran kararmasın
  }

  @override
  void dispose() {
    keepScreenOn(false);
    super.dispose();
  }

  Future<void> _check(RollCall rc, String p) async {
    HapticFeedback.mediumImpact();
    setState(() => _cooldown = true);
    final m = ScaffoldMessenger.of(context);
    try {
      final evs = await st.check(rc, p);
      m.hideCurrentSnackBar();
      m.showSnackBar(SnackBar(
        content: Text('${st.snap.nameOf(p)} sayıldı',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        duration: const Duration(seconds: 8),
        action: SnackBarAction(
          label: 'GERİ AL',
          onPressed: () => st.undoAll(evs).catchError((Object e) {
            m.showSnackBar(SnackBar(
                backgroundColor: Palette.danger, content: Text('GERİ ALINAMADI: $e')));
            return const <Ev>[];
          }),
        ),
      ));
    } catch (e) {
      if (mounted) showError(context, e);
    }
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (mounted) setState(() => _cooldown = false);
  }

  @override
  Widget build(BuildContext context) {
    final store = st;
    return ListenableBuilder(
      listenable: Listenable.merge([store, app.alarm]),
      builder: (context, _) {
        final s = store.snap;
        final rc = s.rollCalls[widget.id];
        if (rc == null) return const Scaffold(body: Center(child: Text('Sayım bulunamadı')));
        // Her kişi kendisine giden son alarmla okunur (toplu + tek kişilik karışık olabilir).
        final alarms =
            rc.evac ? s.alarmByPerson(rc.area, since: rc.start) : const <String, AlarmInfo>{};
        final clockAcks = alarms.entries.where((e) => e.value.acks[e.key]?.$1 == AckState.clock);
        final color = rc.evac ? Palette.danger : Palette.outside;
        final expected = s.expectedOf(rc);
        final missing = s.missingOf(rc);
        final counted = [for (final p in expected) if (!missing.contains(p)) p];
        final all = missing.isEmpty;
        final q = trFold(_q);
        bool shown(String p) => q.isEmpty || trFold('${s.nameOf(p)} ${s.members[p]?.tim ?? ''}').contains(q);
        // Enkazın tahliyesini yalnızca o enkazın cihazı yürütür; diğerleri izler.
        final site = s.areas[rc.area]?.isSite == true;
        final mine = !app.readOnly && (!site || app.authority == rc.area);
        return Scaffold(
          appBar: AppBar(
            backgroundColor: color,
            foregroundColor: Colors.white,
            title: Text('${rc.evac ? 'TAHLİYE' : 'YOKLAMA'} · ${s.areas[rc.area]?.code ?? ''}'),
          ),
          body: Tick(
            every: const Duration(seconds: 5),
            builder: (context) => Column(children: [
              Container(
                width: double.infinity,
                color: all ? Palette.ok : color,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Column(children: [
                  Text(
                    all ? (rc.open ? 'HERKES SAYILDI' : 'SAYIM BİTTİ') : 'HESAPTA OLMAYAN',
                    style: const TextStyle(
                        color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900),
                  ),
                  Text(
                    all
                        ? '${expected.length} / ${expected.length}'
                        : '${missing.length} / ${expected.length}',
                    style: const TextStyle(
                        color: Colors.white, fontSize: 60, height: 1.1, fontWeight: FontWeight.w900),
                  ),
                  Text(
                    'Başladı ${hm(rc.start.w)} · '
                    '${rc.end == null ? dur(store.now - rc.start.w) : 'bitti ${hm(rc.end!.w)}'}',
                    style: const TextStyle(color: Colors.white, fontSize: 16),
                  ),
                ]),
              ),
              Expanded(
                child: ListView(
                  padding: clearNav(context, const EdgeInsets.all(12)),
                  children: [
                    if (!mine && rc.open)
                      Notice(
                        'Bu sayımı ${s.areas[rc.area]?.code ?? ''} güvenlik cihazı yürütüyor; '
                        'siz izliyorsunuz. Gerekirse "Devret" ile o enkazın rolünü alın.',
                        color: Palette.other,
                        icon: Icons.visibility_outlined,
                      ),
                    // Tek, kısa uyarı: ekranın asıl işi liste.
                    Text(
                      '${rc.evac ? 'Sinyal: ${Signal.tahliye.pattern}. ' : ''}'
                      'Liste kayda göredir; herkesi toplanma noktasında yüz yüze teyit edin.',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    // Telefon hangi saatin yanlış olduğunu bilemez; çok telefon
                    // aynı şeyi diyorsa yanlış olan büyük ihtimalle bu cihazdır.
                    if (clockAcks.length >= 2)
                      const Notice(
                        'Birden çok telefon SAAT FARKI bildirdi: önce BU cihazın saatini kontrol '
                        'edin (Ayarlar → Tarih ve saat → Otomatik), sonra yeniden gönderin.',
                        color: Palette.danger,
                      ),
                    ..._alarmActions(rc, missing, alarms, mine),
                    if (expected.length > 12)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: TextField(
                          decoration: const InputDecoration(
                            prefixIcon: Icon(Icons.search),
                            hintText: 'İsim ara',
                            isDense: true,
                          ),
                          onChanged: (v) => setState(() => _q = v),
                        ),
                      ),
                    for (final p in missing)
                      if (shown(p)) _row(s, rc, p, done: false, mine: mine, alarm: alarms[p]),
                    if (counted.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
                        child: Text('Sayılanlar (${counted.length})',
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                      ),
                    for (final p in counted)
                      if (shown(p)) _row(s, rc, p, done: true, mine: mine, alarm: alarms[p]),
                  ],
                ),
              ),
            ]),
          ),
          // Alt çubukta: "geri al" bildirimi bunun ÜSTÜNDE çıkar, düğmeyi örtmez.
          bottomNavigationBar: rc.open && mine
              ? SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: HoldButton(
                      label: all ? 'SAYIMI BİTİR' : 'EKSİKLE BİTİR (${missing.length})',
                      color: all ? Palette.ok : Palette.danger,
                      icon: Icons.flag,
                      onConfirmed: () async {
                        try {
                          await store.endRollCall(rc);
                          if (context.mounted) Navigator.pop(context);
                        } catch (e) {
                          if (context.mounted) showError(context, e);
                        }
                      },
                    ),
                  ),
                )
              : null,
        );
      },
    );
  }

  /// Telefon alarmı: kendisine giden son alarma "aldım" demeyen eksiklere
  /// (hiç alarm gitmemişler dahil) tekrar gönder (korna sinyaline ek).
  List<Widget> _alarmActions(
      RollCall rc, List<String> missing, Map<String, AlarmInfo> alarms, bool mine) {
    if (!rc.evac || !rc.open || !mine || !app.alarm.canSend) return const [];
    final quiet = [for (final p in missing) if (alarms[p]?.acks[p]?.$1 != AckState.seen) p];
    if (quiet.isEmpty) return const [];
    return [
      OutlinedButton.icon(
        onPressed: () async {
          final m = ScaffoldMessenger.of(context);
          final err = await app.sendAlarm(rc.area, quiet);
          m.showSnackBar(SnackBar(
            backgroundColor: err == null ? Palette.ok : Palette.danger,
            content: Text(err ?? 'Telefon alarmı ${quiet.length} kişiye yeniden gönderildi.'),
          ));
        },
        icon: const Icon(Icons.vibration),
        label: Text(alarms.isEmpty
            ? 'Telefon alarmı gönder (${quiet.length})'
            : 'Yanıtsızlara telefon alarmı (${quiet.length})'),
      ),
      const SizedBox(height: 10),
    ];
  }

  /// Satırdaki telefon durumu: alarmın gerçek sonucu, yoksa "yanıt yok".
  (String, Color)? _phone(AlarmInfo? alarm, String p) {
    if (alarm == null || !alarm.to.contains(p)) return null;
    final ack = alarm.acks[p];
    // Telefon yanıtı yüz yüze teyidin yerine geçmez: "aldım" bile danışma bilgisidir.
    return switch (ack?.$1) {
      AckState.seen => ('Telefon "aldım" dedi ${hm(ack!.$2.w)}', Palette.ok),
      AckState.ringing => ('Telefon: çalıyor, henüz "aldım" yok', Palette.warn),
      AckState.failed => ('Telefon: SES ÇIKMADI', Palette.danger),
      AckState.clock => ('Telefon: SAAT FARKI, alarmı reddetti', Palette.danger),
      null => ('Telefon: alarm gitti, yanıt yok', Palette.warn),
    };
  }

  Widget _row(Snapshot s, RollCall rc, String p,
      {required bool done, required bool mine, AlarmInfo? alarm}) {
    final m = s.members[p];
    final l = s.loc[p];
    final wasInside = rc.evac &&
        ((l?.area == rc.area && l?.zone == Zone.inside) || s.conflictOf(p, rc.area) != null);
    final late = !rc.expected.contains(p);
    final seen = rc.seen[p];
    final phone = _phone(alarm, p);
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      constraints: const BoxConstraints(minHeight: 80),
      decoration: BoxDecoration(
        color: done ? Palette.ok.withValues(alpha: 0.08) : cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: done ? Palette.ok : (wasInside ? Palette.danger : cs.outlineVariant),
          width: done || wasInside ? 2.5 : 1,
        ),
      ),
      padding: const EdgeInsets.all(10),
      child: Row(children: [
        done
            ? const Icon(Icons.check_circle, color: Palette.ok, size: 46)
            : SpecBadge(m?.spec ?? Spec.diger),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(s.nameOf(p), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            Text(
              done && seen != null
                  ? 'Sayıldı ${hm(seen.w)} · ${seen.by}'
                  : [
                      if (wasInside) seen != null ? 'SAYILDIKTAN SONRA YİNE İÇERİDE' : 'İÇERİDEYDİ',
                      if (late) 'sayım başladıktan sonra kayda geçti',
                      if (m != null && m.tim.isNotEmpty) m.tim,
                    ].join(' · '),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: wasInside && !done ? Palette.danger : cs.onSurfaceVariant,
              ),
            ),
            if (phone != null && !done)
              Row(children: [
                Icon(Icons.vibration, size: 18, color: phone.$2),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(phone.$1,
                      style: TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w800, color: phone.$2)),
                ),
              ]),
          ]),
        ),
        if (!done && rc.open && mine)
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Palette.ok,
              minimumSize: const Size(124, 64),
            ),
            onPressed: _cooldown ? null : () => _check(rc, p),
            child: Text(rc.evac ? 'ÇIKTI ✓' : 'SAYILDI ✓'),
          ),
      ]),
    );
  }
}
