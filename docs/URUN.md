# Künye — ürün kararları (v1.0)

Arama kurtarma ekipleri için personel takibi: kim anakampta, kim hangi enkazda,
kim enkazın içinde, kaçta girdi, kaçta çıktı. İnternet, şebeke ya da sunucu
gerekmez. Bu belge "neyi neden böyle yaptık" sorusunun cevabıdır.

## 1. Neden var (kaynaklı)

- **AFAD Akreditasyon Kontrol Listesi (2024), 12.5.1:** "Personelin hangi
  alanlarda bulunduğunu izlemek amacıyla personel takip sistemi kurulmalıdır
  (izleme tahtası, tracker vb.)". 12.5.2: sistem tahliye/toplanma ile test
  edilmeli. 12.5.4: operasyon boyunca güvenlik görevlisi atanmalı.
- **INSARAG IEC/R 14.6.1:** personeli her an takip eden bir sistem (BoO'dan
  çıkışlar ve enkazlar dahil). 14.13.5: kapalı alana her giriş-çıkış kaydı.
  14.6.2: tahliye sonrası toplanma noktasında sayım. GEA 2022'de INSARAG
  Light sınıflandırması aldı; yeniden sınıflandırma ~2027.
- **6 Şubat 2023:** Turkcell'in 3300 istasyonundan 1600'ü, Vodafone'un 3050'sinden
  1200'ü düştü; mobil baz istasyonu jeneratörleri 3-4 saat dayandı. INSARAG
  Türkiye AAR'ı: "olabildiğince düşük teknoloji", "kâğıt ve dijital birlikte",
  "mesh ağ araştırılsın". → Altyapı gerektirmemek bir tercih değil, zorunluluk.
- **Kâğıt pano neden yetmiyor:** yalnızca anlık durumu gösterir, geçmişi
  tutmaz ("14:32'de içeride kim vardı?" sorusunu cevaplamaz), yağmurda/gecede
  okunmaz, merkeze taşınamaz. Lucerne madeni vakasında 12 madenci yeraltındayken
  künyeleri "çıktı" panosundaydı: pano ile gerçeğin ayrışması öldürür.

## 2. Kim kullanır (cihaz rolleri)

| Rol | Ekranı | Ne yapar |
|---|---|---|
| Yönetim (yönetim çadırı) | Genel pano: tüm alanlar, sayılar, tazelik | Görev açar, kadro seçer, enkaz ekler, kişileri alanlara atar |
| Anakamp Güvenlik | Kampta / kamp dışında | Kampa giriş-çıkış, kamp yoklaması/tahliyesi |
| Enkaz Güvenlik (enkaz başına) | İÇERİDE / DIŞARIDA, süre sayaçları | Enkaza giriş-çıkış, TAHLİYE, sinyal kaydı, sahaya gelen/misafir |
| İzleyici (tim lideri vb.) | Genel pano, salt okunur | Görür, kayıt yapmaz |

Rol bir yetki sistemi değil, varsayılan ekrandır; hesap/şifre yoktur. Tek kesin
kural aşağıdaki **enkaz yetkisi** kuralıdır. Cihaz el değiştirince (nöbet
devri) "Devret" ile ad/rol değişir ve kayda "görev devri" düşer (INSARAG:
güvenlik sorumlusu operasyon sırasında değişebilir).

## 3. Kişiler: "bir kez kaydet, her görevde seç"

- **Personel listesi** kalıcıdır, yönetim cihazında durur. Ekleme tek tek ya da
  WhatsApp'taki listeyi yapıştırarak (`Ad Soyad; Uzmanlık; Tim`).
- **Görev kadrosu** her görevde listeden işaretlenerek kurulur (Tümü/Hiçbiri,
  arama). Görev başlarken "Hepsi Anakamp'ta mı?" sorusu tek dokunuşla yerleştirir.
- **Misafir:** sahada listede olmayan biri (AFAD, başka ekip, yerel gönüllü)
  enkaza girecekse adı ve kurumuyla eklenir. İçerideki herkes sayılmalı.
- **Tim:** kişilere "Tim 1", "K9" gibi etiket verilir.
- **KVKK, en az veri:** cihazlar arasında yalnızca ad, uzmanlık, tim ve misafirin
  kurumu dolaşır. Telefon, T.C. kimlik no ve kan grubu bilerek **yok**. Kan grubu
  özel nitelikli veridir; 7499 sayılı değişiklikten sonra GEA için tek dayanak
  açık rızadır (bkz. KVKK.md).

## 4. Pano ve etkileşim

