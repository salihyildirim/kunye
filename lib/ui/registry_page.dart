/// Personel listesi: ekip üyeleri bir kez eklenir, her görevde buradan seçilir.
/// Yalnızca ad, uzmanlık ve tim tutulur (KVKK: en az veri).
library;

import 'package:flutter/material.dart';

import '../core/fold.dart';
import '../core/ids.dart';
import '../core/model.dart';
import 'actions.dart';
import 'scope.dart';
import 'widgets.dart';

/// "Sağlık", "sag", "K9", "kurtarma" gibi yazımları uzmanlığa çevirir.
Spec specFromText(String t) {
  final f = trFold(t.trim());
  if (f.isEmpty) return Spec.kurtarma;
  for (final s in Spec.values) {
    if (trFold(s.label).startsWith(f) || trFold(s.code) == f || s.name == f) return s;
  }
  return Spec.diger;
}

Future<Member?> editMemberDialog(BuildContext context, Member? m) async {
  final name = TextEditingController(text: m?.name ?? '');
  final tim = TextEditingController(text: m?.tim ?? '');
  var spec = m?.spec ?? Spec.kurtarma;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: Text(m == null ? 'Kişi ekle' : 'Kişiyi düzenle'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: name,
              autofocus: m == null,
              textCapitalization: TextCapitalization.words,
              style: const TextStyle(fontSize: 19),
              decoration: const InputDecoration(labelText: 'Ad Soyad'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<Spec>(
              initialValue: spec,
              decoration: const InputDecoration(labelText: 'Uzmanlık'),
              items: [
                for (final s in Spec.values) DropdownMenuItem(value: s, child: Text(s.label)),
              ],
              onChanged: (v) => set(() => spec = v ?? spec),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: tim,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Tim (isteğe bağlı: Tim 1, K9...)'),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Kaydet')),
        ],
      ),
    ),
  );
  if (ok != true || name.text.trim().isEmpty) return null;
  return (m ?? Member(id: newId(), name: '')).copyWith(
    name: name.text.trim(),
    spec: spec,
    tim: tim.text.trim(),
  );
}

class RegistryPage extends StatefulWidget {
  const RegistryPage({super.key});

  @override
  State<RegistryPage> createState() => _RegistryPageState();
}

class _RegistryPageState extends State<RegistryPage> {
  String _q = '';

  Future<void> _save(List<Member> list) async {
    try {
      await app.saveRegistry(list);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _edit(Member? m) async {
    final r = await editMemberDialog(context, m);
    if (r == null) return;
    final list = [...app.registry];
    final i = list.indexWhere((x) => x.id == r.id);
    i < 0 ? list.add(r) : list[i] = r;
    await _save(list);
  }

  Future<void> _delete(Member m) async {
    final ok = await confirm(
      context,
      title: '${m.name} listeden silinsin mi?',
      body: 'Geçmiş görev kayıtları etkilenmez.',
      yes: 'Sil',
    );
    if (ok == true) await _save([...app.registry]..removeWhere((x) => x.id == m.id));
  }

  /// Her satıra bir kişi: "Ad Soyad" ya da "Ad Soyad; Uzmanlık; Tim".
  /// WhatsApp'taki listeyi yapıştırmak yeter.
  Future<void> _bulk() async {
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Toplu ekle'),
        content: TextField(
          controller: c,
          maxLines: 10,
          minLines: 6,
          decoration: const InputDecoration(
            hintText: 'Her satıra bir kişi:\nAhmet Yılmaz\nAyşe Demir; Sağlık; Tim 2\n'
                'Kerem Aksoy; K9; Arama',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Ekle')),
        ],
      ),
    );
    if (ok != true) return;
    // Listede ZATEN olan ad atlanır (aynı listeyi ikinci kez yapıştırma); yapıştırılan
    // metnin içindeki aynı adlı iki satır iki ayrı kişi sayılır.
    final known = {for (final m in app.registry) trFold(m.name)};
    final before = app.registry;
    final added = <Member>[];
    var skipped = 0;
    for (final line in c.text.split('\n')) {
      final parts = line.split(RegExp(r'[;\t]')).map((x) => x.trim()).toList();
      final name = parts.first
          .replaceFirst(RegExp(r'^\[[^\]]*\][^:]*:\s*'), '') // WhatsApp "[14:32, 04.11] Ad:"
          .replaceAll('*', '')
          .replaceFirst(RegExp(r'^[\d.\-–)•▪·\s]+'), '')
          .trim();
      if (name.isEmpty || name.endsWith(':')) continue;
      if (known.contains(trFold(name))) {
        skipped++;
        continue;
      }
      added.add(Member(
        id: newId(),
        name: name,
        spec: parts.length > 1 ? specFromText(parts[1]) : Spec.kurtarma,
        tim: parts.length > 2 ? parts[2] : '',
      ));
    }
    await _save([...before, ...added]);
    if (!mounted) return;
    snack(
      context,
      '${added.length} kişi eklendi${skipped > 0 ? ', $skipped kişi listede zaten vardı' : ''}.',
      seconds: 8,
      action: SnackBarAction(label: 'GERİ AL', onPressed: () => _save(before)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final q = trFold(_q);
        final list = [
          for (final m in app.registry)
            if (q.isEmpty || trFold('${m.name} ${m.tim} ${m.spec.label}').contains(q)) m,
        ]..sort((a, b) => trCompare(a.name, b.name));
        return Scaffold(
          appBar: AppBar(
            title: Text('Personel listesi (${app.registry.length})'),
            actions: [
              IconButton(
                tooltip: 'Toplu ekle',
                onPressed: _bulk,
                icon: const Icon(Icons.playlist_add),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _edit(null),
            icon: const Icon(Icons.person_add),
            label: const Text('Kişi ekle'),
          ),
          body: Column(children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text('Ekip üyeleri bir kez eklenir; her görevde buradan seçilir. '
                  'Yalnızca ad, uzmanlık ve tim tutulur.'),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: TextField(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Ara',
                  isDense: true,
                ),
                onChanged: (v) => setState(() => _q = v),
              ),
            ),
            Expanded(
              child: list.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          const Text('Liste boş.', style: TextStyle(fontSize: 18)),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            onPressed: _bulk,
                            icon: const Icon(Icons.playlist_add),
                            label: const Text('Listeyi yapıştırarak ekle'),
                          ),
                        ]),
                      ),
                    )
                  : ListView(
                      padding: clearNav(context, const EdgeInsets.only(bottom: 96)),
                      children: [
                        for (final m in list)
                          ListTile(
                            minTileHeight: 68,
                            leading: SpecBadge(m.spec),
                            title: Text(m.name,
                                style:
                                    const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                            subtitle: Text(
                                [m.spec.label, if (m.tim.isNotEmpty) m.tim].join(' · ')),
                            onTap: () => _edit(m),
                            trailing: IconButton(
                              tooltip: 'Sil',
                              onPressed: () => _delete(m),
                              icon: const Icon(Icons.delete_outline),
                            ),
                          ),
                      ],
                    ),
            ),
          ]),
        );
      },
    );
  }
}
