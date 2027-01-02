import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ilan_takip/core/ai_prompt.dart';
import 'package:ilan_takip/data/ai_prompt_store.dart';
import 'package:ilan_takip/data/models.dart';
import 'package:ilan_takip/data/storage.dart';
import 'package:intl/date_symbol_data_local.dart';

Listing listing({
  Map<String, String>? attributes,
  String status = ListingStatus.active,
  String category = 'Vasıta > Otomobil > Skoda',
}) =>
    Listing(
      id: '1234567890',
      url: 'https://www.sahibinden.com/ilan/vasita-otomobil-skoda-temiz-aile-araci-1234567890/detay',
      title: 'TEMİZ AİLE ARACI',
      category: category,
      location: 'Tekirdağ / Çorlu / Önerler Mh.',
      price: 815000,
      currency: 'TL',
      firstPrice: 865000,
      prevPrice: 865000,
      description: 'Araç temizdir.\nTakas olur.',
      attributes: attributes ??
          {
            'Marka': 'Skoda',
            'Seri': 'Octavia',
            'Model': '1.6 TDI Optimal',
            'Yıl': '2018',
            'KM': '120.000',
            'Donanım · Güvenlik': 'ABS, ESP / VSA, Isofix',
            'Boya/Değişen · Boyalı': 'Kaput, Sol Ön Çamurluk',
          },
      status: status,
      hasDetail: true,
      firstSeen: DateTime(2027, 1, 1, 10),
      lastSeen: DateTime(2027, 1, 9, 18),
      changeCount: 0,
    );

ChangeRecord change(int day, String field, String? oldValue, String? newValue) => ChangeRecord(
      listingId: '1234567890',
      at: DateTime(2027, 1, day),
      field: field,
      oldValue: oldValue,
      newValue: newValue,
    );

