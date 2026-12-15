/// Güvenlik: sorumlu olunan kişilerin giriş-çıkışı. Enkazda içeride/dışarıda,
/// anakampta kampta/çıktı.
library;

import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/fmt.dart';
import '../core/fold.dart';
import '../core/model.dart';
import 'actions.dart';
import 'board.dart';
import 'manage_page.dart';
import 'scope.dart';
import 'settings_page.dart';
import 'setup_page.dart';
import 'sync_page.dart';
import 'theme.dart';
import 'widgets.dart';

class GuardPage extends StatelessWidget {
  const GuardPage({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([app, st]),
    builder: (context, _) {
      final s = st.snap;
      final enkaz = app.device.role == Role.enkaz;
      final site = app.device.site ?? enkazId;
      final mine = [
        for (final id in app.device.mine) ?s.members[id],
      ].where((m) => !m.removed || _inside(s, m.id, site));
      final left = <Member>[], right = <Member>[];
      for (final m in mine) {
        final l = s.loc[m.id];
        final isRight = enkaz ? _inside(s, m.id, site) : l?.area != campId;
        (isRight ? right : left).add(m);
      }
      int byName(Member a, Member b) => trCompare(s.nameOf(a.id), s.nameOf(b.id));
      left.sort(byName);
      // İçeridekiler: en uzun süredir içeride olan en üstte.
      right.sort(enkaz ? (a, b) => _since(s, a.id).compareTo(_since(s, b.id)) : byName);
      return Scaffold(
        appBar: AppBar(
          leading: BackStep(() => openPick(context), tooltip: 'Önceki adım: sorumlu kişiler'),
          title: titleWithUser('Güvenlik'),
          actions: [
            IconButton(
              tooltip: enkaz ? 'Listede olmayan kişi ekle' : 'Misafir ekle',
              onPressed: () => addPersonDialog(context, guest: !enkaz),
              icon: const Icon(Icons.person_add_alt_1),
            ),
            logButton(context),
            PopupMenuButton<VoidCallback>(
              onSelected: (f) => f(),
              itemBuilder: (_) => [
                menuItem(Icons.checklist, 'Sorumlu olduğum kişiler', () => openPick(context)),
                if (enkaz)
                  menuItem(
                    Icons.vibration,
                    'Telefon alarmı gönder',
                    () => alarmSheet(context, site),
                  ),
                menuItem(
                  Icons.qr_code_scanner,
                  'Ekip listesini güncelle (QR okut)',
                  () => scanQr(context),
                ),
                menuItem(
                  Icons.qr_code_2,
                  'Ekip telefonlarını alarma kaydet',
                  () => showEnrollQr(context),
                ),
                menuItem(Icons.settings_outlined, 'Ayarlar', () => openSettings(context)),
              ],
            ),
          ],
        ),
        body: Tick(
          builder: (_) => TwoColumns(
            empty: 'Kimse yok',
            left: enkaz
                ? Side(
                    title: 'DIŞARIDA',
                    color: Palette.outside,
                    icon: Icons.door_front_door_outlined,
                    people: left,
                    moveHere: 'DIŞARI ÇIKTI',
                  )
                : Side(
                    title: 'KAMPTA',
                    color: Palette.camp,
                    icon: Icons.holiday_village_outlined,
                    people: left,
                    moveHere: 'KAMPA GİRDİ',
                  ),
            right: enkaz
                ? Side(
                    title: 'İÇERİDE',
                    color: Palette.inside,
                    icon: Icons.meeting_room,
                    people: right,
                    moveHere: 'İÇERİ GİRDİ',
                  )
                : Side(
                    title: 'ÇIKTI',
                    color: Palette.transit,
                    icon: Icons.logout,
                    people: right,
                    moveHere: 'KAMPTAN ÇIKTI',
                  ),
            detail: (m) {
              final l = s.loc[m.id];
              if (enkaz && _inside(s, m.id, site)) {
                return insideDetail(_since(s, m.id), st.now, s.limitMin);
              }
              // Çıkan kişi: ne zaman çıktı.
              if (!enkaz && l != null && l.area != campId) {
                return ('${hm(l.since)}\'de çıktı', null);
              }
              return null;
            },
            onMove: (ids, toRight) => enkaz
                ? doMove(context, ids, site, toRight ? Zone.inside : Zone.out)
                : doMove(context, ids, toRight ? transitId : campId, Zone.none),
          ),
        ),
      );
    },
  );

  static bool _inside(Snapshot s, String id, String site) {
    final l = s.loc[id];
    return (l?.area == site && l?.zone == Zone.inside) || s.conflictOf(id, site) != null;
  }

  static int _since(Snapshot s, String id) =>
      s.conflicts.where((c) => c.person == id).firstOrNull?.claim.w ?? s.loc[id]?.since ?? 0;
}

void openPick(BuildContext context) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => const PickPage()));

