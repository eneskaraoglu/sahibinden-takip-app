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
}
