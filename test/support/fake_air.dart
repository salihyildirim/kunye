// Bluetooth yerine sahte radyo: aynı süreçte birden çok telefon, gerçek
// (şifreli) mesh çerçeveleriyle konuşur. Menzil dışı, menzile giriş ve
// Bluetooth'un kapanması canlandırılabilir.

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_mesh_network/flutter_mesh_network.dart';

/// Varsayılan: açık radyoların hepsi birbirini duyar; [cut] menzil dışı.
class FakeAir {
  final radios = <FakeRadio>[];
  final _cut = <(FakeRadio, FakeRadio)>{};

  /// AlarmService/AppState'e verilen mesh kurucusu (saati doğru telefon).
  MeshNetwork mesh(MeshConfig config) => meshAt(() => Duration.zero)(config);

  /// Saati [skew] kadar kaymış telefonun mesh kurucusu. Gerçek telefondaki
  /// gibi mesh de mesajı bu saatle damgalar ve geleni bu saatle yaşlandırır
  /// (çok eski ya da ileri tarihliyi uygulamadan önce atar).
  MeshNetwork Function(MeshConfig) meshAt(Duration Function() skew) =>
      meshWith(() => DateTime.now().add(skew()));

  /// Saati [clock] olan telefonun mesh kurucusu (uygulamayla aynı saati
  /// paylaşan testler için).
  MeshNetwork Function(MeshConfig) meshWith(DateTime Function() clock) => (config) {
        final r = FakeRadio(this, config, clock: clock);
        radios.add(r);
        return MeshNetwork.custom(config: config, transports: [r], clock: clock);
      };

  bool hears(FakeRadio a, FakeRadio b) =>
      !identical(a, b) &&
      a.isActive &&
      b.isActive &&
      !_cut.contains((a, b)) &&
      !_cut.contains((b, a));

  Iterable<FakeRadio> neighbours(FakeRadio r) => radios.where((o) => hears(r, o));

  /// İki telefon birbirinin menzilinden çıkar.
  void cut(FakeRadio a, FakeRadio b) => _cut
    ..add((a, b))
    ..add((b, a));

  /// [r] herkesin menzilinden çıkar.
  void isolate(FakeRadio r) {
    for (final o in radios) {
      if (!identical(o, r)) cut(r, o);
    }
  }

  /// İki telefon menzile girer ve birbirini görür (keşif).
  void join(FakeRadio a, FakeRadio b) {
    _cut
      ..remove((a, b))
      ..remove((b, a));
    a.see(b);
    b.see(a);
  }
}

/// Gerçek çerçeveleri (MeshCodec) [FakeAir] üzerinden taşıyan taşıyıcı.
class FakeRadio implements MeshTransport {
  FakeRadio(this.air, MeshConfig config, {DateTime Function()? clock})
      : codec = MeshCodec(config),
        _clock = clock ?? DateTime.now;

  final FakeAir air;
  final MeshCodec codec;

  /// Bu telefonun saati.
  final DateTime Function() _clock;
  final _in = StreamController<MeshMessage>.broadcast();
  final _seen = StreamController<PeerSighting>.broadcast();

  String? userId;
  bool _disposed = false;

  bool _isOn = false;
  bool get _active => _isOn;
  set _active(bool on) {
    if (on == _isOn) return;
    _isOn = on;
    if (!_activity.isClosed) _activity.add(on);
  }

  final _activity = StreamController<bool>.broadcast();

  @override
  TransportType get type => TransportType.ble;

  @override
  bool get isActive => _active;

  @override
  Stream<bool> get activity => _activity.stream;

  @override
  Stream<MeshMessage> get messages => _in.stream;

  @override
  Stream<PeerSighting> get sightings => _seen.stream;

  @override
  Future<bool> start({
    required String userId,
    required String userName,
    double? latitude,
    double? longitude,
  }) async {
    this.userId = userId;
    _active = true;
    scheduleMicrotask(_meetAll);
    return true;
  }

  /// Telefonun Bluetooth'u kapanır/açılır. Açılınca menzildekilerle buluşur.
  void power(bool on) {
    if (_disposed) return;
    _active = on;
    if (on) _meetAll();
  }

  void _meetAll() {
    for (final o in air.neighbours(this).toList()) {
      see(o);
      o.see(this);
    }
  }

  /// Başkalarının bu telefonun yayınında ölçtüğü sinyal (dBm); null: ölçülmez.
  int? rssi;

  /// [other]'ın yayınını görür (sinyalini ölçerek, varsa).
  void see(FakeRadio other) {
    final id = other.userId;
    if (id == null || !_active || _seen.isClosed) return;
    _seen.add(PeerSighting(transport: TransportType.ble, userId: id, rssi: other.rssi));
  }

  /// [other]'ı yalnız açık bağlantıdan bilir: orada olduğu kesin, sinyali ölçülmedi.
  void sightWithoutSignal(FakeRadio other) {
    final id = other.userId;
    if (id == null || !_active || _seen.isClosed) return;
    _seen.add(PeerSighting(transport: TransportType.ble, userId: id));
  }

  /// Bu telefonun yayına koyduğu mesajlar (öncelik ve aktarma sınırı denetimi için).
  final sent = <MeshMessage>[];

  @override
  Future<Set<String>> broadcast(MeshMessage message, {Set<String> delivered = const {}}) async {
    sent.add(message);
    final accepted = <String>{};
    for (final peer in air.neighbours(this).toList()) {
      final id = peer.userId;
      if (id == null || message.hasVisited(id) || delivered.contains(id)) continue;
      final frame = codec.encode(message, now: _clock());
      accepted.add(id);
      // Radyo gibi eşzamansız.
      scheduleMicrotask(() => peer._hear(Uint8List.sublistView(frame, Frame.headerLength)));
    }
    return accepted;
  }

  void _hear(List<int> body) {
    if (!_active || _in.isClosed) return;
    final m = codec.decode(body, receivedAt: _clock());
    if (m != null) _in.add(m);
  }

  @override
  Future<void> updateLocation(double latitude, double longitude) async {}

  @override
  void setUrgentDiscovery(bool urgent) {}

  @override
  Future<void> stop() async => _active = false;

  @override
  Future<void> dispose() async {
    _active = false;
    _disposed = true;
    air.radios.remove(this);
    await _in.close();
    await _seen.close();
    await _activity.close();
  }
}

/// Koşul sağlanana kadar gerçek zamanda bekler (makinenin hızından bağımsız).
Future<void> until(bool Function() ok, {String? what, int ms = 5000}) async {
  final end = DateTime.now().add(Duration(milliseconds: ms));
  while (!ok()) {
    if (DateTime.now().isAfter(end)) {
      throw StateError('Beklenen durum oluşmadı${what == null ? '' : ': $what'}');
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

/// Bir süre boyunca koşulun HİÇ sağlanmadığını doğrular (çalmaması gereken telefon).
Future<void> never(bool Function() bad, {String? what, int ms = 300}) async {
  final end = DateTime.now().add(Duration(milliseconds: ms));
  while (DateTime.now().isBefore(end)) {
    if (bad()) throw StateError('Olmaması gereken durum oluştu${what == null ? '' : ': $what'}');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}
