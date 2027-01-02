/// Ayrıştırıcının ürettiği, veritabanından bağımsız veri sınıfları.
library;

enum PageKind { detail, search, removed, priceHistory, unknown }

/// İlan sayfası okuyucusunun sürümü. Okuyucu yeni bir bölümü okumaya
/// başladığında artar; böylece eski sürümle kaydedilmiş bir ilanda o bölümün
/// ilk kez görünmesi "ilan değişti" sayılmaz (bkz. [AttributeGroup.introducedAfter]).
const detailParserVersion = 3;

/// İlanın türü. Liste görünümü, sıralama, gruplama ve yapay zekâ soruları
/// türe göre değişir; tür kategori yolunun başından anlaşılır.
enum ListingKind { vehicle, realEstate, other }

ListingKind kindOfCategory(String? category) {
  final root = category?.split(' > ').first;
  return switch (root) {
    'Vasıta' => ListingKind.vehicle,
    'Emlak' => ListingKind.realEstate,
    _ => ListingKind.other,
  };
}

/// Emlak ilanlarında kategori yolundan ilan türü: "Emlak > Konut > Satılık >
/// Daire" -> "Satılık Daire", "Emlak > Arsa > Satılık" -> "Satılık Arsa".
String? propertyTypeFromCategory(String? category) {
  if (category == null) return null;
  final parts = category.split(' > ');
  if (parts.first != 'Emlak' || parts.length < 3) return null;
  return parts.length > 3 ? '${parts[2]} ${parts[3]}' : '${parts[2]} ${parts[1]}';
}

/// Liste halindeki bölümler özelliklerle aynı yerde, ön ekli anahtarlarla
/// saklanır: "Donanım · Güvenlik" -> "ABS, ESP, ...". Değerler ", " ile ayrılır.
class AttributeGroup {
  static const equipment = 'Donanım · ';
  static const damage = 'Boya/Değişen · ';

  /// Emlak ilanlarındaki özellik grupları (Cephe, İç Özellikler, Muhit ...).
  static const features = 'Özellik · ';
  static const all = [equipment, damage, features];
  static const separator = ', ';

  static bool isGrouped(String key) => all.any(key.startsWith);

  /// [version] sürümündeki okuyucunun henüz okumadığı bölümlerin ön ekleri.
  static List<String> introducedAfter(int version) => version < 2
      ? all
      : version < 3
          ? const [features]
          : const [];

  /// Bir bölümün satırları: ön eki atılmış başlık -> değer.
  static Map<String, String> of(Map<String, String> attributes, String prefix) => {
        for (final e in attributes.entries)
          if (e.key.startsWith(prefix)) e.key.substring(prefix.length): e.value,
      };

  static List<String> items(String? value) => value == null || value.isEmpty
      ? const []
      : value.split(separator).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
}

/// Araç ilanlarında kategori yolu markayı ve modeli taşır:
/// "Vasıta > Otomobil > Audi > A3 > A3 Sportback > 30 TDI > Sport".
/// Liste sayfalarında özellik tablosu olmadığı için marka ve model buradan
/// okunur. Araç kategorisi değilse null döner.
({String brand, String? series, String? model})? vehicleFromCategory(String? category) {
  if (category == null) return null;
  final parts = category.split(' > ');
  if (parts.length < 3 || parts.first != 'Vasıta') return null;
  return (
    brand: parts[2],
    series: parts.length > 3 ? parts[3] : null,
    model: parts.length > 4 ? parts.sublist(4).join(' ') : null,
  );
}

/// Marka, seri ve modelden gösterilecek ad. Model çoğu zaman seri adını da
/// içerir ("A3" + "A3 Sportback"): tekrar etmesin.
String? vehicleDisplayName(String? brand, String? series, String? model) {
  final showSeries = series != null && !(model?.startsWith(series) ?? false);
  final name = [brand, if (showSeries) series, model].whereType<String>().join(' ');
  return name.isEmpty ? null : name;
}

/// Bir ilan fotoğrafı. [key] boyut ön eki (x5_, thmb_ ...) atılmış dosya adıdır
/// ve fotoğrafın kimliği olarak kullanılır.
class PhotoRef {
  const PhotoRef({required this.key, required this.dir});

  final String key;

  /// Sonunda "/" olan klasör adresi, örn. https://i0.shbdn.com/photos/65/53/51/
  final String dir;

  String get smallUrl => '$dir$key.jpg';
  String get mediumUrl => '${dir}x5_$key.jpg';
}

class ParsedListing {
  ParsedListing({
    required this.id,
    required this.isDetail,
    this.url,
    this.title,
    this.price,
    this.currency,
    this.location,
    this.summary,
    this.category,
    this.description,
    this.thumbUrl,
    this.isFavorite,
    Map<String, String>? attributes,
    List<PhotoRef>? photos,
  })  : attributes = attributes ?? <String, String>{},
        photos = photos ?? <PhotoRef>[];

  final String id;

  /// true: ilan sayfasından okundu (açıklama, özellikler, fotoğraflar var).
  /// false: arama listesindeki bir satırdan okundu (yalnızca özet bilgiler).
  final bool isDetail;

  String? url;
  String? title;
  int? price;
  String? currency;
  String? location;

  /// Listede gösterilecek kısa özet, örn. "Skoda Octavia 1.6 TDI · 2018 · 240.000 km".
  String? summary;

  /// Kategori yolu, örn. "Vasıta > Otomobil > Skoda > Octavia".
  String? category;
  String? description;
  String? thumbUrl;

  /// İlan, sayfayı açan kullanıcının favorilerinde mi? Sayfadan anlaşılamazsa
  /// null. Site fiyat tarihçesini yalnızca favorilerdeki ilanlar için tutar.
  bool? isFavorite;
  final Map<String, String> attributes;
  final List<PhotoRef> photos;
}

/// Sitenin kendi fiyat tarihçesindeki bir satır. Site yalnızca günü verir.
class SitePricePoint {
  const SitePricePoint(this.day, this.price, this.currency);

  /// Yerel saatle o günün başlangıcı.
  final DateTime day;
  final int price;
  final String currency;
}

/// Sitenin "Fiyat Tarihçesi" sayfasından okunan geçmiş. Site bu geçmişi
/// yalnızca favorilere eklenen ilanlar için, eklendiği günden başlayarak tutar.
class ParsedPriceHistory {
  const ParsedPriceHistory(this.listingId, this.points);

  final String listingId;

  /// Eskiden yeniye. Boşsa site bu ilan için geçmiş tutmuyor.
  final List<SitePricePoint> points;
}

class ParsedPage {
  ParsedPage({
    required this.kind,
    required this.url,
    this.pageTitle,
    this.detail,
    this.listingId,
    this.history,
    List<ParsedListing>? items,
  }) : items = items ?? <ParsedListing>[];

  final PageKind kind;
  final String url;
  final String? pageTitle;

  /// [PageKind.detail] için ilan.
  final ParsedListing? detail;

  /// [PageKind.removed] için adresten okunan ilan numarası.
  final String? listingId;

  /// [PageKind.priceHistory] için sitenin fiyat tarihçesi.
  final ParsedPriceHistory? history;

  /// [PageKind.search] için listedeki ilanlar.
  final List<ParsedListing> items;
}
