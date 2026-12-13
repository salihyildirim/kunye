# Mağaza yayını: kontrol listesi (Kasım 2026)

Sıra önemli: en uzun bekleme D-U-N-S'te.

## 1. Hesaplar: kişisel değil, GEA kurum hesabı

- [ ] Derneğin **tescilli unvanını** netleştirin. Kaynaklarda farklı adlar
      geçiyor: "GEA Arama Kurtarma Ekoloji Grubu", "GEA İnsani Yardım Arama
      Kurtarma Derneği". Bu ad mağazada satıcı adı, KVKK metninde de veri
      sorumlusu olarak yazılacak.
- [ ] **D-U-N-S** numarası alın: ücretsiz, en geç 5 iş günü, Apple'a yansıması
      +2 iş günü. Unvan ve adres dernek kütüğüyle birebir aynı olmalı.
- [ ] **Google Play kurum hesabı:** tek seferlik 25 USD. Kişisel hesaplarda
      üretimden önce 12 test kullanıcısı / 14 gün şartı var; kurum hesabında
      yok.
- [ ] **Apple Developer kurum hesabı:** yılda 99 USD. Kurum alan adlı e-posta
      (`@gea.org.tr`) ve çalışan bir web sitesi gerekir. Kâr amacı gütmeyen
      kuruluşlar için ücret muafiyetini **önce formla sorun**: Türkiye eski
      listede yoktu ve ödenen ücret iade edilmiyor.

## 2. Konumlandırma (Apple 3.2 / 4.2 reddine karşı)

- [ ] Uygulamayı "her arama kurtarma ekibinin kullanabileceği personel takip
      aracı" olarak tanıtın. "Yalnızca GEA'ya özel" görünen uygulamayı Apple
      3.2 maddesiyle reddedip Apple Business Manager'a yönlendiriyor.
- [ ] İnceleme notuna şunu yazın: giriş yok; "Tatbikat: örnek görevle dene"
      düğmesi tüm özellikleri gösterir; eşitleme iki telefonla QR üzerinden
      çalışır; uygulama sunucuya bağlanmaz.
- [ ] Kullanımı kısıtlamak isterseniz: Apple'da onaydan sonra **unlisted**
      (yalnızca bağlantıyla) dağıtım; Play'de kalıcı kapalı test kanalı.

## 3. Gizlilik

- [ ] Herkese açık gizlilik politikası sayfası (TR/EN), örneğin
      `gea.org.tr/kunye-gizlilik`. Sayfa hazır: `docs/gizlilik/index.html` (tek
      dosya, dış kaynak yok). Kalan: köşeli parantezli unvan, adres, e-posta
      doldurulup yayımlanacak; adres iki mağazaya da girilecek. Mağaza metinleri:
      `docs/MAGAZA_METIN.md`.
- [x] iOS izin açıklamaları (`Info.plist`): kamera, Bluetooth ve fotoğraf arşivi.
      Fotoğraf metni yalnız Apple'ın yükleme denetimi (ITMS-90683) için: Künye
      fotoğraflara erişmez, `file_picker` fotoğraf seçiciyi de içerdiği için
      bildirilir. iOS alt sürümü 14.0 (`file_picker_darwin` bunu istiyor).
- [ ] App Store "App Privacy": **Data Not Collected**. Veri yalnızca cihazda
      işleniyor; cihazlar arası aktarımı kullanıcı başlatıyor.
- [ ] Play "Data safety": veri toplanmıyor/paylaşılmıyor. Kullanıcının
      başlattığı paylaşım muaftır.
- [ ] Analitik ya da çökme raporu SDK'sı **eklemeyin**; eklenirse beyanlar
      geçersiz kalır.
