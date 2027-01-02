/// Kaydedilen sayfa HTML'inden ilan bilgilerini çıkarır.
///
/// Ayrıştırma bilerek uygulama içi tarayıcıda değil burada, saf Dart ile
/// yapılır: böylece birim testleriyle sınanabilir ve sitenin yapısı
/// değiştiğinde saklanan ham HTML yeniden işlenebilir.
library;

import 'dart:convert';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

import '../core/links.dart';
import '../core/money.dart';
import 'parsed.dart';

final _photoRe = RegExp(
  // Fotoğraflar iki sunucudan gelir: i0.shbdn.com ve (mobil listede) image5.sahibinden.com.
  r'(https?://(?:[a-z0-9.\-]*shbdn\.com|image\d*\.sahibinden\.com)/photos/(?:\d+/)+)'
  r'(?:[a-z0-9]+_)?(\d{6,}[a-z0-9]*)\.(?:jpe?g|png|webp|avif)',
  caseSensitive: false,
);

final _removedRe = RegExp(
  r'[İi]lan[ıi]?\s+(?:artık\s+)?yayında\s+değil|yayından\s+kald[ıi]r[ıi]l|'
  r'[İi]lan\s+bulunamad[ıi]|yayın\s+süresi\s+(?:dolmuş|sona\s+er)',
  caseSensitive: false,
  unicode: true,
);

final _listingHrefRe = RegExp(r'/(?:ilan|listing)/[^"\s?#]*-(\d{8,12})(?:/|$)');

/// [hiddenIds]: sayfanın kendi stiliyle gizlediği, yani kullanıcının ekranda
/// görmediği liste satırlarının ilan numaraları. Uygulama yalnızca kullanıcının
/// gördüğünü kaydeder; bu satırlar listeye alınmaz.
ParsedPage parsePage(String html, String url, {Set<String> hiddenIds = const {}}) {
  final doc = html_parser.parse(html);
  final uri = Uri.tryParse(url);
  final pageTitle = _clean(doc.querySelector('title')?.text);
  final jsonLd = _readJsonLd(doc);

  // Betik ve şablon içerikleri metin aramalarını yanıltmasın.
  for (final e in doc.querySelectorAll('script, style, noscript, template')) {
    e.remove();
  }

  final historyListingId = uri == null ? null : priceHistoryListingIdFromUri(uri);
  if (historyListingId != null) {
    final history = _parsePriceHistory(doc, historyListingId);
    return ParsedPage(
      kind: history == null ? PageKind.unknown : PageKind.priceHistory,
      url: url,
      pageTitle: pageTitle,
      listingId: historyListingId,
      history: history,
    );
  }

  final urlListingId = uri == null ? null : listingIdFromUri(uri);
  final hasStrongMarkers = doc.querySelector('#classifiedId') != null ||
      doc.querySelector('.classifiedPriceValue') != null ||
      doc.querySelector('.classifiedInfoItem, .classified-info-item') != null;

  if (urlListingId != null || hasStrongMarkers) {
    if (!hasStrongMarkers && urlListingId != null && _looksRemoved(doc)) {
      return ParsedPage(
        kind: PageKind.removed,
        url: url,
        pageTitle: pageTitle,
        listingId: urlListingId,
      );
    }
    final detail = _parseDetail(doc, html, uri, jsonLd, hasStrongMarkers);
    if (detail != null) {
      return ParsedPage(kind: PageKind.detail, url: url, pageTitle: pageTitle, detail: detail);
    }
    // İlan adresi ama ilan okunamadı: büyük olasılıkla giriş/doğrulama sayfası.
    return ParsedPage(kind: PageKind.unknown, url: url, pageTitle: pageTitle, listingId: urlListingId);
  }

  final items = _parseSearch(doc, uri, jsonLd)..removeWhere((item) => hiddenIds.contains(item.id));
  if (items.isNotEmpty) {
    return ParsedPage(kind: PageKind.search, url: url, pageTitle: pageTitle, items: items);
  }
  return ParsedPage(kind: PageKind.unknown, url: url, pageTitle: pageTitle);
}

// ------------------------------------------------------------ fiyat tarihçesi

