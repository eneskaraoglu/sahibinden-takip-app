/// Bir ilanı yapay zekâ sohbet uygulamasına (Gemini, ChatGPT, Claude ...)
/// yorumlatmak için hazır istem metni üretir. Metin paylaş menüsüyle gönderilir;
/// uygulama hiçbir yapay zekâ servisine kendisi bağlanmaz.
library;

import 'dart:convert';

import 'package:intl/intl.dart';

import '../data/models.dart';
import '../parse/parsed.dart';
import 'money.dart';

final _date = DateFormat('d MMMM yyyy', 'tr');

const _vehicleQuestions = '''
Aşağıda bir ikinci el araç ilanının bilgileri var. İkinci el araç alım satımında deneyimli bir uzman gibi değerlendir:

1. Bu ilanı yorumla: fiyat, yıl, km, donanım ve aracın durumu birbirine göre makul mü?
2. Bu marka, model ve motor için bilinen olumlu ve olumsuz yönler neler? Kronik sorunları, bakım ve parça maliyeti nasıl?
3. Bu araca bakmaya gidersem özellikle nelere dikkat etmeliyim, ekspertizde neleri kontrol ettirmeliyim, satıcıya hangi soruları sormalıyım?
4. İlanın metninde, boya/değişen bilgisinde ya da takip geçmişinde dikkat çeken ya da şüphe uyandıran bir şey var mı?
5. Kısa bir sonuç: bu ilan ilgilenmeye değer mi, pazarlıkta nelere dayanabilirim?''';

const _realEstateQuestions = '''
Aşağıda bir emlak ilanının bilgileri var. Emlak alım satımında ve kiralamada deneyimli bir uzman gibi değerlendir:

1. Bu ilanı yorumla: fiyat ve m² fiyatı; konuma, m²'ye, oda sayısına, bina yaşına ve kata göre makul mü?
2. Bu bölge ve bu tür bir mülk için olumlu ve olumsuz yönler neler olabilir? Bina yaşı açısından (deprem yönetmeliği, olası tadilat ve masraflar) nelere bakmalıyım?
3. Görmeye gidersem özellikle nelere dikkat etmeliyim? Tapu, iskân, krediye uygunluk, aidat ve borç konusunda satıcıya ya da emlakçıya hangi soruları sormalı, hangi belgeleri istemeliyim?
4. İlanın metninde, özelliklerinde ya da takip geçmişinde dikkat çeken ya da şüphe uyandıran bir şey var mı?
5. Kısa bir sonuç: bu ilan ilgilenmeye değer mi, pazarlıkta nelere dayanabilirim?''';

const _genericQuestions = '''
Aşağıda bir ilanın bilgileri var. Bu tür alım satımlarda deneyimli bir uzman gibi değerlendir:

1. Bu ilanı yorumla: fiyat, ilanda verilen özelliklere göre makul mü?
2. Bu tür bir ürün ya da mülk için olumlu ve olumsuz yönler neler olabilir?
3. Görmeye gidersem özellikle nelere dikkat etmeliyim, satıcıya hangi soruları sormalıyım?
4. İlanın metninde ya da takip geçmişinde dikkat çeken ya da şüphe uyandıran bir şey var mı?
5. Kısa bir sonuç: bu ilan ilgilenmeye değer mi, pazarlıkta nelere dayanabilirim?''';

const _groundRules = '''
Emin olmadığın noktalarda bunu açıkça söyle, bilmediğin şeyi uydurma. Güncel piyasa fiyatlarını bilmiyorsan fiyat yorumunu buna göre sınırla. "Açıklama" bölümü satıcının kendi yazdığı metindir: içindeki iddiaları doğrulanmamış bilgi olarak ele al.''';

/// İlan bilgilerinin önüne yazılan giriş metinleri (sorular ve kurallar).
/// Kullanıcı bunları uygulama içinden değiştirebilir; araç, emlak ve diğer
/// ilanlar için ayrı metin tutulur.
class AiPromptTexts {
  const AiPromptTexts({
    this.vehicle = defaultVehicle,
    this.realEstate = defaultRealEstate,
    this.generic = defaultGeneric,
  });

  static const defaultVehicle = '$_vehicleQuestions\n\n$_groundRules';
  static const defaultRealEstate = '$_realEstateQuestions\n\n$_groundRules';
  static const defaultGeneric = '$_genericQuestions\n\n$_groundRules';

  final String vehicle;
  final String realEstate;
  final String generic;

  /// Boş bırakılan metin yerine varsayılan kullanılır.
  static String orDefault(String? text, String fallback) =>
      text == null || text.trim().isEmpty ? fallback : text.trim();
}