- [ ] Bluetooth: Play "Data safety"de yakındaki ekip telefonlarıyla iletişim
      için kullanıldığını, GPS ya da harita konumu hesaplanmadığını yazın
      (`BLUETOOTH_SCAN` izni `neverForLocation` bayrağıyla bildirilir; Android
      12+'da konum izni istenmez).
- [x] **`neverForLocation` kararı (3 Ara 2026):** "Bul" ekranı aranan telefonun
      anlık sinyal gücünü gösterir; yönü ve yakınlığı insan yorumlar. Uygulama
      tarama sonuçlarından konum (koordinat, harita, oda) hesaplamaz, sinyali
      kaydetmez. Bu yüzden bayrak kalır. Google bunu konum türetme sayarsa
      seçenek: bayrağı kaldırıp Android 12+'da da konum izni istemek (daha fazla
      izin, daha fazla kullanıcı sürtünmesi); o durumda gizlilik sayfası ve Data
      safety de güncellenmeli.
- [ ] Yedekleme dışlaması koddadır: Android'de `allowBackup=false` ve
      `data_extraction_rules.xml`, iOS'ta `AppDelegate.swift` içindeki
      `isExcludedFromBackup`.

## 4. Şifreleme beyanı (export compliance)

Eşitleme paketleri AES-256-GCM ile şifrelenir; telefon alarmı mesajları Ed25519
ile imzalanıp AES-256-GCM ile şifrelenir (ikisi de package:cryptography;
standart algoritmalar, özel kripto değil). App Store Connect ilk yüklemede şifreleme
anketini sorar. Önerilen cevaplar:

1. Uygulama şifreleme kullanıyor mu? **Evet.**
2. Algoritma standart mı? **Evet, standart** (özel ya da tescilli algoritma yok).
3. Dağıtım ülkeleri: başlangıçta Türkiye (Fransa dahil edilirse ANSSI beyanı
   gerekir).

Apple'ın sonraki ekranında doküman isterse yükleyin. Cevap netleşince
`Info.plist`'e `ITSAppUsesNonExemptEncryption` anahtarı eklenip her yüklemede
sorulması engellenebilir. Anahtar şu an **bilerek yok**: şifreleme işletim
sisteminin değil uygulamanın kendi (Dart) kodunda, yani "muaf" (false) varsayılan
cevap değil; yanlış beyan yayıncının sorumluluğudur. Cevap "standart algoritmalar"
olarak netleşirse `<true/>` eklenir (Apple belge isterse yüklenir); yalnızca
hukuki bir inceleme muaf derse `<false/>`. Anahtar yokken her derleme TestFlight'ta
"Missing Compliance" bekler: App Store Connect'te bir kez cevaplanınca açılır.

## 5. Teknik zorunluluklar

