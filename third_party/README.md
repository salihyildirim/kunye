# third_party

## flutter_blue_plus_darwin (9.0.5, yamalı)

Kaynak: pub.dev `flutter_blue_plus_darwin` 9.0.5, lisansı (FlutterBluePlus
License 1.6) ve NOTICE dosyasıyla birlikte, değiştirilmeden kopyalandı;
yalnızca aşağıdaki yama eklendi. Lisans kâr amacı gütmeyen kuruluşlara
değiştirme ve dağıtma izni verir (Section 1–2); Künye dernek uygulamasıdır.

**Neden:** iOS, arka plandaki (kilitli) bir uygulamanın Bluetooth servis
kimliğini reklamda Apple'ın "overflow" alanına taşır. Bu servisi tarayan bir
iPhone onu `CBAdvertisementDataOverflowServiceUUIDsKey` altında görür; ama
flutter_blue_plus yalnızca `CBAdvertisementDataServiceUUIDsKey`'e bakıp bu
cihazı eler. Sonuç: iPhone'dan gelen alarm, kilitli iPhone'a hiç ulaşmaz.

**Yama** (`darwin/.../FlutterBluePlusPlugin.m`, `KUNYE PATCH` ile işaretli):
`advertisedServices:` ana ve overflow servis kimliklerini birleştirir; hem
tarama süzgeci hem Dart'a giden reklam (`service_uuids`) bunu kullanır.

**Güncellerken:** yeni sürümü kopyalayıp `KUNYE PATCH` satırlarını yeniden
uygulayın; `pubspec.yaml` → `dependency_overrides` sürümüyle aynı olmalı.
Yama, flutter_blue_plus'a öneri olarak gönderilebilir (o zaman bu klasör kalkar).
