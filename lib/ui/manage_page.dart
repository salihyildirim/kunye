/// Yönetim: ekipten kim anakampta, kim enkaz bölgesinde.
library;

import 'package:flutter/material.dart';

import '../core/fold.dart';
import '../core/model.dart';
import 'actions.dart';
import 'board.dart';
import 'log_page.dart';
import 'scope.dart';
import 'settings_page.dart';
import 'setup_page.dart';
import 'sync_page.dart';
import 'team_page.dart';
import 'theme.dart';
import 'widgets.dart';

class ManagePage extends StatelessWidget {
  const ManagePage({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: st,
    builder: (context, _) {
      final s = st.snap;
      final camp = <Member>[], site = <Member>[];
      for (final m in s.members.values) {
        if (m.removed && s.loc[m.id]?.zone != Zone.inside) continue;
        (s.loc[m.id]?.area == enkazId || s.conflictOf(m.id, enkazId) != null ? site : camp).add(m);
      }
      int byName(Member a, Member b) => trCompare(s.nameOf(a.id), s.nameOf(b.id));
      camp.sort(byName);
      site.sort(byName);
      return Scaffold(
        appBar: AppBar(
          leading: BackStep(() => openRoleSetup(context), tooltip: 'Önceki adım: rol seçimi'),
          title: titleWithUser('Kim nerede'),
          actions: [
            logButton(context),
            PopupMenuButton<VoidCallback>(
              onSelected: (f) => f(),
              itemBuilder: (_) => [
                menuItem(
                  Icons.groups_2_outlined,
                  'Ekip listesi',
                  () =>
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const TeamPage())),
                ),
                menuItem(
                  Icons.qr_code_2,
                  'Ekip listesini ver (güvenliğe)',
                  () => showJoinQr(context),
                ),
                menuItem(
                  Icons.vibration,
                  'Ekip telefonlarını alarma kaydet',
                  () => showEnrollQr(context),
                ),
                menuItem(Icons.settings_outlined, 'Ayarlar', () => openSettings(context)),
              ],
            ),
          ],
        ),
        body: TwoColumns(
          left: Side(
            title: 'ANAKAMP',
            color: Palette.camp,
            icon: Icons.holiday_village_outlined,
            people: camp,
            moveHere: 'ANAKAMPA AL',
          ),
          right: Side(
            title: 'ENKAZ',
            color: Palette.outside,
            icon: Icons.location_city,
            people: site,
            moveHere: 'ENKAZA GÖNDER',
          ),
          detail: (m) {
            final l = s.loc[m.id];
            if (s.conflictOf(m.id, enkazId) != null || l?.zone == Zone.inside) {
              return ('İÇERİDE', Palette.inside);
            }
            if (l?.area == transitId) return ('kamp dışında', null);
            return null;
          },
          onMove: (ids, toRight) =>
              doMove(context, ids, toRight ? enkazId : campId, toRight ? Zone.out : Zone.none),
        ),
      );
    },
  );
}

/// Üst çubuk başlığı: ekranın adı ve altında telefonu kullanan.
Widget titleWithUser(String title) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Text(title),
    Text(app.label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
  ],
);

Widget logButton(BuildContext context) => IconButton(
  tooltip: 'Giriş-çıkış kayıtları',
  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LogPage())),
  icon: const Icon(Icons.history),
);

PopupMenuItem<VoidCallback> menuItem(IconData icon, String text, VoidCallback onTap) =>
    PopupMenuItem(
      value: onTap,
      child: Row(
        children: [
          Icon(icon),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
        ],
      ),
    );
