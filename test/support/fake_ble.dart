// Gerçek telefondaki gibi Bluetooth yığını: destekli, açık ve durumu hiç
// değişmiyor. Testlerin varsayılan ortamında Bluetooth "yok"tur ve durum
// akışı hemen biter; bu sahte yığınla akış açık kalır (cihazdaki koşul).
// Tarama da başlar (eş bulunmaz); [scanError] ile başlamaz.

import 'dart:async';

import 'package:flutter_blue_plus_platform_interface/flutter_blue_plus_platform_interface.dart';

final class FakeBle extends FlutterBluePlusPlatform {
  final _changes = StreamController<BmBluetoothAdapterState>.broadcast();
  final _scan = StreamController<BmScanResponse>.broadcast();

  /// Doluysa tarama bu hatayla başlamaz (ör. Android'in konum şartı).
  String? scanError;

  var _on = true;

  /// Bluetooth kapanır/açılır (uçak modu).
  void setAdapter({required bool on}) {
    _on = on;
    _changes.add(BmBluetoothAdapterState(adapterState: on ? BmAdapterStateEnum.on : BmAdapterStateEnum.off));
  }

  /// Testin kalanında Bluetooth "açık" görünür.
  static void install() => FlutterBluePlusPlatform.instance = FakeBle();

  @override
  Future<bool> isSupported(BmIsSupportedRequest request) async => true;

  @override
  Future<BmBluetoothAdapterState> getAdapterState(BmBluetoothAdapterStateRequest request) async =>
      BmBluetoothAdapterState(adapterState: _on ? BmAdapterStateEnum.on : BmAdapterStateEnum.off);

  @override
  Stream<BmBluetoothAdapterState> get onAdapterStateChanged => _changes.stream;

  @override
  Future<bool> setLogLevel(BmSetLogLevelRequest request) async => true;

  @override
  Future<bool> setOptions(BmSetOptionsRequest request) async => true;

  @override
  Future<bool> startScan(BmScanSettings settings) async {
    final e = scanError;
    if (e != null) throw Exception(e);
    return true;
  }

  @override
  Future<bool> stopScan(BmStopScanRequest request) async => true;

  @override
  Stream<BmScanResponse> get onScanResponse => _scan.stream;
}
