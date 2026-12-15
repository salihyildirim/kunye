/// Ayarlar: bu telefon, alarm denemesi, görünüm, rapor, ekibi sıfırlama.
library;

import 'dart:io';

import 'package:flutter/material.dart';

import '../alarm/siren.dart';
import '../core/app_state.dart';
import 'actions.dart';
import 'scope.dart';
import 'setup_page.dart';
import 'sync_page.dart';
import 'theme.dart';
import 'widgets.dart';

void openSettings(BuildContext context) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsPage()));

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([app, app.alarm, ?app.store]),
    builder: (context, _) {
      final store = app.store;
      final member = app.device.role == Role.uye;
      return Scaffold(
        appBar: subBar('Ayarlar'),
        body: ListView(
          padding: clearNav(context, const EdgeInsets.symmetric(vertical: 8)),
          children: [
            ListTile(
              leading: const Icon(Icons.badge_outlined, size: 32),
              title: Text(
                member ? 'Ekip üyesi' : app.device.user,
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
              ),
              subtitle: Text(app.device.role.label),
              trailing: FilledButton.tonal(
                onPressed: () =>
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const SetupPage())),
                child: const Text('Değiştir'),
              ),
            ),
            if (!member && store != null)
              SwitchListTile(
                title: const Text('Telefon alarmı (Bluetooth)'),
                subtitle: Text('Durum: ${app.alarm.status}'),
                value: app.device.alarmOn,
                onChanged: (v) async {
                  try {
                    await app.setAlarmOn(v);
                  } catch (e) {
                    if (context.mounted) showError(context, e);
                  }
                },
              ),
            if (member && app.device.listen != null)
              const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: ListenCard()),
            if (!member)
              ListTile(
                leading: const Icon(Icons.volume_up),
                title: const Text('Alarmı bu telefonda dene'),
                onTap: () => loudSelfTest(context),
              ),
            ListTile(
              leading: const Icon(Icons.lock_open),
              title: const Text('Uygulama izinleri'),
              subtitle: Text(
                Platform.isIOS
                    ? 'Bluetooth, bildirim ya da kamera izni reddedildiyse'
                    : 'Bluetooth ya da kamera izni reddedildiyse',
              ),
              onTap: Siren.openSettings,
            ),
            SwitchListTile(
              title: const Text('Gece modu'),
              value: app.device.dark,
              onChanged: (v) => app.setPrefs(dark: v),
            ),
            if (app.device.role == Role.enkaz)
              SwitchListTile(
                title: const Text('Ekranı açık tut'),
                subtitle: const Text('Pil tüketir.'),
                value: app.device.awake,
                onChanged: (v) async {
                  await app.setPrefs(awake: v);
                  applyWakelock();
                },
              ),
            if (store != null && !member) ...[
              const Divider(),
              ListTile(
                leading: const Icon(Icons.sync_alt),
                title: const Text('Telefonlar arası eşitleme'),
                subtitle: const Text('Kayıtları QR ya da dosyayla başka telefona aktarın.'),
                onTap: () =>
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const SyncPage())),
              ),
              Builder(
                builder: (ctx) => ListTile(
                  leading: const Icon(Icons.table_view_outlined),
                  title: const Text('Giriş-çıkış raporu (Excel)'),
                  onTap: () => exportCsv(ctx, moves: true),
                ),
              ),
              Builder(
                builder: (ctx) => ListTile(
                  leading: const Icon(Icons.checklist_rtl),
                  title: const Text('Kim nerede listesi (Excel)'),
                  onTap: () => exportCsv(ctx, moves: false),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.restart_alt, color: Palette.danger),
                title: const Text(
                  'Görevi bitir',
                  style: TextStyle(color: Palette.danger, fontWeight: FontWeight.w800),
                ),
                subtitle: const Text(
                  'Kayıtlar bu telefonda saklanır; yeni görev için ekip '
                  'listesi yeniden kurulur.',
                ),
                onTap: () async {
                  final ok = await confirm(
                    context,
                    title: 'Görev bitirilsin mi?',
                    body: 'Ekran boşalır, kayıtlar silinmez. Önce raporu almanız önerilir.',
                    yes: 'Bitir',
                    color: Palette.danger,
                  );
                  if (ok != true) return;
                  await app.setMine([]);
                  await app.archiveOp(store.meta);
                  if (context.mounted) Navigator.pop(context);
                },
              ),
            ],
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 24),
              child: Text(
                'Künye kayıtları yalnızca bu telefonda tutar; sunucu ve hesap yoktur. '
                'Telefonlar arası aktarım yalnızca sizin başlattığınız QR ya da dosyayla, '
                'şifreli yapılır. Excel raporu şifresizdir; yalnızca yetkililere gönderin.',
              ),
            ),
          ],
        ),
      );
    },
  );
}
