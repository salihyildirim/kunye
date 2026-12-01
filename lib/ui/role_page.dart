/// İlk kurulum ve cihaz devri: kim kullanıyor, cihaz ne için.
library;

import 'package:flutter/material.dart';

import '../core/app_state.dart';
import 'actions.dart';
import 'scope.dart';
import 'theme.dart';

class RolePage extends StatefulWidget {
  const RolePage({super.key, this.first = false});

  final bool first;

  @override
  State<RolePage> createState() => _RolePageState();
}

class _RolePageState extends State<RolePage> {
  late final _name = TextEditingController(text: app.device.user);
  late Role _role = app.device.role;
  late String? _site = app.device.site;

  static const _icons = {
    Role.yonetim: Icons.dashboard_customize_outlined,
    Role.kamp: Icons.holiday_village_outlined,
    Role.enkaz: Icons.meeting_room_outlined,
    Role.izleyici: Icons.visibility_outlined,
  };

  Future<void> _save() async {
    try {
      await app.setUserRole(_name.text, _role, site: _site);
      if (mounted && !widget.first) Navigator.pop(context);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final sites = app.store?.snap.sites.toList() ?? const [];
    final needSite = _role == Role.enkaz && app.store != null && sites.isNotEmpty;
    final canSave = _name.text.trim().isNotEmpty && (!needSite || _site != null);
    return Scaffold(
      appBar: widget.first ? null : AppBar(title: const Text('Cihazı devral / rolü değiştir')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (widget.first) ...[
              const SizedBox(height: 12),
              const Text('Künye', style: TextStyle(fontSize: 40, fontWeight: FontWeight.w900)),
              const Text(
                'Arama kurtarma personel takibi: kim anakampta, kim enkazda, kim içeride. '
                'İnternet, şebeke ya da sunucu gerekmez.',
                style: TextStyle(fontSize: 17),
              ),
              const SizedBox(height: 24),
            ],
            if (!widget.first && app.store != null)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text('Değişiklik kayıt defterine "görev devri" olarak düşer.'),
              ),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              style: const TextStyle(fontSize: 20),
              decoration: const InputDecoration(labelText: 'Adınız (cihazı kullanan görevli)'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 20),
            const Text('Bu cihaz ne için kullanılacak?',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            for (final r in Role.values)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Material(
                  color: _role == r ? selectedFill(cs) : cs.surfaceContainerLow,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(
                      color: _role == r ? cs.primary : cs.outlineVariant,
                      width: _role == r ? 3 : 1,
                    ),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => setState(() => _role = r),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(children: [
                        Icon(_icons[r], size: 34),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(r.label,
                                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                            Text(r.help),
                          ]),
                        ),
                        if (_role == r) Icon(Icons.check_circle, color: cs.primary, size: 30),
                      ]),
                    ),
                  ),
                ),
              ),
            if (needSite) ...[
              const SizedBox(height: 8),
              const Text('Hangi enkaz?', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final a in sites)
                  ChoiceChip(
                    label: Text(a.name, style: const TextStyle(fontSize: 17)),
                    selected: _site == a.id,
                    onSelected: (_) => setState(() => _site = a.id),
                  ),
              ]),
            ],
            const SizedBox(height: 20),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(64)),
              onPressed: canSave ? _save : null,
              child: Text(widget.first ? 'Başla' : 'Kaydet'),
            ),
          ],
        ),
      ),
    );
  }
}