/// Sitenin "Fiyat Tarihçesi" sayfası. Sayfa tanınmazsa ya da bir satırı
/// okunamazsa null döner: eksik bir geçmiş kaydetmektense hiç kaydetmemek iyidir.
ParsedPriceHistory? _parsePriceHistory(Document doc, String listingId) {
  final container = doc.querySelector(
    'efes-my-favorite-price-history, .price-history-wrapper, .price-history-summary',
  );
  if (container == null) return null;
  final points = <SitePricePoint>[];
  for (final row in doc.querySelectorAll('table.history-table tbody tr')) {
    final cells = row.querySelectorAll('td');
    if (cells.length < 2) return null;
    // İlk ve son satırda tarih bir etiketin ("Favoriye Eklendiğindeki Fiyat") altındadır.
    final day = parseSiteDate(row.querySelector('.inner-date')?.text ?? cells.first.text);
    final money = parseMoney(row.querySelector('.price')?.text ?? cells.last.text);
    if (day == null || money == null) return null;
    if (points.isNotEmpty && day.isBefore(points.last.day)) return null;
    points.add(SitePricePoint(day, money.amount, money.currency));
  }
  return ParsedPriceHistory(listingId, points);
}

const _months = {
  'ocak': 1, 'şubat': 2, 'subat': 2, 'mart': 3, 'nisan': 4, 'mayıs': 5, 'mayis': 5, 'haziran': 6,
  'temmuz': 7, 'ağustos': 8, 'agustos': 8, 'eylül': 9, 'eylul': 9, 'ekim': 10, 'kasım': 11,
  'kasim': 11, 'aralık': 12, 'aralik': 12, //
  'january': 1, 'february': 2, 'march': 3, 'april': 4, 'may': 5, 'june': 6, 'july': 7,
  'august': 8, 'september': 9, 'october': 10, 'november': 11, 'december': 12,
};
final _siteDateRe = RegExp(r'(\d{1,2})\s+([^\s\d.,]+)\s+(\d{4})');

/// "31 Aralık 2026" biçimindeki tarihi okur; okuyamazsa null döner.
DateTime? parseSiteDate(String? text) {
  if (text == null) return null;
  final m = _siteDateRe.firstMatch(text);
  if (m == null) return null;
  final day = int.parse(m.group(1)!);
  final month = _months[m.group(2)!.toLowerCase()];
  final year = int.parse(m.group(3)!);
  if (month == null || year < 2000) return null;
  final date = DateTime(year, month, day);
  return date.month == month && date.day == day ? date : null;
}

// ---------------------------------------------------------------- ilan sayfası

ParsedListing? _parseDetail(
  Document doc,
  String rawHtml,
  Uri? uri,
  List<Map<String, dynamic>> jsonLd,
  bool hasStrongMarkers,
) {
  final id = _detailId(doc, uri);
  if (id == null) return null;

  // Masaüstü sayfada fiyat ayrı bir başlıkta, mobil sayfada özellik
  // listesinin "Fiyat" satırındadır.
  Money? money = parseMoney(_firstText(doc, const [
    '.classifiedPriceValue',
    '.classifiedInfo h3',
    '.classified-info-item dd.price',
    '[itemprop="price"]',
  ]));
  money ??= parseMoney(doc.querySelector('#favoriteClassifiedPrice')?.attributes['value']);
  final ldProduct = _jsonLdProductFor(jsonLd, id);
  money ??= _moneyFromOffer(ldProduct?['offers']);
  if (money == null) {
    final amount = doc.querySelector('meta[property="product:price:amount"]')?.attributes['content'];
    final cur = doc.querySelector('meta[property="product:price:currency"]')?.attributes['content'];
    final parsed = amount == null ? null : double.tryParse(amount);
    if (parsed != null) money = Money(parsed.round(), normalizeCurrency(cur ?? 'TL'));
  }

  if (money == null && !hasStrongMarkers) return null;

  final attributes = _detailAttributes(doc);
  final title = _firstText(doc, const ['.classifiedDetailTitle h1', 'h1.classified-title', 'h1']) ??
      _clean(ldProduct?['name']?.toString()) ??
      _clean(doc.querySelector('meta[property="og:title"]')?.attributes['content']);

  final descEl = doc.querySelector('#classifiedDescription') ??
      doc.querySelector('#descriptionBottomSheet') ??
      doc.querySelector('[itemprop="description"]');
  final description = descEl == null ? null : _blockText(descEl);

  final location = _detailLocation(doc);

  final photos = _detailPhotos(doc, rawHtml, id);
  final category = _breadcrumb(doc, jsonLd);
  if (kindOfCategory(category) == ListingKind.realEstate || attributes.containsKey('Emlak Tipi')) {
    _asRealEstateFeatures(attributes);
  }

  final canonical = doc.querySelector('link[rel="canonical"]')?.attributes['href'] ??
      doc.querySelector('meta[property="og:url"]')?.attributes['content'];
  final canonicalUri = canonical == null ? null : Uri.tryParse(canonical);
  final url = (canonicalUri != null && listingIdFromUri(canonicalUri) == id)
      ? canonicalUri.toString()
      : uri?.replace(query: null, fragment: null).toString().replaceFirst(RegExp(r'[?#]$'), '');

  return ParsedListing(
    id: id,
    isDetail: true,
    url: url,
    title: title,
    price: money?.amount,
    currency: money?.currency,
    location: location,
    summary: summarizeAttributes(attributes, category),
    category: category,
    description: (description == null || description.isEmpty) ? null : description,
    thumbUrl: photos.isEmpty ? null : photos.first.mediumUrl,
    isFavorite: _isFavorite(doc),
    attributes: attributes,
    photos: photos,
  );
}

