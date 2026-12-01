/// Hibrit mantıksal saat: yalnızca olayların SIRASINI belirler. Başka bir
/// cihazın olayını gördükten sonra yazılan olay, o cihazın saati ileride
/// olsa bile hep ondan sonra gelir (nedensellik). Ekranda görünen saat ayrı
/// tutulur (Ev.w), bu yüzden ileri saatli bir cihaz herkesin saatini kaydırmaz.
class Hlc {
  Hlc([int Function()? wall]) : _wall = wall ?? _systemMs;

  final int Function() _wall;
  int _last = 0;

  static int _systemMs() => DateTime.now().millisecondsSinceEpoch;

  int get wall => _wall();

  int tick() {
    final w = _wall();
    _last = w > _last ? w : _last + 1;
    return _last;
  }

  /// Görülen olayın sıra zamanını benimser. Reddetmek nedenselliği bozardı:
  /// sonra yazılan kayıt öncekinin önüne düşer, içerideki kişi dışarıda görünürdü.
  void observe(int t) {
    if (t > _last) _last = t;
  }
}
