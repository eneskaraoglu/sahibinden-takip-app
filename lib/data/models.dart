import 'dart:convert';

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
    this.url,
    this.title,
    this.summary,
    this.category,
    this.location,
    this.price,
    this.currency,
    this.firstPrice,
    this.prevPrice,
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
        description: m['description'] as String?,
        attributes: decodeAttributes(m['attributes'] as String?),
        thumbUrl: m['thumb_url'] as String?,
        thumbPath: m['thumb_path'] as String?,
        status: m['status']! as String,
        hasDetail: (m['has_detail'] as int? ?? 0) != 0,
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
  final String? description;
  final Map<String, String> attributes;
  final String? thumbUrl;

  /// Veri klasörüne göre göreli yol.
  final String? thumbPath;
  final String status;
  final bool hasDetail;
  final DateTime firstSeen;
  final DateTime lastSeen;
  final DateTime? lastChanged;
  final int changeCount;

  bool get isRemoved => status == ListingStatus.removed;
  String get displayTitle => title ?? 'İlan $id';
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

class PhotoRow {
  PhotoRow({
    required this.id,
    required this.listingId,
    required this.key,
    required this.dir,
    required this.position,
    required this.firstSeen,
    this.localPath,
    this.removedAt,
  });

  factory PhotoRow.fromMap(Map<String, Object?> m) => PhotoRow(
        id: m['id']! as int,
        listingId: m['listing_id']! as String,
        key: m['key']! as String,
        dir: m['dir']! as String,
        localPath: m['local_path'] as String?,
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
  final int position;
  final DateTime firstSeen;

  /// İlandan çıkarıldığı an; hâlâ ilandaysa null.
  final DateTime? removedAt;

  String get fullUrl => '$dir$key.jpg';
  String get mediumUrl => '${dir}x5_$key.jpg';
}

class SavedSearch {
  SavedSearch({
    required this.id,
    required this.url,
    required this.createdAt,
    this.title,
    this.lastCapturedAt,
    this.lastCount,
    this.listingCount = 0,
  });

  factory SavedSearch.fromMap(Map<String, Object?> m) => SavedSearch(
        id: m['id']! as int,
        url: m['url']! as String,
        title: m['title'] as String?,
        createdAt: _date(m['created_at'])!,
        lastCapturedAt: _date(m['last_captured_at']),
        lastCount: m['last_count'] as int?,
        listingCount: m['listing_count'] as int? ?? 0,
      );

  final int id;
  final String url;
  final String? title;
  final DateTime createdAt;
  final DateTime? lastCapturedAt;
  final int? lastCount;

  /// Bu aramadan kaydedilmiş toplam ilan sayısı.
  final int listingCount;

  String get displayTitle => title ?? url;
}

class PricePoint {
  const PricePoint(this.at, this.amount);

  final DateTime at;
  final int amount;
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