final _favoriteInitRe = RegExp(r'isFavorited\s*=\s*(true|false)');

/// Favori düğmesinin durumu: sayfa ilk durumunu düğmenin üzerinde taşır,
/// sonradan değişirse "favorited" sınıfı eklenir.
bool? _isFavorite(Document doc) {
  final button = doc.querySelector('a.favorite[ng-init], a.favorite.icon');
  if (button == null) return null;
  if (button.classes.contains('favorited')) return true;
  final m = _favoriteInitRe.firstMatch(button.attributes['ng-init'] ?? '');
  return m == null ? null : m.group(1) == 'true';
}

String? _detailId(Document doc, Uri? uri) {
  final idEl = doc.querySelector('#classifiedId');
  final candidates = <String?>[
    idEl?.attributes['data-classifiedid'],
    idEl?.text,
    doc.querySelector('#classifiedIdValue')?.attributes['value'],
  ];
  for (final c in candidates) {
    final digits = c?.replaceAll(RegExp(r'\D'), '') ?? '';
    if (digits.length >= 8 && digits.length <= 12) return digits;
  }
  if (uri != null) {
    final fromUrl = listingIdFromUri(uri);
    if (fromUrl != null) return fromUrl;
  }
  final og = doc.querySelector('meta[property="og:url"]')?.attributes['content'];
  final ogUri = og == null ? null : Uri.tryParse(og);
  return ogUri == null ? null : listingIdFromUri(ogUri);
}

Map<String, String> _detailAttributes(Document doc) {
  final out = <String, String>{};

  void add(String? k, String? v) {
    final key = _clean(k)?.replaceFirst(RegExp(r'\s*:$'), '');
    final value = _clean(v);
    if (key == null || value == null) return;
    if (key.length > 60 || value.length > 200) return;
    // İlan numarası kimliktir, fiyat ayrıca izlenir: ikisi de özellik sayılmaz.
    if (key == 'İlan No' || key == 'Fiyat') return;
    out.putIfAbsent(key, () => value);
  }

  for (final item in doc.querySelectorAll('.classifiedInfoItem, .classified-info-item')) {
    add(item.querySelector('dt')?.text, item.querySelector('dd')?.text);
  }
  if (out.isEmpty) {
    for (final li in doc.querySelectorAll('.classifiedInfoList li')) {
      add(li.querySelector('strong')?.text, li.querySelector('span')?.text);
    }
  }
  if (out.isEmpty) {
    for (final dl in doc.querySelectorAll('dl')) {
      String? pendingKey;
      for (final child in dl.querySelectorAll('dt, dd')) {
        if (child.localName == 'dt') {
          pendingKey = child.text;
        } else if (pendingKey != null) {
          add(pendingKey, child.text);
          pendingKey = null;
        }
      }
    }
  }
  out.addAll(_groupedAttributes(doc));
  return out;
}

