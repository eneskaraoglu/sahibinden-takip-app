import 'dart:convert';

import '../parse/parsed.dart';

class ListingStatus {
  static const active = 'active';
  static const removed = 'removed';
}

/// Değişiklik kayıtlarındaki alan adları. Özellikler `attr:KM` gibi, ön ekli saklanır.
class ChangeField {
  static const price = 'price';
  static const title = 'title';
  static const location = 'location';
  static const description = 'description';
  static const photos = 'photos';
  static const status = 'status';
  static const attrPrefix = 'attr:';
}

class Listing {
  Listing({
    required this.id,
    required this.status,
    required this.hasDetail,
    required this.firstSeen,
    required this.lastSeen,
    required this.changeCount,
    required this.attributes,
    this.detailVersion = 1,
    this.url,
    this.title,
    this.summary,
    this.category,
    this.location,
    this.price,
    this.currency,
    this.firstPrice,
    this.prevPrice,
    this.siteFirstPrice,
    this.sitePricesAt,
    this.description,
    this.thumbUrl,
    this.thumbPath,
    this.lastChanged,
  });

  factory Listing.fromMap(Map<String, Object?> m) => Listing(
        id: m['id']! as String,
        url: m['url'] as String?,
        title: m['title'] as String?,
        summary: m['summary'] as String?,
        category: m['category'] as String?,
        location: m['location'] as String?,
        price: m['price'] as int?,
        currency: m['currency'] as String?,
        firstPrice: m['first_price'] as int?,
        prevPrice: m['prev_price'] as int?,
        siteFirstPrice: m['site_first_price'] as int?,
        sitePricesAt: _date(m['site_prices_at']),
        description: m['description'] as String?,
        attributes: decodeAttributes(m['attributes'] as String?),
        thumbUrl: m['thumb_url'] as String?,
        thumbPath: m['thumb_path'] as String?,
        status: m['status']! as String,
        hasDetail: (m['has_detail'] as int? ?? 0) != 0,
        detailVersion: m['detail_version'] as int? ?? 1,
        firstSeen: _date(m['first_seen'])!,
        lastSeen: _date(m['last_seen'])!,
        lastChanged: _date(m['last_changed']),
        changeCount: m['change_count'] as int? ?? 0,
      );

  final String id;
  final String? url;
  final String? title;
  final String? summary;
  final String? category;
  final String? location;
  final int? price;
  final String? currency;
  final int? firstPrice;
  final int? prevPrice;

  /// Sitenin fiyat tarihçesi bizim ilk kaydımızdan eskiye gidiyorsa oradaki
  /// ilk fiyat.
  final int? siteFirstPrice;

  /// Sitenin fiyat tarihçesinin en son alındığı an; hiç alınmadıysa null.
  final DateTime? sitePricesAt;
  final String? description;
  final Map<String, String> attributes;
  final String? thumbUrl;

  /// Veri klasörüne göre göreli yol.
  final String? thumbPath;
  final String status;
  final bool hasDetail;

  /// İlan sayfasını en son okuyan okuyucunun sürümü ([detailParserVersion]).
  final int detailVersion;
  final DateTime firstSeen;
  final DateTime lastSeen;
  final DateTime? lastChanged;
  final int changeCount;

  bool get isRemoved => status == ListingStatus.removed;

  /// Bilinen en eski fiyat: toplam değişim buna göre hesaplanır.
  int? get startPrice => siteFirstPrice ?? firstPrice;
  String get displayTitle => title ?? 'İlan $id';

  /// Marka ve model, örn. "Audi A3 Sportback 30 TDI Sport". Araç değilse null.
  ///
  /// İlan sayfası açılmadıysa özellikler yoktur; o zaman kategori yolundan okunur.
  String? get vehicleName {
    if (attributes['Marka'] == null) {
      final v = vehicleFromCategory(category);
      if (v != null) return vehicleDisplayName(v.brand, v.series, v.model);
    }
    return vehicleDisplayName(attributes['Marka'], attributes['Seri'], attributes['Model']);
  }

  /// Marka ve seri, örn. "Audi A3": aynı modelin ilanları bununla gruplanır.
  /// Araç değilse null.
  ///
  /// Seri, kategori yolunda markadan sonra gelen addan alınır. İlandaki "Seri"
  /// alanı tutarsızdır: bazı ilanlarda hiç yoktur, bazılarında motoru da içerir
  /// ("3008" yerine "3008 1.2 PureTech").
  String? get modelGroup {
    final brand = attributes['Marka'];
    if (brand != null) {
      final path = category?.split(' > ') ?? const <String>[];
      final i = path.indexOf(brand);
      if (i >= 0 && i + 1 < path.length) return '$brand ${path[i + 1]}';
    }
    final fromCategory = brand == null ? vehicleFromCategory(category) : null;
    final name = [brand ?? fromCategory?.brand, attributes['Seri'] ?? fromCategory?.series]
        .whereType<String>()
        .join(' ');
    return name.isEmpty ? null : name;
  }

