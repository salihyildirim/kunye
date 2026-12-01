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
      `gea.org.tr/kunye-gizlilik`. İçerik `docs/KVKK.md`'deki özetten
      türetilebilir.
- [ ] App Store "App Privacy": **Data Not Collected**. Veri yalnızca cihazda
      işleniyor; cihazlar arası aktarımı kullanıcı başlatıyor.
- [ ] Play "Data safety": veri toplanmıyor/paylaşılmıyor. Kullanıcının
      başlattığı paylaşım muaftır.
- [ ] Analitik ya da çökme raporu SDK'sı **eklemeyin**; eklenirse beyanlar
      geçersiz kalır.
- [ ] Bluetooth: Play "Data safety"de yakındaki ekip telefonlarıyla iletişim
      için kullanıldığını, konum türetilmediğini yazın (`BLUETOOTH_SCAN` izni
      `neverForLocation` bayrağıyla bildirilir; Android 12+'da konum izni
      istenmez).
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
sorulması engellenebilir. Beyanın sorumluluğu yayıncıdadır, emin değilseniz
Apple'ın yönlendirmesini izleyin.

## 5. Teknik zorunluluklar

- [ ] Android targetSdk 36 (31 Ağustos 2026'dan beri zorunlu). Flutter
      3.41.4'ün varsayılanı derleme çıktısında kontrol edilmeli
      (`flutter build appbundle`).
- [ ] 16 KB bellek sayfası desteği (Flutter 3.32+, güncel eklentiler).
- [ ] En düşük Android sürümü 8.0 (minSdk 26; mesh paketi ister). Mağaza
      sayfasında ve ekip duyurusunda belirtin.
- [ ] **Release imzası:** `android/key.properties` (storeFile, storePassword,
      keyAlias, keyPassword) varsa `build.gradle.kts` upload keystore ile
      imzalar; dosya yoksa debug imzaya düşer (mağazaya gitmez). Keystore
      üretin (`keytool -genkeypair -v -keystore upload.jks -alias upload
      -keyalg RSA -keysize 2048 -validity 10000`), Play App Signing'i açın.
- [ ] iOS: Xcode 26 / iOS 26 SDK ile derleme (28 Nisan 2026'dan beri zorunlu).
      Windows'tan **Codemagic** ile yapılabilir: kişisel hesapta ayda 500
      ücretsiz macOS dakikası, App Store Connect API anahtarıyla otomatik imza
      ve TestFlight yüklemesi. Depo herkese açıksa GitHub Actions macOS
      runner'ı da ücretsiz.
- [ ] iOS `PrivacyInfo.xcprivacy`: Runner hedefine ekleyin (Xcode'da ya da
      Codemagic adımında). İçeriği: `NSPrivacyTracking=false`, toplanan veri
      yok, gerekçe gerektiren API olarak dosya zaman damgası (`C617.1`). Her
      yüklemeden sonra ITMS-91053 e-postası gelip gelmediğine bakın.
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
- [ ] App Store inceleme notuna ekleyin: "Bluetooth, yakındaki ekip
      telefonlarına tahliye alarmı göndermek için kullanılır; sunucu yok, konum
      toplanmaz. `bluetooth-central/peripheral` arka plan modları açık Bluetooth
      bağlantılarının sürmesi, `audio` modu sirenin çalabilmesi içindir. Alarm
      dinlenirken ekran kendiliğinden kilitlenmez; yakınlık sensörü cepte ekranı
      karartır." Apple arka plan Bluetooth/ses için kısa bir video isteyebilir.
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
- [ ] `flutter_blue_plus` lisansı: ticari olmayan kullanımda ücretsiz; GEA dernek
      olduğu için uygundur. Uygulama ücretli ya da ticari olursa lisans gerekir.
- [ ] Saha testi (iki gerçek telefon, Android + iOS): menzil, beton arkası,
      sessiz modda ses, "ALDIM" yanıtı, uzaktan susturma, Bluetooth kapatıp
      açma, saati yanlış telefon; **Android:** ekran kilitli ve cepte (dakikalarca
      hareketsiz, Doze), başka uygulama öndeyken, Samsung/Xiaomi gibi pil
      tasarrufu sert cihazlarda; **iPhone:** cep modu (kilitlemeden cepte) ve yan
      tuşla kilitli (beklenen: alarm gelmez). Emülatörde Bluetooth eşi yoktur.
      Emülatörde doğrulananlar (4-5 Kas): ön plan hizmeti, uygulama değiştirince
      donmama (hizmetsiz donduğu görüldü), PIN kilidi üstünde alarm ve "ALDIM"dan
      sonra kilidin geri gelmesi, kaydırıp kapatınca uyarı, geri tuşunda alarm
      ağının yaşaması (önceden ölüyordu), arka planda Bluetooth kapatıp açınca
      bildirimin düzelmesi, güncelleme/yeniden başlatma/süreç ölümünde uyarı.
