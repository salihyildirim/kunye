/// Pano: cihazın rolüne göre yönetim genel bakışı, anakamp kapısı ya da
/// enkaz giriş kontrolü. Taşıma iki yolla: kartı sürükle-bırak ya da
/// kartlara dokunup seç → alttaki çubuktan hedefe dokun.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_state.dart';
import '../core/fmt.dart';
import '../core/fold.dart';
import '../core/model.dart';
import 'actions.dart';
import 'reach.dart';
import 'scope.dart';
import 'theme.dart';
import 'widgets.dart';

class BoardPage extends StatefulWidget {
  const BoardPage({super.key});

  @override
  State<BoardPage> createState() => _BoardPageState();
}

class _BoardPageState extends State<BoardPage> {
  final _sel = <String>{};
  final _search = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _select(Iterable<String> ids, {required bool on}) {
    // Yeni seçim başlarken eski "geri al" çubuğu kapanır: alttaki "nereye?"
    // çubuğunun düğmelerini örtmesin.
    if (_sel.isEmpty && on) ScaffoldMessenger.of(context).hideCurrentSnackBar();
    HapticFeedback.selectionClick();
    setState(() => on ? _sel.addAll(ids) : _sel.removeAll(ids));
  }

  void _toggle(String id) {
    if (app.readOnly) return openPerson(context, id);
    _select([id], on: !_sel.contains(id));
  }

  List<String>? _drag(String id) =>
      app.readOnly ? null : (_sel.contains(id) ? _sel.toList() : [id]);

  Future<void> _to(List<String> ids, String area, Zone zone) =>
      doMove(context, ids, area, zone, done: () => setState(() => _sel.removeAll(ids)));

  /// 80 kişilik ekipte aradığını bulmak: isim/tim araması süzer.
  bool _match(Snapshot s, Member m) =>
      _q.isEmpty || trFold('${s.nameOf(m.id)} ${m.name} ${m.tim}').contains(trFold(_q));

