/// Ekranlar arası ortak eylemler: taşıma (yetki kuralıyla), geri alma,
/// sayım/tahliye, sinyal, gelen/misafir ekleme, dışa aktarma.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../core/app_state.dart';
import '../core/export.dart';
import '../core/fmt.dart';
import '../core/fold.dart';
import '../core/ids.dart';
import '../core/model.dart';
import '../core/store.dart';
import 'person_page.dart';
import 'rollcall_page.dart';
import 'scope.dart';
import 'theme.dart';
import 'widgets.dart';

OpStore get st => app.store!;

void snack(BuildContext context, String msg,
    {Color? color, SnackBarAction? action, int seconds = 4}) {
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    content: Text(msg, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
    backgroundColor: color,
    duration: Duration(seconds: seconds),
    action: action,
  ));
}

/// Kayıt hatası asla sessiz geçmez: sahada "kaydedildi sanılan" giriş en tehlikelisi.
void showError(BuildContext context, Object e) => snack(
      context,
      'KAYDEDİLEMEDİ: ${e is FormatException ? e.message : e}',
      color: Palette.danger,
      seconds: 10,
    );

Future<bool?> confirm(
  BuildContext context, {
  required String title,
  required String body,
  required String yes,
  String no = 'Vazgeç',
  Color? color,
}) =>
    showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(body, style: const TextStyle(fontSize: 17)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(no)),
          FilledButton(
            style: color == null ? null : FilledButton.styleFrom(backgroundColor: color),
            onPressed: () => Navigator.pop(c, true),
            child: Text(yes),
          ),
        ],
      ),
    );

Future<String?> ask(
  BuildContext context, {
  required String title,
  String initial = '',
  String? hint,
  String ok = 'Kaydet',
  TextInputType? keyboard,
}) async {
  final c = TextEditingController(text: initial);
  final r = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        keyboardType: keyboard,
        textCapitalization: TextCapitalization.sentences,
        style: const TextStyle(fontSize: 19),
        decoration: InputDecoration(hintText: hint),
        onSubmitted: (v) => Navigator.pop(ctx, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Vazgeç')),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(ok)),
      ],
    ),
  );
  final v = r?.trim() ?? '';
  return v.isEmpty ? null : v;
}

void openPerson(BuildContext context, String id) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => PersonPage(id: id)));

/// Başka bir enkazın cihazına göre İÇERİDE olan kişileri taşımadan önce sorar.
/// Dönüş: null = vazgeçildi; aksi halde teyit edilen (görülen) iddia kimlikleri
/// (boş liste = teyitsiz taşı; kişi o enkazda içeride sayılmaya devam eder).
Future<List<String>?> confirmClaims(
    BuildContext context, List<String> ids, String area, Zone zone) async {
  final s = st.snap;
  final claims = [
    for (final p in ids)
      for (final c in s.claims[p]?.entries ?? const <MapEntry<String, Ev>>[])
        if (c.key != app.authority && !(area == c.key && zone == Zone.inside)) (p, c.key, c.value),
  ];
  if (claims.isEmpty) return const [];
  final who = [
    for (final (p, site, _) in claims) '${s.nameOf(p)} (${s.areas[site]?.code ?? site})',
  ].join(', ');
  final choice = await showDialog<int>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Enkaz kaydına göre İÇERİDE'),
      content: Text(
        '$who enkaz güvenlik cihazının kaydına göre hâlâ içeride. Çıkışı o enkazın '
        'güvenlik sorumlusu kaydeder.',
        style: const TextStyle(fontSize: 17),
      ),
      actionsOverflowDirection: VerticalDirection.up,
      actionsOverflowButtonSpacing: 8,
      actions: [
        OutlinedButton(
          style: OutlinedButton.styleFrom(foregroundColor: Palette.danger),
          onPressed: () => Navigator.pop(c, 2),
          child: const Text('Telsizle teyit ettim: çıktı'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(c, 1),
          child: const Text('Teyitsiz taşı (içeride kalır)'),
        ),
        FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Vazgeç')),
      ],
    ),
  );
  return switch (choice) {
    2 => [for (final (_, _, ev) in claims) ev.id],
    1 => const [],
    _ => null,
  };
}