/// Emlak ilanlarında sayfadaki özellik grupları (Cephe, İç Özellikler, Muhit
/// ...) araçlardaki donanım gruplarıyla aynı yapıdadır; ayrı bir ön ekle
/// saklanır. Doldurulmamış ("Belirtilmemiş") gruplar alınmaz.
void _asRealEstateFeatures(Map<String, String> attributes) {
  final keys = attributes.keys.where((k) => k.startsWith(AttributeGroup.equipment)).toList();
  for (final key in keys) {
    final value = attributes.remove(key)!;
    if (value == 'Belirtilmemiş') continue;
    attributes['${AttributeGroup.features}${key.substring(AttributeGroup.equipment.length)}'] = value;
  }
}

/// Donanım ve boya/değişen bölümlerini okur (bkz. [AttributeGroup]).
Map<String, String> _groupedAttributes(Document doc) {
  final out = <String, String>{};

  // Donanım: her grup bir başlık ve virgülle ayrılmış özellik listesidir.
  for (final li in doc.querySelectorAll('ul.detail-group > li')) {
    final heading = _clean(li.querySelector('h3')?.text);
    final value = _clean(li.querySelector('span')?.text);
    if (heading == null || value == null) continue;
    out.putIfAbsent('${AttributeGroup.equipment}$heading', () => value);
  }

  // Boya/değişen: bir durum başlığı (Boyalı, Değişen, Orijinal ...) ve
  // ardından o durumdaki parçalar gelir.
  final groups = <String, List<String>>{};
  for (final list in doc.querySelectorAll('.car-damage-info-list')) {
    var current = 'Bilgi';
    for (final li in list.querySelectorAll('li')) {
      final text = _clean(li.text);
      if (text == null) continue;
      if (li.classes.contains('pair-title')) {
        current = text;
      } else {
        groups.putIfAbsent(current, () => <String>[]).add(text);
      }
    }
  }
  groups.forEach((status, parts) {
    out['${AttributeGroup.damage}$status'] = parts.join(AttributeGroup.separator);
  });
  return out;
}

List<PhotoRef> _detailPhotos(Document doc, String rawHtml, String id) {
  final seen = <String>{};
  final out = <PhotoRef>[];

  void scan(String text, {required bool requireIdPrefix}) {
    for (final m in _photoRe.allMatches(text)) {
      final key = m.group(2)!;
      if (requireIdPrefix && !key.startsWith(id)) continue;
      if (seen.add(key)) out.add(PhotoRef(key: key, dir: m.group(1)!));
    }
  }

  // Sayfadaki benzer ilanların fotoğrafları karışmasın diye yalnızca dosya adı
  // bu ilanın numarasıyla başlayanlar alınır.
  scan(rawHtml.replaceAll(r'\/', '/'), requireIdPrefix: true);
  if (out.isEmpty) {
    for (final box in doc.querySelectorAll('.classifiedDetailPhotos, .classifiedDetailThumbList')) {
      scan(box.outerHtml, requireIdPrefix: false);
    }
  }
  return out;
}

const _homeNames = {'Anasayfa', 'Ana Sayfa'};

/// Konumu "İl / İlçe / Mahalle" biçiminde okur.
String? _detailLocation(Document doc) {
  final direct = _clean(
    (doc.querySelector('.classifiedLocation') ?? doc.querySelector('.classifiedInfo h2'))?.text,
  );
  if (direct != null) return direct;

  // Mobil sayfa: adres, her parçası ayrı link olan bir satırdır.
  final parts = doc
      .querySelectorAll('a[track-label^="Adres Breadcrumb"]')
      .map((a) => _clean(a.text))
      .whereType<String>()
      .toList();
  if (parts.isNotEmpty) return parts.join(' / ');

  final compact = _clean(doc.querySelector('.classified-location')?.text);
  return compact?.replaceAll(', ', ' / ');
}

String? _breadcrumb(Document doc, List<Map<String, dynamic>> jsonLd) {
  for (final node in jsonLd) {
    if (node['@type'] != 'BreadcrumbList') continue;
    final items = node['itemListElement'];
    if (items is! List) continue;
    final names = <String>[];
    for (final it in items) {
      if (it is! Map) continue;
      final name = _clean((it['name'] ?? (it['item'] is Map ? it['item']['name'] : null))?.toString());
      if (name != null && !_homeNames.contains(name)) names.add(name);
    }
    if (names.isNotEmpty) return names.join(' > ');
  }
  final links = doc.querySelectorAll('.classifiedBreadCrumb a, .breadcrumb a');
  final names = [
    for (final a in links)
      if (_clean(a.text) != null && !_homeNames.contains(_clean(a.text))) _clean(a.text)!,
  ];
  return names.isEmpty ? null : names.join(' > ');
}

