import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../parse/parsed.dart';
import 'models.dart';

const schemaVersion = 3;

/// Eski sürümle oluşturulmuş veritabanını günceller (yedekten geri yüklenenler dahil).
Future<void> upgradeSchema(Database db, int oldVersion, int newVersion) async {
  if (oldVersion < 2) {
    // İlk sürüm fotoğrafların en küçük boyutunu indiriyordu; büyükleri
    // sonradan indirilebilsin diye mevcut dosyalar "küçük" olarak işaretlenir.
    await db.execute('ALTER TABLE photos ADD COLUMN quality TEXT');
    await db.execute("UPDATE photos SET quality = 'small' WHERE local_path IS NOT NULL");
  }
  if (oldVersion < 3) {
    // Mevcut ilanlar, donanım ve boya/değişen bölümlerini okumayan ilk okuyucuyla kaydedildi.
    await db.execute('ALTER TABLE listings ADD COLUMN detail_version INTEGER NOT NULL DEFAULT 1');
  }
}

Future<void> createSchema(Database db, int version) async {
  await db.execute('''
    CREATE TABLE listings(
      id TEXT PRIMARY KEY,
      url TEXT,
      title TEXT,
      summary TEXT,
      category TEXT,
      location TEXT,
      price INTEGER,
      currency TEXT,
      first_price INTEGER,
      prev_price INTEGER,
      description TEXT,
      attributes TEXT,
      thumb_url TEXT,
      thumb_path TEXT,
      status TEXT NOT NULL DEFAULT 'active',
      has_detail INTEGER NOT NULL DEFAULT 0,
      detail_version INTEGER NOT NULL DEFAULT 1,
      first_seen INTEGER NOT NULL,
      last_seen INTEGER NOT NULL,
      last_changed INTEGER,
      change_count INTEGER NOT NULL DEFAULT 0
    )''');
  await db.execute('''
    CREATE TABLE snapshots(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      listing_id TEXT NOT NULL,
      at INTEGER NOT NULL,
      source TEXT NOT NULL,
      price INTEGER,
      currency TEXT,
      title TEXT,
      location TEXT,
      description TEXT,
      attributes TEXT,
      photos TEXT,
      raw_path TEXT
    )''');
  await db.execute('''
    CREATE TABLE changes(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      listing_id TEXT NOT NULL,
      at INTEGER NOT NULL,
      field TEXT NOT NULL,
      old_value TEXT,
      new_value TEXT
    )''');
  await db.execute('''
    CREATE TABLE photos(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      listing_id TEXT NOT NULL,
      key TEXT NOT NULL,
      dir TEXT NOT NULL,
      local_path TEXT,
      quality TEXT,
      position INTEGER NOT NULL,
      first_seen INTEGER NOT NULL,
      removed_at INTEGER,
      UNIQUE(listing_id, key)
    )''');
  await db.execute('''
    CREATE TABLE searches(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      url TEXT NOT NULL UNIQUE,
      title TEXT,
      created_at INTEGER NOT NULL,
      last_captured_at INTEGER,
      last_count INTEGER
    )''');
  await db.execute('''
    CREATE TABLE search_listings(
      search_id INTEGER NOT NULL,
      listing_id TEXT NOT NULL,
      last_seen_at INTEGER NOT NULL,
      PRIMARY KEY(search_id, listing_id)
    )''');
  await db.execute('CREATE INDEX idx_snapshots_listing ON snapshots(listing_id, at)');
  await db.execute('CREATE INDEX idx_changes_listing ON changes(listing_id, at)');
  await db.execute('CREATE INDEX idx_photos_listing ON photos(listing_id, position)');
}

enum ListingFilter { all, priceChanged, removed }

enum ListingSort {
  recent('Son değişen'),
  brandModel('Marka / model (A → Z)'),
  kmAsc('KM (düşükten yükseğe)'),
  kmDesc('KM (yüksekten düşüğe)'),
  yearDesc('Yıl (yeniden eskiye)'),
  yearAsc('Yıl (eskiden yeniye)');

  const ListingSort(this.label);

  final String label;
}

class CaptureResult {
  CaptureResult({
    required this.listingId,
    required this.isNew,
    required this.changes,
    required this.snapshotWritten,
  });