/// Taşır. Bir enkazın kendi cihazına göre içeride olan kişiyi başka bir cihaz
/// çıkarmak isterse teyit sorar; teyitsiz taşıma kaydı çelişki olarak kalır.
Future<void> doMove(BuildContext context, List<String> ids, String area, Zone zone,
    {VoidCallback? done}) async {
  if (ids.isEmpty || app.readOnly) return;
  final ok = await confirmClaims(context, ids, area, zone);
  if (ok == null || !context.mounted) return;
  final s = st.snap;
  bool all(bool Function(Loc? l) f) => ids.every((p) => f(s.loc[p]));
  // Enkaz cihazında kendi enkazı için sahadaki dil: "GİRDİ" / "ÇIKTI".
  final own = app.device.role == Role.enkaz && area == app.device.site;
  final verb = own && zone == Zone.inside
      ? 'GİRDİ'
      : own && all((l) => l?.area == area && l?.zone == Zone.inside)
          ? 'ÇIKTI'
          : '→ ${s.spot(area, zone)}';
  try {
    final ev = await st.move(ids, area, zone, ok: ok);
    HapticFeedback.lightImpact();
    done?.call();
    if (!context.mounted) return;
    final names = ids.length <= 3 ? ids.map(st.snap.nameOf).join(', ') : '${ids.length} kişi';
    undoSnack(context, '$names $verb · ${hm(ev.w)}', ev);
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}

void undoSnack(BuildContext context, String msg, Ev ev) {
  final m = ScaffoldMessenger.of(context);
  snack(
    context,
    msg,
    seconds: 8,
    action: SnackBarAction(
      label: 'GERİ AL',
      onPressed: () async {
        HapticFeedback.mediumImpact();
        try {
          await st.undo(ev);
          m.showSnackBar(const SnackBar(content: Text('Geri alındı (kayıtta görünür).')));
        } catch (e) {
          m.showSnackBar(SnackBar(
            backgroundColor: Palette.danger,
            content: Text('GERİ ALINAMADI: $e'),
          ));
        }
      },
    ),
  );
}

/// Seçili kişiler için hedefler; cihaz rolüne göre.
List<Dest> destinations(BuildContext context, Snapshot s, List<String> ids, {VoidCallback? done}) {
  Dest d(String label, String area, Zone z) =>
      Dest(label, styleOf(s.areas[area], z), () => doMove(context, ids, area, z, done: done));
  final site = app.device.role == Role.enkaz ? app.device.site : null;
  return [
    if (site != null && s.areas[site] != null) ...[
      d('İÇERİ', site, Zone.inside),
      d('DIŞARI', site, Zone.out),
    ],
    d('ANAKAMP', campId, Zone.none),
    for (final a in s.sites)
      if (a.id != site) d(a.code, a.id, Zone.out),
    d('YOLDA', transitId, Zone.none),
    d('DİĞER', otherId, Zone.none),
  ];
}

Future<void> moveSheet(BuildContext context, List<String> ids) => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Nereye?', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              for (final d in destinations(context, st.snap, ids))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: d.style.color,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(64),
                    ),
                    onPressed: () {
                      Navigator.pop(c);
                      d.onTap();
                    },
                    icon: Icon(d.style.icon),
                    label: Text(d.label),
                  ),
                ),
            ],
          ),
        ),
      ),
    );

