/// İlk açılış (ve sonradan rol değiştirme): bu telefonu kim, ne için kullanıyor.
library;

import 'package:flutter/material.dart';

import '../core/app_state.dart';
import 'actions.dart';
import 'scope.dart';
import 'theme.dart';
import 'widgets.dart';

/// Rol seçimine dön (önceki adım).
void openRoleSetup(BuildContext context) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => const SetupPage()));

class SetupPage extends StatefulWidget {
  const SetupPage({super.key, this.first = false});

  final bool first;

  @override
  State<SetupPage> createState() => _SetupPageState();
}

/// Ekranda üç seçenek: güvenlik iki alt seçeneğe ayrılır.
enum _Pick { yonetim, guvenlik, uye }

class _SetupPageState extends State<SetupPage> {
  late final _name = TextEditingController(
    text: app.device.role == Role.uye ? '' : app.device.user,
  );
  late _Pick? _pick = widget.first
      ? null
      : switch (app.device.role) {
          Role.yonetim => _Pick.yonetim,
          Role.kamp || Role.enkaz => _Pick.guvenlik,
          Role.uye => _Pick.uye,
        };
  late Role? _guard = app.device.role.guard ? app.device.role : null;

  Role? get _role => switch (_pick) {
    _Pick.yonetim => Role.yonetim,
    _Pick.guvenlik => _guard,
    _Pick.uye => Role.uye,
    null => null,
  };

  bool get _needName => _pick != _Pick.uye;

  Future<void> _save() async {
    final role = _role!;
    try {
      await app.setUserRole(role == Role.uye ? 'Ekip üyesi' : _name.text, role);
      if (mounted && !widget.first) Navigator.pop(context);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canSave = _role != null && (!_needName || _name.text.trim().isNotEmpty);
    return Scaffold(
      appBar: widget.first ? null : subBar('Bu telefon'),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (widget.first) ...[
              const SizedBox(height: 8),
              const Text('Künye', style: TextStyle(fontSize: 40, fontWeight: FontWeight.w900)),
              const Text(
                'Ekip takibi: kim anakampta, kim enkazda. İnternet gerekmez.',
                style: TextStyle(fontSize: 17),
              ),
              const SizedBox(height: 20),
            ],
            const Text(
              'Bu telefonu kim kullanacak?',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            _Choice(
              icon: Icons.dashboard_customize_outlined,
              title: 'Yönetim',
              help: 'Ekip listesini tutar; kimin anakampta, kimin enkazda olduğunu yönetir.',
              selected: _pick == _Pick.yonetim,
              onTap: () => setState(() => _pick = _Pick.yonetim),
            ),
            _Choice(
              icon: Icons.shield_outlined,
              title: 'Güvenlik',
              help: 'Anakampın ya da enkazın giriş-çıkışını tutar.',
              selected: _pick == _Pick.guvenlik,
              onTap: () => setState(() => _pick = _Pick.guvenlik),
            ),
            _Choice(
              icon: Icons.person_outline,
              title: 'Ekip üyesi',
              help: 'Tahliye alarmını alır. Başka bir şey yapmanız gerekmez.',
              selected: _pick == _Pick.uye,
              onTap: () => setState(() => _pick = _Pick.uye),
            ),
            if (_pick == _Pick.guvenlik) ...[
              const SizedBox(height: 8),
              const Text(
                'Nerenin güvenliği?',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  for (final (r, icon, text) in [
                    (Role.kamp, Icons.holiday_village_outlined, 'Anakamp'),
                    (Role.enkaz, Icons.location_city, 'Enkaz'),
                  ]) ...[
                    Expanded(
                      child: _Choice(
                        icon: icon,
                        title: text,
                        selected: _guard == r,
                        onTap: () => setState(() => _guard = r),
                      ),
                    ),
                    if (r == Role.kamp) const SizedBox(width: 10),
                  ],
                ],
              ),
            ],
            if (_pick != null && _needName) ...[
              const SizedBox(height: 8),
              TextField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                style: const TextStyle(fontSize: 20),
                decoration: const InputDecoration(labelText: 'Adınız (kayıtlarda görünür)'),
                onChanged: (_) => setState(() {}),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(64)),
              onPressed: canSave ? _save : null,
              child: Text(widget.first ? 'Devam' : 'Kaydet'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.icon,
    required this.title,
    this.help,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String? help;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: selected ? selectedFill(cs) : cs.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: selected ? cs.primary : cs.outlineVariant,
            width: selected ? 3 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(icon, size: 32),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                      ),
                      if (help != null) Text(help!),
                    ],
                  ),
                ),
                if (selected) Icon(Icons.check_circle, color: cs.primary, size: 28),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
