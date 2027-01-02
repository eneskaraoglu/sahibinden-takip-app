/// Paylaşılan metinden link çıkarma ve link türünü tahmin etme.
///
/// Buradaki tür yalnızca bir ipucudur; sayfanın gerçekte ne olduğuna
/// ayrıştırıcı (parse/page_parser.dart) sayfa içeriğine bakarak karar verir.
library;

enum LinkKind { listing, search, unknown }

class SharedLink {
  const SharedLink(this.uri, this.kind, this.listingId);

  final Uri uri;
  final LinkKind kind;
  final String? listingId;
}

final _urlRe = RegExp(r'https?://[^\s<>"]+', caseSensitive: false);
final _listingIdInPathRe = RegExp(r'-(\d{8,12})(?:/|$)');
final _bareIdPathRe = RegExp(r'^/(?:ilan/)?(\d{8,12})/?$');

/// Uygulamanın açmayı kabul ettiği alan adları.
bool isSupportedHost(String host) {
  final h = host.toLowerCase();
  return h == 'sahibinden.com' ||
      h.endsWith('.sahibinden.com') ||
      h == 'shbd.io' ||
      h.endsWith('.shbd.io');
}

bool isShortLinkHost(String host) {
  final h = host.toLowerCase();
  return h == 'shbd.io' || h.endsWith('.shbd.io');
}

/// Bir ilan sayfası adresinden ilan numarasını çıkarır.
String? listingIdFromUri(Uri uri) {
  if (isShortLinkHost(uri.host)) return null;
  final path = uri.path;
  final bare = _bareIdPathRe.firstMatch(path);
  if (bare != null) return bare.group(1);
  if (path.startsWith('/ilan/') || path.startsWith('/listing/')) {
    return _listingIdInPathRe.firstMatch(path)?.group(1);
  }
  return null;
}

final _priceHistoryPathRe = RegExp(r'^/ilanlarim/tarihce/(\d{8,12})/?$');

/// Sitenin kendi "fiyat tarihçesi" sayfasının adresinden ilan numarasını
/// çıkarır. Sayfa, ilan sayfasında fiyatın yanındaki simgeyle açılır.
String? priceHistoryListingIdFromUri(Uri uri) {
  if (!isSupportedHost(uri.host) || isShortLinkHost(uri.host)) return null;
  final m = _priceHistoryPathRe.firstMatch(uri.path);
  if (m != null) return m.group(1);
  if (uri.path == '/fiyat-bilgileri') {
    final id = uri.queryParameters['classifiedId'];
    if (id != null && RegExp(r'^\d{8,12}$').hasMatch(id)) return id;
  }
  return null;
}

/// Giriş yapmış kullanıcı için fiyat tarihçesi sayfasının adresi.
Uri priceHistoryUri(String listingId) =>
    Uri.parse('https://banaozel.sahibinden.com/ilanlarim/tarihce/$listingId?s=cd');

/// Arama sonucu sayfası mı? Bu sayfaların masaüstü görünümü yıl, km ve ilan
/// tarihini de içeren bir tablodur; mobil görünümünde bunlar yoktur.
bool isSearchResultsUri(Uri uri) {
  final host = uri.host.toLowerCase();
  if (host != 'sahibinden.com' && host != 'www.sahibinden.com') return false;
  if (listingIdFromUri(uri) != null || priceHistoryListingIdFromUri(uri) != null) return false;
  final path = uri.path;
  if (path.isEmpty || path == '/') return false;
  // Favori listeleri, giriş ve hesap sayfaları arama sonucu değildir.
  const other = ['/favori', '/login', '/giris', '/kategori', '/banaozel', '/servisler', '/anasayfa'];
  return !other.any(path.startsWith);
}

final _androidPlatformRe = RegExp(r'\(Linux; Android[^)]*\)');

/// Tarayıcıların "masaüstü sitesi iste" seçeneğinin yaptığı gibi, telefonun
/// tarayıcı kimliğinden masaüstü karşılığını üretir. Tanınmayan bir kimlik
/// gelirse genel bir masaüstü kimliği döner.
String desktopUserAgent(String? mobileUserAgent) {
  const fallback = 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) '
      'Chrome/120.0.0.0 Safari/537.36';
  if (mobileUserAgent == null || !_androidPlatformRe.hasMatch(mobileUserAgent)) return fallback;
  return mobileUserAgent
      .replaceFirst(_androidPlatformRe, '(X11; Linux x86_64)')
      .replaceFirst(RegExp(r' Version/[\d.]+'), '')
      .replaceFirst(' Mobile Safari/', ' Safari/');
}

LinkKind kindOfUri(Uri uri) {
  if (isShortLinkHost(uri.host)) return LinkKind.unknown;
  if (listingIdFromUri(uri) != null) return LinkKind.listing;
  return LinkKind.search;
}

/// Paylaş menüsünden ya da panodan gelen metnin içindeki ilk desteklenen
/// linki bulur. Bulamazsa null döner.
SharedLink? parseSharedText(String? text) {
  if (text == null) return null;
  for (final m in _urlRe.allMatches(text)) {
    var raw = m.group(0)!;
    // Cümle sonu noktalama işaretleri linke yapışmış olabilir.
    raw = raw.replaceFirst(RegExp(r'[).,;!?\]]+$'), '');
    final uri = Uri.tryParse(raw);
    if (uri == null || !uri.hasAuthority) continue;
    if (!isSupportedHost(uri.host)) continue;
    final secure = uri.scheme == 'https' ? uri : uri.replace(scheme: 'https');
    return SharedLink(secure, kindOfUri(secure), listingIdFromUri(secure));
  }
  return null;
}

/// Aynı aramanın farklı sayfaları tek bir arama kaydına bağlansın diye
/// sayfalama parametrelerini atar.
String normalizeSearchUrl(Uri uri) {
  final params = Map<String, List<String>>.from(uri.queryParametersAll)
    ..remove('pagingOffset');
  final keys = params.keys.toList()..sort();
  final query = <String>[];
  for (final k in keys) {
    for (final v in params[k]!) {
      query.add('${Uri.encodeQueryComponent(k)}=${Uri.encodeQueryComponent(v)}');
    }
  }
  final base = 'https://${uri.host.toLowerCase()}${uri.path}';
  return query.isEmpty ? base : '$base?${query.join('&')}';
}