/// Listede gösterilecek kısa özeti özelliklerden üretir.
String? summarizeAttributes(Map<String, String> attrs, String? category) {
  if (attrs.isEmpty) return null;
  final parts = <String>[];

  // Emlak: "Satılık Daire · 3+1 · 110 m²".
  if (kindOfCategory(category) == ListingKind.realEstate || attrs.containsKey('Emlak Tipi')) {
    final type = attrs['Emlak Tipi'] ?? propertyTypeFromCategory(category);
    final size = attrs['m² (Brüt)'] ?? attrs['m²'] ?? attrs['m² (Net)'];
    final summary = [?type, ?attrs['Oda Sayısı'], if (size != null) '$size m²'].join(' · ');
    if (summary.isNotEmpty) return summary;
  }

  // Model çoğu zaman seri adını da içerir ("A3" + "A3 Sportback"): tekrar etmesin.
  final series = attrs['Seri'];
  final model = attrs['Model'];
  final showSeries = series != null && !(model?.startsWith(series) ?? false);
  final name = [attrs['Marka'], if (showSeries) series, model].whereType<String>().join(' ');
  if (name.isNotEmpty) parts.add(name);
  if (attrs['Yıl'] != null) parts.add(attrs['Yıl']!);
  if (attrs['KM'] != null) parts.add('${attrs['KM']} km');
  if (parts.isNotEmpty) return parts.join(' · ');

  const skip = {'İlan Tarihi', 'Kimden', 'Takas'};
  for (final e in attrs.entries) {
    if (skip.contains(e.key) || AttributeGroup.isGrouped(e.key)) continue;
    parts.add('${e.key}: ${e.value}');
    if (parts.length == 3) break;
  }
  return parts.isEmpty ? null : parts.join(' · ');
}

bool _looksRemoved(Document doc) {
  final text = doc.body?.text ?? '';
  return _removedRe.hasMatch(text);
}

// ---------------------------------------------------------------- arama listesi

/// Mobil listede kategori yolu satır linkinin tıklama bilgisinde durur:
/// "CategoryBreadcrumb{id=5034, label=Opel}".
final _breadcrumbLabelRe = RegExp(r'label=([^}]*)\}');

/// Listedeki yapısal veriden (JSON-LD) km, renk ve vitesi ekler; satırdan
/// okunmuş değerlerin üzerine yazmaz.
void _addStructuredAttributes(ParsedListing p, Map<String, dynamic> node) {
  final mileage = node['mileageFromOdometer'];
  final first = mileage is List && mileage.isNotEmpty ? mileage.first : mileage;
  final km = int.tryParse((first is Map ? first['value'] : first)?.toString() ?? '');
  if (km != null) p.attributes.putIfAbsent('KM', () => _groupThousands(km));
  final color = _clean(node['color']?.toString());
  if (color != null) p.attributes.putIfAbsent('Renk', () => color);
  final gear = _clean(node['vehicleTransmission']?.toString());
  if (gear != null) p.attributes.putIfAbsent('Vites', () => gear);

  // Emlak: oda sayısı ve (brüt) m².
  final rooms = _clean(node['numberOfRooms']?.toString());
  if (rooms != null) p.attributes.putIfAbsent('Oda Sayısı', () => rooms);
  final floorSize = node['floorSize'];
  final size = _clean((floorSize is Map ? floorSize['value'] : floorSize)?.toString());
  if (size != null) p.attributes.putIfAbsent('m² (Brüt)', () => size);
  final address = node['address'];
  if (p.location == null && address is Map) {
    final place = [address['addressRegion'], address['addressLocality']]
        .map((e) => _clean(e?.toString()))
        .whereType<String>()
        .join(' / ');
    if (place.isNotEmpty) p.location = place;
  }
}

/// 24229 -> "24.229" (ilan sayfasındaki yazımla aynı).
String _groupThousands(int n) => n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => '.');

