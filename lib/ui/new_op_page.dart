/// Yeni görev: ad, enkaz içi uyarı süresi ve personel listesinden kadro.
library;

import 'package:flutter/material.dart';

import '../core/fmt.dart';
import '../core/fold.dart';
import '../core/model.dart';
import 'actions.dart';
import 'registry_page.dart';
import 'scope.dart';
import 'widgets.dart';

class NewOpPage extends StatefulWidget {
  const NewOpPage({super.key});

  @override
  State<NewOpPage> createState() => _NewOpPageState();
}

class _NewOpPageState extends State<NewOpPage> {
  final _name = TextEditingController(text: 'Görev ${dmy(DateTime.now().millisecondsSinceEpoch)}');
  final _limit = TextEditingController(text: '$defaultLimitMin');
  final _picked = <String>{};
  String _q = '';
  bool _busy = false;

  Future<void> _create() async {
    setState(() => _busy = true);
    final people = [for (final m in app.registry) if (_picked.contains(m.id)) m];
    try {
      await app.createOp(
        _name.text.trim().isEmpty ? 'Görev' : _name.text.trim(),
        people,
        limitMin: int.tryParse(_limit.text.trim()) ?? defaultLimitMin,
      );
      if (!mounted) return;
      if (people.isNotEmpty) {
        final all = await confirm(
          context,
          title: 'Kadro şu an Anakamp\'ta mı?',
          body: 'Evet derseniz ${people.length} kişi Anakamp\'a yerleştirilir. '
              'Hayır derseniz panoda "Yerleştirilmemiş" olarak görünürler.',
          yes: 'Evet, hepsi Anakamp\'ta',
          no: 'Hayır',
        );
        if (all == true) await st.move([for (final m in people) m.id], campId, Zone.none);
      }
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showError(context, e);
      }
    }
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
        const pad = EdgeInsets.fromLTRB(16, 12, 16, 0);
        return Scaffold(
          appBar: AppBar(title: const Text('Yeni görev')),
          // Her şey tek kaydırılabilir listede: klavye açıkken ya da yatayda taşmasın.
          body: Column(children: [
            Expanded(
              child: ListView(children: [
                Padding(
                  padding: pad,
                  child: TextField(
                    controller: _name,
                    textCapitalization: TextCapitalization.sentences,
                    style: const TextStyle(fontSize: 19),
                    decoration:
                        const InputDecoration(labelText: 'Görev adı (deprem bölgesi, tatbikat...)'),
                  ),
                ),
                Padding(
                  padding: pad,
                  child: TextField(
                    controller: _limit,
                    keyboardType: TextInputType.number,
                    // iPhone'un sayı klavyesinde "Bitti" tuşu yok: dışarı dokununca kapansın.
                    onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
                    decoration: const InputDecoration(
                      labelText: 'Enkaz içinde uyarı süresi (dk) · 0 = kapalı',
                      helperText: 'Ekip ayarıdır; INSARAG dakika sınırı vermez.',
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
                  child: Row(children: [
                    Expanded(
                      child: Text('Kadro: ${_picked.length} / ${app.registry.length}',
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _picked.addAll(list.map((m) => m.id))),
                      child: const Text('Tümü'),
                    ),
                    TextButton(
                      onPressed: () => setState(_picked.clear),
                      child: const Text('Hiçbiri'),
                    ),
                  ]),
                ),
                if (app.registry.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(children: [
                      const Text(
                        'Personel listesi boş. Önce listeye ekleyin ya da görevi boş başlatıp '
                        'kişileri sahada "misafir" olarak ekleyin.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () => Navigator.push(
                            context, MaterialPageRoute(builder: (_) => const RegistryPage())),
                        icon: const Icon(Icons.groups_2_outlined),
                        label: const Text('Personel listesine git'),
                      ),
                    ]),
                  )
                else ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                    child: TextField(
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: 'Ara (isim, tim, uzmanlık)',
                        isDense: true,
                      ),
                      onChanged: (v) => setState(() => _q = v),
                    ),
                  ),
                  for (final m in list)
                    CheckboxListTile(
                      value: _picked.contains(m.id),
                      onChanged: (v) =>
                          setState(() => v == true ? _picked.add(m.id) : _picked.remove(m.id)),
                      secondary: SpecBadge(m.spec, size: 40),
                      title: Text(m.name, style: const TextStyle(fontSize: 18)),
                      subtitle: Text([m.spec.label, if (m.tim.isNotEmpty) m.tim].join(' · ')),
                    ),
                ],
              ]),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(64)),
                  onPressed: _busy ? null : _create,
                  icon: const Icon(Icons.flag_outlined),
                  label: Text('Görevi başlat (${_picked.length} kişi)'),
                ),
              ),
            ),
          ]),
        );
      },
    );
  }
}
