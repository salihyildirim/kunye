/// Etkin görev yokken: yeni görev, göreve katıl, tatbikat, personel listesi, eski görevler.
library;

import 'package:flutter/material.dart';

import '../core/fmt.dart';
import '../core/store.dart';
import 'actions.dart';
import 'new_op_page.dart';
import 'registry_page.dart';
import 'role_page.dart';
import 'scope.dart';
import 'sync_page.dart';
import 'theme.dart';
import 'widgets.dart';

class StartPage extends StatelessWidget {
  const StartPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final ops = [...app.ops]..sort((a, b) {
            if (a.archived != b.archived) return a.archived ? 1 : -1;
            return b.created.compareTo(a.created);
          });
        return Scaffold(
          appBar: AppBar(
            title: const Text('Künye', style: TextStyle(fontWeight: FontWeight.w900)),
            actions: [
              IconButton(
                tooltip: 'Görevli / rol',
                onPressed: () =>
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const RolePage())),
                icon: const Icon(Icons.badge_outlined),
              ),
            ],
          ),
          body: ListView(
            padding: clearNav(context, const EdgeInsets.all(16)),
            children: [
              Text('${app.device.user} · ${app.device.role.label}',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 16),
              for (final w in app.warnings) Notice(w, color: Palette.warn),
              const ListenCard(),
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(68)),
                onPressed: () =>
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const NewOpPage())),
                icon: const Icon(Icons.add_task),
                label: const Text('Yeni görev başlat'),
              ),
              const SizedBox(height: 10),
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(68)),
                onPressed: () => scanQr(context),
                icon: const Icon(Icons.qr_code_scanner),
                label: const Text('Göreve katıl (QR okut)'),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => Navigator.push(
                    context, MaterialPageRoute(builder: (_) => const RegistryPage())),
                icon: const Icon(Icons.groups_2_outlined),
                label: Text('Personel listesi (${app.registry.length})'),
              ),
              const SizedBox(height: 10),
              if (app.device.listen == null) ...[
                OutlinedButton.icon(
                  onPressed: () => enrollPhone(context),
                  icon: const Icon(Icons.vibration),
                  label: const Text('Alarm için bu telefonu kaydet'),
                ),
                const SizedBox(height: 10),
              ],
              OutlinedButton.icon(
                onPressed: () async {
                  try {
                    await app.createDemo();
                  } catch (e) {
                    if (context.mounted) showError(context, e);
                  }
                },
                icon: const Icon(Icons.school_outlined),
                label: const Text('Tatbikat: örnek görevle dene'),
              ),
              if (ops.isNotEmpty) ...[
                const SizedBox(height: 24),
                const Text('Görevler', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                for (final op in ops) _OpTile(op),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _OpTile extends StatelessWidget {
  const _OpTile(this.op);

  final OpMeta op;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      minTileHeight: 64,
      leading: Icon(op.archived ? Icons.archive_outlined : Icons.assignment_outlined, size: 30),
      title: Text(op.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
      subtitle: Text('${dmy(op.created)}${op.archived ? ' · arşivde' : ''}'),
      onTap: () => app.openOp(op.id),
      trailing: PopupMenuButton<String>(
        onSelected: (v) async {
          if (v == 'archive') return app.archiveOp(op, archived: !op.archived);
          final ok = await confirm(
            context,
            title: '"${op.name}" bu cihazdan silinsin mi?',
            body: 'Kayıtlar bu cihazdan kalıcı olarak silinir (KVKK saklama süresi). '
                'Diğer cihazlardaki kopyalar etkilenmez.',
            yes: 'Kalıcı olarak sil',
            color: Palette.danger,
          );
          if (ok == true) await app.deleteOp(op);
        },
        itemBuilder: (_) => [
          PopupMenuItem(
              value: 'archive', child: Text(op.archived ? 'Arşivden çıkar' : 'Arşivle')),
          const PopupMenuItem(value: 'delete', child: Text('Bu cihazdan sil')),
        ],
      ),
    );
  }
}
