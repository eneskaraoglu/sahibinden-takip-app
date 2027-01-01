# İlan Takip

Sahibinden ilanlarının geçmişini telefonda tutan kişisel bir Flutter uygulaması:
fiyat, başlık, açıklama, özellik ve fotoğraf değişiklikleri kaydedilir; ilan
yayından kalksa bile son hali ve fotoğrafları telefonda kalır.

## Nasıl çalışır

1. Sahibinden uygulamasında bir ilanda ya da arama sonucunda **Paylaş → İlan Takip**
   seçilir (ya da uygulamada "Link ekle" ile link yapıştırılır).
2. Sayfa uygulama içi tarayıcıda açılır. Site giriş ya da doğrulama isterse
   kullanıcı tamamlar; oturum sonraki açılışlarda korunur.
3. Yüklenen sayfanın HTML'i okunur ve ilan (ya da listedeki ilanlar) kaydedilir.
4. İlan daha önce kaydedildiyse yeni hali öncekiyle karşılaştırılır, farklar
   ilanın zaman çizelgesine yazılır.

Uygulama arka planda, görünmeyen bir yerde sayfa açmaz ve siteyi taramaz:
geçmiş, ilanın paylaşıldığı ya da güncellendiği anlardan oluşur. "İlanları
topluca güncelle" kullanıcının başlattığı, ekranda izlenen bir işlemdir:
takipteki ilanlar aralarında beklenerek sırayla açılır, site giriş ya da
doğrulama isterse durup kullanıcıyı bekler. Favorilerdeki ilanlarda sitenin
kendi fiyat tarihçesi de alınır.

## Neyi karşılaştırır

| Kaynak | Kaydedilen | Karşılaştırılan |
|---|---|---|
| İlan sayfası | Fiyat, başlık, konum, açıklama, tüm özellikler, fotoğraflar | Hepsi |
| Arama listesi | Fiyat, başlık, konum, küçük resim | Yalnızca fiyat ve başlık |

Boş ya da eksik okunan alanlar değişiklik sayılmaz; kayıtlı veri silinmez.

## Kod yapısı

- `lib/core` — link ve fiyat ayrıştırma, Android paylaşım kanalı
- `lib/parse` — sayfa HTML'inden ilan çıkarma (saf Dart, testli)
- `lib/data` — SQLite şeması, karşılaştırma mantığı, fotoğraf indirme, yedekleme
- `lib/ui` — ekranlar
- `android/.../MainActivity.kt` — paylaş menüsünden gelen metni Flutter'a iletir

Özellikler kategoriye özel sütunlar yerine anahtar-değer olarak saklanır; bu
yüzden araç dışındaki kategoriler de kod değişmeden çalışır.

Tüm veri uygulamanın `data` klasöründedir (veritabanı, `photos/`, `thumbs/`,
`raw/`). "Yedekle" bu klasörü tek bir zip olarak paylaşır.

## Geliştirme

```
flutter test
flutter build apk --debug
```

Sitenin sayfa yapısı değişirse `lib/parse/page_parser.dart` güncellenir.
Uygulamadaki "Sayfayı HTML olarak paylaş (tanılama)" seçeneği, okunamayan
sayfanın ham halini verir; ilan sayfalarının ham hali ayrıca `raw/` altında
saklandığı için eski kayıtlar yeniden işlenebilir.

iOS için paylaşım eklentisi (share extension) henüz yok; "Link ekle" çalışır.
