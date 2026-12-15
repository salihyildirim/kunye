/// İki sütunlu taşıma panosu: yönetimde Anakamp ↔ Enkaz bölgesi, enkaz
/// güvenliğinde Dışarıda ↔ İçeride, anakamp güvenliğinde Kampta ↔ Çıktı.
///
/// Kişiye dokunmak onu SEÇER (yanlışlıkla taşıma olmaz, birkaç kişi birlikte
/// taşınabilir); alttaki büyük düğme taşır. Kişiyi yana (öbür sütuna)
/// sürüklemek de taşır; yukarı-aşağı kaydırma listeyi kaydırır.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/fmt.dart';
import '../core/model.dart';
import 'actions.dart';
import 'theme.dart';
import 'widgets.dart';

class Side {
  const Side({
    required this.title,
    required this.color,
    required this.icon,
    required this.people,
    required this.moveHere,
  });

  final String title;
  final Color color;
  final IconData icon;
  final List<Member> people;

  /// Bu sütuna taşıma düğmesinin yazısı ("İÇERİ GİRDİ").
  final String moveHere;
}

/// Kişi kutusunun ikinci satırı ve uyarı rengi (null: yok).
typedef Detail = (String, Color?)? Function(Member m);

class TwoColumns extends StatefulWidget {
  const TwoColumns({
    super.key,
    required this.left,
    required this.right,
    required this.onMove,
    this.detail,
    this.empty = 'Kimse yok',
  });

  final Side left, right;

  /// [toRight]: sağ sütuna mı taşınıyor.
  final Future<void> Function(List<String> ids, bool toRight) onMove;
  final Detail? detail;
  final String empty;

  @override
  State<TwoColumns> createState() => _TwoColumnsState();
}

class _TwoColumnsState extends State<TwoColumns> {
  final _sel = <String>{};
  bool _selRight = false;

  void _tap(String id, bool right) {
    HapticFeedback.selectionClick();
    setState(() {
      if (right != _selRight) _sel.clear();
      _selRight = right;
      if (!_sel.remove(id)) _sel.add(id);
    });
  }

  Future<void> _move(List<String> ids, bool toRight) async {
    setState(_sel.clear);
    await widget.onMove(ids, toRight);
  }

  @override
  Widget build(BuildContext context) {
    // Sütundan çıkmış (taşınmış ya da listeden kaldırılmış) kişi seçili kalmasın.
    final here = {for (final m in (_selRight ? widget.right : widget.left).people) m.id};
    _sel.retainAll(here);
    final target = _selRight ? widget.left : widget.right;
    return Column(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _column(widget.left, false)),
                const SizedBox(width: 8),
                Expanded(child: _column(widget.right, true)),
              ],
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
            child: _sel.isEmpty
                ? const SizedBox(
                    height: 64,
                    child: Center(
                      child: Text(
                        'Kişiyi yana sürükleyin ya da dokunup alttaki düğmeye basın.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 16),
                      ),
                    ),
                  )
                : Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: target.color,
                            foregroundColor: Colors.white,
                            minimumSize: const Size.fromHeight(64),
                          ),
                          onPressed: () => _move(_sel.toList(), !_selRight),
                          icon: Icon(target.icon),
                          label: Text('${target.moveHere} (${_sel.length})'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.outlined(
                        tooltip: 'Seçimi bırak',
                        iconSize: 28,
                        style: IconButton.styleFrom(minimumSize: const Size(64, 64)),
                        onPressed: () => setState(_sel.clear),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  Widget _column(Side side, bool right) {
    final cs = Theme.of(context).colorScheme;
    return DragTarget<List<String>>(
      onWillAcceptWithDetails: (d) => !side.people.any((m) => d.data.contains(m.id)),
      onAcceptWithDetails: (d) => _move(d.data, right),
      builder: (context, hover, _) => Container(
        decoration: BoxDecoration(
          color: side.color.withValues(alpha: hover.isEmpty ? 0.06 : 0.2),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: side.color, width: hover.isEmpty ? 2 : 4),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              decoration: BoxDecoration(
                color: side.color,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(11)),
              ),
              child: Row(
                children: [
                  Icon(side.icon, color: Colors.white, size: 20),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      side.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  Text(
                    '${side.people.length}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: side.people.isEmpty
                  ? Center(
                      child: Text(widget.empty, style: TextStyle(color: cs.onSurfaceVariant)),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(6),
                      itemCount: side.people.length,
                      itemBuilder: (context, i) => _tile(side, side.people[i], right),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tile(Side side, Member m, bool right) {
    final cs = Theme.of(context).colorScheme;
    final selected = _sel.contains(m.id) && _selRight == right;
    final detail = widget.detail?.call(m);
    final fg = selected ? Colors.white : cs.onSurface;
    final name = st.snap.nameOf(m.id);
    final box = Material(
      color: selected ? side.color : cs.surface,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _tap(m.id, right),
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: detail?.$2 ?? cs.outlineVariant,
              width: detail?.$2 == null ? 1 : 2,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: fg),
                    ),
                    if (m.guest || detail != null)
                      Text(
                        [if (m.guest) m.org, if (detail != null) detail.$1].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: selected ? Colors.white : detail?.$2 ?? cs.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              if (selected) const Icon(Icons.check_circle, color: Colors.white),
            ],
          ),
        ),
      ),
    );
    final ids = selected ? _sel.toList() : [m.id];
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Draggable<List<String>>(
        data: ids,
        affinity: Axis.horizontal,
        onDragStarted: HapticFeedback.selectionClick,
        feedback: Material(
          color: side.color,
          borderRadius: BorderRadius.circular(10),
          elevation: 6,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Text(
              ids.length == 1 ? name : '${ids.length} kişi',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ),
        childWhenDragging: Opacity(opacity: 0.3, child: box),
        child: box,
      ),
    );
  }
}

/// İçeride geçen süre metni ve rengi (süre sınırına yaklaşınca turuncu, aşınca kırmızı).
(String, Color?) insideDetail(int since, int now, int limitMin) {
  final level = insideLevel(now - since, limitMin);
  return (
    '${hm(since)} · ${dur(now - since)}',
    switch (level) {
      2 => Palette.danger,
      1 => Palette.warn,
      _ => null,
    },
  );
}