List<ParsedListing> _parseSearch(Document doc, Uri? uri, List<Map<String, dynamic>> jsonLd) {
  final byId = <String, ParsedListing>{};

  // 1) Masaüstü tablo görünümü. Sütun başlıkları (Marka, Seri, Model, Yıl, KM
  // ...) aramaya göre değişir; değerler başlıklarla sırasından eşleştirilir.
  List<String?>? headers;
  for (final row in doc.querySelectorAll('tr.searchResultsItem')) {
    final id = row.attributes['data-id'];
    if (id == null || !RegExp(r'^\d{8,12}$').hasMatch(id)) continue; // reklam satırı
    headers ??= [
      for (final cell in row.parent?.parent?.querySelector('thead tr')?.children ?? const <Element>[])
        _clean(cell.text),
    ];
    final cells = row.children;
    final labeled = headers.length == cells.length;
    final attributes = <String, String>{};
    final tags = <String>[];
    final others = <String>[];
    for (var i = 0; i < cells.length; i++) {
      final isTag = cells[i].classes.contains('searchResultsTagAttributeValue');
      if (!isTag && !cells[i].classes.contains('searchResultsAttributeValue')) continue;
      final value = _clean(cells[i].text);
      if (value == null) continue;
      (isTag ? tags : others).add(value);
      final label = labeled ? headers[i] : null;
      if (label != null) attributes[label] = value;
    }
    final dateEl = row.querySelector('.searchResultsDateValue');
    final date = dateEl == null ? null : _clean(_blockText(dateEl).replaceAll('\n', ' '));
    if (date != null) attributes['İlan Tarihi'] = date;

    final link = row.querySelector('a.classifiedTitle') ?? row.querySelector('a[href*="/ilan/"]');
    final money = parseMoney(row.querySelector('.searchResultsPriceValue')?.text);
    final locEl = row.querySelector('.searchResultsLocationValue');
    // Başlıklar okunamadıysa değerler etiketsiz, yalnızca özet olarak saklanır.
    final plain = [if (tags.isNotEmpty) tags.join(' '), ...others].join(' · ');
    byId[id] = ParsedListing(
      id: id,
      isDetail: false,
      url: _resolve(uri, link?.attributes['href']),
      title: _clean(link?.text) ?? _clean(link?.attributes['title']),
      price: money?.amount,
      currency: money?.currency,
      location: locEl == null ? null : _blockText(locEl).replaceAll('\n', ' / '),
      summary: labeled || plain.isEmpty ? null : plain,
      thumbUrl: _firstPhotoUrl(row.outerHtml),
      attributes: labeled ? attributes : null,
    );
  }

  // 1a) Mobil liste: başlık, fiyat, il/ilçe ve kategori yolu (marka, seri,
  // model) satırdadır; km ve renk aşağıda yapısal veriden eklenir. Yıl yoktur.
  for (final row in doc.querySelectorAll('li.search-result-item[data-id]')) {
    final id = row.attributes['data-id']!;
    if (byId.containsKey(id) || !RegExp(r'^\d{8,12}$').hasMatch(id)) continue;
    // Sitenin stil dosyasında gizlenen satır türü: ekranda görünmez, gerçek bir
    // ilan değildir (fotoğrafsız, her açılışta başka bir numarayla gelir).
    if (row.classes.contains('searchResultsPromoSuper')) continue;
    final link = row.querySelector('a.search-classified-link') ?? row.querySelector('a[href*="/ilan/"]');
    final money = parseMoney(row.querySelector('.item-price')?.text);
    final path = [
      for (final m in _breadcrumbLabelRe.allMatches(link?.attributes['s-click'] ?? '')) ?_clean(m.group(1)),
    ];
    final category = path.isEmpty ? null : path.join(' > ');
    final vehicle = vehicleFromCategory(category);
    final place = _clean(row.querySelector('.item-location')?.text);
    byId[id] = ParsedListing(
      id: id,
      isDetail: false,
      url: _resolve(uri, link?.attributes['href']),
      // Uzun başlıklarda satır bölme için görünmez tire (U+00AD) bulunur.
      title: _clean(row.querySelector('.item-title')?.text.replaceAll('\u00AD', '')),
      price: money?.amount,
      currency: money?.currency,
      location: place?.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).join(' / '),
      category: category,
      thumbUrl: _firstPhotoUrl(row.outerHtml),
      attributes: {
        if (vehicle != null) 'Marka': vehicle.brand,
        if (vehicle?.series != null) 'Seri': vehicle!.series!,
        if (vehicle?.model != null) 'Model': vehicle!.model!,
        'Emlak Tipi': ?propertyTypeFromCategory(category),
      },
    );
  }

  // 1b) Paylaşılan favori listesi: satırda başlık, fiyat ve kategori yolu var;
  // konum, yıl ve km yok.
  for (final row in doc.querySelectorAll('tr[data-id]')) {
    final id = row.attributes['data-id'];
    final link = row.querySelector('a.classified-title');
    if (id == null || link == null || byId.containsKey(id) || !RegExp(r'^\d{8,12}$').hasMatch(id)) continue;
    final money = parseMoney(row.querySelector('.price')?.text);
    final path = row.querySelectorAll('ul.breadcrumb li').map((e) => _clean(e.text)).whereType<String>().toList();
    final category = path.isEmpty ? null : path.join(' > ');
    final vehicle = vehicleFromCategory(category);
    byId[id] = ParsedListing(
      id: id,
      isDetail: false,
      url: _resolve(uri, link.attributes['href']),
      title: _clean(link.text),
      price: money?.amount,
      currency: money?.currency,
      category: category,
      summary: vehicle == null ? null : vehicleDisplayName(vehicle.brand, vehicle.series, vehicle.model),
      thumbUrl: _firstPhotoUrl(row.outerHtml),
    );
  }

  // 2) Yapısal veri (JSON-LD): farklı görünümlerde de bulunur.
  for (final node in jsonLd) {
    final offers = node['offers'];
    if (offers is! Map) continue;
    // Emlak listelerinde adres ilanın kendisinde ("url"), araçlarda teklifte durur.
    final offerUrl = (offers['url'] ?? node['url'])?.toString();
    var id = node['sku']?.toString();
    if (id == null || !RegExp(r'^\d{8,12}$').hasMatch(id)) {
      id = offerUrl == null ? null : _listingHrefRe.firstMatch(offerUrl)?.group(1);
    }
    if (id == null) continue;
    final money = _moneyFromOffer(offers);
    final image = node['image'] ?? node['photo'];
    final imageUrl = image is Map ? image['contentUrl']?.toString() : image?.toString();
    final existing = byId[id];
    if (existing == null) {
      final brand = node['brand'] is Map ? node['brand']['name']?.toString() : null;
      final engine = node['vehicleEngine'] is Map ? node['vehicleEngine']['name']?.toString() : null;
      final summary = [brand, engine].map(_clean).whereType<String>().join(' ');
      byId[id] = ParsedListing(
        id: id,
        isDetail: false,
        url: _resolve(uri, offerUrl),
        title: _clean(node['name']?.toString()),
        price: money?.amount,
        currency: money?.currency,
        summary: summary.isEmpty ? null : summary,
        thumbUrl: imageUrl == null ? null : _firstPhotoUrl(imageUrl),
      );
      _addStructuredAttributes(byId[id]!, node);
    } else {
      _addStructuredAttributes(existing, node);
      existing.url ??= _resolve(uri, offerUrl);
      existing.title ??= _clean(node['name']?.toString());
      if (existing.price == null && money != null) {
        existing.price = money.amount;
        existing.currency = money.currency;
      }
      existing.thumbUrl ??= imageUrl == null ? null : _firstPhotoUrl(imageUrl);
    }
  }

  for (final p in byId.values) {
    if (p.attributes.isNotEmpty) p.summary ??= summarizeAttributes(p.attributes, p.category);
  }
  if (byId.isNotEmpty) return byId.values.toList();

  // 3) Son çare: ilan linklerinden ve çevrelerindeki fiyat metninden oku.
  for (final a in doc.querySelectorAll('a[href]')) {
    final href = a.attributes['href']!;
    final id = _listingHrefRe.firstMatch(href)?.group(1);
    if (id == null || byId.containsKey(id)) continue;
    Element? box = a;
    Money? money;
    for (var depth = 0; depth < 8 && box != null; depth++) {
      final ids = box
          .querySelectorAll('a[href]')
          .map((e) => _listingHrefRe.firstMatch(e.attributes['href']!)?.group(1))
          .whereType<String>()
          .toSet();
      if (ids.length > 1) break; // birden fazla ilanı kapsayan kutuya çıktık
      money = parseMoney(box.text);
      if (money != null) break;
      box = box.parent;
    }
    if (money == null) continue;
    final text = _clean(a.text);
    byId[id] = ParsedListing(
      id: id,
      isDetail: false,
      url: _resolve(uri, href),
      title: _clean(a.attributes['title']) ??
          (text != null && text.length > 5 ? text : _clean(a.querySelector('img')?.attributes['alt'])),
      price: money.amount,
      currency: money.currency,
      thumbUrl: box == null ? null : _firstPhotoUrl(box.outerHtml),
    );
  }
  return byId.values.toList();
}