Future<void> addSite(BuildContext context) async {
  final name = await ask(
    context,
    title: 'Enkaz (çalışma sahası) ekle',
    hint: 'A-1, B-2a ya da TUR01-0001 · adres',
  );
  if (name == null || !context.mounted) return;
  // Aynı enkaz iki cihazda ayrı açılırsa kişiler iki ayrı kayda bölünür.
  final twin = st.snap.areas.values.where((a) => a.isSite && trFold(a.name) == trFold(name));
  if (twin.isNotEmpty) {
    final go = await confirm(
      context,
      title: '"$name" zaten var',
      body: 'Aynı enkazı ikinci kez açmak kişileri iki ayrı kayda böler. Bu enkaz başka bir '
          'cihazdan geldiyse onu kullanın.',
      yes: 'Yine de ekle',
    );
    if (go != true || !context.mounted) return;
  }
  try {
    await st.putSite(newId(6), name);
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}

/// Sayım/tahliye başlatır (açık uygun sayım varsa onu açar). Tahliye sinyali
/// ve açık yoklamanın kesilmesi aynı anda kayda geçer. Telefon alarmı açıksa
/// içerideki herkesin telefonuna da alarm gider (korna sinyaline EK olarak).
Future<void> startRollCall(BuildContext context, String area, {required bool evac}) async {
  final open = st.snap.openRollCall(area);
  // Yeni bir tahliye mi başlıyor? (store aynı kuralla karar verir.)
  final fresh = evac && (open == null || !open.evac);
  // Telefon alarmı kayıttan BAĞIMSIZ gider: diske yazılamaması tahliye alarmını
  // geciktirmemeli. Enkazda içeridekiler, kampta oradaki herkes.
  final a = st.snap.areas[area];
  final targets = !fresh
      ? const <String>[]
      : [for (final m in a != null && a.isSite ? st.snap.inside(area) : st.snap.people(area)) m.id];
  String? id;
  Object? error;
  try {
    id = await st.startRollCall(area, evac: evac);
  } catch (e) {
    error = e;
  }
  if (targets.isNotEmpty && app.alarm.canSend) {
    final err = await app.sendAlarm(area, targets);
    if (err != null && context.mounted) snack(context, err, color: Palette.warn, seconds: 8);
  } else if (targets.isNotEmpty && app.alarm.sender && context.mounted) {
    // Alarm bu cihazdan gönderilecekti ama ağ çalışmıyor: sessizce atlanmasın.
    snack(context, 'Telefon alarmı GİTMEDİ: ${app.alarm.status}. Kornayı kullanın.',
        color: Palette.danger, seconds: 10);
  }
  if (fresh) {
    for (var i = 0; i < 3; i++) {
      HapticFeedback.vibrate();
      await Future<void>.delayed(const Duration(milliseconds: 350));
    }
  }
  if (!context.mounted) return;
  final rcId = id;
  if (rcId == null) {
    showError(context, error ?? 'Sayım başlatılamadı');
    return;
  }
  await Navigator.push(context, MaterialPageRoute(builder: (_) => RollCallPage(id: rcId)));
}

Future<void> signalSheet(BuildContext context, String area) => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Verilen sinyali kaydet',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              const Text('Telefon korna yerine geçmez. Sinyali düdük/korna ile verin, '
                  'burada kayda geçirin (INSARAG Manual B §6.4).'),
              const SizedBox(height: 12),
              for (final s in Signal.values)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: switch (s) {
                        Signal.tahliye => Palette.danger,
                        Signal.sessizlik => Palette.warn,
                        Signal.devam => Palette.ok,
                      },
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(76),
                    ),
                    onPressed: () async {
                      Navigator.pop(c);
                      if (s == Signal.tahliye) return startRollCall(context, area, evac: true);
                      try {
                        await st.signal(area, s);
                        HapticFeedback.mediumImpact();
                        if (context.mounted) snack(context, 'Kaydedildi: ${s.label}');
                      } catch (e) {
                        if (context.mounted) showError(context, e);
                      }
                    },
                    child: Column(children: [
                      Text(s.label),
                      Text(s.pattern,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                    ]),
                  ),
                ),
            ],
          ),
        ),
      ),
    );

/// Telefon alarmı: içerideki herkese ya da seçilen kişilere (Bluetooth, ek kanal).
Future<void> alarmSheet(BuildContext context, String site) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => FractionallySizedBox(heightFactor: 0.92, child: _AlarmSheet(site: site)),
    );

class _AlarmSheet extends StatefulWidget {
  const _AlarmSheet({required this.site});

  final String site;

  @override
  State<_AlarmSheet> createState() => _AlarmSheetState();
}