  /// Arama kutusu + "Tim seç" çipleri (bütün timi tek dokunuşla seçer).
  Widget _finder(Snapshot s) {
    final tims = <String, List<String>>{};
    for (final m in s.active) {
      if (m.tim.isNotEmpty) (tims[m.tim] ??= []).add(m.id);
    }
    final names = tims.keys.toList()..sort(trCompare);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(
          controller: _search,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: 'İsim ya da tim ara',
            isDense: true,
            suffixIcon: _q.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Aramayı temizle',
                    onPressed: () => setState(() {
                      _search.clear();
                      _q = '';
                    }),
                    icon: const Icon(Icons.close),
                  ),
          ),
          onChanged: (v) => setState(() => _q = v),
        ),
        // Sarılan düzen: 12 timlik ekipte de hepsi görünür (gizli yatay kaydırma yok).
        if (names.isNotEmpty && !app.readOnly)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text('Tim seç:', style: TextStyle(fontWeight: FontWeight.w800)),
                for (final t in names)
                  FilterChip(
                    label: Text('$t (${tims[t]!.length})'),
                    selected: tims[t]!.every(_sel.contains),
                    onSelected: (on) => _select(tims[t]!, on: on),
                  ),
              ],
            ),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = st;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final s = store.snap;
        _sel.removeWhere((id) => s.members[id]?.removed ?? true);
        return Tick(
          builder: (context) {
            final now = store.now;
            final site = app.device.site;
            final Widget body = switch (app.device.role) {
              Role.enkaz when site == null || s.areas[site]?.isSite != true => _sitePicker(s),
              Role.enkaz => _siteBoard(s, site!, now),
              Role.kamp => _campBoard(s, now),
              _ => OverviewView(
                  snap: s,
                  now: now,
                  selected: _sel,
                  onTap: _toggle,
                  dragIds: _drag,
                  onDrop: app.readOnly ? null : _to,
                  filter: (m) => _match(s, m),
                  header: [...notices(context, s), _finder(s)],
                ),
            };
            return Column(children: [
              Expanded(child: body),
              if (_sel.isNotEmpty)
                DestBar(
                  count: _sel.length,
                  dests: destinations(context, s, _sel.toList(),
                      done: () => setState(_sel.clear)),
                  onClear: () => setState(_sel.clear),
                  onDetails: _sel.length == 1 ? () => openPerson(context, _sel.first) : null,
                ),
            ]);
          },
        );
      },
    );
  }

  // ------------------------------------------------------------ enkaz

  Widget _siteBoard(Snapshot s, String site, int now) {
    final a = s.areas[site]!;
    final inside = s.inside(site);
    final out = s.outside(site);
    final sig = s.lastSignal[site];
    final quiet = sig != null && sig.data['s'] == Signal.sessizlik.name;
    final edit = !app.readOnly;

    // Enkaz panosunda sürükleme yok: içeride ve dışarıda kutuları bitişik, eldivenle
    // kaydırırken yanlışlıkla "çıktı" bırakılabilir. Büyük GİRDİ/ÇIKTI düğmeleri yeter.
    Widget card(Member m, {required bool isInside}) {
      final c = isInside ? s.conflictOf(m.id, site) : null;
      final cl = c?.loc;
      final elsewhere = [
        for (final x in s.conflictsOf(m.id))
          if (x.site != site) s.areas[x.site]?.code ?? x.site,
      ];
      return PersonCard(
        snap: s,
        member: m,
        now: now,
        selected: _sel.contains(m.id),
        onTap: () => _toggle(m.id),
        // Alarm bu cihazdan gidiyorsa: içerideki kişinin telefonuna ulaşır mı.
        extra: isInside && app.alarm.canSend ? ReachRow(m.id) : null,
        alert: c != null || elsewhere.isNotEmpty,
        note: c != null
            ? 'Bu cihaza göre ${hm(c.claim.w)}\'den beri İÇERİDE. ${cl?.ev.by ?? '?'} '
                '${cl == null ? '' : hm(cl.ev.w)}\'de "${s.placeLabel(cl)}" dedi. Teyit edin.'
            : elsewhere.isNotEmpty
                ? '${elsewhere.join(', ')} cihazına göre orada İÇERİDE. Telsizle teyit edin.'
                : null,
        actions: !edit
            ? const []
            : c != null
                ? [
                    CardAction('HÂLÂ İÇERİDE', Palette.inside, () => _to([m.id], site, Zone.inside)),
                    if (cl != null)
                      CardAction('ÇIKTI (teyit)', Palette.outside, () => _to([m.id], cl.area, cl.zone)),
                  ]
                : isInside
                    ? [CardAction('ÇIKTI', Palette.outside, () => _to([m.id], site, Zone.out))]
                    : [CardAction('GİRDİ', Palette.inside, () => _to([m.id], site, Zone.inside))],
      );
    }

    return ListView(
      padding: clearNav(context, const EdgeInsets.fromLTRB(12, 12, 12, 24)),
      children: [
        Text(a.name, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: CountTile('İÇERİDE', inside.length,
                color: Palette.inside, icon: Icons.meeting_room),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: CountTile('DIŞARIDA', out.length,
                color: Palette.outside, icon: Icons.door_front_door_outlined),
          ),
        ]),
        const SizedBox(height: 10),
        ...notices(context, s, site: site),
        if (quiet)
          Notice('SESSİZLİK · çalışma durduruldu (${hm(sig.w)})',
              color: Palette.warn, icon: Icons.volume_off),
        if (edit) ...[
          HoldButton(
            label: 'TAHLİYE',
            icon: Icons.campaign,
            onConfirmed: () => startRollCall(context, site, evac: true),
          ),
          const SizedBox(height: 8),
          Row(children: [
            for (final (label, icon, action) in [
              ('Yoklama', Icons.fact_check_outlined, () => startRollCall(context, site, evac: false)),
              ('Sinyal', Icons.notifications_active_outlined, () => signalSheet(context, site)),
              ('Alarm', Icons.vibration, () => alarmSheet(context, site)),
            ]) ...[
              if (label != 'Yoklama') const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6)),
                  onPressed: action,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(icon), Text(label)]),
                ),
              ),
            ],
          ]),
          const SizedBox(height: 14),
        ],
        ZoneBox(
          style: styleOf(a, Zone.inside),
          title: 'İÇERİDE (enkaz içi)',
          count: inside.length,
          onDrop: edit ? (ids) => _to(ids, site, Zone.inside) : null,
          child: Column(children: [for (final m in inside) card(m, isInside: true)]),
        ),
        ZoneBox(
          style: styleOf(a, Zone.out),
          title: 'DIŞARIDA (sahada)',
          count: out.length,
          onDrop: edit ? (ids) => _to(ids, site, Zone.out) : null,
          child: Column(children: [for (final m in out) card(m, isInside: false)]),
        ),
        if (edit)
          OutlinedButton.icon(
            onPressed: () => arrivalsSheet(context, site),
            icon: const Icon(Icons.group_add_outlined),
            label: const Text('Sahaya gelen / misafir ekle'),
          ),
      ],
    );
  }

  Widget _sitePicker(Snapshot s) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Hangi enkazın güvenlik sorumlususunuz?',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          for (final a in s.sites)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(72)),
                onPressed: () => app.setUserRole(app.device.user, Role.enkaz, site: a.id),
                icon: const Icon(Icons.location_city),
                label: Text(a.name),
              ),
            ),
          if (s.sites.isEmpty)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text('Bu görevde henüz enkaz yok. Önce yönetim cihazıyla eşitleyin '
                  '(Eşitle → QR OKUT): enkaz orada açıldıysa buraya gelir. Yönetim cihazı '
                  'yoksa buradan ekleyin.'),
            ),
          OutlinedButton.icon(
            onPressed: () => addSite(context),
            icon: const Icon(Icons.add_location_alt_outlined),
            label: const Text('Enkaz ekle'),
          ),
        ],
      );

  // ------------------------------------------------------------ anakamp

  Widget _campBoard(Snapshot s, int now) {
    final here = s.people(campId);
    int order(Member m) => switch (s.areas[s.loc[m.id]?.area]?.kind) {
          AreaKind.transit => 0,
          AreaKind.site => 1,
          AreaKind.other => 2,
          _ => 3,
        };
    final away = [
      for (final m in s.active)
        if (s.loc[m.id]?.area != campId) m,
    ]..sort((a, b) {
        final o = order(a) - order(b);
        return o != 0 ? o : trCompare(s.nameOf(a.id), s.nameOf(b.id));
      });
    final edit = !app.readOnly;
    Widget card(Member m, bool inCamp) => PersonCard(
          snap: s,
          member: m,
          now: now,
          selected: _sel.contains(m.id),
          onTap: () => _toggle(m.id),
          dragIds: _drag(m.id),
          showPlace: !inCamp,
          alert: s.conflicts.any((c) => c.person == m.id),
          actions: !edit
              ? const []
              : inCamp
                  ? [CardAction('ÇIKTI\n(yolda)', Palette.transit, () => _to([m.id], transitId, Zone.none))]
                  : [CardAction('KAMPA\nGİRDİ', Palette.camp, () => _to([m.id], campId, Zone.none))],
        );
    return ListView(
      padding: clearNav(context, const EdgeInsets.fromLTRB(12, 12, 12, 24)),
      children: [
        const Text('Anakamp (Operasyon Üssü)',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: CountTile('KAMPTA', here.length, color: Palette.camp)),
          const SizedBox(width: 8),
          Expanded(child: CountTile('DIŞARIDA', away.length, color: Palette.other)),
          const SizedBox(width: 8),
          Expanded(
            child: CountTile('TOPLAM', s.active.length,
                color: Theme.of(context).colorScheme.onSurface),
          ),
        ]),
        const SizedBox(height: 10),
        ...notices(context, s, site: campId),
        _finder(s),
        if (edit) ...[
          HoldButton(
            label: 'KAMP TAHLİYE',
            icon: Icons.campaign,
            onConfirmed: () => startRollCall(context, campId, evac: true),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => startRollCall(context, campId, evac: false),
            icon: const Icon(Icons.fact_check_outlined),
            label: const Text('Kamp yoklaması'),
          ),
          const SizedBox(height: 14),
        ],
        ZoneBox(
          style: styleOf(s.areas[campId], Zone.none),
          title: 'Kampta',
          count: here.length,
          onDrop: edit ? (ids) => _to(ids, campId, Zone.none) : null,
          child: Column(children: [
            for (final m in here)
              if (_match(s, m)) card(m, true),
          ]),
        ),
        ZoneBox(
          style: const PlaceStyle(Palette.other, Icons.directions_walk, ''),
          title: 'Kamp dışında',
          count: away.length,
          child: Column(children: [
            for (final m in away)
              if (_match(s, m)) card(m, false),
          ]),
        ),
      ],
    );
  }
}