  /// İlanın türü: kategori yolundan, o yoksa özelliklerden anlaşılır.
  ListingKind get kind {
    if (category != null) return kindOfCategory(category);
    // Kategorisi kaydedilmemiş eski ilanlar.
    if (attributes.containsKey('Emlak Tipi') || attributes.containsKey('Oda Sayısı')) return ListingKind.realEstate;
    return attributes.containsKey('Marka') ? ListingKind.vehicle : ListingKind.other;
  }

  bool get isRealEstate => kind == ListingKind.realEstate;

  // ---- emlak

  /// "Satılık Daire", "Kiralık Dükkan" ...
  String? get propertyType => attributes['Emlak Tipi'] ?? propertyTypeFromCategory(category);

  /// "3+1" gibi.
  String? get rooms => attributes['Oda Sayısı'];

  /// Brüt m²; yoksa arsalardaki "m²" ya da net m².
  int? get squareMeters {
    final text = attributes['m² (Brüt)'] ?? attributes['m²'] ?? attributes['m² (Net)'];
    final digits = text?.replaceAll(RegExp(r'\D'), '') ?? '';
    return digits.isEmpty ? null : int.tryParse(digits);
  }

  int? get pricePerSquareMeter {
    final size = squareMeters;
    return price == null || size == null || size == 0 ? null : (price! / size).round();
  }

  /// İl ve ilçe ("Ankara / Çankaya"): emlak ilanları bununla gruplanır.
  String? get district {
    final parts = location?.split(' / ') ?? const <String>[];
    return parts.isEmpty ? null : parts.take(2).join(' / ');
  }

  Map<String, String> get features => AttributeGroup.of(attributes, AttributeGroup.features);

  // ---- araç

  int? get year => int.tryParse(attributes['Yıl']?.trim() ?? '');

  int? get km {
    final digits = attributes['KM']?.replaceAll(RegExp(r'\D'), '') ?? '';
    return digits.isEmpty ? null : int.tryParse(digits);
  }

  /// Sayfadaki özellik tablosu (donanım gibi liste halindeki bölümler hariç).
  Map<String, String> get plainAttributes => {
        for (final e in attributes.entries)
          if (!AttributeGroup.isGrouped(e.key)) e.key: e.value,
      };

  Map<String, String> get equipment => AttributeGroup.of(attributes, AttributeGroup.equipment);
  Map<String, String> get damage => AttributeGroup.of(attributes, AttributeGroup.damage);
}

class ChangeRecord {
  ChangeRecord({
    required this.listingId,
    required this.at,
    required this.field,
    this.id,
    this.oldValue,
    this.newValue,
  });

  factory ChangeRecord.fromMap(Map<String, Object?> m) => ChangeRecord(
        id: m['id'] as int?,
        listingId: m['listing_id']! as String,
        at: _date(m['at'])!,
        field: m['field']! as String,
        oldValue: m['old_value'] as String?,
        newValue: m['new_value'] as String?,
      );

  final int? id;
  final String listingId;
  final DateTime at;
  final String field;
  final String? oldValue;
  final String? newValue;

  bool get isAttribute => field.startsWith(ChangeField.attrPrefix);
  String get attributeName => field.substring(ChangeField.attrPrefix.length);
}

/// İndirilen fotoğrafın boyutu; site aynı fotoğrafı üç boyutta sunar.
class PhotoQuality {
  static const large = 'large'; // 1600x1200
  static const medium = 'medium'; // 528x396
  static const small = 'small'; // 480x360

  static const _order = [small, medium, large];

  /// [a], [b]'den daha iyi mi? Bilinmeyen (null) en düşük sayılır.
  static bool isBetter(String a, String? b) => _order.indexOf(a) > (b == null ? -1 : _order.indexOf(b));
}

class PhotoRow {
  PhotoRow({
    required this.id,
    required this.listingId,
    required this.key,
    required this.dir,
    required this.position,
    required this.firstSeen,
    this.localPath,
    this.quality,
    this.removedAt,
  });