class _AlarmSheetState extends State<_AlarmSheet> {
  Set<String>? _to;
  bool _test = false;
  bool _busy = false;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    // Menzildeki telefon sayısı canlı kalsın.
    _tick = Timer.periodic(const Duration(seconds: 3), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() => _busy = true);
    final m = ScaffoldMessenger.of(context);
    final n = _to!.length;
    final err = await app.sendAlarm(widget.site, _to!.toList(), test: _test);
    if (!mounted) return;
    Navigator.pop(context);
    final near = app.alarm.nearbyCount;
    final what = _test ? 'Deneme alarmı' : 'Alarm';
    m.showSnackBar(SnackBar(
      backgroundColor: err == null && near > 0 ? Palette.ok : Palette.danger,
      duration: const Duration(seconds: 10),
      content: Text(
        err ??
            (near == 0
                ? '$what gönderildi ama MENZİLDE TELEFON YOK: menzile giren telefona '
                    'ulaşır. Kornayı kullanın.'
                : '$what gönderildi: $n kişi · menzilde $near telefon. Yanıtlar sayım '
                    'listesinde ve kayıt defterinde görünür.'),
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([st, app.alarm]),
      builder: (context, _) {
        final s = st.snap;
        final inside = s.inside(widget.site);
        final people = [...inside, ...s.outside(widget.site)];
        final to = _to ??= {for (final m in inside) m.id};
        final running = app.alarm.canSend;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // Başlık ve uyarılar listeyle birlikte kayar: büyük yazıda sabit
            // başlık "GÖNDER" düğmesini ekrandan itiyordu. Deneme anahtarı ve
            // gönder düğmesi her yazı boyunda altta, görünür kalır.
            Expanded(
              child: ListView(children: [
                Text('Telefon alarmı · ${s.areas[widget.site]?.code ?? ''}',
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                const SizedBox(height: 8),
                const Notice(
                  'Korna sinyalinin yerine GEÇMEZ. Bluetooth enkaz içinde birkaç metreye düşer; '
                  'telefonu kapalı, sessiz ya da uzak olana ulaşmaz.',
                  color: Palette.warn,
                ),
                Row(children: [
                  Icon(running ? Icons.bluetooth_connected : Icons.bluetooth_disabled,
                      color: running ? Palette.ok : Palette.danger),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(running
                        ? 'Durum: ${app.alarm.status} · menzilde ${app.alarm.nearbyCount} telefon'
                        : 'Durum: ${app.alarm.status}'),
                  ),
                ]),
                if (Platform.isIOS)
                  const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Text(
                      'iPhone: yanıtların gelmesi için Künye açık kalsın, ekranı kilitlemeyin.',
                      style: TextStyle(fontWeight: FontWeight.w700, color: Palette.warn),
                    ),
                  ),
                Wrap(children: [
                  TextButton(
                    onPressed: () => setState(() => _to = {for (final m in inside) m.id}),
                    child: Text('İçerideki herkes (${inside.length})'),
                  ),
                  TextButton(onPressed: () => setState(to.clear), child: const Text('Hiçbiri')),
                ]),
                for (final m in people)
                  CheckboxListTile(
                    value: to.contains(m.id),
                    onChanged: (v) => setState(() => v == true ? to.add(m.id) : to.remove(m.id)),
                    title: Text(s.nameOf(m.id),
                        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                    subtitle: Text(inside.contains(m) ? 'İÇERİDE' : 'dışarıda'),
                  ),
              ]),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Deneme alarmı (tatbikat)'),
              value: _test,
              onChanged: (v) => setState(() => _test = v),
            ),
            // Önce herkese, sonra tek kişiye gönderilmiş olabilir: "sustur" hepsini keser.
            if (app.liveAlarms(widget.site) case final live when live.isNotEmpty && running)
              TextButton.icon(
                onPressed: () async {
                  final m = ScaffoldMessenger.of(context);
                  final real = live.where((a) => !a.test).length;
                  final finds = live.where((a) => a.find).toList();
                  if (real > 0) {
                    // Gerçek alarmı tek dokunuşla susturmak ölümcül olabilir.
                    final yes = await confirm(
                      context,
                      title: 'GERÇEK alarm susturulsun mu?',
                      body: '${live.length == 1 ? 'Son alarm' : '${live.length} alarmın $real tanesi'} '
                          'deneme değil (son: ${hm(live.last.ev.w)}). Susturursanız telefonlar '
                          '"aldım" demeden susar; sayım listesi buna göre okunmalı.',
                      yes: 'Sustur',
                      color: Palette.danger,
                    );
                    if (yes != true || !context.mounted) return;
                  } else if (finds.isNotEmpty) {
                    // Arama ekibi kişiyi telefonun sesinden buluyor olabilir.
                    final yes = await confirm(
                      context,
                      title: 'Bulma sinyali susturulsun mu?',
                      body: 'Arama ekibi telefonu sesinden buluyor olabilir (gönderildi: '
                          '${hm(finds.last.ev.w)}). Susturursanız kişinin telefonu susar.',
                      yes: 'Sustur',
                      color: Palette.danger,
                    );
                    if (yes != true || !context.mounted) return;
                  }
                  final err = await app.silenceAlarms(widget.site);
                  m.showSnackBar(SnackBar(
                    backgroundColor: err == null ? null : Palette.danger,
                    content: Text(err ??
                        'Uzaktan "sus" komutu gönderildi (${live.length} alarm) ve kayda geçti.'),
                  ));
                },
                icon: const Icon(Icons.notifications_off_outlined),
                label: Text(live.length == 1
                    ? 'Son ${live.single.find ? 'bulma sinyalini' : live.single.test ? 'DENEME alarmını' : 'alarmı'} '
                        'uzaktan sustur (${hm(live.single.ev.w)})'
                    : 'Çalan alarmları uzaktan sustur (${live.length} alarm)'),
              ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: _test ? Palette.transit : Palette.danger,
                    minimumSize: const Size.fromHeight(68),
                  ),
                  onPressed: running && to.isNotEmpty && !_busy ? _send : null,
                  icon: const Icon(Icons.vibration),
                  label: Text('${_test ? 'DENEME ' : ''}ALARMI GÖNDER (${to.length} kişi)'),
                ),
              ),
            ),
          ]),
        );
      },
    );
  }
}