/// Uyarı şeritleri: çelişki, süren sayım, saat farkı, okunamayan kayıt.
/// [site] verilirse yalnızca o alanla ilgili çelişki ve sayımlar.
List<Widget> notices(BuildContext context, Snapshot s, {String? site}) {
  final store = st;
  final skewed = [
    for (final p in store.peers.values)
      if ((p.skew ?? 0).abs() > 60000) p,
  ];
  return [
    for (final c in s.conflicts)
      if (site == null || c.site == site)
        Notice(
          'ÇELİŞKİ: ${s.nameOf(c.person)} — ${s.areas[c.site]?.code ?? c.site} cihazına göre '
          'İÇERİDE (${hm(c.claim.w)}), ama ${c.loc?.ev.by ?? '?'} '
          '"${s.placeLabel(c.loc)}" dedi. Enkaz güvenlik sorumlusu teyit etmeli.',
          icon: Icons.report_rounded,
          onTap: () => openPerson(context, c.person),
        ),
    for (final rc in s.rollCalls.values)
      if (rc.open && (site == null || rc.area == site))
        Notice(
          '${rc.evac ? 'TAHLİYE' : 'YOKLAMA'} SÜRÜYOR · ${s.areas[rc.area]?.code ?? ''}: '
          '${s.missingOf(rc).length} kişi hesapta değil',
          icon: Icons.campaign,
          onTap: () => startRollCall(context, rc.area, evac: rc.evac),
        ),
    if (skewed.isNotEmpty || store.clockWarnings.isNotEmpty)
      Notice(
        'Cihaz saatleri farklı'
        '${skewed.isEmpty ? '' : ': ${skewed.map((p) => '${p.label} ${dur(p.skew!.abs())} ${p.skew! > 0 ? 'ileride' : 'geride'}').join(', ')}'}'
        '${store.clockWarnings.isEmpty ? '' : ' · ileri tarihli kayıt geldi'}'
        '. Giriş-çıkış saatleri yanlış görünebilir; telefon saatlerini düzeltin.',
        color: Palette.warn,
        icon: Icons.schedule,
      ),
    if (store.corruptLines > 0)
      Notice(
        '${store.corruptLines} kayıt satırı okunamadı (ör. yazılırken pil bitti). '
        'Diğer kayıtlar sağlam; eşitleme ile eksik tamamlanabilir.',
        color: Palette.warn,
      ),
    if (s.bad > 0)
      Notice(
        '${s.bad} kayıt uygulanamadı (bozuk ya da farklı sürümden). Tüm cihazların '
        'uygulamasını güncelleyin.',
        color: Palette.warn,
      ),
  ];
}