- **İki yoldan taşıma:** (1) karta basılı tutup sürükle-bırak; (2) kartlara
  dokunup seç, alttaki çubukta hedefe dokun. İkinci yol WCAG 2.5.7'nin
  istediği sürüklemesiz alternatif. Eldiven, toz ve kaydırma çakışmasında
  sürükleme güvenilir değildir; Trello mobilde bile bu yüzden "Taşı" menüsü sunar.
- **Tek dokunuşluk ana eylem:** enkaz ekranında her kartın sağında GİRDİ/ÇIKTI,
  anakampta KAMPA GİRDİ/ÇIKTI. Tim halinde giriş için çoklu seçim kullanılır.
- **Onay penceresi yok, GERİ AL var (8 sn).** Geri alma kaydı silmez, "geri
  alındı" olayı ekler; kayıt defterinde üstü çizili görünür. Geri dönüşü zor
  eylemler (tahliye başlat, sayımı bitir) **basılı tutarak** yapılır.
- **Boyutlar:** kişi kartı ≥ 76 dp, ana düğmeler 60-76 dp. Eldivenle rahat
  dokunmak için hedef ~20 mm olmalı (MIL-STD-1472).
- **Renk + ikon + metin:** durum hiçbir yerde yalnız renkle verilmez. Renkler
  renk körlüğünde ayırt edilir (Okabe-Ito). Uzmanlık rozetlerinde INSARAG yelek
  renkleri var: yönetim beyaz, sağlık kırmızı, güvenlik turuncu. Varsayılan
  açık tema güneşte daha okunur; gece modu elle seçilir.
- **Süre:** içerideki herkesin giriş saati ve geçen süresi görünür. Görev
  ayarındaki sınırın %75'inde turuncuya, sınırda kırmızıya ve "SÜRE AŞILDI"
  durumuna geçer. INSARAG dakika sınırı vermez; bu bir **ekip ayarıdır**
  (varsayılan 45 dk, 0 = kapalı).

## 5. Güvenlik kuralları (en önemli bölüm)

1. **Enkaz yetkisi.** Bir kişiyi enkazın içine alan ya da içeriden çıkaran
   kayıt o enkazın güvenlik cihazına aittir. Başka bir cihaz (yönetim,
   anakamp) bu kişiyi başka yere taşırsa uygulama önce sorar: "Telsizle/yüz
   yüze teyit ettiniz mi?" Teyitsiz taşınan kişi o enkazda **İÇERİDE sayılmaya
   devam eder** ve her iki ekranda kırmızı **ÇELİŞKİ** olarak görünür. Çelişki
   üç yolla kapanır: enkaz güvenlik sorumlusu "ÇIKTI (teyit)" ya da "HÂLÂ
   İÇERİDE" der, yönetim telsiz teyidiyle taşır, ya da kişi tahliye sayımında
   toplanma noktasında görülür. Gerekçe: "içeride kimse kalmadı" yanılgısı
   ölümcüldür, birini fazladan aramak ise yalnızca maliyetlidir.
2. **Tazelik her zaman görünür.** Yönetim panosunda her enkazın kendi
   cihazından gelen son kaydın saati yazar. 15 dakikadan eskiyse turuncu uyarı
   çıkar: "ESKİ olabilir, telsizle teyit edin".
3. **Sessiz hata yok.** Diske yazılamayan kayıt "KAYDEDİLEMEDİ" diye kırmızı
   gösterilir. Okunamayan satır (ör. yazılırken pil bitti) sayılır ve uyarı
   olarak görünür. Bozuk satır diğer kayıtları bozmaz.
4. **Saat.** Afette şebeke saati olmayabilir. Olaylar hibrit mantıksal saatle
   sıralanır: başka cihazın kaydını gördükten sonra yazılan kayıt, o cihazın
   saati ileride olsa bile hep sonra gelir. QR'ın her karesinde gönderenin
   saati vardır; 1 dakikadan büyük fark uyarı verir. 10 dakikadan ileri tarihli
   kayıt saati bozmaz, uyarı çıkarır. Ekranda ve CSV'de her olayın duvar saati
   (`w`) gösterilir; sıralama için ayrı tutulan mantıksal saat (`t`) kullanıcıya
   gösterilmez. Alarm dinleyen telefonun saati görevli cihazından 2 dakikadan
   fazla ayrıksa kayıt sırasında uyarılır (1 saati geçen fark alarmı susturur).
