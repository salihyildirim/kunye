import 'package:flutter/material.dart';

import 'board_page.dart';
import 'log_page.dart';
import 'role_page.dart';
import 'scope.dart';
import 'settings_page.dart';
import 'start_page.dart';
import 'sync_page.dart';

/// Etkin görev ekranı: Pano · Kayıt · Eşitle · Ayarlar.
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    app.addListener(applyWakelock);
    applyWakelock();
  }

  @override
  void dispose() {
    app.removeListener(applyWakelock);
    applyWakelock();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: app, builder: _build);

  Widget _build(BuildContext context, Widget? _) {
    final store = app.store;
    if (store == null) return const SizedBox.shrink();
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 12,
        title: ListenableBuilder(
          listenable: Listenable.merge([app, store]),
          builder: (context, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(store.snap.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(app.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
            ],
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Cihazı devral',
            onPressed: () =>
                Navigator.push(context, MaterialPageRoute(builder: (_) => const RolePage())),
            icon: const Icon(Icons.badge_outlined),
          ),
        ],
      ),
      // Görev değişirse sekmeler sıfırdan kurulur; eski göreve bağlı kalmasın.
      body: KeyedSubtree(
        key: ObjectKey(store),
        child: switch (_tab) {
          0 => const BoardPage(),
          1 => const LogPage(),
          2 => const SyncPage(),
          _ => const SettingsPage(),
        },
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) {
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          setState(() => _tab = i);
        },
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'Pano'),
          NavigationDestination(icon: Icon(Icons.history), label: 'Kayıt'),
          NavigationDestination(icon: Icon(Icons.sync_alt), label: 'Eşitle'),
          NavigationDestination(
              icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'Ayarlar'),
        ],
      ),
    );
  }
}

/// Uygulamanın kökü: kurulum → görev listesi → etkin görev.
class Root extends StatelessWidget {
  const Root({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          if (!app.ready) return const RolePage(first: true);
          if (app.store == null) return const StartPage();
          return const HomePage();
        },
      );
}
