// Gerçek telefondaki gibi Bluetooth yığını: destekli, açık ve durumu hiç
// değişmiyor. Testlerin varsayılan ortamında Bluetooth "yok"tur ve durum
// akışı hemen biter; bu sahte yığınla akış açık kalır (cihazdaki koşul).

import 'dart:async';

import 'package:flutter_blue_plus_platform_interface/flutter_blue_plus_platform_interface.dart';

final class FakeBle extends FlutterBluePlusPlatform {
  final _changes = StreamController<BmBluetoothAdapterState>.broadcast();

  /// Testin kalanında Bluetooth "açık" görünür.
  static void install() => FlutterBluePlusPlatform.instance = FakeBle();

  @override
  Future<bool> isSupported(BmIsSupportedRequest request) async => true;

  @override
  Future<BmBluetoothAdapterState> getAdapterState(BmBluetoothAdapterStateRequest request) async =>
      BmBluetoothAdapterState(adapterState: BmAdapterStateEnum.on);

  @override
  Stream<BmBluetoothAdapterState> get onAdapterStateChanged => _changes.stream;
}