/// Yönetim genel bakışı. Geçmiş görünümde ([onDrop] null) salt okunur.
class OverviewView extends StatelessWidget {
  const OverviewView({
    super.key,
    required this.snap,
    required this.now,
    this.selected = const {},
    this.onTap,
    this.dragIds,
    this.onDrop,
    this.filter,
    this.header = const [],
  });

  final Snapshot snap;
  final int now;
  final Set<String> selected;
  final void Function(String id)? onTap;
  final List<String>? Function(String id)? dragIds;
  final Future<void> Function(List<String> ids, String area, Zone zone)? onDrop;

  /// Aramaya uymayan çipler gizlenir; sayılar her zaman tümünü gösterir.
  final bool Function(Member m)? filter;
  final List<Widget> header;

  @override
  Widget build(BuildContext context) {
    final s = snap;
    final drop = onDrop;
    Widget chips(List<Member> list, {String? site}) => Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final m in list)
              if (filter?.call(m) ?? true)
              PersonChip(
                snap: s,
                member: m,
                now: now,
                selected: selected.contains(m.id),
                onTap: onTap == null ? null : () => onTap!(m.id),
                dragIds: dragIds?.call(m.id),
                // Çelişkili kişi her göründüğü yerde işaretli: kampta "boşta" sanılmasın.
                alert: s.conflicts.any((c) => c.person == m.id),
              ),
          ],
        );
    final sites = s.sites.toList();
    final insideN = sites.fold(0, (n, a) => n + s.inside(a.id).length);
    final outN = sites.fold(0, (n, a) => n + s.outside(a.id).length);
    final conflicted = {for (final c in s.conflicts) c.person}.length;

    return ListView(
      padding: clearNav(context, const EdgeInsets.fromLTRB(12, 12, 12, 24)),
      children: [
        ...header,
        Wrap(spacing: 8, runSpacing: 8, children: [
          CountTile('TOPLAM', s.active.length, color: Theme.of(context).colorScheme.onSurface),
          CountTile('ANAKAMP', s.people(campId).length, color: Palette.camp),
          CountTile('SAHADA', outN, color: Palette.outside),
          CountTile('İÇERİDE', insideN, color: Palette.inside),
          CountTile('YOLDA', s.people(transitId).length, color: Palette.transit),
          CountTile('DİĞER', s.people(otherId).length, color: Palette.other),
          if (s.unplaced.isNotEmpty)
            CountTile('YERLEŞMEMİŞ', s.unplaced.length, color: Palette.unplaced),
          if (conflicted > 0) CountTile('ÇELİŞKİ', conflicted, color: Palette.danger),
        ]),
        if (conflicted > 0)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text('Çelişkili kişi, teyit edilene kadar hem enkazda İÇERİDE hem son '
                'kaydedildiği yerde sayılır.'),
          ),
        const SizedBox(height: 14),
        if (s.unplaced.isNotEmpty)
          ZoneBox(
            style: styleOf(null, Zone.none),
            title: 'Yerleştirilmemiş',
            count: s.unplaced.length,
            trailing: drop == null
                ? null
                : TextButton(
                    style: TextButton.styleFrom(foregroundColor: Colors.white),
                    onPressed: () => drop([for (final m in s.unplaced) m.id], campId, Zone.none),
                    child: const Text('Hepsi Anakamp\'ta'),
                  ),
            child: chips(s.unplaced),
          ),
        _zone(s, campId, 'Anakamp', chips),
        for (final a in sites) _siteCard(context, s, a, chips),
        _zone(s, transitId, 'Yolda', chips),
        _zone(s, otherId, 'Diğer (hastane, OYM, görev dışı...)', chips),
        if (drop != null)
          OutlinedButton.icon(
            onPressed: () => addSite(context),
            icon: const Icon(Icons.add_location_alt_outlined),
            label: const Text('Enkaz (çalışma sahası) ekle'),
          ),
      ],
    );
  }

  Widget _zone(Snapshot s, String id, String title, Widget Function(List<Member>) chips) {
    final list = s.people(id);
    return ZoneBox(
      style: styleOf(s.areas[id], Zone.none),
      title: title,
      count: list.length,
      onDrop: onDrop == null ? null : (ids) => onDrop!(ids, id, Zone.none),
      child: chips(list),
    );
  }

  Widget _siteCard(BuildContext context, Snapshot s, Area a,
      Widget Function(List<Member>, {String? site}) chips) {
    final inside = s.inside(a.id);
    final out = s.outside(a.id);
    final last = s.lastFromSite[a.id];
    final age = last == null ? null : now - last.w;
    // Saat farkında yaş eksi çıkar: bu "taze" değil, "bilinmiyor" demektir.
    final stale = age == null || age < -60000 || age > 15 * 60000;
    final color = a.closed ? Palette.danger : Palette.outside;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: color,
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Row(children: [
              const Icon(Icons.location_city, color: Colors.white),
              const SizedBox(width: 10),
              Expanded(
                child: Text(a.closed ? '${a.name} · KAPATILDI ama içinde kişi var' : a.name,
                    style: const TextStyle(
                        color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
              ),
              Text('İç ${inside.length} · Dış ${out.length}',
                  style: const TextStyle(
                      color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
            ]),
          ),
          // Bayat veriyi güncel sanmak en tehlikeli hata: tazelik hep görünür.
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Row(children: [
              Icon(stale ? Icons.history_toggle_off : Icons.verified_outlined,
                  size: 20, color: stale ? Palette.warn : Palette.ok),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  last == null
                      ? 'Bu enkazın kendi cihazından henüz kayıt yok: içi/dışı bilgisi teyitsiz.'
                      : age! < -60000
                          ? 'Enkaz cihazının saati farklı (son kayıt ${hm(last.w)}): tazelik '
                              'bilinmiyor, telsizle teyit edin'
                          : 'Enkaz cihazından son kayıt ${hm(last.w)} (${ago(age)})'
                              '${stale ? ' · ESKİ olabilir, telsizle teyit edin' : ''}',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: stale ? FontWeight.w800 : FontWeight.w500,
                    color: stale ? Palette.warn : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
            child: ZoneBox(
              style: styleOf(a, Zone.inside),
              title: 'İÇERİDE',
              count: inside.length,
              child: chips(inside, site: a.id),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: ZoneBox(
              style: styleOf(a, Zone.out),
              title: 'Dışarıda (sahada)',
              count: out.length,
              onDrop: onDrop == null ? null : (ids) => onDrop!(ids, a.id, Zone.out),
              child: chips(out),
            ),
          ),
        ],
      ),
    );
  }
}