5. **Tahliye.** TAHLİYE (basılı tut) sinyali kayda geçirir ve sayımı başlatır.
   O anda enkazda görünen herkes, çelişkili olanlar dahil, listeye girer. Her
   kişi tek dokunuşla "ÇIKTI ✓" yapılır. Ekranda dev puntoyla "HESAPTA OLMAYAN:
   n / N" yazar ve "liste kayda göredir, yüz yüze teyit edin" uyarısı durur.
6. **Sinyaller** INSARAG Manual B §6.4'e göredir: tahliye 3 kısa (1'er sn) ve
   tekrar; durdur/sessizlik 1 uzun (3 sn); devam 1 uzun + 1 kısa. Telefon
   kornanın yerine geçmez; uygulama verilen sinyali kaydeder ve deseni hatırlatır.
7. **Telefon alarmı (tahliye).** Enkaz güvenlik cihazı, içerideki herkese ya da
   seçtiği kişilere Bluetooth mesh üzerinden alarm gönderir; TAHLİYE basılınca
   içeridekilere kendiliğinden gider. Ekip telefonları INSARAG tahliye
   ritminde (1'er sn 3 kısa, tekrar) sessiz modda bile çalar, titrer, feneri
   yakar ve "çalıyor / ses çıkmadı / ALDIM" yanıtı verir; yanıtlar sayım
   listesinde ve kayıt defterinde görünür. **Kornanın yerine geçmez** (Bluetooth
   beton arkasında birkaç metreye düşer; telefon kapalı, sessiz ya da uzak
   olabilir): ek kanaldır ve gönderirken menzildeki telefon sayısı söylenir.
   Güvenlik: alarmı ve uzaktan susturmayı yalnızca görev anahtarı olan görevli
   cihazı imzalayabilir (Ed25519); ekip telefonuna kayıt QR'ı ile yalnızca
   doğrulama ve okuma anahtarı gider, görev kaydı ve imza anahtarı gitmez. Mesaj
   içeriği şifrelidir (AES-256-GCM) ve gönderilme saatini taşır: 1 saatten
   eski ya da ileri tarihli, ya da daha önce işlenmiş alarm bir daha çalmaz
   (tekrar oynatmaya karşı; kayıt uygulama kapansa da tutulur). Gerçek alarm
   çalarken deneme alarmı onun yerine geçmez (ama yanıtlanır). Bluetooth'ta ad
   dolaşmaz; her açılışta rastgele düğüm kimliği kullanılır.

   **Tek kişi ve toplu çaldırma karışabilir.** Önce herkese, sonra tek kişiye
   alarm gidebilir; sayım listesinde her kişi KENDİSİNE giden son alarmın
   yanıtıyla okunur. Böylece tek kişilik alarm ötekilerin "aldım"ını gölgelemez,
   "Yanıtsızlara telefon alarmı" da yalnızca "aldım" demeyenlere gider. Bir
   telefona arka arkaya birkaç alarm geldiyse ekranda en sonuncusu durur;
   "ALDIM" hepsini yanıtlar. "Uzaktan sustur" enkazın son 1 saatteki susturulmamış
   bütün alarmlarını keser ve kayda tek satır düşer. Bir susturma yalnızca KENDİ
   alarmını keser: telefonda başka bir alarm (ör. ikinci görevli cihazının gerçek
   alarmı) sürüyorsa telefon onunla çalmaya devam eder; gerçek alarm denemeden
   önce gelir. Boş hedef listesiyle alarm gönderilemez (protokolde boş liste
   "herkes" demek).

   **Saat farkı.** Alarm, gönderilme saati telefonun saatinden 1 saatten fazla
   tutmuyorsa çalmaz (tekrar oynatmaya karşı). Mesh katmanı ise 48 saate kadar
   farkı geçirir: saati yanlış telefon "saatiniz yanlış" uyarısı gösterir,
   görevli cihazı "SAAT FARKI" yanıtını görür. (Mesh de 1 saatte kesseydi mesaj
   uygulamaya hiç ulaşmaz, ikisi de olmazdı.) Kayıt QR'ı okutulurken saat farkı
   ölçülür ve fazlaysa kayıt anında söylenir.

   **Telefon ekranda değilken.** Android'de alarm ağı bir ön plan hizmetiyle
   ayakta durur (bildirimde "Tahliye alarmı dinleniyor"; Bluetooth kapanırsa
   "alarm ALINAMAZ" yazar, Bluetooth açılıp ağ birkaç saniyede yeniden kurulunca
   kendiliğinden düzelir). Kilitli ekranda da başka uygulamadayken de alarm
   gelir; kilitliyse alarm ekranı kilidin üstünde açılır, "ALDIM"dan sonra kilit
   geri gelir. Geri tuşu Künye'yi kapatmaz, arka plana alır. Künye son
   uygulamalardan kaydırılırsa, sistem süreci öldürürse, telefon yeniden
   başlarsa ya da uygulama güncellenirse dinleme durur ve "Künye kapalı:
   tahliye alarmı ALINAMAZ" uyarısı çıkar (dokununca açılır). **iPhone'da** kilitli
   telefon Bluetooth'ta Android'e görünmez (Apple kuralı): dinlerken ekran
   kendiliğinden kilitlenmez, yakınlık sensörü cepte ekranı karartır; yan tuşla
   kilitlenen iPhone alarm ALMAZ ve kart bunu açıkça söyler. Her telefon
   "Kilitliyken dene / Cepteyken dene (10 sn)" ile kendi durumunu sınar; Android'de
   bildirim, tam ekran ve pil ayarı eksikse kart uyarır ve düzeltmeye götürür.

## 6. Kayıt ve rapor

- Her hareket bir olaydır: kim, nereden, nereye, saat, kaydeden cihaz/görevli
  ve yetki/teyit bilgisi. Olaylar yalnızca sona eklenir, silinmez.
- **Kayıt defteri:** ters kronolojik, isim/olay araması, alan filtresi.
- **Geçmişe dön:** herhangi bir gün ve saatte kimin nerede olduğunu gösteren
  pano. Artçıdan sonra "14:32'de içeride kim vardı?" sorusunu cevaplar.
- **Kişi sayfası:** şu an nerede, ne zamandan beri, bugün ve görev boyunca
  enkaz içinde ne kadar kaldı, tüm hareket geçmişi.
- **CSV rapor** Excel'de doğrudan açılır (UTF-8 BOM, `;` ayırıcı): hareketler ve
  anlık durum. Operasyon log'u ve AAR için yeterlidir.

## 7. Altyapısız eşitleme (karar ve gerekçe)

Mesafe asıl kısıttır: yönetim çadırı ile 1-5 km uzaktaki enkazı hiçbir telefon
radyosu arada altyapı olmadan bağlayamaz. Bu yüzden **her cihaz kendi başına
tam çalışır, eşitleme fırsat buldukça yapılır.** Gerçek zamanlı uzak kanal
zaten telsizdir; yönetim telsizle gelen bilgiyi panoya kendisi işler.

v1 kanalları (Android ↔ iOS kesin çalışan, izin derdi olmayan):

- **Animasyonlu QR:** biri gösterir, diğeri okutur. Ağ, Bluetooth ve
  eşleştirme gerekmez. Tanıdık cihaza yalnızca eksik kayıtlar gider.
- **Şifreli dosya:** şebeke varsa WhatsApp/Telegram/AirDrop/Quick Share ile
  gider. Paket AES-256-GCM ile şifreli ve doğrulanmıştır; görev anahtarını
  bilmeyen açamaz, kurcalanmış paket reddedilir.
- **Göreve katılım:** yönetim (ya da katılmış herhangi bir cihaz) "Yeni cihazı
  göreve kat" QR'ını gösterir. Bu QR anahtarı içerir, yalnızca yüz yüze okutulur.

Bilinçli olarak **v1'de olmayanlar**:

- Wi-Fi Aware (iOS 26) ile Android arası eşleştirme pratikte çalışmıyor.
- Google Nearby'nin iOS desteği bakımcı tarafından bile doğrulanmamış.
- Multipeer yalnızca Apple'da var.

**Telefon alarmı** (§5.7) GEA'nın kendi `flutter_mesh_network` (0.2.0) paketiyle
BLE mesh üzerinden gider: menzildeki telefonlar mesajı birbirine aktarır,
ulaşılamayan telefona 10 dakika boyunca yeniden denenir; mesh katmanı görev
anahtarından türeyen anahtarla şifrelidir ve diske hiçbir şey yazmaz. Eşitleme
(kayıt aktarımı) v1'de hâlâ QR ve dosyadır; BLE ile eşitleme aynı paketle
sonraki sürümde eklenecek.

Sonraki sürümler:

- **v1.1:** anakampta seyahat router'ı (~30 USD, powerbank'le) ya da Android
  hotspot üzerinden otomatik yerel ağ eşitlemesi.
