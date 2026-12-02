# Mağaza metinleri (Google Play, App Store)

Kopyalayıp yapıştırmak için. Karakter sınırları parantez içinde; metinler
sınırın altında. Görseller: `docs/store/` (Play 512 simgesi, 1024x500 tanıtım
görseli). Gizlilik politikası sayfası: `docs/gizlilik/index.html` (yayımlayıp
adresini iki mağazaya da girin). Konumlandırma ve inceleme notunun gerekçesi
için bkz. `MAGAZA.md` §2 ve §7.

## Ortak

- **Uygulama adı** (Play 30 / App Store 30): `Künye`
- **Kategori:** Play "Araçlar" (Tools); App Store "Productivity" (Üretkenlik).
- **İçerik derecelendirmesi:** şiddet, kullanıcı içeriği, satın alma yok.
- **Destek / iletişim e-postası:** [e-posta]

## Google Play

**Kısa açıklama** (80):

> Arama kurtarma ekipleri için internetsiz personel takibi ve tahliye sayımı.

**Tam açıklama** (4000):

> Künye, arama kurtarma ekiplerinin görev sırasında kimin nerede olduğunu
> tutmasına yarar: kim anakampta, kim hangi enkazda, kim enkazın İÇİNDE, kaçta
> girdi, kaçta çıktı. İnternet, şebeke ya da sunucu gerekmez; hesap açılmaz.
>
> SAHA İÇİN YAPILDI
> • Enkaz panosu: içeridekiler süreleriyle; ÇIKTI/GİRDİ tek dokunuş, yanlışsa
>   GERİ AL.
> • TAHLİYE (basılı tutarak, kazayla başlamaz) ve yoklama: hesapta olmayanlar
>   listede kalır, herkes sayılınca söyler.
> • Kayıt defteri ve "geçmişe dön": o saatte kim neredeydi.
> • Görev sonu CSV raporu.
> • Eldivenle basılacak büyüklükte düğmeler; durumlar renk, ikon ve yazıyla.
>
> GÜVENLİ KURAL
> Bir kişinin enkaz içi/dışı bilgisini yalnızca o enkazın güvenlik cihazı
> değiştirir. Başka cihaz teyitsiz taşırsa kişi içeride sayılmaya devam eder ve
> ÇELİŞKİ olarak görünür.
>
> İNTERNETSİZ EŞİTLEME
> Ekip telefonları kayıtlarını animasyonlu QR koduyla ya da şifreli dosyayla
> (AES-256-GCM) birbirine aktarır. Aynı kayıt iki kez eklenmez.
>
> TELEFON ALARMI (BLUETOOTH)
> Enkaz güvenlik görevlisi, içerideki ekip telefonlarına Bluetooth ile tahliye
> alarmı gönderir; telefon "çalıyor" ve "aldım" yanıtını geri yollar. Android'de
> alarm kilitli ekranda da çalar; iPhone'da alarm dinlenirken ekran kilitlenmez,
> cepte yakınlık sensörüyle kararır. Alarmlar şifreli ve imzalıdır. Korna
> sinyalinin yerine geçmez: Bluetooth enkaz içinde birkaç metreye düşebilir.
>
> GİZLİLİK
> Veriler yalnızca telefonda tutulur, bulut yedeğine gitmez, hiçbir sunucuya
> gönderilmez. Reklam, analitik ya da çökme raporu yoktur; uygulama internete
> hiç bağlanmaz.
>
> Denemek için "Tatbikat: örnek görevle dene" düğmesi 25 kişilik örnek bir görev
> açar. Android 8.0 ve üstü.

**Sürüm notu** (500): `İlk sürüm.`

**Veri güvenliği formu:** "Uygulama kullanıcı verisi toplamıyor ya da
paylaşmıyor". Gerekçesi `MAGAZA.md` §3.

## App Store

- **Alt başlık** (30): `Arama kurtarma personel takibi`
- **Anahtar kelimeler** (100, virgülle, boşluksuz):
  `arama kurtarma,AFAD,INSARAG,USAR,enkaz,tahliye,yoklama,personel,deprem,afet,ekip,çevrimdışı`
- **Tanıtım metni** (170):

  > Kim anakampta, kim enkazın içinde, kaçta girdi? İnternetsiz personel takibi,
  > tahliye sayımı ve Bluetooth tahliye alarmı. Hesap ve sunucu yok.

- **Açıklama:** Play tam açıklamasıyla aynı, iki değişiklikle: "Android'de alarm
  kilitli ekranda da çalar; iPhone'da …" cümlesi yerine "Alarm dinlenirken ekran
  kendiliğinden kilitlenmez, cepte yakınlık sensörüyle kararır." yazın (Apple
  başka platform adı görmek istemez, kural 2.3.10); son satırı "iOS 14 ve üstü"
  yapın.
- **App Privacy:** Data Not Collected.
- **İnceleme notu** (Review Notes):

  > Künye has no login and no server. Tap "Tatbikat: örnek görevle dene"
  > (try with a sample deployment) to open a 25-person sample that shows every
  > feature. Sync between two phones works by QR code. Bluetooth is used to
  > send an evacuation alarm to nearby team phones, to show the safety officer
  > whose phone the alarm can reach, and, on the safety officer's phone ("Bul"
  > screen), to find a team member's phone by its Bluetooth signal strength and
  > make it ring. No location is collected.
  > Background modes: bluetooth-central and bluetooth-peripheral keep the
  > Bluetooth links to nearby team phones alive so an alarm reaches a phone in
  > a pocket; audio lets the evacuation siren sound when an alarm arrives while
  > the app is in the background (it plays only then, and stops when the user
  > taps "ALDIM"). These need a second phone: see the attached video (phone A
  > sends an alarm; the locked iPhone B shows a lock-screen notification and
  > sounds the siren). On one device, Settings → "Alarmı bu telefonda dene"
  > plays the same siren with the app in the foreground. Local notifications
  > show an arriving alarm on the lock screen and warn when the app has been
  > left in the background while listening.

## English (optional listing)

- **Short description** (80):
  > Offline personnel tracking and evacuation roll call for search and rescue.
- **Full description:** translate the Turkish one; keep the line "It does not
  replace the horn signal: Bluetooth can drop to a few metres inside a collapsed
  structure."
