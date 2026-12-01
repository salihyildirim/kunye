/// Tatbikat ve mağaza incelemesi için örnek görev: gerçek kişi yok, isimler uydurma.
library;

import 'fold.dart';
import 'model.dart';

const _people = [
  ('Ahmet Yılmaz', Spec.kurtarma, 'Tim 1'),
  ('Mehmet Kaya', Spec.kurtarma, 'Tim 1'),
  ('Ayşe Demir', Spec.kurtarma, 'Tim 1'),
  ('Fatma Çelik', Spec.kurtarma, 'Tim 1'),
  ('Emre Şahin', Spec.kurtarma, 'Tim 1'),
  ('Can Öztürk', Spec.kurtarma, 'Tim 1'),
  ('Zeynep Arslan', Spec.kurtarma, 'Tim 1'),
  ('Burak Doğan', Spec.kurtarma, 'Tim 2'),
  ('Elif Koç', Spec.kurtarma, 'Tim 2'),
  ('Murat Aydın', Spec.kurtarma, 'Tim 2'),
  ('Seda Kurt', Spec.kurtarma, 'Tim 2'),
  ('Onur Polat', Spec.kurtarma, 'Tim 2'),
  ('Deniz Erdem', Spec.kurtarma, 'Tim 2'),
  ('Hakan Güneş', Spec.kurtarma, 'Tim 2'),
  ('Selin Yıldız', Spec.arama, 'Arama'),
  ('Kerem Aksoy', Spec.k9, 'Arama'),
  ('Gizem Tekin', Spec.k9, 'Arama'),
  ('Ali Vural', Spec.saglik, 'Sağlık'),
  ('Ebru Kılıç', Spec.saglik, 'Sağlık'),
  ('Okan Uçar', Spec.muhendis, ''),
  ('Serkan Bulut', Spec.yonetim, 'Yönetim'),
  ('Nazlı Ateş', Spec.guvenlik, 'Yönetim'),
  ('Tolga Kara', Spec.lojistik, 'Lojistik'),
  ('Pınar Sarı', Spec.haberlesme, 'Lojistik'),
];

/// [now] anına göre son iki saati anlatan olaylar. Bir çelişki örneği de
/// içerir: yönetim Mehmet'i telsiz teyidi olmadan anakampa almış, A-1
/// cihazına göre hâlâ içeride.
List<Ev> demoEvents(int now) {
  var seq = 0;
  final out = <Ev>[];
  String id(int i) => 'd${i.toString().padLeft(2, '0')}';
  List<String> ids(Iterable<int> idx) => [for (final i in idx) id(i)];
  void add(int minAgo, String by, String kind, Map<String, dynamic> d) =>
      out.add(Ev('tatbikat:${++seq}', now - minAgo * 60000, by, kind, d));
  void mv(int minAgo, String by, List<String> who, String area, Zone z, [String? src]) =>
      add(minAgo, by, K.move, {'p': who, 'a': area, 'z': z.index, 'src': ?src});

  const y = 'Yönetim · Tatbikat', k = 'Anakamp · Tatbikat';
  const a1 = 'A-1 · Tatbikat', a2 = 'A-2 · Tatbikat';
  final tim1 = ids([0, 1, 2, 3, 4, 5, 6, 14, 19]);
  final tim2 = ids([7, 8, 9, 10, 11, 12, 13, 15]);

  add(130, y, K.op, {'n': 'Tatbikat (örnek görev)', 'lim': defaultLimitMin});
  for (var i = 0; i < _people.length; i++) {
    final (name, spec, tim) = _people[i];
    add(130, y, K.member, Member(id: id(i), name: name, spec: spec, tim: tim).toJson());
  }
  add(125, y, K.area, {'id': 'a1', 'n': 'A-1 · Cumhuriyet Mh. 5 katlı'});
  add(125, y, K.area, {'id': 'a2', 'n': 'A-2 · Okul binası'});
  mv(120, k, ids(List.generate(_people.length, (i) => i)), campId, Zone.none, campId);

  mv(75, k, tim1, transitId, Zone.none, campId);
  mv(70, a1, tim1, 'a1', Zone.out, 'a1');
  mv(52, a1, ids([0, 1]), 'a1', Zone.inside, 'a1');
  mv(30, a1, ids([4]), 'a1', Zone.inside, 'a1');
  mv(12, a1, ids([3, 5]), 'a1', Zone.inside, 'a1');
  add(15, a1, K.member,
      const Member(id: 'g1', name: 'Rıza Tan', spec: Spec.kurtarma, org: 'AFAD').toJson());
  mv(15, a1, ['g1'], 'a1', Zone.out, 'a1');
  add(9, a1, K.signal, {'a': 'a1', 's': Signal.sessizlik.name});
  add(7, a1, K.signal, {'a': 'a1', 's': Signal.devam.name});

  mv(48, k, tim2, transitId, Zone.none, campId);
  mv(35, a2, tim2, 'a2', Zone.out, 'a2');
  mv(20, a2, ids([7, 8]), 'a2', Zone.inside, 'a2');

  mv(25, y, ids([18]), otherId, Zone.none);
  add(25, y, K.note, {'x': 'Ebru Kılıç yaralı sivile hastaneye refakat ediyor.'});

  // Çelişki örneği: telsiz teyidi yok, A-1 cihazı hâlâ "içeride" diyor.
  mv(5, y, ids([1]), campId, Zone.none);
  return out;
}
