/// Kayıt defteri: kim, ne zaman, nereden nereye, kim kaydetti. Geri alınanlar
/// silinmez, üstü çizili görünür. "Geçmişe dön": herhangi bir anın panosu.
library;

import 'package:flutter/material.dart';

import '../core/export.dart';
import '../core/fmt.dart';
import '../core/fold.dart';
import '../core/model.dart';
import 'actions.dart';
import 'board_page.dart';
import 'scope.dart';
import 'theme.dart';
import 'widgets.dart';

class LogPage extends StatefulWidget {
  const LogPage({super.key});

  @override
  State<LogPage> createState() => _LogPageState();
}

class _LogPageState extends State<LogPage> {
  String _q = '';
  String? _area;

  @override
  void initState() {
    super.initState();
    _area = app.device.site; // enkaz cihazında varsayılan: kendi enkazı
  }

  @override
  Widget build(BuildContext context) {
    final store = st;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final s = store.snap;
        final area = s.areas.containsKey(_area) ? _area : null;
        final events = store.events;
        final touching = area == null ? null : _touching(s, events, area);
        final q = trFold(_q);
        final list = [
          for (var i = events.length - 1; i >= 0; i--)
            if (events[i].kind != K.undo &&
                (touching == null || touching.contains(events[i].id)) &&
                (q.isEmpty || trFold('${describe(s, events[i])} ${events[i].by}').contains(q)))
              events[i],
        ];
        final filters = [
          s.areas[campId]!,
          ...s.areas.values.where((a) => a.isSite),
          s.areas[transitId]!,
          s.areas[otherId]!,
        ];
        final search = TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: 'İsim ya da olay ara',
            isDense: true,
          ),
          onChanged: (v) => setState(() => _q = v),
        );
        final travel = FilledButton.tonalIcon(
          onPressed: () => _timeTravel(context),
          icon: const Icon(Icons.history),
          label: const Text('Geçmişe dön'),
        );
        // Büyük yazıda (erişilebilirlik) ikisi yan yana sığmaz: alt alta dizilir.
        final big = MediaQuery.textScalerOf(context).scale(14) / 14 > 1.5;
        return Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: big
                ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    search,
                    const SizedBox(height: 8),
                    travel,
                  ])
                : Row(children: [Expanded(child: search), const SizedBox(width: 8), travel]),
          ),
          SizedBox(
            height: 56,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: const Text('Tümü'),
                    selected: area == null,
                    onSelected: (_) => setState(() => _area = null),
                  ),
                ),
                for (final a in filters)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(a.code),
                      selected: area == a.id,
                      onSelected: (_) => setState(() => _area = a.id),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? const Center(child: Text('Kayıt yok'))
                : ListView.builder(
                    itemCount: list.length,
                    itemBuilder: (context, i) => _tile(
                      context,
                      s,
                      list[i],
                      i == 0 || dmy(list[i - 1].w) != dmy(list[i].w),
                    ),
                  ),
          ),
        ]);
      },
    );
  }

  /// Bir alana dokunan olaylar: oraya ya da oradan taşımalar (geri alınanlar
  /// dahil, üstü çizili görünsünler), o alanın sinyalleri ve sayım işaretleri.
  static Set<String> _touching(Snapshot s, List<Ev> events, String area) {
    final hit = <String>{};
    final last = <String, Object?>{};
    for (final e in events) {
      final d = e.data;
      if (e.kind == K.move && d['p'] is List) {
        var touches = d['a'] == area;
        for (final p in (d['p'] as List).whereType<String>()) {
          if (last[p] == area) touches = true;
          last[p] = d['a'];
        }
        if (touches) hit.add(e.id);
      } else if (d['a'] == area || s.rollCalls[d['id']]?.area == area) {
        hit.add(e.id);
      }
    }
    return hit;
  }

  Widget _tile(BuildContext context, Snapshot s, Ev e, bool day) {
    final voided = s.voided.contains(e.id);
    final people = e.kind == K.move ? (e.data['p'] as List).cast<String>() : const <String>[];
    final extra = [
      e.by,
      if (e.kind == K.move) moveSource(s, e),
      if (voided) 'GERİ ALINDI',
    ].where((x) => x.isNotEmpty).join(' · ');
    final cs = Theme.of(context).colorScheme;
    final tile = ListTile(
      minLeadingWidth: 76,
      leading: Text(hms(e.w),
          style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              fontFeatures: [FontFeature.tabularFigures()])),
      title: Text(
        describe(s, e),
        style: TextStyle(
          fontSize: 17,
          fontWeight: e.kind == K.signal || e.kind == K.rollCall ? FontWeight.w900 : null,
          color: e.kind == K.signal || e.kind == K.rollCall ? Palette.danger : null,
          decoration: voided ? TextDecoration.lineThrough : null,
        ),
      ),
      subtitle: Text(extra, style: TextStyle(color: voided ? Palette.danger : null)),
      onTap: people.length == 1 ? () => openPerson(context, people.first) : null,
    );
    if (!day) return tile;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        color: cs.surfaceContainerHighest,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Text(dmy(e.w), style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
      tile,
    ]);
  }

  Future<void> _timeTravel(BuildContext context) async {
    final now = DateTime.now();
    final first = DateTime.fromMillisecondsSinceEpoch(st.meta.created)
        .subtract(const Duration(days: 1));
    final d = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: first.isBefore(now) ? first : now,
      lastDate: now,
      helpText: 'Hangi gün?',
    );
    if (d == null || !context.mounted) return;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(now),
      helpText: 'Hangi saat?',
    );
    if (t == null || !context.mounted) return;
    final at = DateTime(d.year, d.month, d.day, t.hour, t.minute, 59).millisecondsSinceEpoch;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => TimeTravelPage(at: at)));
  }
}

class TimeTravelPage extends StatelessWidget {
  const TimeTravelPage({super.key, required this.at});

  final int at;

  @override
  Widget build(BuildContext context) {
    final s = st.at(at);
    return Scaffold(
      appBar: AppBar(title: Text('${dmy(at)} ${hm(at)} itibarıyla')),
      body: OverviewView(
        snap: s,
        now: at,
        header: [
          Notice(
            'Geçmiş görünüm: ${hm(at)} anında kayıtlara göre kim neredeydi. Sonradan geri '
            'alınan hatalı kayıtlar hesaba katılmaz. Bu cihaza o ana kadar ulaşmamış '
            'kayıtlar burada görünmez.',
            color: Palette.transit,
            icon: Icons.history,
          ),
        ],
      ),
    );
  }
}
