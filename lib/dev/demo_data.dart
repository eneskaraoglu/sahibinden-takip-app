/// Kurgusal örnek veri: uygulamayı siteye bağlanmadan denemek ve ekran
/// görüntüsü almak için. Yalnızca `--dart-define=DEMO=true` ile derlenen
/// sürümde çalışır ve ayrı bir klasör kullanır; gerçek veriye dokunmaz.
///
/// Buradaki ilanların hiçbiri gerçek değildir: başlıklar, fiyatlar ve ilan
/// numaraları uydurmadır, fotoğraflar çizimdir.
library;

import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/services.dart';
import '../data/storage.dart';
import '../parse/page_parser.dart';
import '../parse/parsed.dart';

const demoMode = bool.fromEnvironment('DEMO');

Future<void> seedDemoData(Services services) async {
  final repo = services.repo;
  final today = DateTime.now();
  DateTime ago(int days, [int hour = 10]) =>
      DateTime(today.year, today.month, today.day, hour).subtract(Duration(days: days));

  Future<void> addPhotos(String id, {required bool house, required int tone}) async {
    final rows = await repo.photosFor(id);
    for (var i = 0; i < rows.length; i++) {
      final path = AppStorage.photoPath(id, rows[i].key);
      await services.storage.writeBytes(path, await _picture(house: house, tone: tone + i));
      await repo.setPhotoLocalPath(rows[i].id, path, PhotoQuality.large);
    }
    final thumb = AppStorage.thumbPath(id);
    await services.storage.writeBytes(thumb, await _picture(house: house, tone: tone));
    await repo.setThumbPath(id, thumb);
  }

  // ------------------------------------------------------------ araçlar

  var tone = 0;
  Future<void> car(
    String id,
    String title,
    String brand,
    String series,
    String engine,
    String trim, {
    required int year,
    required String km,
    required String city,
    required List<(int daysAgo, int price)> prices,
    String color = 'Beyaz',
    Map<String, String> damage = const {'Orijinal': 'Aracın tüm parçaları orijinaldır.'},
    String? laterDescription,
    bool removed = false,
  }) async {
    ParsedListing page(int price, {String? description}) {
      final category = 'Vasıta > Otomobil > $brand > $series > $engine > $trim';
      final attributes = {
        'İlan Tarihi': '12 Aralık',
        'Marka': brand,
        'Seri': series,
        'Model': '$engine $trim',
        'Yıl': '$year',
        'Yakıt': 'Dizel',
        'Vites': 'Otomatik',
        'KM': km,
        'Renk': color,
        'Kimden': 'Sahibinden',
        'Takas': 'Evet',
        '${AttributeGroup.equipment}Güvenlik': 'ABS, ESP, Hava Yastığı (Sürücü), Hava Yastığı (Yolcu), Isofix',
        '${AttributeGroup.equipment}Multimedya': 'Android Auto, Apple CarPlay, Bluetooth',
        '${AttributeGroup.equipment}İç Donanım': 'Geri Görüş Kamerası, Hız Sabitleme Sistemi, Start / Stop',
        for (final e in damage.entries) '${AttributeGroup.damage}${e.key}': e.value,
      };
      return ParsedListing(
        id: id,
        isDetail: true,
        url: 'https://www.sahibinden.com/ilan/ornek-ilan-$id/detay',
        title: title,
        price: price,
        currency: 'TL',
        location: city,
        category: category,
        summary: summarizeAttributes(attributes, category),
        description: description ?? 'Araç bakımlıdır, içinde sigara içilmemiştir. Tüm bakımları yetkili serviste yapıldı.',
        attributes: attributes,
        photos: [for (final suffix in const ['a', 'b', 'c']) PhotoRef(key: '$id$suffix', dir: 'https://ornek.invalid/')],
      );
    }

    for (final (i, (daysAgo, price)) in prices.indexed) {
      final last = i == prices.length - 1;
      await repo.applyCapture(page(price, description: last ? laterDescription : null), now: ago(daysAgo, 10 + i));
    }
    await addPhotos(id, house: false, tone: tone++);
    if (removed) await repo.markRemoved(id, now: ago(1));
  }

  await car('1900000001', 'SAHİBİNDEN HATASIZ BOYASIZ OCTAVIA', 'Skoda', 'Octavia', '1.6 TDI', 'Style',
      year: 2019, km: '128.000', city: 'Ankara / Çankaya / Ayrancı Mh.', prices: [(24, 1320000), (11, 1285000), (3, 1260000)]);
  await car('1900000002', 'DOKTORDAN TEMİZ AİLE ARACI', 'Skoda', 'Octavia', '1.5 TSI', 'Premium',
      year: 2021, km: '74.500', city: 'İzmir / Bornova / Kazımdirik Mh.', color: 'Gri', prices: [(18, 1540000)]);
  await car('1900000003', 'İLK SAHİBİNDEN, SERVİS BAKIMLI', 'Skoda', 'Octavia', '1.6 TDI', 'Optimal',
      year: 2018, km: '186.000', city: 'Bursa / Nilüfer / Görükle Mh.', color: 'Siyah',
      damage: const {'Boyalı': 'Sağ Ön Çamurluk, Kaput', 'Değişen': 'Sol Arka Kapı'},
      prices: [(30, 1090000), (9, 1120000)],
      laterDescription: 'Araç bakımlıdır. Kaput ve sağ ön çamurluk boyalıdır, sol arka kapı değişmiştir.');
  await car('1900000004', 'ACİL SATILIK COROLLA HYBRID', 'Toyota', 'Corolla', '1.8 Hybrid', 'Dream',
      year: 2020, km: '96.000', city: 'İstanbul / Kadıköy / Göztepe Mh.', prices: [(15, 1410000), (6, 1375000)]);
  await car('1900000005', 'GARAJ ARABASI, 42 BİN KM', 'Toyota', 'Corolla', '1.5', 'Flame X-Pack',
      year: 2022, km: '42.000', city: 'Antalya / Muratpaşa / Fener Mh.', color: 'Kırmızı', prices: [(8, 1495000)]);
  await car('1900000006', 'MEMURDAN, MASRAFSIZ', 'Toyota', 'Corolla', '1.6', 'Advance',
      year: 2017, km: '164.000', city: 'Konya / Selçuklu / Yazır Mh.', color: 'Gümüş Gri',
      prices: [(27, 985000), (20, 960000), (5, 940000)], removed: true);
  await car('1900000007', 'ŞEHİR İÇİ KULLANILDI, HATASIZ', 'Renault', 'Clio', '1.0 TCe', 'Touch',
      year: 2021, km: '58.000', city: 'Ankara / Etimesgut / Eryaman Mh.', color: 'Mavi', prices: [(12, 915000)]);
  await car('1900000008', 'BAYAN KULLANICIDAN TEMİZ CLIO', 'Renault', 'Clio', '1.5 Blue dCi', 'Icon',
      year: 2020, km: '81.000', city: 'Eskişehir / Tepebaşı / Batıkent Mh.', prices: [(21, 990000), (4, 1010000)]);

  // Sitenin kendi fiyat tarihçesinden alınmış gibi: takipten önceki fiyatlar.
  await repo.importSitePrices(
    '1900000001',
    [
      for (final (days, price) in const [(40, 1365000), (31, 1340000), (24, 1320000), (11, 1285000), (3, 1260000)])
        SitePricePoint(ago(days, 0), price, 'TL'),
    ],
    now: ago(2),
  );

  final searchId = await repo.getOrCreateSearch(
    'https://www.sahibinden.com/skoda-octavia?a4_max=1600000',
    'Octavia, 1.600.000 TL altı',
    now: ago(24),
  );
  await repo.applySearchCapture(
    [
      for (final id in const ['1900000001', '1900000002', '1900000003'])
        ParsedListing(id: id, isDetail: false, price: (await repo.getListing(id))!.price, currency: 'TL'),
    ],
    searchId: searchId,
    now: ago(1),
  );

  // ------------------------------------------------------------ emlak

  Future<void> home(
    String id,
    String title, {
    required String place,
    required String rooms,
    required int size,
    required String age,
    required String floor,
    required List<(int daysAgo, int price)> prices,
  }) async {
    ParsedListing page(int price) {
      const category = 'Emlak > Konut > Satılık > Daire';
      final attributes = {
        'İlan Tarihi': '20 Aralık',
        'Emlak Tipi': 'Satılık Daire',
        'm² (Brüt)': '$size',
        'm² (Net)': '${size - 12}',
        'Oda Sayısı': rooms,
        'Bina Yaşı': age,
        'Kat Sayısı': '5',
        'Bulunduğu Kat': floor,
        'Isıtma': 'Kombi (Doğalgaz)',
        'Aidat (TL)': '750',
        'Krediye Uygun': 'Evet',
        'Tapu Durumu': 'Kat Mülkiyetli',
        'Kimden': 'Sahibinden',
        '${AttributeGroup.features}Cephe': 'Doğu, Güney',
        '${AttributeGroup.features}İç Özellikler': 'Ankastre Fırın, Çelik Kapı, Duşakabin, Laminat Zemin',
        '${AttributeGroup.features}Ulaşım': 'Metro, Otobüs Durağı, Anayol',
      };
      return ParsedListing(
        id: id,
        isDetail: true,
        url: 'https://www.sahibinden.com/ilan/ornek-ilan-$id/detay',
        title: title,
        price: price,
        currency: 'TL',
        location: place,
        category: category,
        summary: summarizeAttributes(attributes, category),
        description: 'Ferah ve aydınlık daire. Okula, markete ve toplu taşımaya yürüme mesafesinde.',
        attributes: attributes,
        photos: [for (final suffix in const ['a', 'b']) PhotoRef(key: '$id$suffix', dir: 'https://ornek.invalid/')],
      );
    }

    for (final (i, (daysAgo, price)) in prices.indexed) {
      await repo.applyCapture(page(price), now: ago(daysAgo, 10 + i));
    }
    await addPhotos(id, house: true, tone: tone++);
  }

  await home('1900000101', 'METROYA YAKIN, MASRAFSIZ 3+1', place: 'Ankara / Çankaya / Ayrancı Mh.',
      rooms: '3+1', size: 135, age: '16-20 arası', floor: '3', prices: [(19, 7400000), (7, 7150000)]);
  await home('1900000102', 'YENİ BİNADA GÜNEY CEPHE 2+1', place: 'Ankara / Çankaya / Çayyolu Mh.',
      rooms: '2+1', size: 95, age: '2', floor: '4', prices: [(10, 6250000)]);
  await home('1900000103', 'SAHİBİNDEN GENİŞ AİLE DAİRESİ', place: 'Ankara / Çankaya / Bahçelievler Mh.',
      rooms: '4+1', size: 180, age: '26-30 arası', floor: '2', prices: [(25, 9900000), (14, 9600000), (2, 9350000)]);
  await home('1900000104', 'SİTE İÇİNDE, OTOPARKLI 3+1', place: 'Ankara / Etimesgut / Eryaman Mh.',
      rooms: '3+1', size: 140, age: '5-10 arası', floor: '6', prices: [(16, 5200000)]);
  await home('1900000105', 'PARK MANZARALI, BAKIMLI 2+1', place: 'Ankara / Etimesgut / Elvankent Mh.',
      rooms: '2+1', size: 105, age: '11-15 arası', floor: 'Yüksek Giriş', prices: [(22, 3650000), (8, 3800000)]);
}

