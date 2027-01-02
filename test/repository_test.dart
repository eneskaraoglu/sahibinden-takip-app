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
          await db.execute('ALTER TABLE listings DROP COLUMN site_prices_at');
          await db.execute('ALTER TABLE listings DROP COLUMN site_first_price');
          await db.execute('DROP TABLE site_prices');
          await db.execute('ALTER TABLE searches DROP COLUMN note');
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
    expect(columns.map((c) => c['name']), containsAll(['detail_version', 'site_prices_at', 'site_first_price']));
    expect(await old.query('site_prices'), isEmpty);
    final searchColumns = await old.rawQuery('PRAGMA table_info(searches)');
    expect(searchColumns.map((c) => c['name']), contains('note'));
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

  test('marka ve seriye göre gruplar, fiyat aralığını ve ortalamayı verir', () async {
    Future<void> add(String id, String? brand, String? series, int? price, {String currency = 'TL'}) async {
      await repo.applyCapture(
        ParsedListing(
          id: id,
          isDetail: brand != null,
          title: 'İlan $id',
          price: price,
          currency: currency,
          attributes: brand == null ? null : {'Marka': brand, 'Seri': ?series, 'Model': '1.5'},
        ),
        now: day(int.parse(id.substring(9))),
      );
    }

    await add('1000000001', 'Suzuki', 'S-Cross', 1675000);
    await add('1000000002', 'Suzuki', 'S-Cross', 1285000);
    await add('1000000003', 'Suzuki', 'S-Cross', 1520000);
    await add('1000000004', 'Audi', 'A3', 1795000);
    await add('1000000005', 'Çelik', null, null);
    await add('1000000006', null, null, 900000); // arama listesinden, markası bilinmiyor
    await add('1000000007', 'Suzuki', 'S-Cross', 1100000); // yayından kalkacak
    await add('1000000008', 'Suzuki', 'S-Cross', 50000, currency: 'EUR');
    await add('1000000009', 'Suzuki', 'Vitara', 1400000);
    await repo.markRemoved('1000000007');

    final groups = groupListings(await repo.listListings());
    expect([for (final g in groups) g.name], ['Audi A3', 'Çelik', 'Suzuki S-Cross', 'Suzuki Vitara', null]);

    final cross = groups[2];
    // Grup içinde fiyata göre; kaldırılan ve başka para birimindeki ilanlar da listede.
    expect([for (final l in cross.listings) l.id.substring(9)], ['8', '7', '2', '3', '1']);
    // Özet yalnızca yayındaki TL ilanlardan.
    expect((cross.currency, cross.minPrice, cross.maxPrice, cross.averagePrice), ('TL', 1285000, 1675000, 1493333));
    expect(cross.hasRange, isTrue);
    expect([for (final l in cross.listings) if (cross.isCheapest(l)) l.id.substring(9)], ['2']);
    expect([for (final l in cross.listings) if (cross.isPriciest(l)) l.id.substring(9)], ['1']);

    // Tek ilanlı grupta aralık yoktur, kimse işaretlenmez.
    final audi = groups[0];
    expect((audi.minPrice, audi.maxPrice, audi.averagePrice, audi.hasRange), (1795000, 1795000, 1795000, false));
    expect(audi.isCheapest(audi.listings.single), isFalse);

    // Fiyatı olmayan grupta özet boş kalır.
    expect((groups[1].minPrice, groups[1].currency), (null, null));
    expect(groups.last.listings.single.id, '1000000006');
  });

  group('emlak', () {
    Future<void> home(String id, String place, int price, String m2, {String rooms = '3+1'}) => repo.applyCapture(
          ParsedListing(
            id: id,
            isDetail: true,
            title: 'Daire $id',
            price: price,
            location: place,
            category: 'Emlak > Konut > Satılık > Daire',
            attributes: {'Emlak Tipi': 'Satılık Daire', 'm² (Brüt)': m2, 'Oda Sayısı': rooms},
          ),
          now: day(int.parse(id.substring(9))),
        );

    test('ilan bilgileri: tür, m², m² fiyatı, ilçe', () async {
      await repo.applyCapture(parsePage(homeDetail(), homeDetailUrl).detail!, now: t0);
      final l = (await repo.getListing('1357895494'))!;
      expect(l.kind, ListingKind.realEstate);
      expect(l.propertyType, 'Satılık Daire');
      expect((l.rooms, l.squareMeters, l.pricePerSquareMeter), ('3+1', 110, 54545));
      expect(l.district, 'Ankara / Çankaya');
      expect(l.features.keys, ['Cephe', 'Ulaşım']);
      expect(l.equipment, isEmpty);
      expect(l.vehicleName, isNull);

      // Özellik grubundaki değişiklik izlenir.
      final r = await repo.applyCapture(parsePage(homeDetail(facade: 'Batı, Kuzey'), homeDetailUrl).detail!, now: day(1));
      expect(r.changes.map((c) => c.field), ['attr:Özellik · Cephe']);
    });

    test('emlak ve araç listeleri ayrılır', () async {
      await home('1000000001', 'Ankara / Çankaya / Tınaztepe Mh.', 6000000, '110');
      await repo.applyCapture(detail(), now: t0); // araç
      await repo.applyCapture(ParsedListing(id: '1000000009', isDetail: false, price: 5), now: t0); // türü bilinmiyor

      expect([for (final l in await repo.listListings(realEstate: true)) l.id], ['1000000001']);
      expect({for (final l in await repo.listListings(realEstate: false)) l.id}, {'1234567890', '1000000009'});
      expect(await repo.listListings(), hasLength(3));
    });

    test('ilçeye göre gruplar, m² fiyatına ve m²ye göre sıralar', () async {
      await home('1000000001', 'Ankara / Çankaya / Tınaztepe Mh.', 6000000, '100');
      await home('1000000002', 'Ankara / Çankaya / Ayrancı Mh.', 9000000, '120');
      await home('1000000003', 'Ankara / Etimesgut / Şeker Mh.', 4000000, '160');
      await home('1000000004', 'Ankara / Çankaya / Çayyolu Mh.', 3000000, '1.250'); // arsa gibi büyük

      final groups = groupListings(await repo.listListings(realEstate: true), byDistrict: true);
      expect([for (final g in groups) g.name], ['Ankara / Çankaya', 'Ankara / Etimesgut']);
      final cankaya = groups.first;
      expect([for (final l in cankaya.listings) l.id.substring(9)], ['4', '1', '2']);
      expect((cankaya.minPrice, cankaya.maxPrice, cankaya.averagePrice), (3000000, 9000000, 6000000));
      // (2.400 + 60.000 + 75.000) / 3
      expect(cankaya.averagePricePerM2, 45800);

      Future<List<String>> ids(ListingSort sort) async =>
          [for (final l in await repo.listListings(realEstate: true, sort: sort)) l.id.substring(9)];
      expect(await ids(ListingSort.m2PriceAsc), ['4', '3', '1', '2']);
      expect(await ids(ListingSort.m2Desc), ['4', '3', '2', '1']);
      expect(await ids(ListingSort.m2Asc), ['1', '2', '3', '4']);
      expect((await ids(ListingSort.district)).last, '3');

      expect(ListingSort.forKind(realEstate: true), contains(ListingSort.district));
      expect(ListingSort.forKind(realEstate: true), isNot(contains(ListingSort.kmAsc)));
      expect(ListingSort.forKind(realEstate: false), isNot(contains(ListingSort.district)));
    });

    test('eski okuyucunun "Donanım" adıyla sakladığı emlak grupları değişiklik üretmez', () async {
      final old = parsePage(homeDetail(), homeDetailUrl).detail!;
      // Eski kayıt: gruplar araçlardaki ön ekle, boş gruplar dahil.
      final legacy = {
        for (final e in old.attributes.entries)
          e.key.replaceFirst(AttributeGroup.features, AttributeGroup.equipment): e.value,
        'Donanım · Konut Tipi': 'Belirtilmemiş',
      };
      await repo.applyCapture(
        ParsedListing(id: old.id, isDetail: true, title: old.title, price: old.price, category: old.category, attributes: legacy),
        now: t0,
      );
      await db.update('listings', {'detail_version': 2});

      final r = await repo.applyCapture(parsePage(homeDetail(), homeDetailUrl).detail!, now: day(1));
      expect(r.changes, isEmpty);
      final l = (await repo.getListing(old.id))!;
      expect(l.detailVersion, detailParserVersion);
      expect(l.features.keys, ['Cephe', 'Ulaşım']);
      expect(l.equipment, isEmpty);
    });
  });

  test('bilgisi eksik filtresi yalnızca sayfası açılmamış ilanları verir', () async {
    final searchId = await repo.getOrCreateSearch('https://www.sahibinden.com/skoda-octavia', 'Octavia');
    await repo.applySearchCapture(
      [
        ParsedListing(id: '1000000001', isDetail: false, title: 'Listeden', price: 100),
        ParsedListing(id: '1234567890', isDetail: false, title: 'TEMİZ AİLE ARACI', price: 865000),
      ],
      searchId: searchId,
      now: t0,
    );
    Future<List<String>> missing() async =>
        [for (final l in await repo.listListings(filter: ListingFilter.missingDetail)) l.id];
    expect(await missing(), unorderedEquals(['1000000001', '1234567890']));

    // Sayfası açılan ilan listeden çıkar.
    await repo.applyCapture(detail(), now: day(1));
    expect(await missing(), ['1000000001']);
    expect(await repo.listListings(filter: ListingFilter.missingDetail, searchId: searchId), hasLength(1));
  });

  test('aramaya ad ve açıklama yazılır', () async {
    final id = await repo.getOrCreateSearch('https://www.sahibinden.com/arama?a=1', 'Arama Sonucu');
    expect((await repo.getSearch(id))!.note, isNull);

    await repo.editSearch(id, title: '  Frontera ve C3  ', note: ' 1.650.000 TL altı,\n25 bin km altı ');
    var s = (await repo.getSearch(id))!;
    expect((s.title, s.note), ('Frontera ve C3', '1.650.000 TL altı,\n25 bin km altı'));
    expect((await repo.listSearches()).single.note, s.note);

    // Boş ad eldeki adı silmez; boş açıklama açıklamayı siler.
    await repo.editSearch(id, title: '', note: '   ');
    s = (await repo.getSearch(id))!;
    expect((s.title, s.note), ('Frontera ve C3', null));
  });

  test('seçilen ilanlar birlikte silinir, diğerlerine dokunulmaz', () async {
    for (final id in ['1000000001', '1000000002', '1000000003']) {
      await repo.applyCapture(ParsedListing(id: id, isDetail: true, price: 100, title: 'İlan $id'), now: t0);
      await repo.applyCapture(ParsedListing(id: id, isDetail: true, price: 90, title: 'İlan $id'), now: day(1));
      await repo.importSitePrices(id, [SitePricePoint(DateTime(2026, 12, 20), 110, 'TL')], now: day(2));
    }
    var notified = 0;
    repo.revision.addListener(() => notified++);

    await repo.deleteListings(['1000000001', '1000000003', '1999999999']);

    expect(notified, 1);
    expect([for (final l in await repo.listListings()) l.id], ['1000000002']);
    for (final table in ['changes', 'snapshots', 'site_prices']) {
      final rows = await db.query(table, columns: ['listing_id'], distinct: true);
      expect([for (final r in rows) r['listing_id']], ['1000000002'], reason: table);
    }
  });

  test('grup adı kategori yolundaki seriden alınır', () async {
    Future<String?> groupOf(String id, Map<String, String> attributes, String? category) async {
      await repo.applyCapture(
        ParsedListing(id: id, isDetail: true, price: 100, attributes: attributes, category: category),
        now: t0,
      );
      return (await repo.getListing(id))!.modelGroup;
    }

    // "Seri" alanı motoru da içerse, hiç olmasa da aynı seri aynı gruba düşer.
    expect(
      await groupOf('1000000001', {'Marka': 'Peugeot', 'Seri': '3008 1.2 PureTech', 'Model': 'Active Prime'},
          'Vasıta > Arazi, SUV & Pickup > Peugeot > 3008 > 1.2 PureTech > Active Prime'),
      'Peugeot 3008',
    );
    expect(
      await groupOf('1000000002', {'Marka': 'Peugeot', 'Seri': '3008', 'Model': '1.2 Allure'},
          'Vasıta > Arazi, SUV & Pickup > Peugeot > 3008 > 1.2 > Allure'),
      'Peugeot 3008',
    );
    expect(
      await groupOf('1000000003', {'Marka': 'Citroen', 'Model': 'C3 AirCross 1.2 Max'},
          'Vasıta > Arazi, SUV & Pickup > Citroen > C3 AirCross > 1.2 > Max'),
      'Citroen C3 AirCross',
    );
    // Kategori yoksa ilandaki alanlara dönülür.
    expect(await groupOf('1000000004', {'Marka': 'Audi', 'Seri': 'A3'}, null), 'Audi A3');
    expect(await groupOf('1000000005', {'Marka': 'Audi'}, 'Vasıta > Otomobil > Audi'), 'Audi');
    expect(await groupOf('1000000006', {'Oda Sayısı': '3+1'}, 'Emlak > Konut'), isNull);
  });

  test('listeden gelen yıl ve km saklanır; ilan sayfası açılınca sayfadakiler esas olur', () async {
    final searchId = await repo.getOrCreateSearch('https://www.sahibinden.com/skoda-octavia', 'Octavia');
    ParsedListing row({String km = '240.000', String? color}) => ParsedListing(
          id: '1234567890',
          isDetail: false,
          title: 'TEMİZ AİLE ARACI',
          price: 865000,
          location: 'Tekirdağ / Çorlu',
          attributes: {'Marka': 'Skoda', 'Seri': 'Octavia', 'Model': '1.6 TDI', 'Yıl': '2018', 'KM': km, 'Renk': ?color},
        );

    await repo.applySearchCapture([row()], searchId: searchId, now: t0);
    var l = (await repo.getListing('1234567890'))!;
    expect(l.hasDetail, isFalse);
    expect((l.vehicleName, l.year, l.km, l.location), ('Skoda Octavia 1.6 TDI', 2018, 240000, 'Tekirdağ / Çorlu'));

    // Liste yeniden okununca yeni bilgiler eklenir ama liste farkları değişiklik sayılmaz.
    final again = await repo.applySearchCapture([row(km: '241.500', color: 'Beyaz')], searchId: searchId, now: day(1));
    expect(again.single.changes, isEmpty);
    l = (await repo.getListing('1234567890'))!;
    expect((l.km, l.attributes['Renk']), (241500, 'Beyaz'));

    // Masaüstü tablodaki daha kısa model adı, mobil listeden gelen ayrıntılı adı ezmez.
    await repo.applySearchCapture(
      [
        ParsedListing(
          id: '1234567890',
          isDetail: false,
          price: 865000,
          attributes: {'Model': '1.6', 'KM': '241.500', 'İlan Tarihi': '01 Ocak 2027'},
        ),
      ],
      searchId: searchId,
      now: day(1),
    );
    l = (await repo.getListing('1234567890'))!;
    expect((l.attributes['Model'], l.attributes['İlan Tarihi'], l.year), ('1.6 TDI', '01 Ocak 2027', 2018));

    // İlk ilan sayfası kaydı: listedeki değerlerle farklar değişiklik değildir.
    final first = await repo.applyCapture(detail(km: '245.000'), now: day(2));
    expect(first.changes, isEmpty);
    l = (await repo.getListing('1234567890'))!;
    expect(l.hasDetail, isTrue);
    expect(l.km, 245000);
    expect(l.attributes['Model'], '1.6 TDI Optimal');
    expect(l.attributes.containsKey('Renk'), isFalse);

    // Bundan sonra liste özelliklere dokunmaz; gerçek değişiklik ilan sayfasından izlenir.
    await repo.applySearchCapture([row(km: '1')], searchId: searchId, now: day(3));
    expect((await repo.getListing('1234567890'))!.km, 245000);
    final later = await repo.applyCapture(detail(km: '250.000'), now: day(4));
    expect(later.changes.map((c) => c.field), ['attr:KM']);
  });

  test('listeden gelen ilanın markası ve modeli kategori yolundan bilinir', () async {
    final items = parsePage(favoriteListHtml, 'https://www.sahibinden.com/favori-ilanlar/shared/folder/visit').items;
    final searchId = await repo.getOrCreateSearch('https://www.sahibinden.com/favori-ilanlar', 'Favori İlanlar');

    // Eski okuyucuyla kaydedilmiş hali: yalnızca fiyat ve link.
    await repo.applySearchCapture(
      [ParsedListing(id: '1351889052', isDetail: false, price: 1695000, url: items[0].url)],
      searchId: searchId,
      now: t0,
    );
    expect((await repo.getListing('1351889052'))!.vehicleName, isNull);

    // Yeni okuyucuyla aynı liste yeniden okununca eksikler tamamlanır, değişiklik sayılmaz.
    final results = await repo.applySearchCapture(items, searchId: searchId, now: day(1));
    expect(results.expand((r) => r.changes), isEmpty);

    final opel = (await repo.getListing('1351889052'))!;
    expect(opel.hasDetail, isFalse);
    expect(opel.title, '2025 OPEL FRONTERA 1.2 HYBRİD GS');
    expect(opel.vehicleName, 'Opel Frontera 1.2 T GS');
    expect(opel.modelGroup, 'Opel Frontera');
    expect(opel.year, isNull);

    final audi = (await repo.getListing('1359637517'))!;
    expect(audi.vehicleName, 'Audi A3 Sportback 30 TDI Sport');
    expect(audi.modelGroup, 'Audi A3');

    expect([for (final g in groupListings(await repo.listListings())) g.name], ['Audi A3', 'Opel Frontera']);
  });

  group('sitenin fiyat tarihçesi', () {
    SitePricePoint sp(int month, int dayNo, int price) =>
        SitePricePoint(DateTime(month == 12 ? 2026 : 2027, month, dayNo), price, 'TL');
    Future<List<(DateTime, int, bool)>> history() async =>
        [for (final p in await repo.priceHistory('1234567890')) (p.at, p.amount, p.fromSite)];

    test('kendi kayıtlarla birleştirme kuralları', () {
      PricePoint own(int dayNo, int hour, int amount) => PricePoint(DateTime(2027, 1, dayNo, hour), amount);
      PricePoint site(int dayNo, int amount) => PricePoint(DateTime(2027, 1, dayNo), amount, fromSite: true);
      List<(int, int, bool)> merge(List<PricePoint> o, List<PricePoint> s, DateTime? readAt) =>
          [for (final p in mergePriceHistory(o, s, readAt)) (p.at.day, p.amount, p.fromSite)];

      // Site kaydı yoksa kendi kayıtlarımız olduğu gibi kalır.
      expect(merge([own(5, 10, 100), own(8, 10, 90)], const [], null), [(5, 100, false), (8, 90, false)]);

      // Site aralığındaki kendi kayıtlarımız atılır: site aynı değişiklikleri günüyle bilir.
      expect(
        merge(
          [own(5, 10, 100), own(9, 10, 80)],
          [site(2, 110), site(4, 100), site(6, 90), site(7, 80)],
          DateTime(2027, 1, 9, 12),
        ),
        [(2, 110, true), (4, 100, true), (6, 90, true), (7, 80, true)],
      );

      // Favoriye eklemeden önceki ve site okunduktan sonraki kayıtlarımız korunur.
      expect(
        merge(
          [own(1, 10, 120), own(3, 10, 100), own(12, 10, 70)],
          [site(2, 100), site(6, 90)],
          DateTime(2027, 1, 9, 12),
        ),
        [(1, 120, false), (2, 100, true), (6, 90, true), (12, 70, false)],
      );

      // Aynı fiyatın art arda iki kaydı tek satır olur; eskisi kalır.
      expect(merge([own(1, 10, 100)], [site(2, 100), site(6, 90)], DateTime(2027, 1, 7)), [
        (1, 100, false),
        (6, 90, true),
      ]);
    });

    test('takibe başlamadan önceki fiyatlar geçmişe eklenir', () async {
      // 2 Ocak'ta 1.720.000 ile takibe alındı; site 31 Aralık'tan beri biliyor.
      await repo.applyCapture(detail(price: '1.720.000 TL'), now: DateTime(2027, 1, 2, 9));
      expect(await history(), [(DateTime(2027, 1, 2, 9), 1720000, false)]);

      final r = (await repo.importSitePrices(
        '1234567890',
        [sp(12, 31, 1750000), sp(12, 31, 1740000), sp(12, 31, 1725000), sp(1, 1, 1720000)],
        now: DateTime(2027, 1, 2, 10),
      ))!;
      expect(r.count, 4);
      expect(r.changed, isTrue);
      expect(r.priceChange, isNull);

      expect(await history(), [
        (DateTime(2026, 12, 31), 1750000, true),
        (DateTime(2026, 12, 31, 0, 1), 1740000, true),
        (DateTime(2026, 12, 31, 0, 2), 1725000, true),
        (DateTime(2027, 1, 1), 1720000, true),
      ]);

      final l = (await repo.getListing('1234567890'))!;
      expect(l.price, 1720000);
      expect(l.firstPrice, 1720000);
      expect(l.siteFirstPrice, 1750000);
      expect(l.startPrice, 1750000);
      expect(l.sitePricesAt, DateTime(2027, 1, 2, 10));
      expect(l.changeCount, 0);
      expect(await repo.changesFor('1234567890'), isEmpty);
      // Kendi kaydımızda değişiklik yok ama site geçmişine göre fiyat düşmüş.
      expect(await repo.listListings(filter: ListingFilter.priceChanged), hasLength(1));

      // Sonradan kendi gördüğümüz değişiklik geçmişin sonuna eklenir.
      await repo.applyCapture(detail(price: '1.700.000 TL'), now: DateTime(2027, 1, 5, 9));
      expect((await history()).last, (DateTime(2027, 1, 5, 9), 1700000, false));
      expect(await history(), hasLength(5));
    });

    test('aynı geçmiş yeniden alınınca bir şey değişmez', () async {
      await repo.applyCapture(detail(price: '1.720.000 TL'), now: DateTime(2027, 1, 2, 9));
      final points = [sp(12, 31, 1750000), sp(1, 1, 1720000)];
      await repo.importSitePrices('1234567890', points, now: DateTime(2027, 1, 2, 10));
      final again = (await repo.importSitePrices('1234567890', points, now: DateTime(2027, 1, 3, 10)))!;
      expect(again.changed, isFalse);
      expect(again.count, 2);
      expect(await history(), hasLength(2));
      expect((await repo.getListing('1234567890'))!.sitePricesAt, DateTime(2027, 1, 3, 10));
    });

    test('sitedeki güncel fiyat farklıysa fiyat değişikliği yazılır', () async {
      await repo.applyCapture(detail(price: '1.750.000 TL'), now: DateTime(2026, 12, 31, 9));
      final r = (await repo.importSitePrices(
        '1234567890',
        [sp(12, 31, 1750000), sp(1, 3, 1720000)],
        now: DateTime(2027, 1, 4, 10),
      ))!;
      expect(r.priceChange!.oldValue, '1750000 TL');
      expect(r.priceChange!.newValue, '1720000 TL');

      final l = (await repo.getListing('1234567890'))!;
      expect(l.price, 1720000);
      expect(l.prevPrice, 1750000);
      expect(l.siteFirstPrice, 1750000);
      // Geçmişte değişikliğin sitedeki günü görünür, bizim fark ettiğimiz an değil.
      expect(await history(), [
        (DateTime(2026, 12, 31), 1750000, true),
        (DateTime(2027, 1, 3), 1720000, true),
      ]);
    });

    test('takip favoriden önce başladıysa kendi ilk fiyatımız korunur', () async {
      await repo.applyCapture(detail(price: '1.800.000 TL'), now: DateTime(2026, 12, 20, 9));
      await repo.applyCapture(detail(price: '1.750.000 TL'), now: DateTime(2026, 12, 28, 9));
      await repo.importSitePrices(
        '1234567890',
        [sp(12, 31, 1750000), sp(1, 1, 1720000)],
        now: DateTime(2027, 1, 1, 12),
      );
      expect(await history(), [
        (DateTime(2026, 12, 20, 9), 1800000, false),
        (DateTime(2026, 12, 28, 9), 1750000, false),
        (DateTime(2027, 1, 1), 1720000, true),
      ]);
      final l = (await repo.getListing('1234567890'))!;
      expect(l.siteFirstPrice, isNull);
      expect(l.startPrice, 1800000);
    });

    test('favoriden çıkarılıp yeniden eklenen ilanda eski site kayıtları korunur', () async {
      await repo.applyCapture(detail(price: '1.700.000 TL'), now: DateTime(2027, 1, 10, 9));
      await repo.importSitePrices(
        '1234567890',
        [sp(12, 20, 1750000), sp(12, 25, 1720000), sp(1, 5, 1700000)],
        now: DateTime(2027, 1, 10, 10),
      );
      final r = (await repo.importSitePrices(
        '1234567890',
        [sp(1, 5, 1700000), sp(1, 12, 1690000)],
        now: DateTime(2027, 1, 13, 10),
      ))!;
      expect(r.count, 4);
      expect(r.changed, isTrue);
      expect([for (final p in await history()) p.$2], [1750000, 1720000, 1700000, 1690000]);
      expect((await repo.getListing('1234567890'))!.price, 1690000);
    });

    test('takipte olmayan ilan için kayıt yapılmaz; ilan silinince geçmişi de silinir', () async {
      expect(await repo.importSitePrices('1234567890', [sp(12, 31, 1750000)]), isNull);
      expect(await db.query('site_prices'), isEmpty);

      await repo.applyCapture(detail(price: '1.750.000 TL'), now: DateTime(2027, 1, 2, 9));
      await repo.importSitePrices('1234567890', [sp(12, 31, 1750000)], now: DateTime(2027, 1, 2, 10));
      expect(await db.query('site_prices'), hasLength(1));
      await repo.deleteListing('1234567890');
      expect(await db.query('site_prices'), isEmpty);
    });

    test('kaldırılmış ilanın durumuna dokunulmaz', () async {
      await repo.applyCapture(detail(price: '1.750.000 TL'), now: DateTime(2027, 1, 2, 9));
      await repo.markRemoved('1234567890');
      final r = (await repo.importSitePrices(
        '1234567890',
        [sp(12, 31, 1760000), sp(1, 1, 1720000)],
        now: DateTime(2027, 1, 3, 10),
      ))!;
      expect(r.priceChange, isNull);
      final l = (await repo.getListing('1234567890'))!;
      expect(l.isRemoved, isTrue);
      expect(l.price, 1750000);
    });
  });
}
