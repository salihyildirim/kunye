# Künye

Arama kurtarma personel takibi. Kim anakampta, kim hangi enkazda, kim enkazın
**içinde**, kaçta girdi, kaçta çıktı. İnternet, şebeke ya da sunucu gerekmez.
Android ve iOS için tek Flutter kod tabanı vardır.

- Ürün kararları ve gerekçeleri: [docs/URUN.md](docs/URUN.md)
- Mağaza yayını kontrol listesi: [docs/MAGAZA.md](docs/MAGAZA.md)
- KVKK notları ve aydınlatma taslağı: [docs/KVKK.md](docs/KVKK.md)

## Çalıştırma

```bash
flutter pub get
flutter test             # çekirdek, ölçek (80 kişi / 7 gün), alarm, çok telefonlu
                         # uçtan uca alarm (sahte radyo), yeniden kurulum, ekran testleri
flutter run              # bağlı telefonda
flutter build apk        # Android (Windows'ta)
# iOS: Codemagic / GitHub Actions macOS (bkz. docs/MAGAZA.md)
```

Uygulamada "Tatbikat: örnek görevle dene" örnek bir görev açar. Görevde 25 kişi,
2 enkaz, içeride çalışanlar ve bir çelişki örneği vardır.

## Mimari (kısa)

Tek doğruluk kaynağı **yalnızca sona eklenen olay kaydıdır**. Her taşıma,
sayım, sinyal ve görev devri bir olaydır. Pano, kayıt defteri, kişi geçmişi ve
"o saatte içeride kim vardı" sorgusu bu kayıttan hesaplanır. Cihazlar
eşitlenirken yalnızca olayları birleştirir: aynı olay iki kez eklenmez, sıra
hibrit mantıksal saatle belirlenir.

```
lib/core/   model, fold (durum), store (JSONL günlük + birleştirme),
            clock (HLC), bundle (AES-GCM paket), frames (animasyonlu QR),
            app_state (cihaz/rol/görevler), export (CSV), demo
lib/ui/     pano (yönetim / anakamp / enkaz), tahliye-yoklama, kayıt defteri,
            geçmişe dön, kişi, eşitle (QR/dosya), ayarlar, personel listesi
lib/alarm/  telefon alarmı: protokol (Ed25519 imza + AES-GCM, tekrar koruması),
            servis (BLE mesh: flutter_mesh_network paketi), siren (INSARAG 3 kısa),
            background (Android ön plan hizmeti, iPhone cep modu, hazırlık denetimi)
android/…/kunye/  MainActivity (siren, kilit ekranı), KeepAliveService, Notices
```

**Güvenlik kuralı:** enkazın içi/dışı bilgisini o enkazın kendi cihazı yazar.
Başka cihaz teyitsiz taşırsa kişi içeride sayılmaya devam eder ve **çelişki**
olarak görünür (`lib/core/fold.dart`, `claims`/`conflicts`).

Yeni bir taşıyıcı (yerel ağ, BLE/mesh) eklemek için `Codec.seal` ve
`AppState.receive` yeterlidir. Paket biçimi taşıyıcıdan bağımsızdır.

**Telefon alarmı:** enkaz güvenlik cihazı içerideki telefonları BLE mesh ile
alarma sokar (`lib/alarm`). Alarmı yalnızca görev anahtarı olan cihaz
imzalayabilir; ekip telefonu kayıt QR'ı ile yalnızca doğrulama/okuma anahtarı
alır. Kornanın yerine geçmez. Android'de ön plan hizmetiyle kilitli ekranda ve
başka uygulamadayken de dinler; iPhone kilitlenince Bluetooth'ta Android'e
görünmez, bu yüzden dinlerken ekran kendiliğinden kilitlenmez (cep modu). Mesh
paketi pub.dev'den gelir: `flutter_mesh_network` 0.2.0. Derlemek için başka
bir depo gerekmez.

**Paketle birlikte geliştirme:** paketi de değiştirecekseniz deposunu
Künye'nin yanına alın (`../flutter_mesh_network`) ve Künye klasöründe
`pubspec_overrides.yaml` oluşturun (git'e girmez):

```yaml
dependency_overrides:
  flutter_mesh_network:
    path: ../flutter_mesh_network
  # Bu dosya pubspec.yaml'daki dependency_overrides bölümünün yerine geçer:
  # yamalı Bluetooth kopyası burada da yazılmazsa sessizce devre dışı kalır
  # (third_party/README.md).
  flutter_blue_plus_darwin:
    path: third_party/flutter_blue_plus_darwin
```

Sonra `flutter pub get`. Dosyayı silip yeniden `flutter pub get` demek pub.dev
sürümüne döndürür.