/// Listede olmayan kişi (anakampta misafir: başka ekip, vali...). Doğrudan bu
/// telefonun alanına ve sorumluluk listesine girer.
Future<Member?> addPersonDialog(
  BuildContext context, {
  required bool guest,
  bool mine = true,
}) async {
  final name = TextEditingController();
  final org = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(guest ? 'Misafir ekle' : 'Kişi ekle'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: name,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            style: const TextStyle(fontSize: 19),
            decoration: const InputDecoration(labelText: 'Ad Soyad'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: org,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: guest ? 'Kurumu (isteğe bağlı)' : 'Ekip dışındaysa kurumu (isteğe bağlı)',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Ekle')),
      ],
    ),
  );
  if (ok != true || name.text.trim().isEmpty || !context.mounted) return null;
  try {
    final m = await app.addPerson(
      name.text,
      org: org.text.trim().isEmpty && guest ? 'Misafir' : org.text,
      mine: mine,
    );
    if (context.mounted) snack(context, '${m.name} eklendi');
    return m;
  } catch (e) {
    if (context.mounted) showError(context, e);
    return null;
  }
}

/// Sorumlu olunan kişileri seç. İlk açılışta bu telefonun alanındakiler seçili gelir.
class PickPage extends StatefulWidget {
  const PickPage({super.key, this.first = false});

  final bool first;

  @override
  State<PickPage> createState() => _PickPageState();
}

class _PickPageState extends State<PickPage> {
  late final Set<String> _sel = app.device.mine.isNotEmpty
      ? {...app.device.mine}
      : {
          for (final m in st.snap.active)
            if (st.snap.loc[m.id]?.area == _area) m.id,
        };
  String _q = '';
  bool _busy = false;

  String get _area => app.device.role == Role.enkaz ? (app.device.site ?? enkazId) : campId;

  Future<void> _save() async {
    setState(() => _busy = true);
    final s = st.snap;
    // Yeni eklenen ve henüz bu alanda görünmeyen kişi buraya gelmiş sayılır.
    final arrived = [
      for (final id in _sel)
        if (!app.device.mine.contains(id) && s.loc[id]?.area != _area) id,
    ];
    try {
      if (arrived.isNotEmpty) {
        await st.move(arrived, _area, _area == campId ? Zone.none : Zone.out);
      }
      await app.setMine([
        for (final m in s.members.values)
          if (_sel.contains(m.id)) m.id,
      ]);
      if (mounted && !widget.first) Navigator.pop(context);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: st,
    builder: (context, _) {
      final s = st.snap;
      final q = trFold(_q);
      final all = s.active.toList()..sort((a, b) => trCompare(a.name, b.name));
      final list = [
        for (final m in all)
          if (q.isEmpty || trFold(m.name).contains(q)) m,
      ];
      return Scaffold(
        appBar: subBar(
          'Sorumlu kişiler',
          home: !widget.first,
          leading: BackStep(() => openRoleSetup(context), tooltip: 'Önceki adım: rol seçimi'),
          actions: [
            IconButton(
              tooltip: 'Listede olmayan kişi ekle',
              onPressed: () async {
                final m = await addPersonDialog(
                  context,
                  guest: app.device.role == Role.kamp,
                  mine: false,
                );
                if (m != null && mounted) setState(() => _sel.add(m.id));
              },
              icon: const Icon(Icons.person_add_alt_1),
            ),
            if (widget.first)
              IconButton(
                tooltip: 'Ayarlar',
                onPressed: () => openSettings(context),
                icon: const Icon(Icons.settings_outlined),
              ),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: TextField(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'İsim ara',
                  isDense: true,
                ),
                onChanged: (v) => setState(() => _q = v),
              ),
            ),
            Row(
              children: [
                TextButton(
                  onPressed: () => setState(() => _sel.addAll(list.map((m) => m.id))),
                  child: const Text('Hepsini seç'),
                ),
                TextButton(
                  onPressed: () => setState(() => _sel.removeAll(list.map((m) => m.id))),
                  child: const Text('Hiçbiri'),
                ),
              ],
            ),
            Expanded(
              child: ListView(
                children: [
                  for (final m in list)
                    CheckboxListTile(
                      value: _sel.contains(m.id),
                      onChanged: (v) =>
                          setState(() => v == true ? _sel.add(m.id) : _sel.remove(m.id)),
                      title: Text(
                        m.name,
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text([if (m.guest) m.org, s.placeLabel(s.loc[m.id])].join(' · ')),
                    ),
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(64)),
                  onPressed: _sel.isEmpty || _busy ? null : _save,
                  child: Text('${widget.first ? 'BAŞLAT' : 'KAYDET'} (${_sel.length} kişi)'),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}