/// Sahada listede olmayan biri (başka kurum, yerel gönüllü) enkaza girecekse
/// adıyla eklenir: içerideki herkes, ekipten olmasa da, sayılmalı.
Future<Member?> addGuest(BuildContext context) async {
  final name = TextEditingController();
  final org = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Misafir ekle'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(
          controller: name,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Ad Soyad'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: org,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Kurum (AFAD, AKUT, gönüllü...)'),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Ekle')),
      ],
    ),
  );
  if (ok != true || name.text.trim().isEmpty) return null;
  final m = Member(
    id: newId(),
    name: name.text.trim(),
    org: org.text.trim().isEmpty ? 'Misafir' : org.text.trim(),
  );
  try {
    await st.putMember(m);
    return m;
  } catch (e) {
    if (context.mounted) showError(context, e);
    return null;
  }
}

Future<void> arrivalsSheet(BuildContext context, String site) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => FractionallySizedBox(heightFactor: 0.9, child: _Arrivals(site: site)),
    );

class _Arrivals extends StatefulWidget {
  const _Arrivals({required this.site});

  final String site;

  @override
  State<_Arrivals> createState() => _ArrivalsState();
}

class _ArrivalsState extends State<_Arrivals> {
  String _q = '';
  Ev? _last;
  String _lastName = '';