// ---------------------------------------------------------------- yardımcılar

List<Map<String, dynamic>> _readJsonLd(Document doc) {
  final out = <Map<String, dynamic>>[];

  void walk(Object? node) {
    if (node is List) {
      node.forEach(walk);
    } else if (node is Map) {
      out.add(node.cast<String, dynamic>());
      walk(node['@graph']);
      final items = node['itemListElement'];
      if (items is List && node['@type'] != 'BreadcrumbList') {
        for (final it in items) {
          walk(it is Map && it['item'] is Map ? it['item'] : it);
        }
      }
    }
  }

  for (final s in doc.querySelectorAll('script[type="application/ld+json"]')) {
    try {
      walk(jsonDecode(s.text));
    } catch (_) {
      // Bozuk JSON-LD yok sayılır; diğer kaynaklara düşülür.
    }
  }
  return out;
}

Map<String, dynamic>? _jsonLdProductFor(List<Map<String, dynamic>> jsonLd, String id) {
  for (final node in jsonLd) {
    if (node['offers'] is Map && node['sku']?.toString() == id) return node;
  }
  return null;
}

Money? _moneyFromOffer(Object? offers) {
  if (offers is! Map) return null;
  final raw = offers['price']?.toString();
  if (raw == null) return null;
  final value = double.tryParse(raw.replaceAll(',', '.'));
  if (value == null) return null;
  return Money(value.round(), normalizeCurrency(offers['priceCurrency']?.toString() ?? 'TL'));
}

