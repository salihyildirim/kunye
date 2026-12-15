/// Giriş-çıkış kayıtları: saat, kim, nereden nereye, kim kaydetti.
/// Güvenlik telefonunda yalnızca kendi alanının hareketleri görünür.
library;

import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/fmt.dart';
import '../core/fold.dart';
import '../core/model.dart';
import 'actions.dart';
import 'scope.dart';
import 'theme.dart';
import 'widgets.dart';

/// Hareketin sahadaki dille özeti. null: kayda değmez (ekip listesi kurulurken
/// herkesin anakampa yerleşmesi). Sonradan eklenen misafir ise giriş sayılır.
(String, Color)? moveText(Snapshot s, Move m) {
  final f = m.from, t = m.to;
  String place(Loc l) => switch (s.areas[l.area]?.kind) {
    AreaKind.camp => 'Anakamp',
    AreaKind.transit => 'Kamp dışı',
    _ => s.areas[l.area]?.name ?? l.area,
  };
  if (t.zone == Zone.inside) return ('ENKAZA GİRDİ', Palette.inside);
  if (f?.zone == Zone.inside && f!.area == t.area) return ('ENKAZDAN ÇIKTI', Palette.outside);
  if (f == null) {
    if (s.members[m.person]?.guest != true) return null;
    return t.area == campId
        ? ('ANAKAMPA GİRDİ', Palette.camp)
        : ('${place(t)}: geldi', Palette.outside);
  }
  if (t.area == campId && f.area == transitId) return ('ANAKAMPA GİRDİ', Palette.camp);
  if (t.area == transitId && f.area == campId) return ('ANAKAMPTAN ÇIKTI', Palette.transit);
  if (f.area == campId && t.area == enkazId) return ('ENKAZA GİTTİ', Palette.outside);
  if (f.area == enkazId && t.area == campId) return ('ANAKAMPA DÖNDÜ', Palette.camp);
  return ('${place(f)} → ${place(t)}', styleOf(s.areas[t.area], t.zone).color);
}

class LogPage extends StatefulWidget {
  const LogPage({super.key});

  @override
  State<LogPage> createState() => _LogPageState();
}

class _LogPageState extends State<LogPage> {
  String _q = '';

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: st,
    builder: (context, _) {
      final s = st.snap;
      final area = switch (app.device.role) {
        Role.enkaz => app.device.site,
        Role.kamp => campId,
        _ => null,
      };
      final q = trFold(_q);
      final list = [
        for (final m in s.moves.reversed)
          if (moveText(s, m) != null &&
              (area == null || m.to.area == area || m.from?.area == area) &&
              (q.isEmpty || trFold(s.members[m.person]?.name ?? '').contains(q)))
            m,
      ];
      return Scaffold(
        appBar: subBar(
          'Kayıtlar',
          actions: [
            Builder(
              builder: (ctx) => IconButton(
                tooltip: 'Excel olarak paylaş',
                onPressed: () => exportCsv(ctx, moves: true),
                icon: const Icon(Icons.ios_share),
              ),
            ),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: TextField(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'İsim ara',
                  isDense: true,
                ),
                onChanged: (v) => setState(() => _q = v),
              ),
            ),
            Expanded(
              child: list.isEmpty
                  ? const Center(child: Text('Henüz kayıt yok'))
                  : ListView.builder(
                      padding: clearNav(context, EdgeInsets.zero),
                      itemCount: list.length,
                      itemBuilder: (context, i) => _tile(
                        context,
                        s,
                        list[i],
                        i == 0 || dmy(list[i - 1].ev.w) != dmy(list[i].ev.w),
                      ),
                    ),
            ),
          ],
        ),
      );
    },
  );

  Widget _tile(BuildContext context, Snapshot s, Move m, bool day) {
    final (text, color) = moveText(s, m)!;
    final tile = ListTile(
      minLeadingWidth: 56,
      leading: Text(
        hm(m.ev.w),
        style: const TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w800,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
      title: Text(
        s.members[m.person]?.name ?? '?',
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ),
      subtitle: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: text,
              style: TextStyle(color: color, fontWeight: FontWeight.w800),
            ),
            TextSpan(text: ' · ${m.ev.by}'),
          ],
        ),
      ),
      onTap: () => openPerson(context, m.person),
    );
    if (!day) return tile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Text(dmy(m.ev.w), style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
        tile,
      ],
    );
  }
}