  final String listingId;
  final bool isNew;
  final List<ChangeRecord> changes;

  /// Bu kayıt için anlık kayıt (ve varsa ham sayfa yolu) saklandı mı?
  final bool snapshotWritten;

  bool get priceChanged => changes.any((c) => c.field == ChangeField.price);
}

class Repository {
  Repository(this.db, {ValueNotifier<int>? revision}) : revision = revision ?? ValueNotifier<int>(0);

  final Database db;

  /// Veri her değiştiğinde artar; ekranlar bunu dinleyip yeniden yükler.
  final ValueNotifier<int> revision;

  void _bump() => revision.value++;

  // ------------------------------------------------------------ kayıt

  /// Okunan bir ilanı kaydeder; ilan zaten varsa öncekiyle karşılaştırıp
  /// farkları değişiklik olarak yazar.
  ///
  /// Arama listesinden gelen kayıtlar yalnızca fiyat ve başlığı karşılaştırır.
  /// Konum, açıklama, özellikler ve fotoğraflar yalnızca iki ilan sayfası
  /// kaydı arasında karşılaştırılır; böylece listedeki kısaltılmış bilgi sahte
  /// değişiklik üretmez. Boş okunan alanlar da değişiklik sayılmaz.
  Future<CaptureResult> applyCapture(
    ParsedListing p, {
    DateTime? now,
    int? searchId,
    String? rawPath,
  }) async {
    final at = now ?? DateTime.now();
    final result = await db.transaction((txn) => _apply(txn, p, at, searchId, rawPath));
    _bump();
    return result;
  }

  /// Bir arama sayfasındaki tüm ilanları tek işlemde kaydeder.
  Future<List<CaptureResult>> applySearchCapture(
    List<ParsedListing> items, {
    required int searchId,
    DateTime? now,
  }) async {
    final at = now ?? DateTime.now();
    final results = await db.transaction((txn) async {
      final out = <CaptureResult>[];
      for (final p in items) {
        out.add(await _apply(txn, p, at, searchId, null));
      }
      await txn.update(
        'searches',
        {'last_captured_at': at.millisecondsSinceEpoch, 'last_count': items.length},
        where: 'id = ?',
        whereArgs: [searchId],
      );
      return out;
    });
    _bump();
    return results;
  }

