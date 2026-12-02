/// Görevli cihazında kişinin telefonuna alarmın ulaşıp ulaşamayacağı: enkaz
/// panosunda içeridekilerin kartında bir satır. Sinyal metre olarak
/// yazılmaz: Bluetooth sinyalinden mesafe güvenilir çıkarılamaz.
library;

import 'package:flutter/material.dart';

import '../alarm/alarm_service.dart';
import '../core/fmt.dart';
import 'scope.dart';
import 'theme.dart';

/// "güçlü / orta / zayıf" (dBm). Eşikler kabaca; telefona ve ortama göre değişir.
String signalWord(int rssi) => rssi >= -70
    ? 'güçlü'
    : rssi >= -85
        ? 'orta'
        : 'zayıf';

/// Kartta gösterilecek kısa metin, ikon ve renk.
({String text, IconData icon, Color? color}) reachLine(PhoneReach r) {
  final age = r.age?.inMilliseconds ?? 0;
  return switch (r.state) {
    Reach.near => (
        text: 'Telefonu yakında${r.rssi == null ? '' : ' · sinyal ${signalWord(r.rssi!)}'}',
        icon: Icons.bluetooth_connected,
        color: Palette.ok,
      ),
    Reach.relay => (
        text: 'Telefonu başka telefon üzerinden duyuluyor (${ago(age)})',
        icon: Icons.bluetooth_searching,
        color: Palette.warn,
      ),
    Reach.heard => (
        text: 'Telefonu ${ago(age)} duyuldu, şu an görülmüyor. Alarm ulaşmayabilir',
        icon: Icons.bluetooth_searching,
        color: Palette.warn,
      ),
    Reach.lost => (
        text: 'Telefonu duyulmuyor (son: ${ago(age)}). Alarm ulaşmayabilir',
        icon: Icons.bluetooth_disabled,
        color: Palette.danger,
      ),
    Reach.unknown => (
        text: 'Telefonu henüz duyulmadı (kayıtlı değil, kapalı ya da menzil dışında). '
            'Alarm ulaşmayabilir',
        icon: Icons.bluetooth_disabled,
        color: Palette.warn,
      ),
  };
}

/// Enkaz panosunda içerideki kişinin kartındaki alarm erişim satırı.
class ReachRow extends StatelessWidget {
  const ReachRow(this.person, {super.key});

  final String person;

  @override
  Widget build(BuildContext context) {
    final l = reachLine(app.alarm.reach(person));
    final color = l.color ?? Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(children: [
      Icon(l.icon, size: 18, color: color),
      const SizedBox(width: 4),
      Flexible(
        child: Text(l.text, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: color)),
      ),
    ]);
  }
}
