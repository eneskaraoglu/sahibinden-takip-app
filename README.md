# İlan Takip

Sahibinden ilanlarının geçmişini telefonda tutan kişisel bir Flutter uygulaması.
Takibe alınan ilanın fiyatı, başlığı, açıklaması, özellikleri ve fotoğrafları
kaydedilir; ilan sonradan değişirse farklar tarihleriyle saklanır, yayından
kalksa bile son hali ve fotoğrafları telefonda kalır.

Araç ve emlak ilanları için ayrı görünümler vardır; diğer kategoriler de
kaydedilir ve izlenir.

> Bu uygulama sahibinden.com ile bağlantılı değildir ve kişisel kullanım için
> yazılmıştır. Yalnızca kullanıcının kendi hesabıyla, uygulama içi tarayıcıda
> açtığı sayfaları okur.

## Ekran görüntüleri

Görüntüler kurgusal örnek veriyle alınmıştır (bkz. [Örnek veriyle deneme](#örnek-veriyle-deneme));
ilanlar gerçek değildir, fotoğrafların yerinde çizimler vardır.

<p>
  <img src="docs/screenshots/arac-liste.png" width="250" alt="Araç listesi">
  <img src="docs/screenshots/arac-gruplu.png" width="250" alt="Modele göre gruplu liste">
  <img src="docs/screenshots/ilan-detay.png" width="250" alt="İlan sayfası">
</p>
<p>
  <img src="docs/screenshots/fiyat-gecmisi.png" width="250" alt="Fiyat geçmişi">
  <img src="docs/screenshots/emlak-gruplu.png" width="250" alt="İlçeye göre gruplu emlak listesi">
  <img src="docs/screenshots/secim.png" width="250" alt="Seçerek güncelleme ve silme">
</p>

## Kullanım

### İlan ekleme

1. Sahibinden uygulamasında bir ilanda, arama sonucunda ya da favori listesinde
   **Paylaş → İlan Takip** seçilir. Uygulamadaki **Link ekle** ile link de
   yapıştırılabilir.
2. Sayfa uygulama içi tarayıcıda açılır. Site giriş ya da doğrulama isterse
   kullanıcı tamamlar; oturum sonraki açılışlarda korunur.
3. Sayfa yüklenince ilan (ya da listedeki ilanlar) kendiliğinden kaydedilir ve
   üstteki şeritte sonuç yazar.
4. Aynı ilan yeniden paylaşıldığında ya da **Güncelle**'ye basıldığında yeni
   hali öncekiyle karşılaştırılır; farklar ilanın zaman çizelgesine yazılır.

### Ana ekran

Altta dört sekme vardır:

| Sekme | İçerik |
|---|---|
| **Araç** | Araç ilanları ve türü bilinmeyen ilanlar |
| **Emlak** | Emlak ilanları |
| **Aramalar** | Kaydedilmiş arama ve favori listeleri |
| **Diğer** | Toplu güncelleme, yapay zekâ soruları, yedekleme |

Liste ekranının üst satırında arama kutusu ve üç düğme bulunur:

- **Filtre:** Tümü, fiyatı değişen, kaldırılan.
- **Seçim:** Birden çok ilanı seçip birlikte güncellemek ya da silmek için.
  Bir ilana uzun basmak da seçimi başlatır.
- **Sıralama:** Araçta marka/model (gruplu), km ve yıl; emlakta ilçe (gruplu),
  m² fiyatı ve m².

Gruplu sıralamada her grubun başlığında ilan sayısı, en düşük – en yüksek fiyat
ve ortalama (emlakta ortalama m² fiyatı) yazar; grubun en ucuz ve en pahalı
ilanı işaretlenir. Başlığa dokununca grup kapanır ya da açılır.

Bir ilanı sağa kaydırmak silme onayını açar.

### İlan sayfası

- Fotoğraflar (telefona indirilir, ilan kalksa da durur)
- Güncel fiyat ve bilinen ilk fiyata göre değişim
- **Fiyat geçmişi:** grafik ve her fiyatın tarihi
- **Değişiklikler:** fiyat, başlık, konum, açıklama, özellik ve fotoğraf
  değişikliklerinin zaman çizelgesi
- Özellikler; araçta boya/değişen ve donanım, emlakta cephe, iç/dış özellikler,
  muhit ve ulaşım grupları
- Açıklama

### Sitedeki fiyat geçmişi

Site, favorilere eklenen ilanlar için eklendiği günden beri olan fiyat
değişikliklerini tutar. İlan sayfasındaki **Sitedeki fiyat geçmişini al** bu
kayıtları getirir; böylece takibe başlamadan önceki fiyatlar da görünür.
Favorilerdeki bir ilan kaydedildiğinde bu adım kendiliğinden yapılır.
Favoride olmayan ilanlarda sitede geçmiş yoktur.

### Toplu güncelleme

**Diğer → İlanları topluca güncelle** (ya da arama sayfasının menüsü, ya da
seçim çubuğundaki güncelleme düğmesi) ilanları uygulama içi tarayıcıda sırayla
açıp kaydeder. "Yalnızca bilgisi eksik olanlar" seçeneği, arama listesinden
gelmiş ve sayfası hiç açılmamış ilanları tamamlar.

Güncelleme ekranda izlenir, ilanlar arasında beklenir ve site giriş ya da
doğrulama isterse durup kullanıcıyı bekler.

### Yapay zekâya yorumlatma

İlan sayfasının menüsündeki **Yapay zekâya yorumlat**, ilanın tüm metnini
(özellikler, açıklama, fiyat ve değişiklik geçmişi) hazır sorularla birlikte
Android paylaş menüsüne verir; oradan Gemini, ChatGPT ya da başka bir uygulama
seçilir. Sorular **Diğer → Yapay zekâ soruları** ekranından araç, emlak ve
diğer ilanlar için ayrı ayrı düzenlenebilir. Uygulama hiçbir yapay zekâ
servisine kendisi bağlanmaz ve fotoğraf göndermez.

### Yedekleme

**Diğer → Yedekle** tüm veriyi (veritabanı, fotoğraflar, düzenlenmiş sorular)
tek bir zip dosyası olarak paylaşır. **Yedekten geri yükle** telefondaki
verinin yerine yedektekini koyar.

## Siteden ne okunur

| Kaynak | Okunan | Karşılaştırılan |
|---|---|---|
| İlan sayfası | Fiyat, başlık, konum, kategori, açıklama, tüm özellikler, özellik grupları, fotoğraflar | Hepsi |
| Arama listesi (mobil) | Fiyat, başlık, il/ilçe, kategori yolu (marka, seri, model ya da emlak tipi), küçük fotoğraf; varsa km, oda sayısı, m² | Yalnızca fiyat ve başlık |
| Arama listesi (masaüstü) | Yukarıdakilere ek olarak yıl, km, ilan tarihi | Yalnızca fiyat ve başlık |
| Paylaşılan favori listesi | Fiyat, başlık, kategori yolu, küçük fotoğraf | Yalnızca fiyat ve başlık |
| Fiyat tarihçesi sayfası | Favoriye eklendiğinden beri fiyatlar ve tarihleri | — |

Kurallar:

- Boş ya da eksik okunan alanlar değişiklik sayılmaz; kayıtlı veri silinmez.
- Listeden gelen bilgiler, ilanın kendi sayfası açılana kadar saklanır; sayfa
  açıldıktan sonra sayfadaki özellikler esas alınır.
- Sayfanın kendi stiliyle gizlediği, ekranda görünmeyen liste satırları
  okunmaz: uygulama yalnızca kullanıcının gördüğü ilanları kaydeder.
- Satıcının adı ve telefonu ayrıştırılmaz ve gösterilmez (ilan sayfasının `raw/`
  altındaki ham kopyasında yer alabilir).

### Sınırlar

- Uygulama arka planda ya da görünmeyen bir yerde sayfa açmaz, siteyi taramaz
  ve sitenin giriş ya da doğrulama adımlarını aşmaya çalışmaz. Geçmiş, ilanın
  paylaşıldığı ya da güncellendiği anlardan oluşur.
- Site otomatik okumaya karşı önlem alır. Toplu güncelleme gibi çok sayfa açan
  işlemler doğrulama istenmesine yol açabilir; az ve aralıklı kullanılmalıdır.
- Mobil arama listesinde yıl ve ilan tarihi yoktur, km yalnızca bazı sayfalarda
  gelir. Sayfa kaydı ekranının menüsündeki **Masaüstü görünümüne geç** bunları
  getirebilir, ama site bu durumda doğrulama isteyebilir.
- Sitenin sayfa yapısı değişirse okuyucunun güncellenmesi gerekir.
- iOS için paylaşım eklentisi (share extension) henüz yok; **Link ekle** çalışır.

## Teknik

### Mimari

```
Paylaş menüsü ──► MainActivity.kt ──► ShareChannel ──► CapturePage (WebView)
                                                          │  sayfanın HTML'i
                                                          ▼
                                              parsePage()  (saf Dart, isolate)
                                                          │  ParsedPage
                                                          ▼
                                              Repository  (SQLite, karşılaştırma)
                                                          │
                                   PhotoStore (fotoğraf indirme) ── AppStorage (dosyalar)
```

- **WebView yalnızca sayfayı gösterir ve HTML'ini verir.** Ayrıştırma sayfanın
  içinde değil Dart tarafında yapılır; bu yüzden birim testleriyle sınanır ve
  saklanan ham sayfalar üzerinde yeniden çalıştırılabilir.
- **Özellikler anahtar–değer olarak saklanır** (JSON). Kategoriye özel sütun
  yoktur; araç ve emlak görünümleri bu değerlerden ve kategori yolundan türetilir.
- **Veri bir kez yazılır, ekranlar dinler:** `Repository.revision` her
  değişiklikte artar, açık ekranlar yeniden yükler.

### Klasörler

| Yol | İçerik |
|---|---|
| `lib/core` | Link ve fiyat ayrıştırma, Android paylaşım kanalı, yapay zekâ metni |
| `lib/parse` | Sayfa HTML'inden ilan, liste ve fiyat tarihçesi çıkarma |
| `lib/data` | SQLite şeması ve yükseltmeler, karşılaştırma, fiyat geçmişi birleştirme, sıralama ve gruplama, fotoğraf indirme, yedekleme |
| `lib/ui` | Ekranlar |
| `lib/dev` | Kurgusal örnek veri (yalnızca `DEMO` derlemesinde) |
| `android/.../MainActivity.kt` | Paylaş menüsünden gelen metni Flutter'a iletir |
| `tool/make_icon.py` | Uygulama simgesini üretir |
| `test` | Okuyucu, veritabanı ve metin üretimi testleri |

### Veri

Tüm veri uygulamanın `data` klasöründedir; veritabanındaki dosya yolları bu
klasöre görelidir, yedek bu klasörün zip'idir.

| Tablo / klasör | İçerik |
|---|---|
| `listings` | İlanın güncel hali (özellikler JSON), ilk ve önceki fiyat, durum |
| `snapshots` | Her değişiklikte ilanın o anki hali ve ham sayfanın yolu |
| `changes` | Alan bazında eski ve yeni değer (özellikler `attr:<ad>` olarak) |
| `photos` | Fotoğraf anahtarı, indirilen dosya, boyut, ilandan çıkarıldığı an |
| `site_prices` | Sitenin fiyat tarihçesinden alınan günlük fiyatlar |
| `searches`, `search_listings` | Kayıtlı aramalar ve ilanları |
| `photos/`, `thumbs/` | İndirilen fotoğraflar (varsa 1600×1200) |
| `raw/` | İlan sayfalarının sıkıştırılmış ham hali |
| `yapay_zeka_sorulari.json` | Düzenlenmiş sorular (yalnızca hazır metinden farklıysa) |

Şema sürümü `schemaVersion` (şu an 4) ile izlenir; eski veritabanları ve eski
yedekler `upgradeSchema` ile yükseltilir.

### Karşılaştırma kuralları

- Arama listesi kayıtları yalnızca fiyat ve başlığı karşılaştırır; konum,
  açıklama, özellik ve fotoğraflar yalnızca iki ilan sayfası kaydı arasında
  karşılaştırılır.
- Okuyucu yeni bir bölümü okumaya başladığında `detailParserVersion` artar;
  eski sürümle kaydedilmiş bir ilanda o bölümün ilk görünüşü değişiklik sayılmaz.
- İki kayıt arasında hiç ortak özellik adı yoksa (sayfanın dili ya da düzeni
  değişmiştir) özellik değişikliği yazılmaz.
- **Fiyat geçmişi birleştirme:** Sitenin tarihçesi, favoriye eklenen günden
  okunduğu ana kadarki aralıkta esas alınır (değişikliklerin gerçek günlerini
  verir); aralığın öncesinde ve sonrasında uygulamanın kendi kayıtları kullanılır.

### Geliştirme

Flutter 3.41 / Dart 3.11 ile geliştirildi.

```
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
flutter build apk --release
```

Sitenin sayfa yapısı değişirse `lib/parse/page_parser.dart` güncellenir.
Okunamayan bir sayfanın ham hali, sayfa kaydı ekranındaki **Sayfayı HTML olarak
paylaş (tanılama)** ile alınabilir; geliştirme derlemesi ayrıca okunan son
sayfayı uygulamanın geçici klasörüne `son_sayfa.html` olarak yazar. Yeni bir
sayfa düzeni için `test/fixtures.dart` içine o düzeni örnekleyen küçük bir
sayfa eklenip testi yazılır.

### Örnek veriyle deneme

```
flutter run --dart-define=DEMO=true
```

Bu derleme kurgusal araç ve emlak ilanlarıyla açılır, ayrı bir klasör
(`demo_data`) kullanır ve her açılışta onu yeniden oluşturur; gerçek veriye
dokunmaz ve siteye bağlanmaz. Ekran görüntüleri bu sürümle alınmıştır.
