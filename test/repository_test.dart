import 'dart:convert';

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