String? _firstPhotoUrl(String html) {
  final m = _photoRe.firstMatch(html.replaceAll(r'\/', '/'));
  if (m == null) return null;
  return PhotoRef(key: m.group(2)!, dir: m.group(1)!).mediumUrl;
}

String? _resolve(Uri? base, String? href) {
  if (href == null || href.isEmpty) return null;
  final target = Uri.tryParse(href);
  if (target == null) return null;
  if (target.hasScheme) return target.toString();
  final origin = base ?? Uri.parse('https://www.sahibinden.com/');
  return origin.resolveUri(target).toString();
}

String? _firstText(Document doc, List<String> selectors) {
  for (final s in selectors) {
    final text = _clean(doc.querySelector(s)?.text);
    if (text != null) return text;
  }
  return null;
}

/// Boşlukları teke indirir; boş metin için null döner.
String? _clean(String? text) {
  if (text == null) return null;
  final t = text.replaceAll('\u00a0', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  return t.isEmpty ? null : t;
}

const _blockTags = {
  'p', 'div', 'li', 'ul', 'ol', 'tr', 'table', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'section',
};

/// Satır sonlarını koruyarak düz metin üretir (açıklama gibi uzun metinler için).
String _blockText(Element root) {
  final sb = StringBuffer();

  void walk(Node node) {
    if (node is Text) {
      sb.write(node.text.replaceAll(RegExp(r'[ \t\r\n\u00a0]+'), ' '));
    } else if (node is Element) {
      if (node.localName == 'br') {
        sb.write('\n');
        return;
      }
      final block = _blockTags.contains(node.localName);
      if (block) sb.write('\n');
      node.nodes.forEach(walk);
      if (block) sb.write('\n');
    }
  }

  walk(root);
  final lines = sb.toString().split('\n').map((l) => l.trim()).toList();
  final out = <String>[];
  for (final line in lines) {
    if (line.isEmpty && (out.isEmpty || out.last.isEmpty)) continue;
    out.add(line);
  }
  while (out.isNotEmpty && out.last.isEmpty) {
    out.removeLast();
  }
  return out.join('\n');
}