  Future<CaptureResult> _apply(
    Transaction txn,
    ParsedListing p,
    DateTime at,
    int? searchId,
    String? rawPath,
  ) async {
    final ms = at.millisecondsSinceEpoch;
    final rows = await txn.query('listings', where: 'id = ?', whereArgs: [p.id]);
    final changes = <ChangeRecord>[];
    final isNew = rows.isEmpty;
    var writeSnapshot = false;

    void change(String field, String? oldValue, String? newValue) {
      changes.add(ChangeRecord(listingId: p.id, at: at, field: field, oldValue: oldValue, newValue: newValue));
    }

    if (isNew) {
      await txn.insert('listings', {
        'id': p.id,
        'url': p.url,
        'title': p.title,
        'summary': p.summary,
        'category': p.category,
        'location': p.location,
        'price': p.price,
        'currency': p.price == null ? null : (p.currency ?? 'TL'),
        'first_price': p.price,
        'description': p.isDetail ? p.description : null,
        'attributes': p.isDetail && p.attributes.isNotEmpty ? jsonEncode(p.attributes) : null,
        'thumb_url': p.thumbUrl,
        'status': ListingStatus.active,
        'has_detail': p.isDetail ? 1 : 0,
        'detail_version': detailParserVersion,
        'first_seen': ms,
        'last_seen': ms,
      });
      if (p.isDetail) await _syncPhotos(txn, p, at, silent: true);
      writeSnapshot = true;
    } else {
      final old = Listing.fromMap(rows.first);
      final update = <String, Object?>{'last_seen': ms};

      if (old.isRemoved) {
        change(ChangeField.status, ListingStatus.removed, ListingStatus.active);
        update['status'] = ListingStatus.active;
      }

      if (p.price != null) {
        final currency = p.currency ?? old.currency ?? 'TL';
        if (old.price == null) {
          update['price'] = p.price;
          update['currency'] = currency;
          if (old.firstPrice == null) update['first_price'] = p.price;
        } else if (p.price != old.price || currency != (old.currency ?? 'TL')) {
          change(ChangeField.price, encodePrice(old.price, old.currency), encodePrice(p.price, currency));
          update['price'] = p.price;
          update['currency'] = currency;
          update['prev_price'] = old.price;
        }
      }

      if (p.title != null) {
        if (old.title == null) {
          update['title'] = p.title;
        } else if (!_sameTitle(old.title!, p.title!, lenient: !p.isDetail)) {
          change(ChangeField.title, old.title, p.title);
          update['title'] = p.title;
        }
      }

      if (p.url != null && p.url != old.url && (p.isDetail || old.url == null)) update['url'] = p.url;
      if (p.summary != null && (p.isDetail || !old.hasDetail)) update['summary'] = p.summary;
      if (p.category != null) update['category'] = p.category;
      if (p.thumbUrl != null && old.thumbUrl == null) update['thumb_url'] = p.thumbUrl;
      if (p.location != null && old.location == null) update['location'] = p.location;

      if (p.isDetail) {
        final firstDetail = !old.hasDetail;
        update['has_detail'] = 1;
        update['detail_version'] = detailParserVersion;
        if (firstDetail) writeSnapshot = true;

        if (p.location != null && old.location != null && p.location != old.location) {
          if (!firstDetail) change(ChangeField.location, old.location, p.location);
          update['location'] = p.location;
        }

        if (p.description != null && p.description != old.description) {
          if (old.description != null) change(ChangeField.description, old.description, p.description);
          update['description'] = p.description;
        }

        if (p.attributes.isNotEmpty) {
          // Hiç ortak özellik adı yoksa ilan değişmemiş, sayfanın dili ya da düzeni
          // değişmiştir (örn. Türkçe yerine İngilizce sayfa): değişiklik sayılmaz.
          final comparable = old.attributes.keys.any(p.attributes.containsKey);
          if (comparable) {
            // İlk sürüm mobil sayfadaki fiyatı "Fiyat" özelliği olarak kaydediyordu;
            // fiyat artık ayrı izlendiği için o eski satır karşılaştırmaya girmez.
            final keys = <String>{...old.attributes.keys, ...p.attributes.keys}..remove('Fiyat');
            // Eski okuyucunun hiç okumadığı bölümlerin ilk kez gelmesi değişiklik değildir.
            final unread = AttributeGroup.introducedAfter(old.detailVersion);
            for (final k in keys) {
              if (unread.any(k.startsWith)) continue;
              final a = old.attributes[k];
              final b = p.attributes[k];
              if (a != b) change('${ChangeField.attrPrefix}$k', a, b);
            }
          }
          update['attributes'] = jsonEncode(p.attributes);
        }

        if (p.photos.isNotEmpty) {
          changes.addAll(await _syncPhotos(txn, p, at, silent: firstDetail));
        }
      }

      if (changes.isNotEmpty) {
        update['last_changed'] = ms;
        update['change_count'] = old.changeCount + changes.length;
        writeSnapshot = true;
        for (final c in changes) {
          await txn.insert('changes', {
            'listing_id': c.listingId,
            'at': ms,
            'field': c.field,
            'old_value': c.oldValue,
            'new_value': c.newValue,
          });
        }
      }
      await txn.update('listings', update, where: 'id = ?', whereArgs: [p.id]);
    }

    if (writeSnapshot) await _insertSnapshot(txn, p.id, at, p.isDetail ? 'detail' : 'search', rawPath);

    if (searchId != null) {
      await txn.insert(
        'search_listings',
        {'search_id': searchId, 'listing_id': p.id, 'last_seen_at': ms},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    return CaptureResult(listingId: p.id, isNew: isNew, changes: changes, snapshotWritten: writeSnapshot);
  }

  /// Fotoğraf listesini eşitler; eklenen/çıkarılan varsa tek bir değişiklik döner.
  Future<List<ChangeRecord>> _syncPhotos(
    Transaction txn,
    ParsedListing p,
    DateTime at, {
    required bool silent,
  }) async {
    final ms = at.millisecondsSinceEpoch;
    final existing = (await txn.query('photos', where: 'listing_id = ?', whereArgs: [p.id]))
        .map(PhotoRow.fromMap)
        .toList();
    final byKey = {for (final r in existing) r.key: r};
    final added = <String>[];
    final removed = <String>[];

    for (var i = 0; i < p.photos.length; i++) {
      final ph = p.photos[i];
      final row = byKey[ph.key];
      if (row == null) {
        await txn.insert('photos', {
          'listing_id': p.id,
          'key': ph.key,
          'dir': ph.dir,
          'position': i,
          'first_seen': ms,
        });
        added.add(ph.key);
      } else if (row.removedAt != null || row.position != i) {
        if (row.removedAt != null) added.add(ph.key);
        await txn.update('photos', {'removed_at': null, 'position': i}, where: 'id = ?', whereArgs: [row.id]);
      }
    }

    final current = p.photos.map((e) => e.key).toSet();
    for (final row in existing) {
      if (row.removedAt == null && !current.contains(row.key)) {
        await txn.update('photos', {'removed_at': ms}, where: 'id = ?', whereArgs: [row.id]);
        removed.add(row.key);
      }
    }

    if (silent || existing.isEmpty || (added.isEmpty && removed.isEmpty)) return const [];
    return [
      ChangeRecord(
        listingId: p.id,
        at: at,
        field: ChangeField.photos,
        oldValue: jsonEncode(removed),
        newValue: jsonEncode(added),
      ),
    ];
  }

  Future<void> _insertSnapshot(Transaction txn, String id, DateTime at, String source, String? rawPath) async {
    final row = (await txn.query('listings', where: 'id = ?', whereArgs: [id])).first;
    final photos = await txn.query(
      'photos',
      columns: ['key'],
      where: 'listing_id = ? AND removed_at IS NULL',
      whereArgs: [id],
      orderBy: 'position',
    );
    await txn.insert('snapshots', {
      'listing_id': id,
      'at': at.millisecondsSinceEpoch,
      'source': source,
      'price': row['price'],
      'currency': row['currency'],
      'title': row['title'],
      'location': row['location'],
      'description': row['description'],
      'attributes': row['attributes'],
      'photos': jsonEncode([for (final r in photos) r['key']]),
      'raw_path': rawPath,
    });
  }

  Future<bool> setStatus(String id, String status, {DateTime? now}) async {
    final at = now ?? DateTime.now();
    final changed = await db.transaction((txn) async {
      final rows = await txn.query('listings', where: 'id = ?', whereArgs: [id]);
      if (rows.isEmpty) return false;
      final old = Listing.fromMap(rows.first);
      if (old.status == status) return false;
      final ms = at.millisecondsSinceEpoch;
      await txn.insert('changes', {
        'listing_id': id,
        'at': ms,
        'field': ChangeField.status,
        'old_value': old.status,
        'new_value': status,
      });
      await txn.update(
        'listings',
        {'status': status, 'last_changed': ms, 'change_count': old.changeCount + 1},
        where: 'id = ?',
        whereArgs: [id],
      );
      return true;
    });
    if (changed) _bump();
    return changed;
  }

  Future<bool> markRemoved(String id, {DateTime? now}) => setStatus(id, ListingStatus.removed, now: now);

  Future<void> deleteListing(String id) async {
    await db.transaction((txn) async {
      for (final table in const ['snapshots', 'changes', 'photos', 'search_listings']) {
        await txn.delete(table, where: 'listing_id = ?', whereArgs: [id]);
      }
      await txn.delete('listings', where: 'id = ?', whereArgs: [id]);
    });
    _bump();
  }

  // ------------------------------------------------------------ sorgular

  Future<Listing?> getListing(String id) async {
    final rows = await db.query('listings', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : Listing.fromMap(rows.first);
  }

  Future<List<Listing>> listListings({
    ListingFilter filter = ListingFilter.all,
    ListingSort sort = ListingSort.recent,
    String query = '',
    int? searchId,
  }) async {
    final where = <String>[];
    final args = <Object?>[];
    var from = 'listings l';
    if (searchId != null) {
      from += ' JOIN search_listings sl ON sl.listing_id = l.id AND sl.search_id = ?';
      args.add(searchId);
    }
    switch (filter) {
      case ListingFilter.all:
        break;
      case ListingFilter.priceChanged:
        where.add('l.prev_price IS NOT NULL');
      case ListingFilter.removed:
        where.add("l.status = '${ListingStatus.removed}'");
    }
    final sql = 'SELECT l.* FROM $from'
        '${where.isEmpty ? '' : ' WHERE ${where.join(' AND ')}'}'
        ' ORDER BY COALESCE(l.last_changed, l.first_seen) DESC, l.id DESC';
    final all = (await db.rawQuery(sql, args)).map(Listing.fromMap).toList();
    sortListings(all, sort);
    final needle = foldForSearch(query.trim());
    if (needle.isEmpty) return all;
    return all.where((l) {
      final hay = foldForSearch('${l.title ?? ''} ${l.summary ?? ''} ${l.location ?? ''} ${l.id}');
      return hay.contains(needle);
    }).toList();
  }

  Future<List<ChangeRecord>> changesFor(String id) async {
    final rows = await db.query('changes', where: 'listing_id = ?', whereArgs: [id], orderBy: 'at DESC, id DESC');
    return rows.map(ChangeRecord.fromMap).toList();
  }

  /// [includeRemoved] true ise ilandan çıkarılmış fotoğraflar da sona eklenir.
  Future<List<PhotoRow>> photosFor(String id, {bool includeRemoved = true}) async {
    final rows = await db.query(
      'photos',
      where: includeRemoved ? 'listing_id = ?' : 'listing_id = ? AND removed_at IS NULL',
      whereArgs: [id],
      orderBy: 'removed_at IS NOT NULL, position',
    );
    return rows.map(PhotoRow.fromMap).toList();
  }

  /// İndirilmemiş ya da daha iyisi henüz denenmemiş fotoğraflar. Orta boyutta
  /// kayıtlı olanlar listeye girmez: o kayıt, büyük boyutun sitede olmadığı
  /// görüldükten sonra yapılır.
  Future<List<PhotoRow>> photosToDownload(String id) async {
    final rows = await db.query(
      'photos',
      where: 'listing_id = ? AND removed_at IS NULL AND '
          "(local_path IS NULL OR quality IS NULL OR quality = '${PhotoQuality.small}')",
      whereArgs: [id],
      orderBy: 'position',
    );
    return rows.map(PhotoRow.fromMap).toList();
  }

  /// [quality] null ise dosya kayıtlıdır ama daha iyisi sonra yeniden denenir.
  Future<void> setPhotoLocalPath(int photoId, String relativePath, String? quality) async {
    await db.update(
      'photos',
      {'local_path': relativePath, 'quality': quality},
      where: 'id = ?',
      whereArgs: [photoId],
    );
    _bump();
  }

  Future<void> setThumbPath(String listingId, String relativePath) async {
    await db.update('listings', {'thumb_path': relativePath}, where: 'id = ?', whereArgs: [listingId]);
    _bump();
  }

  Future<List<Listing>> listingsMissingThumb(Iterable<String> ids) async {
    final out = <Listing>[];
    for (final id in ids) {
      final l = await getListing(id);
      if (l != null && l.thumbPath == null && l.thumbUrl != null) out.add(l);
    }
    return out;
  }

  /// Grafikte gösterilecek fiyat noktaları: ilk görülen fiyat ve her değişiklik.
  Future<List<PricePoint>> priceHistory(String id) async {
    final listing = await getListing(id);
    if (listing == null) return const [];
    final points = <PricePoint>[];
    if (listing.firstPrice != null) points.add(PricePoint(listing.firstSeen, listing.firstPrice!));
    final rows = await db.query(
      'changes',
      where: 'listing_id = ? AND field = ?',
      whereArgs: [id, ChangeField.price],
      orderBy: 'at, id',
    );
    for (final r in rows.map(ChangeRecord.fromMap)) {
      final p = decodePrice(r.newValue);
      if (p != null) points.add(PricePoint(r.at, p.amount));
    }
    return points;
  }

  // ------------------------------------------------------------ aramalar

  Future<int> getOrCreateSearch(String normalizedUrl, String? title, {DateTime? now}) async {
    final rows = await db.query('searches', where: 'url = ?', whereArgs: [normalizedUrl]);
    if (rows.isNotEmpty) return rows.first['id']! as int;
    final id = await db.insert('searches', {
      'url': normalizedUrl,
      'title': title,
      'created_at': (now ?? DateTime.now()).millisecondsSinceEpoch,
    });
    _bump();
    return id;
  }

  Future<SavedSearch?> getSearch(int id) async {
    final rows = await db.rawQuery(_searchSql('WHERE s.id = ?'), [id]);
    return rows.isEmpty ? null : SavedSearch.fromMap(rows.first);
  }

  Future<List<SavedSearch>> listSearches() async {
    final rows = await db.rawQuery(_searchSql('ORDER BY COALESCE(s.last_captured_at, s.created_at) DESC'));
    return rows.map(SavedSearch.fromMap).toList();
  }

  String _searchSql(String tail) => 'SELECT s.*, '
      '(SELECT COUNT(*) FROM search_listings sl WHERE sl.search_id = s.id) AS listing_count '
      'FROM searches s $tail';

  Future<void> renameSearch(int id, String title) async {
    await db.update('searches', {'title': title}, where: 'id = ?', whereArgs: [id]);
    _bump();
  }

  /// Aramayı siler; aramadan kaydedilmiş ilanlar takipte kalır.
  Future<void> deleteSearch(int id) async {
    await db.transaction((txn) async {
      await txn.delete('search_listings', where: 'search_id = ?', whereArgs: [id]);
      await txn.delete('searches', where: 'id = ?', whereArgs: [id]);
    });
    _bump();
  }
}

/// Listeyi yerinde sıralar. Sıralama değeri bilinmeyen ilanlar (örn. yalnızca
/// arama listesinden kaydedilmiş, yılı ve km'si okunmamış olanlar) sona kalır;
/// eşit olanlar "son değişen" sırasını korur.
void sortListings(List<Listing> items, ListingSort sort) {
  if (sort == ListingSort.recent) return; // sorgu zaten bu sırada döner

  int byNumber(int? a, int? b, {required bool ascending}) {
    if (a == null || b == null) return a == null ? (b == null ? 0 : 1) : -1;
    return ascending ? a.compareTo(b) : b.compareTo(a);
  }

  String? nameKey(Listing l) {
    final name = l.vehicleName ?? l.summary;
    return name == null ? null : foldForSort(name);
  }

  final order = {for (var i = 0; i < items.length; i++) items[i].id: i};
  items.sort((a, b) {
    final int c;
    switch (sort) {
      case ListingSort.recent:
        c = 0;
      case ListingSort.brandModel:
        final x = nameKey(a);
        final y = nameKey(b);
        c = (x == null || y == null) ? (x == null ? (y == null ? 0 : 1) : -1) : x.compareTo(y);
      case ListingSort.kmAsc:
        c = byNumber(a.km, b.km, ascending: true);
      case ListingSort.kmDesc:
        c = byNumber(a.km, b.km, ascending: false);
      case ListingSort.yearAsc:
        c = byNumber(a.year, b.year, ascending: true);
      case ListingSort.yearDesc:
        c = byNumber(a.year, b.year, ascending: false);
    }
    return c != 0 ? c : order[a.id]!.compareTo(order[b.id]!);
  });
}

/// Arama listeleri uzun başlıkları kısaltabildiği için, listeden gelen başlık
/// ötekinin başlangıcıysa aynı sayılır.
bool _sameTitle(String a, String b, {required bool lenient}) {
  String norm(String s) => foldForSearch(s.replaceAll(RegExp(r'(\.\.\.|…)$'), '').trim());
  final x = norm(a);
  final y = norm(b);
  if (x == y) return true;
  if (!lenient || x.isEmpty || y.isEmpty) return false;
  return x.startsWith(y) || y.startsWith(x);
}

/// Alfabetik sıralama anahtarı: Türkçe harfler en yakın Latin harfinin yanına düşer.
String foldForSort(String s) => foldForSearch(s)
    .replaceAll('ç', 'c')
    .replaceAll('ğ', 'g')
    .replaceAll('ö', 'o')
    .replaceAll('ş', 's')
    .replaceAll('ü', 'u');

/// Türkçe harfleri de kapsayan, büyük/küçük harfe duyarsız karşılaştırma için.
String foldForSearch(String s) => s
    .replaceAll('İ', 'i')
    .replaceAll('I', 'i')
    .replaceAll('ı', 'i')
    .toLowerCase()
    .replaceAll(RegExp(r'\s+'), ' ');