- [x] Android targetSdk 36 (31 Ağustos 2026'dan beri zorunlu): release
      AAB'nin birleşik manifestinde `targetSdkVersion="36"`, `minSdkVersion="26"`
      (1 Ara 2026).
- [x] 16 KB bellek sayfası desteği: AAB'deki 64 bit (arm64-v8a, x86_64) `.so`
      dosyalarının hepsi ≥ 16 KB hizalı (`llvm-readelf -lW`, 1 Ara 2026). Tek
      4 KB'lık dosya ML Kit'in 32 bit `armeabi-v7a/libbarhopper_v3.so`'su; 16 KB
      sayfalı cihazlar yalnız 64 bit çalıştırdığından etkisi yok. Bağımlılık
      güncellenince yeniden bakın.
- [ ] En düşük Android sürümü 8.0 (minSdk 26; mesh paketi ister). Mağaza
      sayfasında ve ekip duyurusunda belirtin.
- [x] **Release imzası (1 Ara 2026):** yükleme anahtarı
      `C:\Users\Salih\Keystores\kunye-upload.jks` (PKCS12, takma ad `upload`,
      RSA 4096, 2054'e dek geçerli, SHA-256 `DA:35:BA:7F:…:89:0D:28`). Şifre
      `android/key.properties`'te ve anahtarın yanındaki `kunye-key.properties`'te;
      ikisi de git'e girmez. `build.gradle.kts` dosya varsa bu anahtarla imzalar,
      yoksa debug imzaya düşer (Play kabul etmez). Release AAB bu anahtarla
      imzalanıp doğrulandı (`jarsigner -verify`).
- [ ] **`Keystores` klasörünü (anahtar + şifre) bilgisayar dışına yedekleyin**
      (şifre yöneticisi + çevrimdışı kopya). Codemagic'e de bu dosya yüklenir.
- [ ] Play Console'da Play App Signing açık kalsın (varsayılan): bu anahtar
      yalnız *yükleme* anahtarıdır, kaybolursa Play Console'dan sıfırlatılır.
      Sonucu: Play'den inen sürümü Google'ın anahtarı imzalar, elden kurulan
      APK'yı bu anahtar. İkisi birbirini güncelleyemez; kaldır-yükle gerekir ve
      yedekleme kapalı olduğundan görev kayıtları silinir. **Tatbikat
      telefonlarına sürümü Play dahili test kanalından dağıtın**, elden APK
      kurmayın.
- [ ] iOS: Xcode 26 / iOS 26 SDK ile derleme (28 Nisan 2026'dan beri zorunlu).
      Windows'tan **Codemagic** ile yapılabilir: kişisel hesapta ayda 500
      ücretsiz macOS dakikası, App Store Connect API anahtarıyla otomatik imza
      ve TestFlight yüklemesi. Depo herkese açıksa GitHub Actions macOS
      runner'ı da ücretsiz.
- [x] iOS `PrivacyInfo.xcprivacy` (2 Ara 2026): `ios/Runner/PrivacyInfo.xcprivacy`
      Runner hedefinin kaynaklarına eklendi (`project.pbxproj`). İçeriği:
      `NSPrivacyTracking=false`, toplanan veri yok, gerekçe gerektiren API olarak
      dosya zaman damgası (`C617.1`). İlk Codemagic derlemesinde dosyanın
      paketlendiğini doğrulayın; her yüklemeden sonra ITMS-91053 e-postası gelip
      gelmediğine bakın.
- [x] **Uygulama simgesi** (2 Ara 2026; önceden Flutter'ın varsayılan logosuydu):
      turuncu zeminde zincirli künye. Tek çizimden `flutter test
      tool/app_icon_test.dart` ile üretilir: Android uyarlanabilir + temalı
      (monochrome) simge, iOS AppIcon seti (alfasız), Play 512 simgesi ve
      1024x500 tanıtım görseli (`docs/store/`). Pixel başlatıcısında görüldü.
- [x] Play ekran görüntüleri (2 Ara 2026): `docs/store/screenshots/`, 7 adet,
      1080x1920 (Play en-boy oranı en fazla 2:1 ister). Örnek görevden: enkaz
      panosu, enkazdakiler, TAHLİYE sayımı, telefon alarmı, yönetim panosu, kayıt
      defteri, alarm ayarları. Temiz durum çubuğu (sistem demo modu).
- [ ] App Store ekran görüntüleri: 6,9" (1320x2868) ya da 6,5" (1284x2778)
      iPhone. iOS derlemesi olunca simülatörde aynı yedi ekran çekilecek
      (Android görüntüsü iPhone sayfasında kullanılmamalı).
- [x] **Yalnız iPhone** (3 Ara 2026): `TARGETED_DEVICE_FAMILY = 1`. Cep modu
      yakınlık sensörü ve titreşim ister, iPad'de ikisi de yok; iPad yerel hedef
      olsaydı 13" iPad ekran görüntüleri de zorunluydu. iPad'de iPhone uygulaması
      olarak yine çalışır.
- [ ] **iOS bildirim yetenekleri** (Apple geliştirici hesabı açılınca): App ID'de
      "Time Sensitive Notifications" açılıp `Runner.entitlements`'a
      `com.apple.developer.usernotifications.time-sensitive` eklenince alarm
      bildirimi Odak/Rahatsız Etmeyin'i aşar (kod bunu zaten istiyor; yetki yoksa
      sıradan bildirim olur). **Kritik Uyarı** (Critical Alerts) yetkisi ise
      sessiz mod ve ses düzeyini de aşar; Apple'a başvuruyla verilir (kamu
      güvenliği uygulamaları kabul görür): başvurun.
- [x] **iOS derlemesi GitHub Actions'ta** (3 Ara 2026): özel depo
      `salihyildirim/kunye`, iş akışı `.github/workflows/ios.yml` (elle başlatılır:
      `gh workflow run ios.yml -f mesh_ref=<dal>`): imzasız release derlemesi,
      kurulabilir imzasız IPA (Sideloadly/AltStore ile kendi Apple kimliğinizle
      imzalanır) ve simülatörde açılış + siren testi (`integration_test/`). Paket
      deposunda da her gönderimde örnek uygulama iOS için derlenir.
- [ ] Yaş derecelendirme anketini doldurun (App Store Connect).
- [ ] AB'ye açılırsanız DSA "non-trader" beyanı verin. Yalnızca Türkiye
      seçilirse gerekmez.

## 6. Saha denemeleri

- [ ] TestFlight'ta harici test grubu (en fazla 10.000 kişi; derleme 90 gün
      geçerli, ilk harici derleme Beta App Review'dan geçer).
- [ ] Play'de dahili test (en fazla 100 kişi; derleme dakikalar içinde ulaşır).
- [ ] Her tatbikattan önce TestFlight derlemesinin süresinin dolmadığını
      kontrol edin.

## 7. Telefon alarmı (Bluetooth) için ek şartlar

- [ ] `flutter_mesh_network` şu an yol bağımlılığı (`../flutter_mesh_network`).
      Codemagic/GitHub Actions'ta derlenmesi için paketin 0.2.0 sürümü pub.dev'e
      (ya da git deposuna) gönderilip `pubspec.yaml`'da `^0.2.0` yapılmalı.
- [ ] App Store inceleme notu `MAGAZA_METIN.md`'de. Arka plan modları (Bluetooth,
      ses) tek telefonda gösterilemez: Bluetooth'ta onu uyandıracak eş yoktur.
      İki telefonla kısa bir video çekip nota ekleyin (A alarm gönderir; kilitli
      iPhone B kilit ekranında bildirim gösterir ve siren çalar). Tek telefonda
      siren "Bu telefonda dene" ile görülür.
- [x] **Künye'ye özgü Bluetooth servis kimliği** (3 Ara 2026): paketin
      varsayılanı herkesin kullandığı Nordic UART kimliğiydi; yakındaki seri port
      cihazları "eş" sanılıp alarm çerçevesi yazılıyordu. Eski sürümlerle
      konuşmaz: tatbikattan önce bütün telefonlar aynı sürüme geçmeli.
- [x] **iPhone Bluetooth uyumu** (3 Ara 2026, denetim sonrası): iOS tarafı
      gelen her mesajı sessizce atıyordu (kanal bellekte tutulmuyordu); iPhone
      kimliği Apple'ın 8 baytlık sınırını aşıyordu; kilitli iPhone'a Android'den
      ulaşmanın yolu yoktu. Şimdi: iPhone yakındaki iki telefonla (önce Android)
      Bluetooth bağlantısı tutar, Android bu bağlantıdan geri yazar; kilitli
      iPhone'u başka iPhone görür (`third_party/flutter_blue_plus_darwin` yaması);
      Künye arka plandayken gelen alarm kilit ekranına bildirim düşer, siren
      arka planda da başlar; dinlerken Künye öne dönmezse 2 dk içinde "Künye
      ekranda değil: alarm GELMEYEBİLİR" uyarısı gelir. **Gerçek iPhone'da
      doğrulanmadı.**
- [ ] **Play Console → Uygulama içeriği → Ön plan hizmeti izinleri:** tür
      "Bağlı cihaz" (`connectedDevice`). Açıklama: "Ekip telefonu, Künye ekranda
      değilken (kilitli ekran, başka uygulama) yakındaki görevli cihazından
      Bluetooth ile tahliye alarmı alır; hizmet yalnızca alarm açıkken çalışır ve
      kalıcı bildirimle görünür." İstenen videoda: kayıtlı telefon kilitlenir,
      alarm gelir, ekran açılıp çalar.
- [ ] **Play Console → Tam ekran amaç (USE_FULL_SCREEN_INTENT) beyanı:** kullanım
      "Alarm". Android 14+'ta izin yalnızca beyanla verilir; verilmezse alarm
      kilitli ekranda tam ekran açılmaz, üstte bildirim olarak çıkar (uygulama
      kartı bunu "Tam ekran bildirim izni yok" diye gösterir).
- [ ] **`REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`:** Künye açılışta pil
      kısıtlamasının kaldırılmasını sistem penceresiyle ister (kullanıcı tek
      dokunuşla onaylar). Play bu izni yalnızca çekirdek işlevi pil
      kısıtlamasıyla bozulan uygulamalara verir; gerekçe: "Tahliye alarmı,
      telefon dakikalarca hareketsiz ve kilitliyken Bluetooth ile alınmalı;
      pil kısıtlaması uygulamayı kapatırsa alarm gelmez." Reddedilirse izin
      kaldırılır, kart eski yolla ayar sayfasını açar.
- [ ] `flutter_blue_plus` lisansı: ticari olmayan kullanımda ücretsiz; GEA dernek
      olduğu için uygundur. Uygulama ücretli ya da ticari olursa lisans gerekir.
- [ ] Saha testi (iki gerçek telefon, Android + iOS): menzil, beton arkası,
      sessiz modda ses, "ALDIM" yanıtı, uzaktan susturma, Bluetooth kapatıp
      açma, saati yanlış telefon; **Android:** ekran kilitli ve cepte (dakikalarca
      hareketsiz, Doze), başka uygulama öndeyken, Samsung/Xiaomi gibi pil
      tasarrufu sert cihazlarda; **iPhone:** cep modu (kilitlemeden cepte), yan
      tuşla kilitli ve başka uygulamadayken (beklenen: alarm Android'den de iPhone'dan
      da gelir, kilit ekranına "TAHLİYE ALARMI" bildirimi düşer, siren çalar;
      iPhone yakın bir telefonla bağlantı kurmamışsa gelmeyebilir), 2 dk arka
      planda kalınca "Künye ekranda değil" uyarısı, enkaz panosunda iPhone'un
      "Telefonu yakında" görünmesi, "Bul" ekranında kilitli iPhone'un sinyali.
      Emülatörde Bluetooth eşi yoktur.
      Emülatörde doğrulananlar (4-5 Kas): ön plan hizmeti, uygulama değiştirince
      donmama (hizmetsiz donduğu görüldü), PIN kilidi üstünde alarm ve "ALDIM"dan
      sonra kilidin geri gelmesi, kaydırıp kapatınca uyarı, geri tuşunda alarm
      ağının yaşaması (önceden ölüyordu), arka planda Bluetooth kapatıp açınca
      bildirimin düzelmesi, güncelleme/yeniden başlatma/süreç ölümünde uyarı.
      **2 Ara:** Rahatsız Etme (öncelikli mod, alarmlara izin varsayılan) açıkken
      kilitli telefonda alarm ekranı açıldı, siren `USAGE_ALARM` ile çaldı
      (`dumpsys audio`: started, mutedState none), "ALDIM" ile sustu. Rahatsız
      Etme'nin "tam sessizlik" seçeneği alarmları da susturur (Android kuralı);
      ekip duyurusunda söyleyin.
- [x] Android 15+ kenardan kenara çizim (hedef 35+ zorunlu): ayrı sayfalarda
      liste sonu ve QR okutma düğmeleri sistem gezinme çubuğunun altında
      kalıyordu (Samsung'da varsayılan üç düğme, 48 dp); `clearNav` ile düzeltildi,
      testi var. Büyük yazı (×1,3 ve ×2,0): sayaç kutuları, Kayıt arama satırı ve
      alarm gönderme sayfası taşıyordu (büyük yazıda "GÖNDER" düğmesi ekrandan
      çıkıyordu); düzeltildi, testi var.