  factory PhotoRow.fromMap(Map<String, Object?> m) => PhotoRow(
        id: m['id']! as int,
        listingId: m['listing_id']! as String,
        key: m['key']! as String,
        dir: m['dir']! as String,
        localPath: m['local_path'] as String?,
        quality: m['quality'] as String?,
        position: m['position']! as int,
        firstSeen: _date(m['first_seen'])!,
        removedAt: _date(m['removed_at']),
      );

  final int id;
  final String listingId;
  final String key;
  final String dir;

  /// Veri klasörüne göre göreli yol; henüz indirilmediyse null.
  final String? localPath;

  /// İndirilmiş dosyanın boyutu ([PhotoQuality]); indirilmediyse null.
  final String? quality;
  final int position;
  final DateTime firstSeen;

  /// İlandan çıkarıldığı an; hâlâ ilandaysa null.
  final DateTime? removedAt;

  String get largeUrl => '${dir}x16_$key.jpg';
  String get mediumUrl => '${dir}x5_$key.jpg';
  String get smallUrl => '$dir$key.jpg';

  /// En iyiden en kötüye indirme seçenekleri.
  List<(String quality, String url)> get variants => [
        (PhotoQuality.large, largeUrl),
        (PhotoQuality.medium, mediumUrl),
        (PhotoQuality.small, smallUrl),
      ];
}

class SavedSearch {
  SavedSearch({
    required this.id,
    required this.url,
    required this.createdAt,
    this.title,
    this.note,
    this.lastCapturedAt,
    this.lastCount,
    this.listingCount = 0,
  });

  factory SavedSearch.fromMap(Map<String, Object?> m) => SavedSearch(
        id: m['id']! as int,
        url: m['url']! as String,
        title: m['title'] as String?,
        note: m['note'] as String?,
        createdAt: _date(m['created_at'])!,
        lastCapturedAt: _date(m['last_captured_at']),
        lastCount: m['last_count'] as int?,
        listingCount: m['listing_count'] as int? ?? 0,
      );

  final int id;
  final String url;
  final String? title;

  /// Kullanıcının yazdığı açıklama: aramanın ne için olduğu.
  final String? note;
  final DateTime createdAt;
  final DateTime? lastCapturedAt;
  final int? lastCount;

  /// Bu aramadan kaydedilmiş toplam ilan sayısı.
  final int listingCount;

  String get displayTitle => title ?? url;
}

class PricePoint {
  const PricePoint(this.at, this.amount, {this.fromSite = false});

  final DateTime at;
  final int amount;

  /// Sitenin fiyat tarihçesinden alındı: saati değil yalnızca günü bilinir.
  final bool fromSite;
}

/// Uygulamanın kendi fiyat kayıtlarını sitenin fiyat tarihçesiyle birleştirir.
///
/// Site, ilanın favoriye eklendiği günden [siteReadAt] anına kadarki her
/// değişikliği günüyle verir. O aralıktaki kendi kayıtlarımız aynı
/// değişikliklerin daha geç fark edilmiş halleridir; bu yüzden aralıkta site
/// esas alınır, aralığın öncesinde ve sonrasında kendi kayıtlarımız kullanılır.
List<PricePoint> mergePriceHistory(List<PricePoint> own, List<PricePoint> site, DateTime? siteReadAt) {
  if (site.isEmpty) return own;
  final start = site.first.at;
  final end = siteReadAt ?? site.last.at;
  final merged = [
    ...own.where((p) => p.at.isBefore(start)),
    ...site,
    ...own.where((p) => p.at.isAfter(end)),
  ];
  final out = <PricePoint>[];
  for (final p in merged) {
    if (out.isEmpty || out.last.amount != p.amount) out.add(p);
  }
  return out;
}

/// Fiyat değişikliği değerleri "865000 TL" biçiminde saklanır.
String encodePrice(int? amount, String? currency) => amount == null ? '' : '$amount ${currency ?? 'TL'}';

({int amount, String currency})? decodePrice(String? value) {
  if (value == null || value.isEmpty) return null;
  final parts = value.split(' ');
  final amount = int.tryParse(parts.first);
  if (amount == null) return null;
  return (amount: amount, currency: parts.length > 1 ? parts[1] : 'TL');
}

Map<String, String> decodeAttributes(String? json) {
  if (json == null || json.isEmpty) return <String, String>{};
  final decoded = jsonDecode(json);
  if (decoded is! Map) return <String, String>{};
  return decoded.map((k, v) => MapEntry(k.toString(), v.toString()));
}

DateTime? _date(Object? millis) =>
    millis is int ? DateTime.fromMillisecondsSinceEpoch(millis) : null;
