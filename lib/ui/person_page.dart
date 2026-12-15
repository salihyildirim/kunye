/// Kişi kartı: şu an nerede, ne zamandan beri, bugün enkaz içinde ne kadar
/// kaldı ve tüm hareket geçmişi.
library;

import 'package:flutter/material.dart';

import '../core/export.dart';
import '../core/fmt.dart';
import '../core/model.dart';
import 'actions.dart';
import 'find_page.dart';
import 'log_page.dart';
import 'reach.dart';
import 'scope.dart';
import 'theme.dart';
import 'widgets.dart';

class PersonPage extends StatelessWidget {
  const PersonPage({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context) {
    final store = st;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final s = store.snap;
        final m = s.members[id];
        if (m == null) return const Scaffold(body: Center(child: Text('Kişi bulunamadı')));
        final l = s.loc[id];
        final now = store.now;
        final d = DateTime.now();
        final dayStart = DateTime(d.year, d.month, d.day).millisecondsSinceEpoch;
        final moves = [
          for (final mv in s.moves.reversed)
            if (mv.person == id && moveText(s, mv) != null) mv,
        ];
        final conflicts = s.conflictsOf(id);
        // Çelişkide "şu an" temkinli gösterilir: enkaza göre İÇERİDE.
        final c0 = conflicts.isEmpty ? null : conflicts.first;
        final style = c0 != null
            ? const PlaceStyle(Palette.danger, Icons.report_rounded, '')
            : styleOf(s.areas[l?.area], l?.zone ?? Zone.none);
        return Scaffold(
          appBar: subBar(m.name),
          body: ListView(
            padding: clearNav(context, const EdgeInsets.all(16)),
            children: [
              Row(
                children: [
                  SpecBadge(m.spec, size: 64),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          m.name,
                          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
                        ),
                        Text(
                          [
                            m.spec.label,
                            if (m.tim.isNotEmpty) m.tim,
                            if (m.guest) 'Misafir: ${m.org}',
                            if (m.removed) 'GÖREVDEN ÇIKARILDI',
                          ].join(' · '),
                          style: const TextStyle(fontSize: 16),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: style.color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: style.color, width: 2),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('ŞU AN', style: TextStyle(fontWeight: FontWeight.w800)),
                    Row(
                      children: [
                        Icon(style.icon, color: style.color, size: 30),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            c0 != null
                                ? '${s.areas[c0.site]?.code ?? c0.site} · İÇERİDE (enkaz cihazına göre)'
                                : s.placeLabel(l),
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                              color: style.color,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (c0 != null)
                      Text(
                        '${hm(c0.claim.w)}\'den beri. Son kayıt başka diyor: '
                        '"${s.placeLabel(l)}" (${l?.ev.by ?? '?'}), teyitsiz.',
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                      ),
                    if (l != null && c0 == null) ...[
                      Text(
                        '${hm(l.since)}\'den beri · ${dur(now - l.since)}',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                      ),
                      Text('Son kaydeden: ${l.ev.by} (${hm(l.ev.w)})'),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),
              for (final c in conflicts.skip(1))
                Notice(
                  'ÇELİŞKİ: ${s.areas[c.site]?.code ?? c.site} cihazına göre de İÇERİDE '
                  '(${hm(c.claim.w)}\'den beri). Enkaz güvenlik sorumlusu teyit etmeli.',
                  icon: Icons.report_rounded,
                ),
              Text(
                'Bugün enkaz içinde: ${dur(s.insideTotal(id, from: dayStart, to: now))} · '
                'görev boyunca: ${dur(s.insideTotal(id, from: 0, to: now))}',
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
              // Alarm bu cihazdan gidiyorsa: telefonuna ulaşılır mı, ve Bluetooth'la bul.
              if (app.alarm.canSend && !m.removed) ...[
                const SizedBox(height: 10),
                Tick(every: const Duration(seconds: 5), builder: (_) => ReachRow(id)),
                const SizedBox(height: 6),
                OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          FindPage(person: id, name: m.name, area: app.device.site ?? l?.area),
                    ),
                  ),
                  icon: const Icon(Icons.radar),
                  label: const Text('Bul (Bluetooth sinyali)'),
                ),
              ],
              const SizedBox(height: 20),
              const Text(
                'Hareket geçmişi',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              ),
              if (moves.isEmpty) const Text('Henüz hareket yok.'),
              for (final mv in moves)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  minLeadingWidth: 76,
                  leading: Text(
                    hms(mv.ev.w),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                  title: Text(
                    moveText(s, mv)!.$1,
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: moveText(s, mv)!.$2),
                  ),
                  subtitle: Text(
                    [
                      dmy(mv.ev.w),
                      mv.ev.by,
                      moveSource(s, mv.ev),
                    ].where((x) => x.isNotEmpty).join(' · '),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
