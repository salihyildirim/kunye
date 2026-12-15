/// Saha koşulları için ortak parçalar: eldivenle basılacak büyüklükte,
/// durumlar renk + ikon + metinle, kritik eylemler basılı tutarak.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/fmt.dart';
import '../core/fold.dart';
import '../core/model.dart';
import 'theme.dart';

/// Kaydırılan listenin ya da alta yaslı kutunun iç boşluğu, sistem gezinme
/// çubuğu payıyla. Android 15+ uygulamayı ekranın en altına kadar çizer;
/// çubuk (Samsung'da varsayılan üç düğme, 48 dp) son satırı ya da alttaki
/// düğmeyi örtmesin. Alt sekme çubuğu olan sayfada Scaffold bu payı 0 yapar;
/// Android 14 ve öncesinde de 0'dır.
EdgeInsets clearNav(BuildContext context, EdgeInsets p) =>
    p.copyWith(bottom: p.bottom + MediaQuery.paddingOf(context).bottom);

/// Süre sayaçları için belirli aralıkla yeniden çizer.
class Tick extends StatefulWidget {
  const Tick({super.key, required this.builder, this.every = const Duration(seconds: 15)});

  final WidgetBuilder builder;
  final Duration every;

  @override
  State<Tick> createState() => _TickState();
}

class _TickState extends State<Tick> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(widget.every, (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}

/// 0 = normal, 1 = sınıra yaklaşıyor (%75) ya da saat farkı yüzünden
/// bilinmiyor, 2 = süre aşıldı.
int insideLevel(int elapsedMs, int limitMin) {
  if (elapsedMs < -60000) return 1;
  if (limitMin <= 0) return 0;
  final limit = limitMin * 60000;
  if (elapsedMs >= limit) return 2;
  return elapsedMs >= limit * 3 ~/ 4 ? 1 : 0;
}

/// INSARAG yelek renkleri: yönetim beyaz, sağlık kırmızı, güvenlik turuncu.
(Color bg, Color fg) specColors(Spec s) => switch (s) {
      Spec.yonetim => (Colors.white, Colors.black),
      Spec.saglik => (const Color(0xFFB3261E), Colors.white),
      Spec.guvenlik => (const Color(0xFFE65100), Colors.white),
      Spec.kurtarma => (const Color(0xFF1F4E99), Colors.white),
      Spec.arama => (const Color(0xFF00695C), Colors.white),
      Spec.k9 => (const Color(0xFF6D4C41), Colors.white),
      Spec.muhendis => (const Color(0xFF37474F), Colors.white),
      Spec.lojistik => (const Color(0xFF5D6B00), Colors.white),
      Spec.haberlesme => (const Color(0xFF283593), Colors.white),
      Spec.kbrn => (const Color(0xFF7B1FA2), Colors.white),
      Spec.diger => (const Color(0xFF616161), Colors.white),
    };

class SpecBadge extends StatelessWidget {
  const SpecBadge(this.spec, {super.key, this.size = 46});

  final Spec spec;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = specColors(spec);
    return Tooltip(
      message: spec.label,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.black54),
        ),
        child: Text(
          spec.code,
          style: TextStyle(
            color: fg,
            fontWeight: FontWeight.w900,
            fontSize: spec.code.length > 3 ? size * 0.24 : size * 0.3,
          ),
        ),
      ),
    );
  }
}

class CardAction {
  const CardAction(this.label, this.color, this.onPressed);

  final String label;
  final Color color;
  final VoidCallback onPressed;
}

/// Odak ekranlarındaki (enkaz, anakamp) büyük kişi kartı: en az 76 dp,
/// sağda tek dokunuşluk ana eylem (GİRDİ / ÇIKTI).
class PersonCard extends StatelessWidget {
  const PersonCard({
    super.key,
    required this.snap,
    required this.member,
    required this.now,
    this.selected = false,
    this.onTap,
    this.actions = const [],
    this.dragIds,
    this.note,
    this.alert = false,
    this.showPlace = false,
    this.extra,
  });

  final Snapshot snap;
  final Member member;
  final int now;
  final bool selected;
  final VoidCallback? onTap;
  final List<CardAction> actions;

  /// Sürüklenince taşınacak kişiler (seçiliyse tüm seçim). null = sürüklenmez.
  final List<String>? dragIds;
  final String? note;
  final bool alert;
  final bool showPlace;

