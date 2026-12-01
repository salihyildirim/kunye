# KVKK notları ve aydınlatma metni taslağı

> Hukuki danışmanlık değildir. Metinler GEA'nın tescilli unvanıyla ve bir
> hukukçu kontrolüyle kesinleşmelidir. KVKK'nın 2026/347 sayılı ilke kararı
> metinlerin başka kurumlardan kopyalanmamasını istiyor; aşağıdaki taslak bu
> uygulamaya özgüdür.

## Veri envanteri (v1.0)

| Veri | Nerede | Kimde | Neden |
|---|---|---|---|
| Ad soyad, uzmanlık, tim | Görev kaydı | Göreve katılmış cihazlar | Kimin nerede olduğunu bilmek (can güvenliği) |
| Misafirin adı ve kurumu | Görev kaydı | Göreve katılmış cihazlar | Enkaza giren herkesin sayılması |
| Konum (alan) ve giriş-çıkış saatleri | Görev kaydı | Göreve katılmış cihazlar | Takip, tahliye sayımı, operasyon raporu |
| Kaydı yapan görevlinin adı | Görev kaydı | Göreve katılmış cihazlar | Hesap verebilirlik |
| Personel listesi (ad, uzmanlık, tim) | registry.json | Yalnız listeyi tutan cihaz | Her görevde kadro seçmek |
| Alarm kaydı (kişinin kendi adı ve kimliği, görev adı, alarm doğrulama/okuma anahtarı) | device.json | Alarm dinleyen ekip telefonu | Alarmın yalnızca o kişiye çalması |
| Alarm kayıt QR'ındaki kadro (ad ve kimlik) | Yalnızca ekranda gösterilir; okuyan telefon seçilen kişi dışında saklamaz | — | Kişinin kendi adını seçmesi |
| İşlenen alarm kimlikleri ve saatleri (kişisel veri yok) | alarm_seen.json | Ekip telefonu | Aynı alarmın tekrar çalmaması |
| Alarm yanıtı (kişi, çalıyor/aldım, saat) | Görev kaydı | Alarmı gönderen cihaz ve eşitlenenler | Tahliyede kime ulaşıldığının bilinmesi |

**Tutulmayanlar:**

- T.C. kimlik no, telefon, doğum tarihi, kan grubu, acil durum kişisi.
- GPS konumu, fotoğraf.

Kan grubu özel nitelikli (sağlık) veridir. 7499 sayılı Kanun'la değişen
6. maddeye göre GEA için tek dayanak açık rızadır. Bu yüzden v1.0'da bilerek
yok; ileride yalnızca yönetim cihazında, şifreli ve ayrı açık rıza metniyle
eklenecek.

## Teknik önlemler

- **Sunucu yok.** Veri sunucuya gönderilmez; hesap açılmaz; analitik ve çökme
  raporu yok.
- **Yedeğe gitmez.** Bulut yedeğine ve cihazdan cihaza aktarıma kapalıdır
  (Android yedek kuralları, iOS iCloud dışlaması). Böylece yurt dışına
  aktarım (m.9) gündeme gelmez.
- **Aktarım.** Cihazlar arası aktarım yalnızca kullanıcının başlattığı QR ya
  da dosya ile yapılır. Dosya AES-256-GCM ile şifreli ve doğrulanmıştır.
  Anahtar yalnızca yüz yüze okutulan katılım QR'ında bulunur.
- **Cihazda saklama.** Veri uygulamanın kendi alanında tutulur ve işletim
  sisteminin cihaz şifrelemesiyle korunur. Telefon ekran kilidi zorunlu
  tutulmalıdır (ekip kuralı).
- **Bluetooth (telefon alarmı).** Yayınlarda ad ya da kişi kimliği yoktur; her
  açılışta rastgele düğüm kimliği kullanılır. Alarm mesajları AES-256-GCM ile
  şifreli ve Ed25519 ile imzalıdır; mesh katmanı diske hiçbir şey yazmaz ve
  yayın sürümünde günlük tutmaz. GPS kullanılmaz; Android'de `BLUETOOTH_SCAN`
  izni `neverForLocation` ile bildirilir.
- **Bildirimler (kilit ekranında görünür).** "Tahliye alarmı dinleniyor",
  "TAHLİYE ALARMI · A-1" gibi yalnızca durum ve enkaz kodu yazar; kişi adı,
  görev adı ya da gönderen bilgisi yazmaz. Alarm ekranı kilidin üstünde
  açılır, "ALDIM"dan sonra telefon yeniden kilitlenir (görev verisi kilitsiz
  görünmez).
- **Silme.** Saklama süresi dolan görev "Bu cihazdan sil" ile kalıcı olarak
  silinir. Bunun her cihazda ayrı ayrı yapılması gerekir.
- **Paylaşılan dosyalar.** Gönderilen CSV ve .kunye dosyaları alıcı
  uygulamada (WhatsApp vb.) kalır. CSV **şifresizdir**; yalnızca yetkili
  kişilere gönderin.

## Ekip kuralları (öneri)

1. Görev bitince rapor (CSV) alınır, değerlendirme yapılır. Saklama süresi
   sonunda görev tüm cihazlardan silinir. Süreyi yönetim belirler, örneğin
   değerlendirme ve akreditasyon için 1 yıl.
2. Kaybolan ya da çalınan telefon hemen yönetime bildirilir. Veri ihlali
   değerlendirmesi 72 saat içinde yapılır (Kurul kararı 2019/10).
3. Katılım QR'ının ve alarm kayıt QR'ının fotoğrafı çekilmez, paylaşılmaz
   (kayıt QR'ındaki okuma anahtarı alarm trafiğini okutur).
4. Görev cihazdan silinince o görevin alarm kaydı da kendiliğinden kalkar;
   başka görevin kaydı için "Kaydı kaldır" kullanılır.

## Aydınlatma metni taslağı (ekip üyelerine, işlemeden önce)

**Künye uygulaması kişisel veri aydınlatma metni**

**Veri sorumlusu:** [DERNEĞİN TESCİLLİ UNVANI], [adres], [e-posta].

**Hangi verileriniz:** adınız soyadınız, uzmanlığınız, tim bilginiz. Arama
kurtarma görevleri sırasında hangi alanda bulunduğunuz (anakamp, enkaz, enkaz
içi), bu alanlara giriş-çıkış saatleriniz ve görevli olduğunuzda yaptığınız
kayıtlarda adınız. Telefonunuzu tahliye alarmı için kaydettiyseniz, alarma
telefonunuzun verdiği yanıt (çalıyor / aldım) ve saati.

**Amaç:** görev sırasında can güvenliğiniz için her an nerede olduğunuzun
bilinmesi, tahliye ve yoklamada sayılmanız, görev sonrası değerlendirme ve
akreditasyon (AFAD/INSARAG) kayıtları.

**Hukuki sebep:** [hukukçuyla belirlenecek; örneğin KVKK m.5/2-c gönüllülük
ilişkisinin ifası ve m.5/2-f meşru menfaat (ekip güvenliği)].

**Aktarım:** verileriniz sunucuya ya da yurt dışına gönderilmez. Yalnızca
göreve katılan ekip cihazları arasında, yüz yüze QR ya da şifreli dosya ile
aktarılır.

**Saklama:** görev kayıtları [süre] sonunda ekip cihazlarından silinir.

**Haklarınız:** KVKK m.11 kapsamındaki taleplerinizi [e-posta] adresine
iletebilirsiniz.

Okudum: ☐ (yalnızca "okudum" alınır; aydınlatma rıza değildir.)
