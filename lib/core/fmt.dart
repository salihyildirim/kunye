import 'dart:io' show Platform;

/// Telefonun tarih/saat ayarına giden yol (saati yanlış telefona söylenir).
String get clockSettings => Platform.isIOS
    ? 'Ayarlar → Genel → Tarih ve Saat → Otomatik Olarak Ayarla'
    : 'Ayarlar → Tarih ve saat → Otomatik';

String _two(int n) => n.toString().padLeft(2, '0');

DateTime _d(int t) => DateTime.fromMillisecondsSinceEpoch(t);

String hm(int t) {
  final d = _d(t);
  return '${_two(d.hour)}:${_two(d.minute)}';
}

String hms(int t) => '${hm(t)}:${_two(_d(t).second)}';

String dmy(int t) {
  final d = _d(t);
  return '${_two(d.day)}.${_two(d.month)}.${d.year}';
}

/// "45 dk", "1 sa 05 dk".
String dur(int ms) {
  final m = ms ~/ 60000;
  if (m < 60) return '$m dk';
  return '${m ~/ 60} sa ${_two(m % 60)} dk';
}

/// "az önce", "12 dk önce", "3 sa önce".
String ago(int ms) {
  if (ms < 60000) return 'az önce';
  return '${dur(ms)} önce';
}