  /// Adın altında ek satır (ör. telefonuna alarm ulaşır mı).
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l = snap.loc[member.id];
    final inside = l != null && l.zone == Zone.inside;
    final elapsed = l == null ? 0 : now - l.since;
    final level = inside ? insideLevel(elapsed, snap.limitMin) : 0;
    final timeColor = [cs.onSurfaceVariant, Palette.warn, Palette.danger][level];
    final sub = [
      if (member.guest) 'Misafir · ${member.org}' else member.spec.label,
      if (member.tim.isNotEmpty) member.tim,
      if (showPlace) snap.placeLabel(l),
    ].join(' · ');
    // İki eylem varsa (çelişki kartı) dar ekranda isim ezilmesin: alt satıra.
    final below = actions.length > 1;
    Widget button(CardAction a) => FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: a.color,
            foregroundColor: Colors.white,
            minimumSize: const Size(96, 60),
            padding: const EdgeInsets.symmetric(horizontal: 12),
          ),
          onPressed: a.onPressed,
          child: Text(a.label, textAlign: TextAlign.center),
        );

    final card = Container(
      constraints: const BoxConstraints(minHeight: 76),
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: selected ? selectedFill(cs) : cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: selected ? cs.primary : (alert || level == 2 ? Palette.danger : cs.outlineVariant),
          width: selected || alert || level == 2 ? 3 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
          child: Column(children: [
            Row(
              children: [
                selected
                    ? Icon(Icons.check_circle, size: 46, color: cs.primary)
                    : SpecBadge(member.spec),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(snap.nameOf(member.id),
                          style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
                      Text(sub, style: TextStyle(fontSize: 15, color: cs.onSurfaceVariant)),
                      if (inside)
                        Row(children: [
                          Icon(level == 2 ? Icons.warning_amber_rounded : Icons.timer_outlined,
                              size: 18, color: timeColor),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              elapsed < -60000
                                  ? 'Giriş ${hm(l.since)} · saat farkı, süre bilinmiyor'
                                  : 'Giriş ${hm(l.since)} · ${dur(elapsed)}'
                                      '${level == 2 ? ' · SÜRE AŞILDI' : ''}',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w700, color: timeColor),
                            ),
                          ),
                        ]),
                      ?extra,
                      if (note != null)
                        Text(note!,
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w700, color: Palette.danger)),
                    ],
                  ),
                ),
                if (!below)
                  for (final a in actions)
                    Padding(padding: const EdgeInsets.only(left: 8), child: button(a)),
              ],
            ),
            if (below)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(children: [
                  for (var i = 0; i < actions.length; i++)
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(left: i == 0 ? 0 : 8),
                        child: button(actions[i]),
                      ),
                    ),
                ]),
              ),
          ]),
        ),
      ),
    );
    return _draggable(context, card, dragIds, snap.nameOf(member.id));
  }
}

/// Yönetim panosundaki sıkı yerleşimli kişi çipi (48 dp).
class PersonChip extends StatelessWidget {
  const PersonChip({
    super.key,
    required this.snap,
    required this.member,
    required this.now,
    this.selected = false,
    this.onTap,
    this.dragIds,
    this.alert = false,
  });

  final Snapshot snap;
  final Member member;
  final int now;
  final bool selected;
  final VoidCallback? onTap;
  final List<String>? dragIds;
  final bool alert;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l = snap.loc[member.id];
    final inside = l != null && l.zone == Zone.inside;
    final level = inside ? insideLevel(now - l.since, snap.limitMin) : 0;
    final chip = Material(
      color: selected ? selectedFill(cs) : cs.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected ? cs.primary : (alert || level == 2 ? Palette.danger : cs.outlineVariant),
          width: selected || alert || level == 2 ? 3 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (selected) Icon(Icons.check_circle, size: 20, color: cs.primary),
                if (!selected) SpecBadge(member.spec, size: 26),
                const SizedBox(width: 8),
                Text(snap.nameOf(member.id),
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                if (alert) ...[
                  const SizedBox(width: 4),
                  const Icon(Icons.report_rounded, size: 20, color: Palette.danger),
                ],
                if (inside) ...[
                  const SizedBox(width: 6),
                  Text(
                    dur(now - l.since),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: [cs.onSurfaceVariant, Palette.warn, Palette.danger][level],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    return _draggable(context, chip, dragIds, snap.nameOf(member.id));
  }
}

Widget _draggable(BuildContext context, Widget child, List<String>? ids, String name) {
  if (ids == null) return child;
  return LongPressDraggable<List<String>>(
    data: ids,
    delay: const Duration(milliseconds: 350),
    hapticFeedbackOnStart: true,
    feedback: Material(
      elevation: 10,
      borderRadius: BorderRadius.circular(14),
      color: Theme.of(context).colorScheme.primary,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Text(
          ids.length > 1 ? '$name +${ids.length - 1}' : name,
          style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800),
        ),
      ),
    ),
    childWhenDragging: Opacity(opacity: 0.3, child: child),
    child: child,
  );
}

/// Bir alan/bölge kutusu. [onDrop] verilirse sürüklenen kişiler bırakılabilir.
class ZoneBox extends StatelessWidget {
  const ZoneBox({
    super.key,
    required this.style,
    required this.title,
    required this.count,
    required this.child,
    this.onDrop,
    this.trailing,
    this.subtitle,
  });

