/// Uygulamanın kökü: rolüne göre telefonun tek ekranı.
library;

import 'package:flutter/material.dart';

import '../core/app_state.dart';
import 'guard_page.dart';
import 'manage_page.dart';
import 'scope.dart';
import 'settings_page.dart';
import 'setup_page.dart';
import 'sync_page.dart';
import 'team_page.dart';
import 'widgets.dart';

class Root extends StatefulWidget {
  const Root({super.key});

  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> {
  @override
  void initState() {
    super.initState();
    app.addListener(applyWakelock);
    applyWakelock();
  }

  @override
  void dispose() {
    app.removeListener(applyWakelock);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) {
      if (!app.ready) return const SetupPage(first: true);
      final role = app.device.role;
      if (role == Role.uye) return const MemberPage();
      // Görev değişirse ekran sıfırdan kurulur; eski göreve bağlı kalmasın.
      final store = app.store;
      if (store == null) return TeamCreatePage(canScan: role.guard);
      return KeyedSubtree(
        key: ObjectKey(store),
        child: role == Role.yonetim
            ? const ManagePage()
            : app.device.mine.isEmpty
            ? const PickPage(first: true)
            : const GuardPage(),
      );
    },
  );
}

/// Ekip üyesinin telefonu: bir kez QR okutur, sonra yalnızca alarm dinler.
class MemberPage extends StatelessWidget {
  const MemberPage({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: app, builder: _build);

  Widget _build(BuildContext context, Widget? _) {
    final enrolled = app.device.listen != null;
    return Scaffold(
      appBar: AppBar(
        leading: BackStep(() => openRoleSetup(context), tooltip: 'Önceki adım: rol seçimi'),
        title: const Text('Künye'),
        actions: [
          IconButton(
            tooltip: 'Ayarlar',
            onPressed: () => openSettings(context),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (enrolled)
              const ListenCard()
            else ...[
              const Text(
                'Alarm kaydı',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              const Text(
                'Güvenlik ya da yönetim telefonunda sağ üstteki menüden "Ekip telefonlarını '
                'alarma kaydet" açılsın. Çıkan QR\'ı okutun ve listeden adınızı seçin. Bu bir '
                'kez yapılır.',
                style: TextStyle(fontSize: 18),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(72)),
                onPressed: () => enrollPhone(context),
                icon: const Icon(Icons.qr_code_scanner),
                label: const Text('QR OKUT'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