  Future<void> _arrive(String id) async {
    final ok = await confirmClaims(context, [id], widget.site, Zone.out);
    if (ok == null || !mounted) return;
    try {
      final ev = await st.move([id], widget.site, Zone.out, ok: ok);
      HapticFeedback.lightImpact();
      setState(() {
        _last = ev;
        _lastName = st.snap.nameOf(id);
      });
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final s = st.snap;
        final q = trFold(_q);
        final list = [
          for (final m in s.active)
            if (s.loc[m.id]?.area != widget.site && (q.isEmpty || trFold(m.name).contains(q))) m,
        ]..sort((a, b) => trCompare(a.name, b.name));
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('${s.areas[widget.site]?.code ?? ''} · sahaya gelen',
                  style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              TextField(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'İsim ara',
                ),
                onChanged: (v) => setState(() => _q = v),
              ),
              if (_last != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(children: [
                    const Icon(Icons.check_circle, color: Palette.ok),
                    const SizedBox(width: 6),
                    Expanded(child: Text('$_lastName sahaya eklendi')),
                    TextButton(
                      onPressed: () async {
                        final ev = _last!;
                        setState(() => _last = null);
                        try {
                          await st.undo(ev);
                        } catch (e) {
                          if (context.mounted) showError(context, e);
                        }
                      },
                      child: const Text('GERİ AL'),
                    ),
                  ]),
                ),
              Expanded(
                child: ListView(
                  children: [
                    for (final m in list)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        minTileHeight: 72,
                        leading: SpecBadge(m.spec),
                        title: Text(s.nameOf(m.id),
                            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                        subtitle: Text(s.placeLabel(s.loc[m.id])),
                        trailing: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: Palette.outside,
                            minimumSize: const Size(96, 56),
                          ),
                          onPressed: () => _arrive(m.id),
                          child: const Text('GELDİ'),
                        ),
                      ),
                  ],
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final m = await addGuest(context);
                      if (m != null) await _arrive(m.id);
                    },
                    icon: const Icon(Icons.person_add_alt_1),
                    label: const Text('Listede yok: misafir ekle'),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// -------------------------------------------------------------- dışa aktarma

String fileSafe(String s) =>
    trFold(s).replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');

String stamp(int t) {
  final d = DateTime.fromMillisecondsSinceEpoch(t);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}${two(d.month)}${two(d.day)}-${two(d.hour)}${two(d.minute)}';
}

/// Dosyayı paylaşım menüsüne verir; paylaşım bitince cihazdaki geçici kopyayı
/// siler (kişisel veri ortada kalmasın).
Future<void> shareBytes(BuildContext context, List<int> bytes, String fileName,
    {String? text}) async {
  final box = context.findRenderObject() as RenderBox?;
  final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
  final dir = await AppState.shareDir();
  await dir.create(recursive: true);
  final f = File('${dir.path}/$fileName');
  await f.writeAsBytes(bytes, flush: true);
  try {
    await SharePlus.instance.share(ShareParams(
      files: [XFile(f.path)],
      // iOS metni dosyanın yanında ayrı bir öğe yapar (AirDrop/Dosyalar iki
      // öğe alır): orada yalnızca konu olarak gider.
      text: Platform.isIOS ? null : text,
      subject: text,
      sharePositionOrigin: origin,
    ));
  } finally {
    await f.delete();
  }
}

Future<void> exportCsv(BuildContext context, {required bool moves}) async {
  final s = st.snap;
  final now = st.now;
  try {
    await shareBytes(
      context,
      utf8.encode(moves ? movesCsv(s) : statusCsv(s, now)),
      '${fileSafe(s.name)}_${moves ? 'hareketler' : 'durum'}_${stamp(now)}.csv',
    );
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}

/// Paket şifrelidir; paylaşım metni ve dosya adı da kişi/görev adı taşımaz
/// (aracı servisler bunları açık görür).
Future<void> shareSyncFile(BuildContext context) async {
  try {
    final bytes = await app.syncPacket();
    if (!context.mounted) return;
    await shareBytes(
      context,
      bytes,
      'kunye_${st.meta.id.substring(0, 4)}_${stamp(st.now)}.kunye',
      text: 'Künye eşitleme paketi. Künye\'de Eşitle → "Dosyadan al" ile açın.',
    );
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}

void showReceived(ScaffoldMessengerState m, Received r) {
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    content: Text(r.text, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
    backgroundColor: r.warn ? Palette.warn : Palette.ok,
    duration: Duration(seconds: r.warn ? 12 : 6),
  ));
}

Future<void> importFile(BuildContext context) async {
  final m = ScaffoldMessenger.of(context);
  try {
    final f = await FilePicker.pickFile();
    if (f == null) return;
    final size = await f.length();
    if (size == null || size > 20 * 1024 * 1024) {
      throw const FormatException('Bu bir Künye eşitleme dosyası değil (çok büyük).');
    }
    showReceived(m, await app.receive(await f.readAsBytes()));
  } on FormatException catch (e) {
    if (context.mounted) snack(context, e.message, color: Palette.danger, seconds: 10);
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}