- **v1.2:** sahada test edildikten sonra BLE ile yakın otomatik eşitleme
  (universal_ble ya da flutter_mesh_network). Paket biçimi taşıyıcıdan
  bağımsız olduğu için bunlar çekirdeği değiştirmeden takılır.

## 8. Dil/çatı kararı: Flutter (Dart)

| Seçenek | Karar | Neden |
|---|---|---|
| **Flutter** | ✔ | Tek kod tabanı, iki mağaza. Salih Flutter ve BLE mesh paketi yazıyor. Pano, haptik, QR, paylaşım SDK'da ya da olgun paketlerde var. Android Windows'ta derlenir, iOS bulut Mac'te (Codemagic). |
| Kotlin Multiplatform + Compose | ✘ | En olgun KMP BLE kütüphanesi (Kable) yalnızca central; v1.2'deki BLE eşitleme için peripheral şart. |
| React Native | ✘ | ble-plx peripheral desteklemiyor; ekipte RN bilgisi yok. |
| Native Swift + Kotlin | ✘ | İki kat iş; gönüllü bakımı için tek dil şart. Swift için sürekli Mac gerekir. |
| PWA | ✘ | iOS'ta Web Bluetooth ve hotspot yok, depolama silinebilir, mağaza şartı karşılanmaz. |