  final PlaceStyle style;
  final String title;
  final int count;
  final Widget child;
  final void Function(List<String> ids)? onDrop;
  final Widget? trailing;
  final Widget? subtitle;

  @override
  Widget build(BuildContext context) {
    return DragTarget<List<String>>(
      onWillAcceptWithDetails: (_) => onDrop != null,
      onAcceptWithDetails: (d) => onDrop!(d.data),
      builder: (context, candidates, _) {
        final hot = candidates.isNotEmpty;
        return Container(
          margin: const EdgeInsets.only(bottom: 14),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: style.color.withValues(alpha: hot ? 0.18 : 0.05),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: style.color, width: hot ? 4 : 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                color: style.color,
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                child: Row(
                  children: [
                    Icon(style.icon, color: Colors.white, size: 26),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(title,
                          style: const TextStyle(
                              color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
                    ),
                    ?trailing,
                    const SizedBox(width: 8),
                    Text('$count',
                        style: const TextStyle(
                            color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900)),
                  ],
                ),
              ),
              ?subtitle,
              Padding(
                padding: const EdgeInsets.all(10),
                child: count == 0 && !hot
                    ? Text(onDrop == null ? 'Kimse yok' : 'Kimse yok · buraya bırakabilirsiniz',
                        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))
                    : child,
              ),
            ],
          ),
        );
      },
    );
  }
}

class Dest {
  const Dest(this.label, this.style, this.onTap);

  final String label;
  final PlaceStyle style;
  final VoidCallback onTap;
}

/// Seçim yapılınca altta açılan "nereye?" çubuğu: sürüklemeden taşıma yolu
/// (WCAG 2.5.7; eldivenle sürüklemek güvenilir değil).
class DestBar extends StatelessWidget {
  const DestBar({
    super.key,
    required this.count,
    required this.dests,
    required this.onClear,
    this.onDetails,
  });

  final int count;
  final List<Dest> dests;
  final VoidCallback onClear;
  final VoidCallback? onDetails;

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 16,
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Expanded(
                  child: Text('$count kişi seçili · nereye?',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                ),
                if (onDetails != null)
                  TextButton(onPressed: onDetails, child: const Text('Ayrıntı')),
                TextButton.icon(
                  onPressed: onClear,
                  icon: const Icon(Icons.close),
                  label: const Text('Bırak'),
                ),
              ]),
              const SizedBox(height: 6),
              SizedBox(
                height: 76,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final d in dests)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: d.style.color,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(128, 76),
                          ),
                          onPressed: d.onTap,
                          icon: Icon(d.style.icon),
                          label: Text(d.label),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Basılı tutarak onay (1,5 sn): tahliye başlatma, sayımı bitirme gibi
/// geri alınması zor eylemler için. Onay penceresi okunmadan geçilir; bu geçilmez.
class HoldButton extends StatefulWidget {
  const HoldButton({
    super.key,
    required this.label,
    required this.onConfirmed,
    this.color = Palette.danger,
    this.icon,
    this.hold = const Duration(milliseconds: 1500),
  });

  final String label;
  final VoidCallback onConfirmed;
  final Color color;
  final IconData? icon;
  final Duration hold;