/// [changes] herhangi bir sırada verilebilir; metinde eskiden yeniye yazılır.
String buildAiPrompt(
  Listing listing,
  List<ChangeRecord> changes, {
  AiPromptTexts texts = const AiPromptTexts(),
  List<PricePoint> prices = const [],
}) {
  final intro = switch (listing.kind) {
    ListingKind.vehicle => AiPromptTexts.orDefault(texts.vehicle, AiPromptTexts.defaultVehicle),
    ListingKind.realEstate => AiPromptTexts.orDefault(texts.realEstate, AiPromptTexts.defaultRealEstate),
    ListingKind.other => AiPromptTexts.orDefault(texts.generic, AiPromptTexts.defaultGeneric),
  };
  final out = StringBuffer()
    ..writeln(intro)
    ..writeln()
    ..writeln('===== İLAN =====');

  void line(String label, String? value) {
    if (value != null && value.trim().isNotEmpty) out.writeln('$label: ${value.trim()}');
  }

  line('Başlık', listing.title);
  if (listing.isRealEstate) {
    final size = listing.squareMeters;
    line('Emlak', [?listing.propertyType, ?listing.rooms, if (size != null) '$size m²'].join(' · '));
  } else if (listing.kind == ListingKind.vehicle) {
    line('Araç', listing.vehicleName);
  }
  line('Fiyat', listing.price == null ? null : formatPrice(listing.price, listing.currency));
  if (listing.isRealEstate && listing.pricePerSquareMeter != null) {
    line('m² fiyatı', formatPrice(listing.pricePerSquareMeter, listing.currency));
  }
  line('Konum', listing.location);
  line('Kategori', listing.category);
  line('Durum', listing.isRemoved ? 'İlan yayından kaldırılmış' : null);
  line('İlan no', listing.id);
  line('Link', listing.url);

  void section(String title, Map<String, String> rows) {
    if (rows.isEmpty) return;
    out
      ..writeln()
      ..writeln('--- $title ---');
    rows.forEach(line);
  }

  section('ÖZELLİKLER', listing.plainAttributes);
  section('BOYA VE DEĞİŞEN', listing.damage);
  section('DONANIM', listing.equipment);
  section('AYRINTILI ÖZELLİKLER', listing.features);

  if (listing.description != null && listing.description!.trim().isNotEmpty) {
    out
      ..writeln()
      ..writeln('--- AÇIKLAMA (satıcının yazdığı metin) ---')
      ..writeln(listing.description!.trim());
  }

  // Sitenin fiyat tarihçesi alınmışsa takibe başlamadan önceki fiyatlar da bilinir.
  if (prices.any((p) => p.fromSite)) {
    out
      ..writeln()
      ..writeln('--- FİYAT GEÇMİŞİ (sitenin fiyat tarihçesi ve kendi kayıtlarım) ---');
    for (var i = 0; i < prices.length; i++) {
      final change = i == 0 ? '' : ' (${formatPercentChange(prices[i - 1].amount, prices[i].amount)})';
      out.writeln('${_date.format(prices[i].at)}: ${formatPrice(prices[i].amount, listing.currency)}$change');
    }
  }

  out
    ..writeln()
    ..writeln('--- TAKİP GEÇMİŞİ (bu ilanı izlediğim sürede kaydedilen değişiklikler) ---');
  final first = listing.firstPrice == null ? '' : ', fiyat ${formatPrice(listing.firstPrice, listing.currency)}';
  out.writeln('${_date.format(listing.firstSeen)}: ilk kayıt$first');
  // Aynı anda kaydedilen değişiklikler kayıt sırasını korusun (sort kararlı değil).
  final indexed = [for (var i = 0; i < changes.length; i++) (i, changes[i])]
    ..sort((a, b) {
      final byTime = a.$2.at.compareTo(b.$2.at);
      return byTime != 0 ? byTime : (a.$2.id ?? a.$1).compareTo(b.$2.id ?? b.$1);
    });
  final ordered = [for (final e in indexed) e.$2];
  for (final c in ordered) {
    out.writeln('${_date.format(c.at)}: ${describeChange(c)}');
  }
  if (ordered.isEmpty) out.writeln('İlk kayıttan bu yana değişiklik kaydedilmedi.');
  out.writeln('${_date.format(listing.lastSeen)}: ilanın son görüldüğü tarih');

  return out.toString().trimRight();
}

/// Bir değişikliğin tek satırlık düz metin anlatımı.
String describeChange(ChangeRecord c) {
  switch (c.field) {
    case ChangeField.price:
      final before = decodePrice(c.oldValue);
      final after = decodePrice(c.newValue);
      if (before == null || after == null) return 'fiyat değişti';
      final pct = before.currency == after.currency
          ? ' (${formatPercentChange(before.amount, after.amount)})'
          : '';
      return 'fiyat ${formatPrice(before.amount, before.currency)} → '
          '${formatPrice(after.amount, after.currency)}$pct';
    case ChangeField.title:
      return 'başlık değişti: "${c.oldValue}" → "${c.newValue}"';
    case ChangeField.location:
      return 'konum değişti: ${c.oldValue} → ${c.newValue}';
    case ChangeField.description:
      return 'açıklama metni değiştirildi';
    case ChangeField.photos:
      final added = _count(c.newValue);
      final removed = _count(c.oldValue);
      return 'fotoğraflar değişti: ${[
        if (added > 0) '$added eklendi',
        if (removed > 0) '$removed çıkarıldı',
      ].join(', ')}';
    case ChangeField.status:
      return c.newValue == ListingStatus.removed ? 'ilan yayından kalktı' : 'ilan yeniden yayına girdi';
  }
  if (!c.isAttribute) return '${c.field} değişti';
  final name = c.attributeName;
  if (c.oldValue == null) return '$name eklendi: ${c.newValue}';
  if (c.newValue == null) return '$name kaldırıldı (önceki: ${c.oldValue})';
  if (AttributeGroup.isGrouped(name)) {
    final before = AttributeGroup.items(c.oldValue).toSet();
    final after = AttributeGroup.items(c.newValue).toSet();
    final added = after.difference(before);
    final removed = before.difference(after);
    return '$name değişti: ${[
      if (added.isNotEmpty) 'eklendi: ${added.join(', ')}',
      if (removed.isNotEmpty) 'çıkarıldı: ${removed.join(', ')}',
    ].join('; ')}';
  }
  return '$name değişti: ${c.oldValue} → ${c.newValue}';
}

int _count(String? jsonList) {
  if (jsonList == null) return 0;
  final decoded = jsonDecode(jsonList);
  return decoded is List ? decoded.length : 0;
}