Durum yönetimi `ChangeNotifier` ile yapılıyor; BLoC/DI paketi yok, depolama
dosya tabanlı ve yalnızca sona eklenen bir günlük (JSONL). Toplam 8 paket var
ve her birinin bir işi var (pubspec.yaml'da yazıyor); alarm için GEA'nın kendi
mesh paketi kullanılır ve Bluetooth izinlerini o paket kendisi ister. Sunucu, analitik ya da
çökme raporu SDK'sı yoktur; mağazadaki "veri toplanmıyor" beyanı buna dayanır.

## 9. Kapsam

**v1.0 (bu sürüm):**

- Personel listesi ve görev kadrosu.
- Üç rol panosu ve sürükle-bırak + seç-dokun.
- Enkaz yetkisi/çelişki kuralı, süre uyarısı, tahliye/yoklama, sinyal kaydı,
  görev devri.
- Kayıt defteri, geçmişe dön, kişi geçmişi, CSV.
- QR ve dosya eşitlemesi, katılım QR'ı.
- Örnek verili tatbikat görevi, gece modu, ekranı açık tutma, yedek dışlama (KVKK).
- Telefon alarmı: BLE mesh, imzalı ve şifreli, INSARAG tahliye sesi, yanıt
  takibi, uzaktan susturma, tekrar oynatma koruması, "bu telefonda dene" ve
  "kilitliyken dene", Android ön plan hizmeti ve kilit ekranında alarm,
  iPhone cep modu.
- Otomatik testler: çekirdek, 80 kişilik ekip ve 7 günlük görev ölçeği
  (`test/scale_test.dart`), alarm protokolü ve servisi, uçtan uca çok telefonlu
  alarm senaryoları (`test/e2e_test.dart`: gerçek uygulama durumu ve şifreli
  mesh çerçeveleri, Bluetooth yerine sahte radyo), yeniden yapılandırma,
  ekran akışları.

**Sonra (öncelik sırasıyla):**

1. Anakampta yerel ağ ile otomatik eşitleme.
2. Kask/yaka QR künyesi basma ve okutarak giriş-çıkış.
3. PDF rapor ve basılı boş giriş-çıkış formu (kâğıt yedek).
4. Periyodik yoklama hatırlatıcısı (ör. 20 dk, varsayılan kapalı).
5. İçeride tek kişi kalınca uyarı (eş sistemi).
6. AFAD manifestosu (açık rıza akışıyla, yalnız yönetim cihazında, şifreli).
7. İngilizce arayüz (yurt dışı INSARAG görevleri).
8. BLE ile yakın eşitleme.
9. 2027 INSARAG enkaz kimliği biçimi yardımcısı (TUR01-0001).

## 10. GEA'ya sorulacaklar

- GEA'nın bugünkü takip yöntemi nedir (künye panosu, form, WhatsApp)?
  "Anakamp" ve "yönetim çadırı" GEA'nın resmi terimleri mi?
- Enkaz içi uyarı süresi ve yoklama aralığı için SOP var mı?
- Sahada kullanılan kurtarma eldiveni dokunmatik ekranla çalışıyor mu?
- Kritik rollerde (yönetim, enkaz güvenlik) kurum malı Android cihaz verilebilir mi?
- Derneğin tescilli unvanı ve iktisadi işletmesi var mı? (KVKK veri sorumlusu,
  VERBİS muafiyeti ve mağaza kurum hesabı bu bilgiye bağlı.)
- Kayıtlar ne kadar süre saklanacak (değerlendirme, akreditasyon kanıtı)?