  @override
  State<HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<HoldButton> with SingleTickerProviderStateMixin {
  /// Bu basışta onay tamamlandı mı (bırakınca "basılı tutun" ipucu çıkmasın).
  bool _done = false;

  late final AnimationController _c = AnimationController(vsync: this, duration: widget.hold)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) {
        _done = true;
        HapticFeedback.heavyImpact();
        _c.reset();
        widget.onConfirmed();
      }
    });

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// Erken bırakılırsa (ne kadar kısa olursa olsun) ne yapılacağını söyler:
  /// düğmenin bozuk sanılmasın.
  void _release() {
    if (_done) return;
    _c.reverse();
    final m = ScaffoldMessenger.maybeOf(context);
    m?.hideCurrentSnackBar();
    m?.showSnackBar(SnackBar(
      content: Text('${widget.label}: başlatmak için 1,5 sn basılı tutun',
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
      duration: const Duration(seconds: 3),
    ));
  }

  @override
  Widget build(BuildContext context) {
    // Ham dokunuş dinlenir: eldivenli parmak kayınca liste kaydırması basılı
    // tutmayı sessizce iptal etmesin.
    return Semantics(
      button: true,
      label: '${widget.label}, onaylamak için basılı tutun',
      onLongPress: widget.onConfirmed,
      child: Listener(
        onPointerDown: (_) {
          _done = false;
          HapticFeedback.selectionClick();
          _c.forward();
        },
        onPointerUp: (_) => _release(),
        onPointerCancel: (_) => _c.reverse(),
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final filled = _c.value > 0.5;
            return Container(
              height: 68,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: widget.color.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: widget.color, width: 2.5),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: _c.value,
                    child: ColoredBox(color: widget.color),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (widget.icon != null)
                            Icon(widget.icon, color: filled ? Colors.white : widget.color),
                          const SizedBox(width: 8),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(widget.label,
                                  style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w900,
                                      color: filled ? Colors.white : widget.color)),
                              Text('basılı tut',
                                  style: TextStyle(
                                      fontSize: 13, color: filled ? Colors.white : widget.color)),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class CountTile extends StatelessWidget {
  const CountTile(this.label, this.value, {super.key, required this.color, this.icon});

  final String label;
  final int value;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) Icon(icon, size: 18, color: color),
            if (icon != null) const SizedBox(width: 4),
            // Büyük yazıda dar kutuya sığmazsa alt satıra geçer (taşmaz).
            Flexible(
              child: Text(label,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: color)),
            ),
          ]),
          Text('$value',
              style: TextStyle(fontSize: 34, height: 1.1, fontWeight: FontWeight.w900, color: color)),
        ],
      ),
    );
  }
}

/// Ekranın üstündeki uyarı şeridi.
class Notice extends StatelessWidget {
  const Notice(this.text, {super.key, this.color = Palette.danger, this.icon, this.onTap});

  final String text;
  final Color color;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Icon(icon ?? Icons.warning_amber_rounded, color: Colors.white, size: 28),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(text,
                      style: const TextStyle(
                          color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
                ),
                if (onTap != null) const Icon(Icons.chevron_right, color: Colors.white),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Alt sayfaların üst çubuğu: küçük geri oku yerine belirgin "Ana sayfa"
/// düğmesi (iç içe sayfalardan da tek dokunuşla ana ekrana döner).
AppBar subBar(String title, {List<Widget>? actions, bool home = true, Widget? leading}) => AppBar(
  automaticallyImplyLeading: home,
  leadingWidth: home ? 124 : null,
  leading: !home
      ? leading
      : Builder(
          builder: (c) => Padding(
            padding: const EdgeInsets.only(left: 8),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
                onPressed: () => Navigator.of(c).popUntil((r) => r.isFirst),
                icon: const Icon(Icons.home_outlined),
                label: const Text('Ana sayfa'),
              ),
            ),
          ),
        ),
  title: Text(title),
  actions: actions,
);
/// Kök ekranın geri düğmesi. Hem bu düğme hem telefonun geri hareketi bir
/// önceki adıma gider (uygulamadan çıkmaz).
class BackStep extends StatelessWidget {
  const BackStep(this.onBack, {super.key, required this.tooltip});

  final VoidCallback onBack;
  final String tooltip;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) onBack();
    },
    child: IconButton(tooltip: tooltip, onPressed: onBack, icon: const Icon(Icons.arrow_back)),
  );
}