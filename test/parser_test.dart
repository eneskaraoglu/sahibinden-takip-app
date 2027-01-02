import 'package:flutter_test/flutter_test.dart';
import 'package:ilan_takip/core/links.dart';
import 'package:ilan_takip/core/money.dart';
import 'package:ilan_takip/parse/page_parser.dart';
import 'package:ilan_takip/parse/parsed.dart';

import 'fixtures.dart';

void main() {
  group('paylaşılan metin', () {
    test('ilan linkini ve numarasını bulur', () {
      final link = parseSharedText('Şu ilana bak: $detailUrl.')!;
      expect(link.kind, LinkKind.listing);
      expect(link.listingId, '1234567890');
      expect(link.uri.toString(), detailUrl);
    });

    test('arama linkini tanır', () {
      final link = parseSharedText('http://www.sahibinden.com/skoda-octavia?a4_max=300000')!;
      expect(link.kind, LinkKind.search);
      expect(link.listingId, isNull);
      expect(link.uri.scheme, 'https');
    });

    test('arama sonucu sayfalarını tanır', () {
      bool search(String url) => isSearchResultsUri(Uri.parse(url));
      expect(search('https://www.sahibinden.com/arama?category=257537&price_max=1650000'), isTrue);
      expect(search('https://www.sahibinden.com/arazi-suv-pickup-opel-grandland#/'), isTrue);
      expect(search('https://www.sahibinden.com/skoda-octavia?pagingOffset=20'), isTrue);
      expect(search(detailUrl), isFalse);
      expect(search(priceHistoryUrl), isFalse);
      expect(search('https://www.sahibinden.com/'), isFalse);
      expect(search('https://www.sahibinden.com/favori-ilanlar/shared/folder/visit?token=abc'), isFalse);
      expect(search('https://secure.sahibinden.com/login'), isFalse);
      expect(search('https://banaozel.sahibinden.com/favori-ilanlar'), isFalse);
      expect(search('https://shbd.io/s/AbCd1234'), isFalse);
    });

    test('telefonun tarayıcı kimliğinden masaüstü karşılığını üretir', () {
      expect(
        desktopUserAgent('Mozilla/5.0 (Linux; Android 9; LG-H930 Build/PKQ1.190522.001; wv) AppleWebKit/537.36 '
            '(KHTML, like Gecko) Version/4.0 Chrome/138.0.7204.179 Mobile Safari/537.36'),
        'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/138.0.7204.179 Safari/537.36',
      );
      for (final unknown in [null, '', 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X)']) {
        final ua = desktopUserAgent(unknown);
        expect(ua, contains('X11; Linux x86_64'));
        expect(ua, isNot(contains('Mobile')));
      }
    });

    test('kısa linkin türü sayfa açılana kadar bilinmez', () {
      final link = parseSharedText('https://shbd.io/s/AbCd1234')!;
      expect(link.kind, LinkKind.unknown);
      expect(link.listingId, isNull);
    });

    test('başka sitelerin linklerini kabul etmez', () {
      expect(parseSharedText('https://example.com/ilan/x-1234567890/detay'), isNull);
      expect(parseSharedText('https://sahibinden.com.example.org/ilan/x-1234567890/detay'), isNull);
      expect(parseSharedText('link yok'), isNull);
      expect(parseSharedText(null), isNull);
    });

    test('arama adresinden sayfalama parametresi atılır', () {
      expect(
        normalizeSearchUrl(Uri.parse(searchUrl)),
        'https://www.sahibinden.com/skoda-octavia?a4_max=300000',
      );
      expect(
        normalizeSearchUrl(Uri.parse('https://www.sahibinden.com/otomobil?pagingOffset=40')),
        'https://www.sahibinden.com/otomobil',
      );
    });
  });

  group('fiyat', () {
    test('Türkçe biçimleri okur', () {
      expect(parseMoney(' 865.000 TL')!.amount, 865000);
      expect(parseMoney('1.250.000,50 TL')!.amount, 1250000);
      expect(parseMoney(r'12.500 $')!.currency, 'USD');
      expect(parseMoney('950 TL')!.amount, 950);
      expect(parseMoney('Fiyat sorunuz'), isNull);
    });

    test('yan yana sayıları tek fiyat sanmaz', () {
      expect(parseMoney('2018 240.000 865.000 TL')!.amount, 865000);
    });

    test('biçimlendirir', () {
      expect(formatPrice(865000, 'TL'), '865.000 TL');
      expect(formatPercentChange(1000000, 950000), '-%5,0');
      expect(formatPercentChange(100, 125), '+%25');
    });
  });

  group('ilan sayfası', () {
    test('tüm alanları okur', () {
      final page = parsePage(detailHtml(), detailUrl);
      expect(page.kind, PageKind.detail);
      final d = page.detail!;
      expect(d.id, '1234567890');
      expect(d.isDetail, isTrue);
      expect(d.title, 'TEMİZ AİLE ARACI');
      expect(d.price, 865000);
      expect(d.currency, 'TL');
      expect(d.location, 'Tekirdağ / Çorlu / Önerler Mh.');
      expect(d.category, 'Vasıta > Otomobil > Skoda');
      expect(d.url, detailUrl);
      expect(d.description, 'Araç temizdir.\n\nTakas olur.\nPazarlık payı vardır.');
      expect(d.attributes['KM'], '240.000');
      expect(d.attributes['İlan Tarihi'], '01 Ocak 2027');
      expect(d.attributes.containsKey('İlan No'), isFalse);
      expect(d.summary, 'Skoda Octavia 1.6 TDI Optimal · 2018 · 240.000 km');
    });

    test('fotoğrafları tekilleştirir ve benzer ilanların fotoğrafını almaz', () {
      final d = parsePage(detailHtml(), detailUrl).detail!;
      expect(d.photos.map((p) => p.key), ['1234567890aaa', '1234567890bbb', '1234567890ccc']);
      expect(d.photos.first.smallUrl, 'https://i0.shbdn.com/photos/65/53/51/1234567890aaa.jpg');
      expect(d.thumbUrl, 'https://i0.shbdn.com/photos/65/53/51/x5_1234567890aaa.jpg');
    });

    test('betik içindeki "yayından kaldırıldı" metni ilanı kaldırılmış saydırmaz', () {
      expect(parsePage(detailHtml(), detailUrl).kind, PageKind.detail);
    });

    test('kısa linkten gelinse bile sayfa içeriğinden tanınır', () {
      final page = parsePage(detailHtml(), 'https://shbd.io/s/AbCd1234');
      expect(page.kind, PageKind.detail);
      expect(page.detail!.id, '1234567890');
      expect(page.detail!.url, detailUrl);
    });
  });

  group('mobil ilan sayfası', () {
    test('fiyatı, konumu ve açıklamayı okur', () {
      final page = parsePage(mobileDetailHtml, detailUrl);
      expect(page.kind, PageKind.detail);
      final d = page.detail!;
      expect(d.id, '1234567890');
      expect(d.title, 'TEMİZ AİLE ARACI');
      expect(d.price, 865000);
      expect(d.currency, 'TL');
      expect(d.location, 'Tekirdağ / Çorlu / Önerler Mh.');
      expect(d.description, 'Araç temizdir.\n\nTakas olur.\nPazarlık payı vardır.');
      expect(d.category, 'Vasıta > Otomobil');
      expect(d.photos.map((p) => p.key), ['1234567890aaa', '1234567890bbb']);
    });

    test('fiyat ve ilan no özellik sayılmaz', () {
      final d = parsePage(mobileDetailHtml, detailUrl).detail!;
      final plain = d.attributes.keys.where((k) => !AttributeGroup.isGrouped(k));
      expect(plain, ['İlan Tarihi', 'Marka', 'Seri', 'Model', 'Yıl', 'KM', 'Takas']);
      expect(d.summary, 'Skoda Octavia 1.6 TDI Optimal · 2018 · 240.000 km');
    });

    test('donanımı gruplarıyla okur', () {
      final d = parsePage(mobileDetailHtml, detailUrl).detail!;
      final equipment = AttributeGroup.of(d.attributes, AttributeGroup.equipment);
      expect(equipment.keys, ['Güvenlik', 'Multimedya']);
      expect(AttributeGroup.items(equipment['Güvenlik']), [
        'ABS',
        'ESP / VSA',
        'Hava Yastığı (Sürücü)',
        'Isofix',
      ]);
      expect(equipment['Multimedya'], 'Android Auto, Apple CarPlay');
    });

    test('boya ve değişen bilgisini durumlarına göre okur', () {
      final original = parsePage(mobileDetailHtml, detailUrl).detail!;
      expect(AttributeGroup.of(original.attributes, AttributeGroup.damage), {
        'Orijinal': 'Aracın tüm parçaları orijinaldır. Değişen ve boyalı parçası bulunmamaktadır.',
      });

      final painted = parsePage(mobileDetail(damage: paintedDamage), detailUrl).detail!;
      expect(AttributeGroup.of(painted.attributes, AttributeGroup.damage), {
        'Boyalı': 'Kaput, Sol Ön Çamurluk',
        'Değişen': 'Sağ Arka Kapı',
      });
    });

    test('masaüstü sayfayla aynı alanları üretir', () {
      final mobile = parsePage(mobileDetailHtml, detailUrl).detail!;
      final desktop = parsePage(detailHtml(), detailUrl).detail!;
      expect(mobile.price, desktop.price);
      expect(mobile.title, desktop.title);
      expect(mobile.location, desktop.location);
      expect(mobile.description, desktop.description);
    });
  });

  group('arama listesi', () {
    test('satırları okur, reklamı atlar, yapısal veriyle tamamlar', () {
      final page = parsePage(searchHtml, searchUrl);
      expect(page.kind, PageKind.search);
      expect(page.items.map((e) => e.id), ['1234567890', '1234567891', '1234567893']);

      final first = page.items[0];
      expect(first.isDetail, isFalse);
      expect(first.title, 'TEMİZ AİLE ARACI');
      expect(first.price, 865000);
      expect(first.location, 'Tekirdağ / Çorlu');
      expect(first.summary, 'Skoda Octavia · 2018 · 240.000');
      expect(first.url, detailUrl);
      expect(first.thumbUrl, 'https://i0.shbdn.com/photos/65/53/51/x5_1234567890aaa.jpg');
      expect(first.photos, isEmpty);

      expect(page.items[1].price, 1100000);

      final ldOnly = page.items[2];
      expect(ldOnly.title, 'YALNIZCA YAPISAL VERİDE OLAN İLAN');
      expect(ldOnly.price, 1250000);
      expect(ldOnly.currency, 'TL');
      expect(ldOnly.summary, 'Skoda 1.0 TSI');
    });

    test('tanınmayan düzende ilan linklerinden okur', () {
      final page = parsePage(genericListHtml, 'https://www.sahibinden.com/kiralik-daire');
      expect(page.kind, PageKind.search);
      expect(page.items, hasLength(2));
      expect(page.items[0].id, '2000000001');
      expect(page.items[0].title, 'Kiralık 2+1 daire');
      expect(page.items[0].price, 25000);
      expect(page.items[1].title, 'Satılık geniş daire');
      expect(page.items[1].price, 4750000);
    });
  });

  group('diğer sayfalar', () {
    test('kaldırılmış ilan', () {
      final page = parsePage(removedHtml, detailUrl);
      expect(page.kind, PageKind.removed);
      expect(page.listingId, '1234567890');
    });

    test('doğrulama sayfası ilan sayılmaz ve kaldırılmış da sayılmaz', () {
      final page = parsePage(challengeHtml, detailUrl);
      expect(page.kind, PageKind.unknown);
      expect(page.listingId, '1234567890');
    });

    test('ilan adresinde benzer ilan listesi olsa da arama sayılmaz', () {
      const html = '<html><body><a href="/ilan/x-9999999999/detay">Benzer 500.000 TL</a></body></html>';
      expect(parsePage(html, detailUrl).kind, PageKind.unknown);
    });
  });

  test('mobil arama listesinden başlık, konum, marka/model ve km okunur', () {
    final page = parsePage(mobileSearchHtml, 'https://www.sahibinden.com/arazi-suv-pickup-opel-grandland');
    expect(page.kind, PageKind.search);
    expect(page.items.map((e) => e.id), ['1359708354', '1358271046']);

    final first = page.items[0];
    expect(first.isDetail, isFalse);
    expect(first.title, 'İLK ELDEN GARANTİLİ CAM TAVAN CARPLAY'); // görünmez tire atılır
    expect(first.price, 1989900);
    expect(first.currency, 'TL');
    expect(first.location, 'İstanbul / Ataşehir');
    expect(first.url, 'https://www.sahibinden.com/ilan/vasita-arazi-suv-pickup-opel-ilk-elden-garantili-1359708354/detay');
    expect(first.category, 'Vasıta > Arazi, SUV & Pickup > Opel > Grandland > 1.2 T > Edition');
    expect(first.attributes, {
      'Marka': 'Opel',
      'Seri': 'Grandland',
      'Model': '1.2 T Edition',
      'KM': '24.229',
      'Renk': 'Beyaz',
      'Vites': 'Otomatik',
    });
    expect(first.summary, 'Opel Grandland 1.2 T Edition · 24.229 km');
    expect(first.thumbUrl, contains('1359708354d6d'));

    final second = page.items[1];
    expect(second.location, 'Balıkesir / Havran');
    expect(second.attributes['Model'], '1.2 T GS');
    expect(second.attributes['KM'], '111.000');
    expect(second.attributes.containsKey('Renk'), isFalse); // boş değer yazılmaz
  });

  test('sayfanın gizlediği satırlar listeye alınmaz', () {
    const url = 'https://www.sahibinden.com/arama?category=257537';
    // Sayfada üç satır var; biri sitenin stiliyle gizlenen türden, o okunmaz.
    expect(mobileSearchHtml, contains('data-id="846823165"'));
    expect(parsePage(mobileSearchHtml, url).items.map((e) => e.id), ['1359708354', '1358271046']);

    final page = parsePage(mobileSearchHtml, url, hiddenIds: {'1358271046'});
    expect(page.kind, PageKind.search);
    expect(page.items.map((e) => e.id), ['1359708354']);

    // Görünen hiç satır kalmazsa sayfa arama sonucu sayılmaz.
    expect(parsePage(mobileSearchHtml, url, hiddenIds: {'1359708354', '1358271046'}).kind, PageKind.unknown);
  });

  test('masaüstü arama tablosunda değerler sütun başlıklarıyla eşleşir', () {
    final page = parsePage(desktopSearchHtml, 'https://www.sahibinden.com/arazi-suv-pickup');
    final item = page.items.single;
    expect(item.title, '2024 ÇIKIŞLI CHERY BOYASIZ');
    expect(item.price, 1659901);
    expect(item.location, 'Antalya / Muratpaşa');
    expect(item.attributes, {
      'Marka': 'Chery',
      'Seri': 'Tiggo 7 Pro',
      'Model': '1.6 T-GDI',
      'Yıl': '2023',
      'KM': '75.000',
      'İlan Tarihi': '02 Ocak 2027',
    });
    expect(item.summary, 'Chery Tiggo 7 Pro 1.6 T-GDI · 2023 · 75.000 km');
  });

  group('emlak', () {
    test('ilan sayfasından özellikleri ve özellik gruplarını okur', () {
      final page = parsePage(homeDetail(), homeDetailUrl);
      expect(page.kind, PageKind.detail);
      final d = page.detail!;
      expect(d.id, '1357895494');
      expect(d.title, 'FERAH 3+1 DAİRE');
      expect(d.price, 6000000);
      expect(d.location, 'Ankara / Çankaya / Tınaztepe Mh.');
      expect(d.category, 'Emlak > Konut > Satılık > Daire');
      expect(kindOfCategory(d.category), ListingKind.realEstate);
      expect(d.isFavorite, isFalse);
      expect(d.description, 'Masrafsız, ferah daire.');
      expect(d.attributes['Emlak Tipi'], 'Satılık Daire');
      expect(d.attributes['m² (Brüt)'], '110');
      expect(d.attributes['Oda Sayısı'], '3+1');
      expect(d.attributes['Bina Yaşı'], '26-30 arası');
      // Gruplar araçlardaki "Donanım" yerine emlak ön ekiyle saklanır; boş gruplar alınmaz.
      expect(AttributeGroup.of(d.attributes, AttributeGroup.features), {
        'Cephe': 'Batı, Doğu, Güney',
        'Ulaşım': 'Anayol, Metro, Otobüs Durağı',
      });
      expect(AttributeGroup.of(d.attributes, AttributeGroup.equipment), isEmpty);
      expect(d.summary, 'Satılık Daire · 3+1 · 110 m²');
    });

    test('arama listesinden oda sayısı, m² ve fotoğraf okunur', () {
      final page = parsePage(homeSearchHtml, 'https://www.sahibinden.com/satilik-daire/ankara-cankaya');
      final item = page.items.single;
      expect(item.id, '1357895494');
      expect(item.title, 'FERAH 3+1 DAİRE');
      expect(item.price, 6000000);
      expect(item.location, 'Ankara / Çankaya');
      expect(item.category, 'Emlak > Konut > Satılık > Daire');
      expect(item.attributes, {'Emlak Tipi': 'Satılık Daire', 'Oda Sayısı': '3+1', 'm² (Brüt)': '110'});
      expect(item.summary, 'Satılık Daire · 3+1 · 110 m²');
      expect(item.thumbUrl, contains('1357895494shz'));
    });

    test('kategori yolundan ilan türü çıkarılır', () {
      expect(propertyTypeFromCategory('Emlak > Konut > Kiralık > Daire'), 'Kiralık Daire');
      expect(propertyTypeFromCategory('Emlak > Arsa > Satılık'), 'Satılık Arsa');
      expect(propertyTypeFromCategory('Emlak > Konut'), isNull);
      expect(propertyTypeFromCategory('Vasıta > Otomobil > Audi > A3'), isNull);
      expect(kindOfCategory('Vasıta > Otomobil'), ListingKind.vehicle);
      expect(kindOfCategory('İkinci El ve Sıfır Alışveriş > Bilgisayar'), ListingKind.other);
      expect(kindOfCategory(null), ListingKind.other);
    });
  });

  test('paylaşılan favori listesinden başlığı, fiyatı, marka ve modeli okur', () {
    final page = parsePage(
      favoriteListHtml,
      'https://www.sahibinden.com/favori-ilanlar/shared/folder/visit?token=abc',
    );
    expect(page.kind, PageKind.search);
    expect(page.pageTitle, 'Favori İlanlar');
    expect(page.items, hasLength(2));

    final opel = page.items[0];
    expect(opel.id, '1351889052');
    expect(opel.isDetail, isFalse);
    expect(opel.title, '2025 OPEL FRONTERA 1.2 HYBRİD GS');
    expect(opel.price, 1695000);
    expect(opel.currency, 'TL');
    expect(opel.url, 'https://www.sahibinden.com/ilan/vasita-arazi-suv-pickup-opel-2025-opel-frontera-1351889052/detay');
    expect(opel.category, 'Vasıta > Arazi, SUV & Pickup > Opel > Frontera > 1.2 T > GS');
    expect(opel.summary, 'Opel Frontera 1.2 T GS');
    expect(opel.thumbUrl, contains('1351889052teh'));

    final audi = page.items[1];
    expect(audi.category, 'Vasıta > Otomobil > Audi > A3 > A3 Sportback > 30 TDI > Sport');
    expect(audi.summary, 'Audi A3 Sportback 30 TDI Sport');
  });

  test('kategori yolundan marka ve model çıkarılır', () {
    final v = vehicleFromCategory('Vasıta > Arazi, SUV & Pickup > Citroen > C3 AirCross > 1.2 > Max')!;
    expect((v.brand, v.series, v.model), ('Citroen', 'C3 AirCross', '1.2 Max'));
    final short = vehicleFromCategory('Vasıta > Otomobil > Audi')!;
    expect((short.brand, short.series, short.model), ('Audi', null, null));
    expect(vehicleFromCategory('Vasıta > Otomobil'), isNull);
    expect(vehicleFromCategory('Emlak > Konut > Satılık > Daire'), isNull);
    expect(vehicleFromCategory(null), isNull);
  });

  test('ilanın favorilerde olup olmadığını okur', () {
    bool? favorite(String button) =>
        parsePage(mobileDetailHtml.replaceFirst('</body>', '$button</body>'), detailUrl).detail!.isFavorite;

    // Sayfanın ilk hali: durum düğmenin üzerinde yazılıdır.
    expect(favorite('<a class="favorite icon" ng-init="isFavorited=true;ifs=false;classifiedId=1"></a>'), isTrue);
    expect(favorite('<a class="favorite icon" ng-init="isFavorited=false;ifs=false;classifiedId=1"></a>'), isFalse);
    // Sayfa açıkken favoriye eklendiyse sınıf değişir.
    expect(favorite('<a class="favorite icon favorited" ng-init="isFavorited=false;ifs=false"></a>'), isTrue);
    expect(favorite(''), isNull);
    expect(favorite('<a class="favorite icon"></a>'), isNull);
  });

  group('sitenin fiyat tarihçesi', () {
    test('adresinden ilan numarası okunur', () {
      String? id(String url) => priceHistoryListingIdFromUri(Uri.parse(url));
      expect(id(priceHistoryUrl), '1234567890');
      expect(id('https://www.sahibinden.com/fiyat-bilgileri?classifiedId=1234567890'), '1234567890');
      expect(id('https://banaozel.sahibinden.com/ilanlarim/tarihce/abc'), isNull);
      expect(id('https://banaozel.sahibinden.com/ilanlarim/favori-ilanlar'), isNull);
      expect(id('https://ornek.com/ilanlarim/tarihce/1234567890'), isNull);
      expect(id(detailUrl), isNull);
      expect(priceHistoryListingIdFromUri(priceHistoryUri('1234567890')), '1234567890');
    });

    test('tarihleri okur', () {
      expect(parseSiteDate('31 Aralık 2026'), DateTime(2026, 12, 31));
      expect(parseSiteDate(' 01 Ocak 2027 '), DateTime(2027, 1, 1));
      expect(parseSiteDate('5 Şubat 2027'), DateTime(2027, 2, 5));
      expect(parseSiteDate('12 August 2026'), DateTime(2026, 8, 12));
      expect(parseSiteDate('01 Ocak 1970'), isNull);
      expect(parseSiteDate('31 Şubat 2027'), isNull);
      expect(parseSiteDate('Son Güncelleme'), isNull);
      expect(parseSiteDate(null), isNull);
    });

    test('satırları eskiden yeniye okur', () {
      final page = parsePage(
        priceHistoryHtml([
          ('31 Aralık 2026', '1.750.000 TL'),
          ('31 Aralık 2026', '1.740.000 TL'),
          ('31 Aralık 2026', '1.725.000 TL'),
          ('01 Ocak 2027', '1.720.000 TL'),
        ]),
        priceHistoryUrl,
      );
      expect(page.kind, PageKind.priceHistory);
      expect(page.items, isEmpty);
      final history = page.history!;
      expect(history.listingId, '1234567890');
      expect([for (final p in history.points) (p.day, p.price, p.currency)], [
        (DateTime(2026, 12, 31), 1750000, 'TL'),
        (DateTime(2026, 12, 31), 1740000, 'TL'),
        (DateTime(2026, 12, 31), 1725000, 'TL'),
        (DateTime(2027, 1, 1), 1720000, 'TL'),
      ]);
    });

    test('tek satırlık geçmişi okur', () {
      final page = parsePage(priceHistoryHtml([('31 Aralık 2026', '1.570.000 TL')]), priceHistoryUrl);
      expect(page.history!.points.single.price, 1570000);
    });

    test('favorilerde olmayan ilanda geçmiş boştur', () {
      final page = parsePage(priceHistoryHtml(const []), priceHistoryUrl);
      expect(page.kind, PageKind.priceHistory);
      expect(page.history!.points, isEmpty);
    });

    test('okunamayan satır varsa hiçbir şey kaydedilmez', () {
      for (final rows in [
        [('31 Aralık 2026', '1.750.000 TL'), ('dün', '1.740.000 TL'), ('01 Ocak 2027', '1.720.000 TL')],
        [('31 Aralık 2026', '1.750.000 TL'), ('01 Ocak 2027', 'fiyat yok')],
        [('01 Ocak 2027', '1.750.000 TL'), ('31 Aralık 2026', '1.720.000 TL')],
      ]) {
        final page = parsePage(priceHistoryHtml(rows), priceHistoryUrl);
        expect(page.kind, PageKind.unknown);
        expect(page.history, isNull);
        expect(page.listingId, '1234567890');
      }
    });

    test('sayfa açılmadıysa (giriş sayfası) arama listesi sanılmaz', () {
      final page = parsePage(searchHtml, priceHistoryUrl);
      expect(page.kind, PageKind.unknown);
      expect(page.items, isEmpty);
    });
  });
}