void main() {
  setUpAll(() => initializeDateFormatting('tr'));

  test('araç ilanı için soruları ve ilanın tüm metnini içerir', () {
    final prompt = buildAiPrompt(listing(), const []);

    expect(prompt, startsWith('Aşağıda bir ikinci el araç ilanının bilgileri var.'));
    expect(prompt, contains('Bu marka, model ve motor için bilinen olumlu ve olumsuz yönler'));
    expect(prompt, contains('nelere dikkat etmeliyim'));
    expect(prompt, contains('bilmediğin şeyi uydurma'));

    expect(prompt, contains('Başlık: TEMİZ AİLE ARACI'));
    expect(prompt, contains('Araç: Skoda Octavia 1.6 TDI Optimal'));
    expect(prompt, contains('Fiyat: 815.000 TL'));
    expect(prompt, contains('Konum: Tekirdağ / Çorlu / Önerler Mh.'));
    expect(prompt, contains('--- ÖZELLİKLER ---\nMarka: Skoda\n'));
    expect(prompt, contains('KM: 120.000'));
    expect(prompt, contains('--- BOYA VE DEĞİŞEN ---\nBoyalı: Kaput, Sol Ön Çamurluk'));
    expect(prompt, contains('--- DONANIM ---\nGüvenlik: ABS, ESP / VSA, Isofix'));
    expect(prompt, contains('--- AÇIKLAMA (satıcının yazdığı metin) ---\nAraç temizdir.\nTakas olur.'));

    // Liste halindeki bölümler özellik tablosunda tekrar etmez.
    expect(prompt, isNot(contains('Donanım · Güvenlik')));
    expect(prompt, contains('1 Ocak 2027: ilk kayıt, fiyat 865.000 TL'));
    expect(prompt, contains('İlk kayıttan bu yana değişiklik kaydedilmedi.'));
    expect(prompt, endsWith('9 Ocak 2027: ilanın son görüldüğü tarih'));
  });

  test('takip geçmişini eskiden yeniye yazar', () {
    final prompt = buildAiPrompt(listing(), [
      change(7, 'attr:Donanım · Güvenlik', 'ABS, Isofix', 'ABS, ESP / VSA, Isofix'),
      change(5, ChangeField.photos, jsonEncode(['a']), jsonEncode(['b', 'c'])),
      change(3, ChangeField.price, '865000 TL', '815000 TL'),
      change(3, 'attr:KM', '240.000', '120.000'),
      change(5, ChangeField.description, 'eski', 'yeni'),
      change(8, 'attr:Boya/Değişen · Boyalı', null, 'Kaput, Sol Ön Çamurluk'),
    ]);
    final history = prompt.substring(prompt.indexOf('--- TAKİP GEÇMİŞİ'));
    final lines = history.split('\n').skip(1).toList();
    expect(lines, [
      '1 Ocak 2027: ilk kayıt, fiyat 865.000 TL',
      '3 Ocak 2027: fiyat 865.000 TL → 815.000 TL (-%5,8)',
      '3 Ocak 2027: KM değişti: 240.000 → 120.000',
      '5 Ocak 2027: fotoğraflar değişti: 2 eklendi, 1 çıkarıldı',
      '5 Ocak 2027: açıklama metni değiştirildi',
      '7 Ocak 2027: Donanım · Güvenlik değişti: eklendi: ESP / VSA',
      '8 Ocak 2027: Boya/Değişen · Boyalı eklendi: Kaput, Sol Ön Çamurluk',
      '9 Ocak 2027: ilanın son görüldüğü tarih',
    ]);
  });

  test('araç ve emlak olmayan ilanda genel sorular kullanılır, kaldırılan ilan belirtilir', () {
    final prompt = buildAiPrompt(
      listing(
        attributes: {'Marka': 'Apple', 'Model': 'iPhone 13', 'Dahili Hafıza': '128 GB'},
        status: ListingStatus.removed,
        category: 'İkinci El ve Sıfır Alışveriş > Cep Telefonu > Modeller',
      ),
      [change(6, ChangeField.status, ListingStatus.active, ListingStatus.removed)],
    );
    expect(prompt, startsWith('Aşağıda bir ilanın bilgileri var.'));
    expect(prompt, isNot(contains('ikinci el araç')));
    expect(prompt, isNot(contains('\nAraç: ')));
    expect(prompt, contains('Durum: İlan yayından kaldırılmış'));
    expect(prompt, contains('Dahili Hafıza: 128 GB'));
    expect(prompt, contains('6 Ocak 2027: ilan yayından kalktı'));
  });

  test('emlak ilanında emlak soruları, m² fiyatı ve ayrıntılı özellikler yazılır', () {
    final prompt = buildAiPrompt(
      listing(
        attributes: {
          'Emlak Tipi': 'Satılık Daire',
          'm² (Brüt)': '110',
          'm² (Net)': '100',
          'Oda Sayısı': '3+1',
          'Bina Yaşı': '26-30 arası',
          'Özellik · Cephe': 'Batı, Doğu',
        },
        category: 'Emlak > Konut > Satılık > Daire',
      ),
      const [],
    );
    expect(prompt, startsWith('Aşağıda bir emlak ilanının bilgileri var.'));
    expect(prompt, contains('Tapu, iskân'));
    expect(prompt, contains('bilmediğin şeyi uydurma'));
    expect(prompt, contains('Emlak: Satılık Daire · 3+1 · 110 m²'));
    expect(prompt, contains('Fiyat: 815.000 TL\nm² fiyatı: 7.409 TL'));
    expect(prompt, isNot(contains('\nAraç: ')));
    expect(prompt, contains('--- ÖZELLİKLER ---\nEmlak Tipi: Satılık Daire\n'));
    expect(prompt, contains('Bina Yaşı: 26-30 arası'));
    expect(prompt, contains('--- AYRINTILI ÖZELLİKLER ---\nCephe: Batı, Doğu'));
    expect(prompt, isNot(contains('Özellik · Cephe')));
  });

  test('düzenlenmiş sorular hazır metnin yerine geçer, boş metin hazır metne döner', () {
    const texts = AiPromptTexts(
      vehicle: '  Bu aracı 3 maddede özetle.\n',
      realEstate: 'Bu evi kısaca yorumla.',
      generic: '   ',
    );

    final vehicle = buildAiPrompt(listing(), const [], texts: texts);
    expect(vehicle, startsWith('Bu aracı 3 maddede özetle.\n\n===== İLAN =====\nBaşlık: TEMİZ AİLE ARACI'));
    expect(vehicle, isNot(contains('bilmediğin şeyi uydurma')));

    final home = buildAiPrompt(listing(attributes: {'Oda Sayısı': '3+1'}, category: 'Emlak > Konut'), const [], texts: texts);
    expect(home, startsWith('Bu evi kısaca yorumla.\n\n===== İLAN ====='));

    final generic = buildAiPrompt(
      listing(attributes: {'Marka': 'Apple'}, category: 'İkinci El ve Sıfır Alışveriş > Cep Telefonu'),
      const [],
      texts: texts,
    );
    expect(generic, startsWith('${AiPromptTexts.defaultGeneric}\n\n===== İLAN ====='));
  });

  test('sitenin fiyat tarihçesi alınmışsa fiyat geçmişi ayrı bölümde yazılır', () {
    final prices = [
      PricePoint(DateTime(2026, 12, 20), 900000, fromSite: true),
      PricePoint(DateTime(2026, 12, 25), 865000, fromSite: true),
      PricePoint(DateTime(2027, 1, 3, 10), 815000),
    ];
    final prompt = buildAiPrompt(listing(), const [], prices: prices);
    expect(
      prompt,
      contains('--- FİYAT GEÇMİŞİ (sitenin fiyat tarihçesi ve kendi kayıtlarım) ---\n'
          '20 Aralık 2026: 900.000 TL\n'
          '25 Aralık 2026: 865.000 TL (-%3,9)\n'
          '3 Ocak 2027: 815.000 TL (-%5,8)\n'),
    );
    expect(prompt.indexOf('--- FİYAT GEÇMİŞİ'), lessThan(prompt.indexOf('--- TAKİP GEÇMİŞİ')));

    // Yalnızca kendi kayıtlarımız varsa bölüm eklenmez: takip geçmişi zaten anlatır.
    final own = buildAiPrompt(listing(), const [], prices: [PricePoint(DateTime(2027, 1, 3), 815000)]);
    expect(own, isNot(contains('--- FİYAT GEÇMİŞİ')));
  });

  group('soruların saklanması', () {
    late Directory dir;
    late AiPromptStore store;
    File file() => File('${dir.path}/${AiPromptStore.fileName}');

    setUp(() {
      dir = Directory.systemTemp.createTempSync('ilan_takip_sorular');
      store = AiPromptStore(AppStorage(dir));
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test('kayıt yokken hazır metinler gelir', () async {
      final texts = await store.load();
      expect(texts.vehicle, AiPromptTexts.defaultVehicle);
      expect(texts.generic, AiPromptTexts.defaultGeneric);
      expect(texts.vehicle, contains('ikinci el araç'));
      expect(texts.vehicle, contains('bilmediğin şeyi uydurma'));
    });

    test('yalnızca değiştirilen metin saklanır', () async {
      await store.save(const AiPromptTexts(vehicle: 'Kısaca yorumla.\nÇok "uzun" yazma.  '));
      expect(jsonDecode(file().readAsStringSync()), {'vehicle': 'Kısaca yorumla.\nÇok "uzun" yazma.'});

      final texts = await store.load();
      expect(texts.vehicle, 'Kısaca yorumla.\nÇok "uzun" yazma.');
      expect(texts.generic, AiPromptTexts.defaultGeneric);
    });

    test('emlak soruları ayrı saklanır', () async {
      await store.save(const AiPromptTexts(realEstate: 'Bu evi yorumla.'));
      expect(jsonDecode(file().readAsStringSync()), {'realEstate': 'Bu evi yorumla.'});
      final texts = await store.load();
      expect(texts.realEstate, 'Bu evi yorumla.');
      expect(texts.vehicle, AiPromptTexts.defaultVehicle);
      expect(AiPromptTexts.defaultRealEstate, contains('emlak ilanının'));
    });

    test('hazır metne dönülünce ya da metin boşaltılınca kayıt silinir', () async {
      await store.save(const AiPromptTexts(vehicle: 'Özel', generic: 'Özel 2'));
      expect(file().existsSync(), isTrue);

      await store.save(const AiPromptTexts(vehicle: '  ', generic: '${AiPromptTexts.defaultGeneric}\n'));
      expect(file().existsSync(), isFalse);
      expect((await store.load()).vehicle, AiPromptTexts.defaultVehicle);
    });

    test('bozuk kayıt hazır metne düşer', () async {
      file().writeAsStringSync('{bozuk');
      expect((await store.load()).vehicle, AiPromptTexts.defaultVehicle);
      file().writeAsStringSync('{"vehicle": 5, "generic": "Özel"}');
      final texts = await store.load();
      expect(texts.vehicle, AiPromptTexts.defaultVehicle);
      expect(texts.generic, 'Özel');
    });
  });
}
