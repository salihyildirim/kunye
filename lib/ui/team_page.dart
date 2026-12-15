/// Ekip listesi: bir kez yazılır (her satıra bir kişi), sonra gerektikçe
/// kişi eklenir, adı düzeltilir ya da listeden çıkarılır.
library;

import 'package:flutter/material.dart';

import '../core/fold.dart';
import '../core/model.dart';
import 'actions.dart';
import 'scope.dart';
import 'settings_page.dart';
import 'setup_page.dart';
import 'sync_page.dart';
import 'theme.dart';
import 'widgets.dart';

/// Yapıştırılan/yazılan metinden ad listesi: boş ve tekrar eden satırlar atılır.
List<String> parseNames(String text, {Iterable<String> known = const []}) {
  final seen = {for (final k in known) trFold(k)};
  return [
    for (final line in text.split('\n'))
      if (line.trim().replaceAll(RegExp(r'^\d+[.)-]?\s*'), '') case final n
          when n.isNotEmpty && seen.add(trFold(n)))
        n,
  ];
}

/// Henüz ekip yokken: listeyi bir kez yaz, kaydet.
class TeamCreatePage extends StatefulWidget {
  const TeamCreatePage({super.key, this.canScan = false});

  /// Güvenlik telefonu: önce yönetimden QR ile almayı önerir.
  final bool canScan;

  @override
  State<TeamCreatePage> createState() => _TeamCreatePageState();
}

class _TeamCreatePageState extends State<TeamCreatePage> {
  final _text = TextEditingController();
  bool _busy = false;
  bool _write = false;

  Future<void> _save(List<String> names) async {
    setState(() => _busy = true);
    try {
      await app.createTeam(names);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final names = parseNames(_text.text);
    final scanFirst = widget.canScan && !_write;
    return Scaffold(
      appBar: AppBar(
        leading: BackStep(
          () => widget.canScan && _write
              ? setState(() => _write = false)
              : openRoleSetup(context),
          tooltip: 'Önceki adım',
        ),
        title: Text(scanFirst ? 'Ekip listesini al' : 'Ekip listesi'),
        actions: [_settingsButton(context)],
      ),
      body: SafeArea(
        child: scanFirst
            ? ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const Text(
                    'Yönetimin telefonunda sağ üstteki menüden "Ekip listesini ver" açılsın; '
                    'çıkan QR\'ı okutun. Liste bir kez gelir, sonra internet gerekmez.',
                    style: TextStyle(fontSize: 18),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(72)),
                    onPressed: () => scanQr(context),
                    icon: const Icon(Icons.qr_code_scanner),
                    label: const Text('QR OKUT'),
                  ),
                  const SizedBox(height: 24),
                  TextButton(
                    onPressed: () => setState(() => _write = true),
                    child: const Text('Yönetim telefonu yok: listeyi bu telefona yazacağım'),
                  ),
                ],
              )
            : Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Ekipteki herkesi yazın: her satıra bir kişi. Bunu bir kez '
                      'yaparsınız; sonradan kişi eklenebilir.',
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: TextField(
                        controller: _text,
                        autofocus: true,
                        expands: true,
                        maxLines: null,
                        textAlignVertical: TextAlignVertical.top,
                        textCapitalization: TextCapitalization.words,
                        keyboardType: TextInputType.multiline,
                        style: const TextStyle(fontSize: 19),
                        decoration: const InputDecoration(hintText: 'Ahmet Yılmaz\nFatma Kaya\n…'),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(height: 10),
                    FilledButton(
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(64)),
                      onPressed: names.isEmpty || _busy ? null : () => _save(names),
                      child: Text('EKİBİ KAYDET (${names.length} kişi)'),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

/// Ekip varken: listeyi düzenle.
class TeamPage extends StatelessWidget {
  const TeamPage({super.key});

  Future<void> _add(BuildContext context) async {
    final c = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Kişi ekle'),
        content: TextField(
          controller: c,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          onSubmitted: (v) => Navigator.pop(ctx, v),
          style: const TextStyle(fontSize: 19),
          decoration: const InputDecoration(hintText: 'Ad Soyad'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Ekle')),
        ],
      ),
    );
    if (text == null || !context.mounted) return;
    final name = text.trim();
    if (name.isEmpty) return;
    if (parseNames(name, known: [for (final m in st.snap.active) m.name]).isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$name zaten listede.')));
      return;
    }
    try {
      await app.addPerson(name);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  Future<void> _edit(BuildContext context, Member m) async {
    final s = st.snap;
    final l = s.loc[m.id];
    final inside = l?.zone == Zone.inside || s.conflictsOf(m.id).isNotEmpty;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(m.name, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
            ListTile(
              leading: const Icon(Icons.edit),
              title: const Text('Adını düzelt'),
              onTap: () => Navigator.pop(c, 'name'),
            ),
            ListTile(
              leading: const Icon(Icons.history),
              title: const Text('Hareket geçmişi'),
              onTap: () => Navigator.pop(c, 'info'),
            ),
            ListTile(
              leading: const Icon(Icons.person_remove_outlined, color: Palette.danger),
              title: const Text('Listeden çıkar', style: TextStyle(color: Palette.danger)),
              onTap: () => Navigator.pop(c, 'remove'),
            ),
          ],
        ),
      ),
    );
    if (!context.mounted) return;
    try {
      switch (choice) {
        case 'name':
          final n = await ask(context, title: 'Ad Soyad', initial: m.name);
          if (n != null) await st.putMember(m.copyWith(name: n));
        case 'info':
          openPerson(context, m.id);
        case 'remove':
          // İçerideki biri listeden "kaybolmasın": önce çıkışı kaydedilmeli.
          if (inside) {
            return snack(
              context,
              '${m.name} enkazın İÇİNDE görünüyor. Önce çıkışı kaydedilmeli.',
              color: Palette.danger,
              seconds: 8,
            );
          }
          final ok = await confirm(
            context,
            title: '${m.name} listeden çıkarılsın mı?',
            body: 'Geçmiş kayıtları silinmez.',
            yes: 'Çıkar',
            color: Palette.danger,
          );
          if (ok == true) await st.putMember(m.copyWith(removed: true));
      }
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: st,
    builder: (context, _) {
      final s = st.snap;
      final people = s.active.toList()..sort((a, b) => trCompare(a.name, b.name));
      return Scaffold(
        appBar: subBar('Ekip listesi (${people.length})'),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _add(context),
          icon: const Icon(Icons.person_add_alt_1),
          label: const Text('Kişi ekle'),
        ),
        body: ListView(
          padding: clearNav(context, const EdgeInsets.only(bottom: 96)),
          children: [
            for (final m in people)
              ListTile(
                minTileHeight: 60,
                title: Text(
                  m.name,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                subtitle: Text([if (m.guest) m.org, s.placeLabel(s.loc[m.id])].join(' · ')),
                trailing: const Icon(Icons.more_vert),
                onTap: () => _edit(context, m),
              ),
          ],
        ),
      );
    },
  );
}

Widget _settingsButton(BuildContext context) => IconButton(
  tooltip: 'Ayarlar',
  onPressed: () => openSettings(context),
  icon: const Icon(Icons.settings_outlined),
);
