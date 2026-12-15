# Saha testi: Android + iPhone (Bluetooth alarmı, menzil, Bul)

Emülatör ve simülatörde ölçülemeyenler burada. En az **bir Android ve bir
iPhone** (tercihen iki Android + iki iPhone) gerekir. Her telefonda Künye'nin
**aynı sürümü** olmalı: Bluetooth kimliği değişti, eski sürümle konuşmaz.

Hazırlık: bir telefon "Güvenlik → Enkaz" (ekip listesini yazar ya da yönetimden
QR ile alır, sorumlu kişileri seçer). Ötekiler "Ekip üyesi" olarak açılır ve
güvenlik telefonunda menü → "Ekip telefonlarını alarma kaydet" QR'ını okutup
adını seçer. Alarm: güvenlik telefonunda menü → "Telefon alarmı gönder". Bul:
"Giriş-çıkış kayıtları"nda kişiye dokunun → "Bul". Sesler sonuna kadar açık.
Sonuçları (geçti/kaldı, kaç saniye, kaç metre) bu tabloya yazın.

## 1. Dört yön, ekran açık

| # | Gönderen → alan | Beklenen | Sonuç |
|---|---|---|---|
| 1a | Android → Android | Alan telefon çalar; görevlide "çalıyor", ALDIM'dan sonra "aldı" | |
| 1b | Android → iPhone (Künye önde) | Aynı | |
| 1c | iPhone → Android | Aynı | |
| 1d | iPhone → iPhone (Künye önde) | Aynı | |

## 2. Alan telefon kilitli / arka planda (asıl sınav)

Ekip telefonunu kilitleyin (yan tuş) ya da başka uygulamaya geçin, 1 dk
bekleyin, sonra alarm gönderin.

| # | Durum | Beklenen | Sonuç |
|---|---|---|---|
| 2a | Android kilitli | Ekran açılır, tam ekran alarm, siren | |
| 2b | iPhone kilitli, görevli Android | Kilit ekranına "TAHLİYE ALARMI" bildirimi + siren (iPhone yakındaki bir telefonla bağlantı kurduysa). Gelmezse yazın: en önemli bulgu | |
| 2c | iPhone kilitli, görevli iPhone | Aynı | |
| 2d | iPhone başka uygulamada | Üstte bildirim + siren | |
| 2e | iPhone'da müzik çalarken (kilitli) | Siren müziği bastırır (müzik kısılır) | |
| 2f | iPhone'da arama sürerken | Titreşim + fener; arama bitince siren | |

## 3. iPhone uyarıları

| # | Adım | Beklenen | Sonuç |
|---|---|---|---|
| 3a | Dinlerken Künye'den çıkın, 2 dk bekleyin | "Künye ekranda değil: alarm GELMEYEBİLİR" bildirimi | |
| 3b | İlk kayıtta | Bildirim izni sorulur | |
| 3c | Sesi kısıp kartı açın | "iPhone'un ses düzeyi düşük" uyarısı | |
| 3d | Kulaklık takılıyken alarm | Görevlide "ses çıkmadı"; ekranda kulaklık uyarısı | |

## 4. Kimin telefonu menzilde (kişi sayfası)

Şimdilik yalnız kişi sayfasında görünür (kayıtlarda kişiye dokunun). Alarm
bölümü yeniden tasarlanınca ana ekrana dönecek.

| # | Adım | Beklenen | Sonuç |
|---|---|---|---|
| 4a | Ekip telefonu yanınızda | "Telefonu yakında · sinyal güçlü" | |
| 4b | Telefonla uzaklaşın (her 10 m) | güçlü → orta → zayıf; kesildiği metre: ____ | |
| 4c | Menzilden çıkın, 2 dk bekleyin | "Telefonu … önce duyuldu, şu an görülmüyor" (turuncu); 12 dk sonra "Telefonu duyulmuyor" (kırmızı) | |
| 4d | Araya üçüncü telefon (aktarma) | "başka telefon üzerinden duyuluyor" | |
| 4e | iPhone kilitli, cepte | "Telefonu yakında" kalmalı (bağlantı üzerinden; sinyal yazmayabilir). Kalmıyorsa yazın | |
| 4f | Kaydolmamış kişi | "Telefonu henüz duyulmadı (…)" (turuncu) | |
| 4g | Görevli iPhone, Künye açık; Android ekip telefonları 5 dk yanında | Hepsi "Telefonu yakında" kalmalı (yalnız iki tanesi değil) | |

## 5. Bul

Görevli: kişiye dokunun → Ayrıntı → "Bul (Bluetooth sinyali)".

| # | Adım | Beklenen | Sonuç |
|---|---|---|---|
| 5a | Kişiye doğru yürüyün | "Sinyal: GÜÇLENİYOR", çubuk büyür | |
| 5b | Uzaklaşın | "Sinyal: ZAYIFLIYOR" | |
| 5c | Telefonu göğsünüze yaslayıp dönün | Sinyal kişiye dönükken en güçlü (dikey çizgi). Yön doğruluğu: ____ | |
| 5d | "TELEFONUNU ÇALDIR" | Kişinin telefonu "SİZİ ARIYORLAR" ile çalar; Bul ekranında "Telefon: ÇALIYOR", kişi ALDIM'a basınca "ALDIM dedi" | |
| 5e | Kişinin iPhone'u kilitli (görevli Android) | Sinyal yine görünür mü? (iPhone'un tuttuğu bağlantıdan ölçülür). Görünmüyorsa "ÖLÇÜLEMİYOR" mu, "YOK" mu yazıyor: ____ | |
| 5f | Bulma sinyali çalarken Pano → Alarm → "bulma sinyalini uzaktan sustur" | Onay sorar; susunca TAHLİYE sayımında kişi "aldı" görünmez | |

## 6. Menzil (bir kez, açık alanda ve binada)

"Deneme alarmı (tatbikat)" ile 10, 20, 30, 50, 75, 100 m'de gönderin.
Ölçüt: alan telefon çaldı mı, görevlide "çalıyor" kaç saniyede geldi.
"Menzilde N telefon" sayısına güvenmeyin.

| Mesafe | Açık alan | Telefon cepte | Bir beton duvar arkası |
|---|---|---|---|
| 10 m | | | |
| 20 m | | | |
| 30 m | | | |
| 50 m | | | |
| 75 m | | | |
| 100 m | | | |

Sonuçları Claude'a yazın: uygulamadaki ve mağaza metnindeki uyarılar gerçek
sayılara göre düzeltilir.
