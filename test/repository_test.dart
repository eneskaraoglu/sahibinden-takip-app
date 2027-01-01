import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ilan_takip/data/models.dart';
import 'package:ilan_takip/data/repository.dart';
import 'package:ilan_takip/parse/page_parser.dart';
import 'package:ilan_takip/parse/parsed.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures.dart';

ParsedListing detail({
  String price = '865.000 TL',
  String km = '240.000',
  String? description,
  List<String>? photoKeys,
}) {
  final html = detailHtml(
    price: price,
    km: km,
    description: description ?? '<p>Araç temizdir.</p>',
    photoKeys: photoKeys ?? const ['1234567890aaa', '1234567890bbb', '1234567890ccc'],
  );
  return parsePage(html, detailUrl).detail!;
}

void main() {
  late Database db;
  late Repository repo;
  final t0 = DateTime(2027, 1, 1, 10);
  DateTime day(int n) => t0.add(Duration(days: n));

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(version: schemaVersion, onCreate: createSchema, singleInstance: false),
    );
    repo = Repository(db);
  });

  tearDown(() => db.close());

  test('ilk kayıt değişiklik üretmez', () async {
    final r = await repo.applyCapture(detail(), now: t0);
    expect(r.isNew, isTrue);
    expect(r.changes, isEmpty);

    final l = (await repo.getListing('1234567890'))!;
    expect(l.price, 865000);
    expect(l.firstPrice, 865000);
    expect(l.prevPrice, isNull);
    expect(l.hasDetail, isTrue);
    expect(l.changeCount, 0);
    expect(await repo.photosFor(l.id), hasLength(3));
    expect(await repo.changesFor(l.id), isEmpty);
  });

  test('aynı ilan değişmeden gelirse yalnızca son görülme güncellenir', () async {
    await repo.applyCapture(detail(), now: t0);
    final r = await repo.applyCapture(detail(), now: day(1));
    expect(r.isNew, isFalse);
    expect(r.changes, isEmpty);
    final l = (await repo.getListing('1234567890'))!;
    expect(l.lastSeen, day(1));
    expect(l.lastChanged, isNull);
    expect(await db.query('snapshots'), hasLength(1));
  });

  test('fiyat, km, açıklama ve fotoğraf değişiklikleri kaydedilir', () async {
    await repo.applyCapture(detail(), now: t0);
    final r = await repo.applyCapture(
      detail(
        price: '815.000 TL',
        km: '120.000',
        description: '<p>Araç çok temizdir.</p>',
        photoKeys: const ['1234567890aaa', '1234567890ccc', '1234567890ddd', '1234567890eee'],
      ),
      now: day(3),
    );
    final byField = {for (final c in r.changes) c.field: c};
    expect(byField.keys, containsAll(['price', 'attr:KM', 'description', 'photos']));
    expect(r.changes, hasLength(4));
    expect(r.priceChanged, isTrue);

    expect(decodePrice(byField['price']!.oldValue)!.amount, 865000);
    expect(decodePrice(byField['price']!.newValue)!.amount, 815000);
    expect(byField['attr:KM']!.oldValue, '240.000');
    expect(byField['attr:KM']!.newValue, '120.000');
    expect(byField['description']!.oldValue, 'Araç temizdir.');
    expect(jsonDecode(byField['photos']!.newValue!), ['1234567890ddd', '1234567890eee']);
    expect(jsonDecode(byField['photos']!.oldValue!), ['1234567890bbb']);

    final l = (await repo.getListing('1234567890'))!;
    expect(l.price, 815000);
    expect(l.prevPrice, 865000);
    expect(l.firstPrice, 865000);
    expect(l.lastChanged, day(3));
    expect(l.changeCount, 4);
    expect(l.attributes['KM'], '120.000');

    // Çıkarılan fotoğraf silinmez, işaretlenir.
    final photos = await repo.photosFor(l.id);
    expect(photos, hasLength(5));
    expect(photos.where((p) => p.removedAt != null).map((p) => p.key), ['1234567890bbb']);
    expect(await repo.photosFor(l.id, includeRemoved: false), hasLength(4));

    final history = await repo.priceHistory(l.id);
    expect(history.map((p) => p.amount), [865000, 815000]);
    expect(history.map((p) => p.at), [t0, day(3)]);
    expect(await db.query('snapshots'), hasLength(2));
  });

  test('arama listesinden gelen kayıt yalnızca fiyatı karşılaştırır', () async {
    await repo.applyCapture(detail(), now: t0);
    final searchId = await repo.getOrCreateSearch('https://www.sahibinden.com/skoda-octavia', 'Octavia');
    final items = parsePage(searchHtml, searchUrl).items;
    items.first.price = 800000;

    final results = await repo.applySearchCapture(items, searchId: searchId, now: day(1));
    expect(results, hasLength(3));
    expect(results[0].isNew, isFalse);
    // Konum listede kısa ("Tekirdağ / Çorlu"), özellik ve fotoğraf yok: bunlar değişiklik sayılmaz.
    expect(results[0].changes.map((c) => c.field), ['price']);
    expect(results[1].isNew, isTrue);

    final l = (await repo.getListing('1234567890'))!;
    expect(l.price, 800000);
    expect(l.location, 'Tekirdağ / Çorlu / Önerler Mh.');
    expect(l.description, 'Araç temizdir.');
    expect(l.attributes['KM'], '240.000');
    expect(l.summary, 'Skoda Octavia 1.6 TDI Optimal · 2018 · 240.000 km');
    expect(await repo.photosFor(l.id, includeRemoved: false), hasLength(3));

    final search = (await repo.getSearch(searchId))!;
    expect(search.listingCount, 3);
    expect(search.lastCount, 3);
    expect(search.lastCapturedAt, day(1));
    expect(await repo.listListings(searchId: searchId), hasLength(3));
  });

  test('önce listeden, sonra ilan sayfasından gelen kayıt sahte değişiklik üretmez', () async {
    final searchId = await repo.getOrCreateSearch('https://www.sahibinden.com/skoda-octavia', null);
    await repo.applySearchCapture(parsePage(searchHtml, searchUrl).items, searchId: searchId, now: t0);
    var l = (await repo.getListing('1234567890'))!;
    expect(l.hasDetail, isFalse);
    expect(l.description, isNull);

    final r = await repo.applyCapture(detail(), now: day(1));
    expect(r.isNew, isFalse);
    expect(r.changes, isEmpty);
    l = (await repo.getListing('1234567890'))!;
    expect(l.hasDetail, isTrue);
    expect(l.location, 'Tekirdağ / Çorlu / Önerler Mh.');
    expect(l.attributes, isNotEmpty);
    expect(await repo.photosFor(l.id), hasLength(3));
  });

  test('eksik okunan ilan sayfası veriyi silmez', () async {
    await repo.applyCapture(detail(), now: t0);
    final broken = ParsedListing(id: '1234567890', isDetail: true);
    final r = await repo.applyCapture(broken, now: day(1));
    expect(r.changes, isEmpty);
    final l = (await repo.getListing('1234567890'))!;
    expect(l.price, 865000);
    expect(l.description, isNotNull);
    expect(l.attributes, isNotEmpty);
    expect(await repo.photosFor(l.id, includeRemoved: false), hasLength(3));
  });

  test('sayfa başka dilde gelirse özellikler değişmiş sayılmaz', () async {
    await repo.applyCapture(detail(), now: t0);
    final english = detail()
      ..attributes.clear()
      ..attributes.addAll({'Make': 'Skoda', 'Year': '2018', 'Mileage': '240,000'});
    final r = await repo.applyCapture(english, now: day(1));
    expect(r.changes, isEmpty);
    expect((await repo.getListing('1234567890'))!.attributes['Make'], 'Skoda');
  });

  test('eski kayıttaki "Fiyat" özelliği ve eksik fiyat sahte değişiklik üretmez', () async {
    // İlk sürümün mobil sayfadan kaydettiği hal: fiyat yok, fiyat özelliklerin içinde.
    final legacy = detail()
      ..price = null
      ..description = null
      ..location = null
      ..attributes['Fiyat'] = '865.000 TL';
    await repo.applyCapture(legacy, now: t0);
    expect((await repo.getListing('1234567890'))!.price, isNull);

    final r = await repo.applyCapture(detail(), now: day(1));
    expect(r.changes, isEmpty);
    final l = (await repo.getListing('1234567890'))!;
    expect(l.price, 865000);
    expect(l.firstPrice, 865000);
    expect(l.description, 'Araç temizdir.');
    expect(l.location, 'Tekirdağ / Çorlu / Önerler Mh.');
    expect(l.attributes.containsKey('Fiyat'), isFalse);

    // Sonraki gerçek fiyat değişimi normal biçimde kaydedilir.
    final r2 = await repo.applyCapture(detail(price: '840.000 TL'), now: day(2));
    expect(r2.changes.single.field, 'price');
  });

  test('indirilmemiş ve daha iyisi denenmemiş fotoğraflar indirme listesinde kalır', () async {
    await repo.applyCapture(detail(), now: t0);
    var pending = await repo.photosToDownload('1234567890');
    expect(pending, hasLength(3));
    expect(pending.first.variants.map((v) => v.$2), [
      'https://i0.shbdn.com/photos/65/53/51/x16_1234567890aaa.jpg',
      'https://i0.shbdn.com/photos/65/53/51/x5_1234567890aaa.jpg',
      'https://i0.shbdn.com/photos/65/53/51/1234567890aaa.jpg',
    ]);

    // Büyük: tamam. Orta: büyüğü sitede yok demektir, yeniden denenmez.
    await repo.setPhotoLocalPath(pending[0].id, 'photos/a.jpg', PhotoQuality.large);
    await repo.setPhotoLocalPath(pending[1].id, 'photos/b.jpg', PhotoQuality.medium);
    expect((await repo.photosToDownload('1234567890')).map((p) => p.key), ['1234567890ccc']);

    // Boyutu belirsiz (bağlantı hatasından sonra alınmış) ve küçük olanlar yeniden denenir.
    await repo.setPhotoLocalPath(pending[1].id, 'photos/b.jpg', null);
    await repo.setPhotoLocalPath(pending[2].id, 'photos/c.jpg', PhotoQuality.small);
    pending = await repo.photosToDownload('1234567890');
    expect(pending.map((p) => p.key), ['1234567890bbb', '1234567890ccc']);
    expect(PhotoQuality.isBetter(PhotoQuality.large, pending[0].quality), isTrue);
    expect(PhotoQuality.isBetter(PhotoQuality.medium, pending[1].quality), isTrue);
    expect(PhotoQuality.isBetter(PhotoQuality.small, pending[1].quality), isFalse);
  });

  test('ilk sürümün veritabanı yükseltilir, eski fotoğraflar küçük sayılır', () async {
    final dir = await Directory.systemTemp.createTemp('ilan_takip_test');
    final path = '${dir.path}/eski.db';
    var old = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, v) async {
          await createSchema(db, v);
          // İlk sürümün şeması: sonradan eklenen sütunlar yok.
          await db.execute('ALTER TABLE photos DROP COLUMN quality');
          await db.execute('ALTER TABLE listings DROP COLUMN detail_version');
        },
      ),
    );
    Map<String, Object?> photo(String key, String? local) => {
          'listing_id': '1234567890',
          'key': key,
          'dir': 'https://i0.shbdn.com/photos/65/53/51/',
          'local_path': local,
          'position': 0,
          'first_seen': 0,
        };
    await old.insert('photos', photo('1234567890aaa', 'photos/1234567890/1234567890aaa.jpg'));
    await old.insert('photos', photo('1234567890bbb', null));
    await old.close();

    old = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(version: schemaVersion, onCreate: createSchema, onUpgrade: upgradeSchema),
    );
    final pending = await Repository(old).photosToDownload('1234567890');
    expect({for (final p in pending) p.key: p.quality}, {
      '1234567890aaa': PhotoQuality.small,
      '1234567890bbb': null,
    });
    final columns = await old.rawQuery('PRAGMA table_info(listings)');
    expect(columns.map((c) => c['name']), contains('detail_version'));
    await old.close();
    await dir.delete(recursive: true);
  });

  test('eski okuyucuyla kaydedilmiş ilanda donanım ve boya bilgisinin ilk gelişi değişiklik sayılmaz', () async {
    ParsedListing mobile({String? damage, String? safety}) => parsePage(
          damage == null && safety == null
              ? mobileDetailHtml
              : mobileDetail(
                  damage: damage ?? paintedDamage,
                  safety: safety ?? 'ABS, ESP / VSA, Hava Yastığı (Sürücü), Isofix',
                ),
          detailUrl,
        ).detail!;

    // Eski sürümün kaydı: bu bölümler hiç okunmamış.
    final legacy = mobile()..attributes.removeWhere((k, _) => AttributeGroup.isGrouped(k));
    await repo.applyCapture(legacy, now: t0);
    await db.update('listings', {'detail_version': 1});

    final first = await repo.applyCapture(mobile(), now: day(1));
    expect(first.changes, isEmpty);
    final l = (await repo.getListing('1234567890'))!;
    expect(l.detailVersion, detailParserVersion);
    expect(l.equipment.keys, ['Güvenlik', 'Multimedya']);
    expect(l.damage.keys, ['Orijinal']);
    expect(l.plainAttributes.keys, isNot(contains(startsWith('Donanım'))));

    // Bundan sonraki gerçek değişiklikler kaydedilir.
    final second = await repo.applyCapture(
      mobile(damage: paintedDamage, safety: 'ABS, ESP / VSA, Isofix, Şerit Takip Sistemi'),
      now: day(2),
    );
    expect(second.changes.map((c) => c.field).toSet(), {
      'attr:Donanım · Güvenlik',
      'attr:Boya/Değişen · Orijinal',
      'attr:Boya/Değişen · Boyalı',
      'attr:Boya/Değişen · Değişen',
    });
    final painted = second.changes.firstWhere((c) => c.field == 'attr:Boya/Değişen · Boyalı');
    expect(painted.oldValue, isNull);
    expect(painted.newValue, 'Kaput, Sol Ön Çamurluk');
  });

  test('marka, km ve yıla göre sıralar; değeri bilinmeyenler sona kalır', () async {
    Future<void> add(String id, String brand, String model, String year, String km, int dayNo) async {
      final p = ParsedListing(
        id: id,
        isDetail: true,
        title: 'İlan $id',
        price: 100,
        attributes: {'Marka': brand, 'Seri': model, 'Model': model, 'Yıl': year, 'KM': km},
      );
      await repo.applyCapture(p, now: day(dayNo));
    }

    await add('1000000001', 'Skoda', 'Octavia', '2018', '240.000', 1);
    await add('1000000002', 'Audi', 'A3 Sportback', '2019', '115.777', 2);
    await add('1000000003', 'Çelik', 'Araba', '2021', '9.500', 3);
    await add('1000000004', 'Audi', 'A1', '2019', '80.000', 4);
    // Yalnızca arama listesinden gelen ilan: yıl ve km bilinmiyor.
    await repo.applyCapture(ParsedListing(id: '1000000005', isDetail: false, price: 50), now: day(5));

    Future<List<String>> ids(ListingSort sort) async =>
        [for (final l in await repo.listListings(sort: sort)) l.id.substring(9)];

    expect(await ids(ListingSort.recent), ['5', '4', '3', '2', '1']);
    expect(await ids(ListingSort.brandModel), ['4', '2', '3', '1', '5']);
    expect(await ids(ListingSort.kmAsc), ['3', '4', '2', '1', '5']);
    expect(await ids(ListingSort.kmDesc), ['1', '2', '4', '3', '5']);
    expect(await ids(ListingSort.yearDesc), ['3', '4', '2', '1', '5']);
    expect(await ids(ListingSort.yearAsc), ['1', '4', '2', '3', '5']);

    final audi = (await repo.getListing('1000000002'))!;
    expect(audi.vehicleName, 'Audi A3 Sportback');
    expect(audi.year, 2019);
    expect(audi.km, 115777);
  });

  test('kaldırıldı işaretlenir, yeniden görülürse aktife döner', () async {
    await repo.applyCapture(detail(), now: t0);
    expect(await repo.markRemoved('1234567890', now: day(2)), isTrue);
    expect(await repo.markRemoved('1234567890', now: day(3)), isFalse);
    expect(await repo.markRemoved('0000000000'), isFalse);
    expect((await repo.getListing('1234567890'))!.isRemoved, isTrue);
    expect(await repo.listListings(filter: ListingFilter.removed), hasLength(1));

    final r = await repo.applyCapture(detail(), now: day(5));
    expect(r.changes.single.field, 'status');
    expect((await repo.getListing('1234567890'))!.isRemoved, isFalse);
    expect(await repo.changesFor('1234567890'), hasLength(2));
  });

  test('filtreler ve Türkçe arama', () async {
    await repo.applyCapture(detail(), now: t0);
    await repo.applyCapture(detail(price: '800.000 TL'), now: day(1));
    final searchId = await repo.getOrCreateSearch('https://www.sahibinden.com/skoda-octavia', null);
    await repo.applySearchCapture(parsePage(searchHtml, searchUrl).items.sublist(1), searchId: searchId, now: day(2));

    expect(await repo.listListings(), hasLength(3));
    expect((await repo.listListings(filter: ListingFilter.priceChanged)).single.id, '1234567890');
    expect((await repo.listListings(query: 'ikinci ilan')).single.id, '1234567891');
    expect((await repo.listListings(query: 'KADIKÖY')).single.id, '1234567891');
    expect(await repo.listListings(query: 'yok böyle bir şey'), isEmpty);
  });

  test('ilan silinince tüm kayıtları gider, arama silinince ilanlar kalır', () async {
    final searchId = await repo.getOrCreateSearch('https://www.sahibinden.com/skoda-octavia', null);
    await repo.applySearchCapture(parsePage(searchHtml, searchUrl).items, searchId: searchId, now: t0);
    await repo.applyCapture(detail(price: '700.000 TL'), now: day(1));

    await repo.deleteListing('1234567890');
    expect(await repo.getListing('1234567890'), isNull);
    for (final table in ['snapshots', 'changes', 'photos', 'search_listings']) {
      expect(await db.query(table, where: 'listing_id = ?', whereArgs: ['1234567890']), isEmpty);
    }

    await repo.deleteSearch(searchId);
    expect(await repo.listSearches(), isEmpty);
    expect(await repo.listListings(), hasLength(2));
  });
}
