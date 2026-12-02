/// Ayarlar: cihaz/görevli, görünüm, görev ayarları, enkazlar, rapor, kapatma.
library;

import 'dart:io';

import 'package:flutter/material.dart';

import '../alarm/siren.dart';
import '../core/app_state.dart';
import '../core/fold.dart';
import '../core/model.dart';
import 'actions.dart';
import 'role_page.dart';
import 'scope.dart';
import 'sync_page.dart';
import 'theme.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final store = st;
    return ListenableBuilder(
      listenable: Listenable.merge([app, store]),
      builder: (context, _) {
        final s = store.snap;
        final manager = app.device.role == Role.yonetim;
        final sites = s.areas.values.where((a) => a.isSite).toList();
        return ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            const _Head('Bu cihaz'),
            ListTile(
              leading: const Icon(Icons.badge_outlined, size: 32),
              title: Text(app.device.user,
                  style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              subtitle: Text(app.label),
              trailing: FilledButton.tonal(
                onPressed: () =>
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const RolePage())),
                child: const Text('Devret'),
              ),
            ),
            if (!app.readOnly)
              ListenableBuilder(
                listenable: app.alarm,
                builder: (context, _) => SwitchListTile(
                  title: const Text('Telefon alarmı (Bluetooth)'),
                  subtitle: Text('Tahliyede içeridekilerin telefonu da öter (korna sinyaline ek). '
                      'Durum: ${app.alarm.status}'),
                  value: app.device.alarmOn,
                  onChanged: (v) async {
                    try {
                      await app.setAlarmOn(v);
                    } catch (e) {
                      if (context.mounted) showError(context, e);
                    }
                  },
                ),
              ),
            ListTile(
              leading: const Icon(Icons.volume_up),
              title: const Text('Alarmı bu telefonda dene'),
              subtitle: const Text('Bluetooth gerekmez; sesi, titreşimi ve feneri sınar.'),
              onTap: app.alarm.selfTest,
            ),
            ListTile(
              leading: Icon(Platform.isIOS ? Icons.phone_iphone : Icons.lock_clock),
              title: Text(Platform.isIOS ? 'Cepteyken dene (10 sn)' : 'Kilitliyken dene (10 sn)'),
              subtitle: Text(Platform.isIOS
                  ? 'Dokunun, telefonu KİLİTLEMEDEN cebinize koyun: 10 sn sonra çalmalı.'
                  : 'Dokunun, telefonu kilitleyin: 10 sn sonra ekran açılıp çalmalı.'),
              onTap: () async {
                final m = ScaffoldMessenger.of(context);
                await app.alarm.selfTest(after: const Duration(seconds: 10));
                m.showSnackBar(const SnackBar(
                  duration: Duration(seconds: 9),
                  content: Text('10 saniye sonra çalacak.',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                ));
              },
            ),
            ListTile(
              leading: const Icon(Icons.lock_open),
              title: const Text('Uygulama izinleri'),
              subtitle: Text(Platform.isIOS
                  ? 'Bluetooth, bildirim ve kamera izni reddedildiyse'
                  : 'Bluetooth ("Yakındaki cihazlar") ve kamera izni reddedildiyse'),
              onTap: Siren.openSettings,
            ),
            const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: ListenCard()),
            SwitchListTile(
              title: const Text('Gece modu'),
              subtitle: const Text('Gündüz/güneşte açık tema daha okunur.'),
              value: app.device.dark,
              onChanged: (v) => app.setPrefs(dark: v),
            ),
            SwitchListTile(
              title: const Text('Enkaz ekranında ekranı açık tut'),
              subtitle: const Text('Pil tüketir; enkaz güvenlik cihazı için önerilir.'),
              value: app.device.awake,
              onChanged: (v) async {
                await app.setPrefs(awake: v);
                applyWakelock();
              },
            ),
            const _Head('Görev'),
            ListTile(
              title: const Text('Görev adı'),
              subtitle: Text(s.name),
              trailing: manager ? const Icon(Icons.edit) : null,
              onTap: !manager
                  ? null
                  : () async {
                      final v = await ask(context, title: 'Görev adı', initial: s.name);
                      if (v == null || !context.mounted) return;
                      try {
                        await store.setOp(name: v);
                      } catch (e) {
                        if (context.mounted) showError(context, e);
                      }
                    },
            ),
            ListTile(
              title: const Text('Enkaz içinde uyarı süresi'),
              subtitle: Text(s.limitMin == 0
                  ? 'Kapalı'
                  : '${s.limitMin} dk · ekip ayarı (INSARAG dakika sınırı vermez)'),
              trailing: manager ? const Icon(Icons.edit) : null,
              onTap: !manager
                  ? null
                  : () async {
                      final v = await ask(
                        context,
                        title: 'Uyarı süresi (dk, 0 = kapalı)',
                        initial: '${s.limitMin}',
                        keyboard: TextInputType.number,
                      );
                      final n = int.tryParse(v ?? '');
                      if (n == null || n < 0 || !context.mounted) return;
                      try {
                        await store.setOp(limitMin: n);
                      } catch (e) {
                        if (context.mounted) showError(context, e);
                      }
                    },
            ),
            const _Head('Enkazlar (çalışma sahaları)'),
            for (final a in sites)
              ListTile(
                leading: Icon(Icons.location_city,
                    color: a.closed ? Theme.of(context).disabledColor : Palette.outside),
                title: Text(a.name),
                subtitle: Text(a.closed ? 'Kapatıldı' : '${s.count(a.id)} kişi'),
                trailing: app.readOnly
                    ? null
                    : PopupMenuButton<String>(
                        onSelected: (v) => _siteAction(context, s, a, v),
                        itemBuilder: (_) => [
                          const PopupMenuItem(value: 'rename', child: Text('Yeniden adlandır')),
                          PopupMenuItem(
                            value: a.closed ? 'open' : 'close',
                            child: Text(a.closed ? 'Yeniden aç' : 'Kapat'),
                          ),
                        ],
                      ),
              ),
            if (!app.readOnly)
              ListTile(
                leading: const Icon(Icons.add_location_alt_outlined),
                title: const Text('Enkaz ekle'),
                onTap: () => addSite(context),
              ),
            const _Head('Rapor (Excel açar)'),
            Builder(
              builder: (ctx) => ListTile(
                leading: const Icon(Icons.table_view_outlined),
                title: const Text('Giriş-çıkış hareketleri (CSV)'),
                subtitle: const Text('Kim, ne zaman, nereden nereye, kim kaydetti'),
                onTap: () => exportCsv(ctx, moves: true),
              ),
            ),
            Builder(
              builder: (ctx) => ListTile(
                leading: const Icon(Icons.checklist_rtl),
                title: const Text('Anlık durum listesi (CSV)'),
                subtitle: const Text('Kim nerede, ne zamandan beri'),
                onTap: () => exportCsv(ctx, moves: false),
              ),
            ),
            const _Head('Görevi kapat'),
            ListTile(
              leading: const Icon(Icons.list_alt),
              title: const Text('Görev listesine dön'),
              onTap: app.closeOp,
            ),
            ListTile(
              leading: const Icon(Icons.archive_outlined),
              title: const Text('Görevi arşivle'),
              subtitle: const Text('Bu cihazda saklanır, listede arşivde görünür.'),
              onTap: () => app.archiveOp(store.meta),
            ),
            ListTile(
              leading: const Icon(Icons.delete_forever, color: Palette.danger),
              title: const Text('Bu cihazdan sil',
                  style: TextStyle(color: Palette.danger, fontWeight: FontWeight.w800)),
              subtitle: const Text('Saklama süresi dolunca (KVKK). Geri alınamaz; önce '
                  'raporu ve eşitlemeyi alın.'),
              onTap: () async {
                final ok = await confirm(
                  context,
                  title: '"${s.name}" bu cihazdan silinsin mi?',
                  body: 'Tüm kayıtlar bu cihazdan kalıcı olarak silinir. Diğer cihazlardaki '
                      'kopyalar etkilenmez.',
                  yes: 'Kalıcı olarak sil',
                  color: Palette.danger,
                );
                if (ok == true) await app.deleteOp(store.meta);
              },
            ),
            const _Head('Gizlilik'),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: Text(
                'Künye kayıtları yalnızca bu cihazda tutar. Sunucu ve hesap yoktur; uygulamanın '
                'internet izni bile yoktur. Tutulanlar: kişinin adı, uzmanlığı, timi (misafirse '
                'kurumu), kimin ne zaman nerede olduğu ve kaydı kimin yaptığı. Cihazlar arası '
                'aktarım yalnızca sizin başlattığınız QR ya da dosya ile, görev anahtarıyla '
                'şifreli yapılır. Dışa aktarılan CSV raporu şifresizdir; yalnızca yetkili kişilere '
                'gönderin. Saklama süresi dolan görevi "Bu cihazdan sil" ile silin.',
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _siteAction(BuildContext context, Snapshot s, Area a, String v) async {
    try {
      switch (v) {
        case 'rename':
          final name = await ask(context, title: 'Enkaz adı', initial: a.name);
          if (name != null) await st.putSite(a.id, name, closed: a.closed);
        case 'close':
          if (s.count(a.id) > 0) {
            if (context.mounted) {
              snack(context, 'Önce enkazdaki ${s.count(a.id)} kişiyi başka yere alın.',
                  color: Palette.warn);
            }
            return;
          }
          await st.putSite(a.id, a.name, closed: true);
        case 'open':
          await st.putSite(a.id, a.name);
      }
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }
}

class _Head extends StatelessWidget {
  const _Head(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
        child: Text(text,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w900,
              color: Theme.of(context).colorScheme.primary,
            )),
      );
}
