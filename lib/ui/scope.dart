import 'package:wakelock_plus/wakelock_plus.dart';

import '../core/app_state.dart';

/// Uygulama durumu. main() içinde bir kez yüklenir.
late AppState app;

/// Ekranı açık tutmak isteyen açık sayfa sayısı (sayım, QR gösterme).
int _screenHolds = 0;

/// Bu sayfa açıkken ekran kararmasın ([hold] true), sayfa kapanınca bırak.
void keepScreenOn(bool hold) {
  _screenHolds = hold ? _screenHolds + 1 : (_screenHolds > 0 ? _screenHolds - 1 : 0);
  applyWakelock();
}

/// Ekran açık kalsın mı: ekranı isteyen sayfa açıkken, enkaz güvenlik
/// ekranında (ayar açıksa) ya da iPhone alarm dinlerken (kilitli iPhone
/// Bluetooth'ta görünmez). Hata olursa sessizce geçilir.
void applyWakelock() {
  final on = _screenHolds > 0 ||
      app.alarm.pocket ||
      (app.store != null && app.device.role == Role.enkaz && app.device.awake);
  WakelockPlus.toggle(enable: on).ignore();
}