// ---------------------------------------------------------------- çizimler

const _tones = [
  (Color(0xFF8FB8DE), Color(0xFFDCEAF6), Color(0xFF2F5D8A)),
  (Color(0xFFF2C7A5), Color(0xFFFBEADB), Color(0xFFB4532A)),
  (Color(0xFFA9D6B8), Color(0xFFE3F3E8), Color(0xFF2E7D5B)),
  (Color(0xFFCFC3E8), Color(0xFFEFEAF8), Color(0xFF5B4A9B)),
  (Color(0xFFE6D58F), Color(0xFFF8F1D4), Color(0xFF8A6D1F)),
  (Color(0xFFB9C4CE), Color(0xFFE9EDF0), Color(0xFF3F4C57)),
];

/// Fotoğraf yerine geçen sade bir çizim: renkli zemin üzerinde araç ya da ev.
Future<List<int>> _picture({required bool house, required int tone}) async {
  const w = 800.0, h = 600.0;
  final (sky, horizon, body) = _tones[tone % _tones.length];
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, w, h),
    Paint()..shader = ui.Gradient.linear(Offset.zero, const Offset(0, h), [sky, horizon]),
  );
  canvas.drawRect(const Rect.fromLTWH(0, h * 0.74, w, h * 0.26), Paint()..color = const Color(0x22000000));

  final fill = Paint()..color = body;
  final glass = Paint()..color = const Color(0xCCFFFFFF);
  final dark = Paint()..color = const Color(0xFF26323B);
  if (house) {
    canvas.drawPath(
      Path()
        ..moveTo(210, 290)
        ..lineTo(400, 150)
        ..lineTo(590, 290)
        ..close(),
      dark,
    );
    canvas.drawRect(const Rect.fromLTRB(250, 290, 550, 470), fill);
    canvas.drawRect(const Rect.fromLTRB(375, 370, 425, 470), dark);
    canvas.drawRect(const Rect.fromLTRB(280, 325, 345, 385), glass);
    canvas.drawRect(const Rect.fromLTRB(455, 325, 520, 385), glass);
  } else {
    canvas.drawPath(
      Path()
        ..moveTo(235, 335)
        ..lineTo(300, 250)
        ..lineTo(495, 250)
        ..lineTo(575, 335)
        ..close(),
      fill,
    );
    canvas.drawPath(
      Path()
        ..moveTo(270, 330)
        ..lineTo(312, 268)
        ..lineTo(390, 268)
        ..lineTo(390, 330)
        ..close(),
      glass,
    );
    canvas.drawPath(
      Path()
        ..moveTo(405, 330)
        ..lineTo(405, 268)
        ..lineTo(485, 268)
        ..lineTo(540, 330)
        ..close(),
      glass,
    );
    canvas.drawRRect(RRect.fromLTRBR(120, 330, 680, 440, const Radius.circular(38)), fill);
    for (final x in const [245.0, 560.0]) {
      canvas.drawCircle(Offset(x, 445), 56, dark);
      canvas.drawCircle(Offset(x, 445), 26, Paint()..color = const Color(0xFFB9C4CE));
    }
  }

  final image = await recorder.endRecording().toImage(w.toInt(), h.toInt());
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}
