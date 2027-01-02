import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/links.dart';
import '../core/money.dart';
import '../data/models.dart';
import '../data/services.dart';
import '../parse/page_parser.dart';
import '../parse/parsed.dart';
import 'listing_page.dart';
import 'widgets.dart';

enum _Status { loading, reading, saved, removed, notFound, error }

ParsedPage _parseInBackground((String html, String url, Set<String> hiddenIds) input) =>
    parsePage(input.$1, input.$2, hiddenIds: input.$3);

/// Sayfada olup ekranda görünmeyen (sitenin stiliyle gizlenmiş) liste
/// satırlarının ilan numaralarını toplar.
const _hiddenRowsJs = "Array.from(document.querySelectorAll('li[data-id], tr[data-id]'))"
    ".filter(function(e){var s=getComputedStyle(e);"
    "return s.display==='none'||s.visibility==='hidden'||e.getClientRects().length===0;})"
    ".map(function(e){return e.getAttribute('data-id');})";

/// Toplu güncellemede açılacak bir ilan.
class BulkItem {
  const BulkItem({required this.listingId, required this.uri, required this.title});

  final String listingId;
  final Uri uri;
  final String title;
}

/// Toplu güncellemede iki sayfa arasındaki bekleme.
const _bulkPause = Duration(seconds: 3);

/// Sayfayı uygulama içi tarayıcıda açar ve gösterilen sayfadaki ilanı (ya da
/// arama listesindeki ilanları) kaydeder.
///
/// Tarayıcı sıradan bir tarayıcıdır: sayfayı kullanıcı görür, giriş ya da
/// doğrulama istenirse kullanıcı tamamlar. Uygulama yalnızca yüklenmiş
/// sayfanın HTML'ini okur; arka planda, görünmeyen bir yerde sayfa açmaz.
///
/// İki durumda sayfayı kendisi değiştirir, ikisi de ekranda görünür:
/// favorilerdeki bir ilan kaydedilince sitenin fiyat tarihçesi sayfasına
/// geçer; toplu güncellemede ([CapturePage.bulk]) kullanıcının başlattığı
/// listedeki ilanları aralarında bekleyerek sırayla açar. Site giriş ya da
/// doğrulama isterse ikisi de durup kullanıcıyı bekler.
class CapturePage extends StatefulWidget {
  const CapturePage({super.key, required this.initialUrl, this.searchId}) : queue = null;

  CapturePage.bulk(List<BulkItem> this.queue, {super.key})
      : initialUrl = queue.first.uri,
        searchId = null;

  final Uri initialUrl;

  /// Kayıtlı bir arama güncelleniyorsa o aramanın kimliği.
  final int? searchId;

  /// Toplu güncellemede sırayla açılacak ilanlar.
  final List<BulkItem>? queue;

  @override
  State<CapturePage> createState() => _CapturePageState();
}

class _CapturePageState extends State<CapturePage> {
  final _services = Services.instance;
  late final WebViewController _web;

  _Status _status = _Status.loading;
  String _message = 'Sayfa yükleniyor…';
  String? _savedListingId;
  int _progress = 0;

  int? _sessionSearchId;
  int _captureSeq = 0;
  int _requestSeq = 0;
  final _requests = <int, Completer<Map<String, dynamic>>>{};

  /// Bu oturumda zaten kaydedilmiş sayfalar için gösterilen son mesaj; aynı
  /// sayfa ikinci kez okunduğunda "değişiklik yok" ilk mesajı ezmesin.
  final _sessionMessages = <String, String>{};

  String? _lastHtml;
  String? _lastUrl;

  // Otomatik fiyat geçmişi adımı.
  /// Bu oturumda fiyat geçmişi sayfası kendiliğinden açılmış ilanlar.
  final _historyTried = <String>{};

  /// Fiyat geçmişi sayfası şu an kendiliğinden açılmış olan ilan.
  String? _historyStepFor;
  Timer? _stepTimer;

  // Toplu güncelleme.
  bool get _isBulk => widget.queue != null;
  int _queueIndex = 0;
  int? _advancedFrom;
  bool _bulkWaiting = false;
  bool _bulkDone = false;
  int _bulkSaved = 0;
  int _bulkPriceChanges = 0;
  int _bulkRemoved = 0;
  int _bulkHistories = 0;
  int _bulkSkipped = 0;

  @override
  void dispose() {
    _stepTimer?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _sessionSearchId = widget.searchId;
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel('IlanTakip', onMessageReceived: _onPageMessage)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            // Masaüstü görünümündeki listeden bir ilana geçilirken mobil görünüme
            // dönülür: donanım ve boya bilgisi yalnızca mobil ilan sayfasından okunur.
            final target = Uri.tryParse(request.url);
            if (_desktop &&
                request.isMainFrame &&
                target != null &&
                isSupportedHost(target.host) &&
                !isSearchResultsUri(target)) {
              _loadWithView(target, desktop: false);
              return NavigationDecision.prevent;
            }
            // Yalnızca web sayfaları: uygulama açmaya çalışan özel şemaları izleme.
            final scheme = target?.scheme;
            return scheme == 'https' || scheme == 'http' || scheme == 'about'
                ? NavigationDecision.navigate
                : NavigationDecision.prevent;
          },
          onPageStarted: (_) {
            _captureSeq++;
            _setStatus(
              _Status.loading,
              _historyStepFor != null ? 'Sitedeki fiyat geçmişi açılıyor…' : 'Sayfa yükleniyor…',
            );
          },
          onProgress: (value) {
            if (mounted) setState(() => _progress = value);
          },
          onPageFinished: (_) => _autoCapture(),
          onUrlChange: (_) => _autoCapture(),
          onWebResourceError: (error) {
            if (error.isForMainFrame ?? false) {
              _captureSeq++;
              _setStatus(_Status.error, 'Sayfa yüklenemedi: ${error.description}');
            }
          },
        ),
      );
    _web.loadRequest(widget.initialUrl);
  }

  // ------------------------------------------------------------ görünüm

  /// Site şu an masaüstü görünümünde mi isteniyor?
  ///
  /// Görünümü yalnızca kullanıcı menüden değiştirir (tarayıcılardaki "masaüstü
  /// sitesi iste" seçeneği gibi). Arama sonuçlarının masaüstü tablosunda yıl,
  /// km ve ilan tarihi de bulunur; mobil listede bunlar yoktur.
  bool _desktop = false;
  String? _mobileUserAgent;

  Future<void> _loadWithView(Uri uri, {required bool desktop}) async {
    try {
      if (desktop != _desktop) {
        _mobileUserAgent ??= await _web.getUserAgent();
        await _web.setUserAgent(desktop ? desktopUserAgent(_mobileUserAgent) : _mobileUserAgent);
        if (!mounted) return;
        setState(() => _desktop = desktop);
      }
    } catch (e) {
      debugPrint('Görünüm değiştirilemedi: $e');
    }
    await _web.loadRequest(uri);
  }

  Future<void> _toggleView() async {
    final url = await _web.currentUrl();
    final uri = url == null ? null : Uri.tryParse(url);
    if (uri != null) await _loadWithView(uri, desktop: !_desktop);
  }

  void _setStatus(_Status status, String message, {String? listingId}) {
    if (!mounted) return;
    setState(() {
      _status = status;
      _message = message;
      _savedListingId = listingId;
    });
  }

  // ------------------------------------------------------------ okuma

  void _onPageMessage(JavaScriptMessage message) {
    try {
      final data = jsonDecode(message.message) as Map<String, dynamic>;
      _requests.remove(data['id'])?.complete(data);
    } catch (e) {
      debugPrint('Sayfa mesajı okunamadı: $e');
    }
  }

  /// Yüklenmiş sayfanın adresini, HTML'ini ve gizli liste satırlarını ister.
  Future<({String url, String html, Set<String> hiddenIds})> _readHtml() async {
    final id = ++_requestSeq;
    final completer = Completer<Map<String, dynamic>>();
    _requests[id] = completer;
    try {
      await _web.runJavaScript(
        'IlanTakip.postMessage(JSON.stringify('
        '{id: $id, url: location.href, html: document.documentElement.outerHTML, hidden: $_hiddenRowsJs}));',
      );
      final data = await completer.future.timeout(const Duration(seconds: 15));
      return (
        url: data['url'] as String,
        html: data['html'] as String,
        hiddenIds: {...(data['hidden'] as List? ?? const []).whereType<String>()},
      );
    } finally {
      _requests.remove(id);
    }
  }

  /// Sayfa yüklendikten sonra otomatik okur. İçerik geç gelebildiği için
  /// birkaç kez dener; denemeler yalnızca yüklü sayfayı yeniden okur, siteye
  /// yeni istek göndermez.
  Future<void> _autoCapture() async {
    final seq = ++_captureSeq;
    const delays = [700, 1500, 2500];
    ParsedPage? last;
    for (var i = 0; i < delays.length; i++) {
      await Future<void>.delayed(Duration(milliseconds: delays[i]));
      if (!mounted || seq != _captureSeq) return;
      final page = await _capture(seq, lastAttempt: i == delays.length - 1);
      if (page == null) return;
      last = page;
      if (page.kind != PageKind.unknown && !_emptyHistory(page)) break;
    }
    if (!mounted || seq != _captureSeq || last == null) return;
    if (last.kind == PageKind.unknown) _showNotFound(last);
    _afterCapture(last);
  }

  // ------------------------------------------------------------ sıradaki adım

  /// Bir sayfanın okunması bittiğinde sıradaki adımı belirler: favorilerdeki
  /// ilan için fiyat geçmişi sayfası, toplu güncellemede sıradaki ilan.
  void _afterCapture(ParsedPage page) {
    final historyFor = _historyStepFor;
    if (historyFor != null) {
      final uri = Uri.tryParse(page.url);
      final onHistoryPage = uri != null && priceHistoryListingIdFromUri(uri) == historyFor;
      // Başka bir sayfadaysak (giriş, doğrulama) kullanıcı bekleniyor demektir.
      if (!onHistoryPage) {
        if (_isBulk && page.kind == PageKind.unknown) setState(() => _bulkWaiting = true);
        return;
      }
      _historyStepFor = null;
      if (_isBulk) _advance();
      return;
    }

    if (page.kind == PageKind.detail && page.detail!.isFavorite == true && _historyTried.add(page.detail!.id)) {
      final id = page.detail!.id;
      _historyStepFor = id;
      _stepTimer?.cancel();
      _stepTimer = Timer(const Duration(milliseconds: 1500), () {
        if (mounted && _historyStepFor == id) _web.loadRequest(priceHistoryUri(id));
      });
      return;
    }

    if (!_isBulk) return;
    if (page.kind == PageKind.unknown) {
      // Giriş ya da doğrulama: kullanıcı tamamlayınca sayfa yeniden okunur.
      setState(() => _bulkWaiting = true);
    } else {
      _advance();
    }
  }

  /// Toplu güncellemede kısa bir bekleyişten sonra sıradaki ilanı açar.
  void _advance({bool skipped = false}) {
    final queue = widget.queue!;
    if (_bulkDone || _advancedFrom == _queueIndex) return;
    _advancedFrom = _queueIndex;
    _historyStepFor = null;
    _stepTimer?.cancel();
    if (skipped) _bulkSkipped++;
    if (_queueIndex + 1 >= queue.length) {
      _captureSeq++;
      setState(() {
        _bulkDone = true;
        _bulkWaiting = false;
      });
      _setStatus(_Status.saved, _bulkSummary());
      return;
    }
    setState(() => _bulkWaiting = false);
    _stepTimer = Timer(skipped ? Duration.zero : _bulkPause, () {
      if (!mounted) return;
      setState(() => _queueIndex++);
      _web.loadRequest(queue[_queueIndex].uri);
    });
  }

  String _bulkSummary() => [
        'Toplu güncelleme bitti · $_bulkSaved ilan kaydedildi',
        if (_bulkPriceChanges > 0) '$_bulkPriceChanges fiyat değişimi',
        if (_bulkHistories > 0) '$_bulkHistories ilanın site fiyat geçmişi alındı',
        if (_bulkRemoved > 0) '$_bulkRemoved ilan yayından kalkmış',
        if (_bulkSkipped > 0) '$_bulkSkipped ilan okunamadı',
      ].join(' · ');

  /// Fiyat tarihçesi sayfasında tablo geç dolabilir: boş görünen geçmiş
  /// son denemeye kadar "yok" sayılmaz.
  bool _emptyHistory(ParsedPage page) => page.kind == PageKind.priceHistory && page.history!.points.isEmpty;

  Future<void> _manualCapture() async {
    final seq = ++_captureSeq;
    final page = await _capture(seq);
    if (page == null || !mounted || seq != _captureSeq) return;
    if (page.kind == PageKind.unknown) _showNotFound(page);
    _afterCapture(page);
  }

  void _showNotFound(ParsedPage page) {
    final uri = Uri.tryParse(page.url);
    if (uri != null && !isSupportedHost(uri.host)) {
      _setStatus(_Status.notFound, 'Bu sayfa sahibinden.com sayfası değil; kaydedilmedi.');
    } else if (_lastHtml?.contains('Bağlantınız kontrol ediliyor') ?? false) {
      _setStatus(
        _Status.notFound,
        'Site bağlantını kontrol ediyor. Ekrandaki doğrulamayı tamamla; sayfa açılınca otomatik kaydedilir.',
      );
    } else if (_lastHtml?.contains(RegExp('type=["\']password["\']')) ?? false) {
      _setStatus(
        _Status.notFound,
        'Site giriş istiyor. Giriş yap; ilan ya da arama sayfası açılınca otomatik kaydedilir.',
      );
    } else if (page.listingId != null) {
      _setStatus(
        _Status.notFound,
        'İlan bilgileri okunamadı. Giriş ya da doğrulama isteniyorsa tamamla, '
        'sonra "Yeniden oku"ya bas.',
      );
    } else {
      _setStatus(
        _Status.notFound,
        'Bu sayfada ilan bulunamadı. Bir ilan ya da arama sonucu açıp "Yeniden oku"ya bas.',
      );
    }
  }

  /// Sayfayı okur, ayrıştırır ve tanınırsa kaydeder. Bu sırada yeni bir okuma
  /// başladıysa (seq eskidiyse) null döner.
  Future<ParsedPage?> _capture(int seq, {bool lastAttempt = true}) async {
    try {
      _setStatus(_Status.reading, 'Sayfa okunuyor…');
      final raw = await _readHtml();
      if (!mounted || seq != _captureSeq) return null;
      _lastHtml = raw.html;
      _lastUrl = raw.url;
      if (kDebugMode) unawaited(_dumpForDebugging(raw.url, raw.html));

      final host = Uri.tryParse(raw.url)?.host ?? '';
      if (!isSupportedHost(host) || isShortLinkHost(host)) {
        return ParsedPage(kind: PageKind.unknown, url: raw.url);
      }

      final page = await compute(_parseInBackground, (raw.html, raw.url, raw.hiddenIds));
      if (!mounted || seq != _captureSeq) return null;
      switch (page.kind) {
        case PageKind.detail:
          await _saveDetail(page.detail!, raw.html);
        case PageKind.search:
          // Toplu güncellemede liste beklenmez: ilan sayfası yerine liste
          // açıldıysa (ilan kalkmış olabilir) listedekiler takibe alınmaz.
          if (_isBulk) {
            _bulkSkipped++;
            _setStatus(_Status.notFound, 'İlan sayfası yerine bir liste açıldı; ilan kaydedilmedi.');
          } else {
            await _saveSearch(page);
          }
        case PageKind.removed:
          await _saveRemoved(page.listingId!);
        case PageKind.priceHistory:
          if (lastAttempt || !_emptyHistory(page)) await _saveSiteHistory(page.history!);
        case PageKind.unknown:
          break;
      }
      return page;
    } catch (e, st) {
      debugPrint('Sayfa kaydı başarısız: $e\n$st');
      if (mounted && seq == _captureSeq) _setStatus(_Status.error, 'Sayfa okunamadı: $e');
      return null;
    }
  }

  // ------------------------------------------------------------ kaydetme

  Future<void> _saveDetail(ParsedListing listing, String html) async {
    final now = DateTime.now();
    final rawPath = await _services.storage.saveRawHtml(listing.id, now, html);
    final result = await _services.repo.applyCapture(listing, now: now, rawPath: rawPath);
    if (!result.snapshotWritten) {
      // Değişiklik yoksa ham sayfayı saklamaya gerek yok.
      await _services.storage.file(rawPath).delete();
    }
    unawaited(_services.photos.downloadPhotos(listing.id));
    if (_isBulk && _sessionMessages['ilan:${listing.id}'] == null) {
      _bulkSaved++;
      if (result.priceChanged) _bulkPriceChanges++;
    }

    final String message;
    if (result.isNew) {
      message = 'İlan takibe alındı · ${formatPrice(listing.price, listing.currency)}';
    } else if (result.changes.isEmpty) {
      message = _sessionMessages['ilan:${listing.id}'] ?? 'Kaydedildi · değişiklik yok';
    } else {
      message = _describeChanges(result.changes);
    }
    _sessionMessages['ilan:${listing.id}'] = message;
    _setStatus(_Status.saved, message, listingId: listing.id);
  }

  String _describeChanges(List<ChangeRecord> changes) {
    final parts = <String>[];
    for (final c in changes) {
      if (c.field != ChangeField.price) continue;
      final before = decodePrice(c.oldValue);
      final after = decodePrice(c.newValue);
      if (before != null && after != null) {
        parts.add('Fiyat ${formatPrice(before.amount, before.currency)} → '
            '${formatPrice(after.amount, after.currency)}');
      }
    }
    final others = changes.where((c) => c.field != ChangeField.price).length;
    if (others > 0) parts.add(parts.isEmpty ? '$others değişiklik kaydedildi' : '$others değişiklik daha');
    return parts.join(' · ');
  }

  Future<void> _saveSearch(ParsedPage page) async {
    final uri = Uri.parse(page.url);
    _sessionSearchId ??= await _services.repo.getOrCreateSearch(normalizeSearchUrl(uri), page.pageTitle);
    final results = await _services.repo.applySearchCapture(page.items, searchId: _sessionSearchId!);
    unawaited(_services.photos.downloadThumbs(results.map((r) => r.listingId)));

    final added = results.where((r) => r.isNew).length;
    final priceChanges = results.where((r) => r.priceChanged).length;
    final key = 'arama:${page.url}';
    final String message;
    // Yıl yalnızca masaüstü tablodan gelir: geldiyse kullanıcı bilsin.
    final withYear = page.items.where((i) => i.attributes.containsKey('Yıl')).length;
    if (added == 0 && priceChanges == 0 && withYear == 0 && _sessionMessages.containsKey(key)) {
      message = _sessionMessages[key]!;
    } else {
      message = [
        '${results.length} ilan kaydedildi',
        if (added > 0) '$added yeni',
        if (priceChanges > 0) '$priceChanges fiyat değişimi',
        if (added == 0 && priceChanges == 0 && withYear == 0) 'değişiklik yok',
        if (withYear > 0) '$withYear ilanın yıl ve km bilgisi alındı',
      ].join(' · ');
    }
    _sessionMessages[key] = message;
    _setStatus(_Status.saved, message);
  }

  Future<void> _saveRemoved(String listingId) async {
    final existing = await _services.repo.getListing(listingId);
    if (existing == null) {
      _setStatus(_Status.removed, 'Bu ilan yayında değil ve daha önce kaydedilmemiş.');
      return;
    }
    await _services.repo.markRemoved(listingId);
    if (_isBulk) _bulkRemoved++;
    _setStatus(
      _Status.removed,
      'İlan yayından kalkmış. Kaldırıldı olarak işaretlendi; kayıtlı bilgiler duruyor.',
      listingId: listingId,
    );
  }

  Future<void> _saveSiteHistory(ParsedPriceHistory history) async {
    final id = history.listingId;
    if (await _services.repo.getListing(id) == null) {
      _setStatus(
        _Status.notFound,
        'Bu ilan takipte değil. Önce ilanın sayfasını açıp takibe al, sonra fiyat geçmişini alabilirsin.',
      );
      return;
    }
    // İlan kaydedildikten sonra kendiliğinden açılan adımda sonuç, ilanın
    // kayıt mesajına eklenir.
    final automatic = _historyStepFor == id;
    final listingMessage = _sessionMessages['ilan:$id'] ?? 'Kaydedildi';
    if (history.points.isEmpty) {
      if (automatic) {
        _setStatus(_Status.saved, listingMessage, listingId: id);
      } else {
        _setStatus(
          _Status.notFound,
          'Sitede bu ilan için fiyat geçmişi yok. Site, geçmişi yalnızca favorilerine eklediğin '
          'ilanlar için ve eklediğin günden başlayarak tutuyor.',
          listingId: id,
        );
      }
      return;
    }
    final result = (await _services.repo.importSitePrices(id, history.points))!;
    if (automatic) {
      final news = result.changed || result.priceChange != null;
      if (_isBulk && news) _bulkHistories++;
      if (_isBulk && result.priceChange != null) _bulkPriceChanges++;
      final message = [
        listingMessage,
        if (news) 'sitedeki fiyat geçmişi alındı (${result.count} kayıt)',
        if (result.priceChange != null) _describeChanges([result.priceChange!]),
      ].join(' · ');
      _sessionMessages['ilan:$id'] = message;
      _setStatus(_Status.saved, message, listingId: id);
      return;
    }
    final key = 'gecmis:$id';
    final String message;
    if (!result.changed && result.priceChange == null) {
      message = _sessionMessages[key] ?? 'Sitedeki fiyat geçmişi zaten kayıtlı · ${result.count} kayıt';
    } else {
      message = [
        'Sitedeki fiyat geçmişi alındı · ${result.count} kayıt · '
            '${formatDate(history.points.first.day)} tarihinden beri',
        if (result.priceChange != null) _describeChanges([result.priceChange!]),
      ].join(' · ');
    }
    _sessionMessages[key] = message;
    _setStatus(_Status.saved, message, listingId: id);
  }

  // ------------------------------------------------------------ tanılama

  /// Yalnızca geliştirme derlemesinde: okunan son sayfayı geçici klasöre yazar
  /// ki okuyucu gerçek sayfa yapısına göre ayarlanabilsin. Yedeğe girmez.
  Future<void> _dumpForDebugging(String url, String html) async {
    try {
      final tmp = await getTemporaryDirectory();
      await File(p.join(tmp.path, 'son_sayfa.html')).writeAsString('<!-- $url -->\n$html');
    } catch (e) {
      debugPrint('Tanılama dosyası yazılamadı: $e');
    }
  }

  Future<void> _shareHtml() async {
    final html = _lastHtml;
    if (html == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Önce sayfanın okunmasını bekle.')),
      );
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sayfayı HTML olarak paylaş'),
        content: const Text(
          'Uygulama bir sayfayı yanlış ya da eksik okuyorsa, okuyucuyu düzeltmek için '
          'sayfanın ham haline bakmak gerekir.\n\n'
          'Dosya sayfanın tamamını içerir: giriş yaptıysan adın gibi sayfada görünen '
          'kişisel bilgiler de içindedir. Kime gönderdiğine dikkat et.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Paylaş')),
        ],
      ),
    );
    if (ok != true) return;
    final tmp = await getTemporaryDirectory();
    final file = File(p.join(tmp.path, 'sayfa-${DateTime.now().millisecondsSinceEpoch}.html'));
    await file.writeAsString('<!-- $_lastUrl -->\n$html');
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: 'text/html')]));
  }

  // ------------------------------------------------------------ arayüz

  Future<void> _handleBack() async {
    if (_isBulk) {
      await _close();
    } else if (await _web.canGoBack()) {
      await _web.goBack();
    } else if (mounted) {
      Navigator.of(context).pop();
    }
  }

  /// Sürmekte olan toplu güncellemeyi yanlışlıkla kapatmamak için sorar.
  Future<void> _close() async {
    if (_isBulk && !_bulkDone) {
      final stop = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Toplu güncelleme durdurulsun mu?'),
          content: Text(
            '${widget.queue!.length} ilandan $_queueIndex tanesi tamamlandı. '
            'Kaydedilenler durur; kalanları sonra yeniden başlatabilirsin.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Sürdür')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Durdur')),
          ],
        ),
      );
      if (stop != true) return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Kapat',
            icon: const Icon(Icons.close),
            onPressed: _close,
          ),
          title: Text(_isBulk ? 'Toplu güncelleme' : 'Sayfa kaydı'),
          actions: [
            IconButton(
              tooltip: 'Yeniden oku',
              icon: const Icon(Icons.document_scanner_outlined),
              onPressed: _status == _Status.reading ? null : _manualCapture,
            ),
            IconButton(
              tooltip: 'Sayfayı yenile',
              icon: const Icon(Icons.refresh),
              onPressed: _web.reload,
            ),
            PopupMenuButton<String>(
              onSelected: (value) => value == 'view' ? _toggleView() : _shareHtml(),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'view',
                  child: Text(_desktop ? 'Mobil görünüme geç' : 'Masaüstü görünümüne geç'),
                ),
                const PopupMenuItem(value: 'html', child: Text('Sayfayı HTML olarak paylaş (tanılama)')),
              ],
            ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(3),
            child: _status == _Status.loading
                ? LinearProgressIndicator(value: _progress == 0 ? null : _progress / 100, minHeight: 3)
                : const SizedBox(height: 3),
          ),
        ),
        body: Column(
          children: [
            _StatusBanner(
              status: _status,
              message: _message,
              onOpenListing: _savedListingId == null
                  ? null
                  : () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ListingPage(listingId: _savedListingId!),
                        ),
                      ),
            ),
            if (_isBulk)
              _BulkBar(
                index: _queueIndex,
                total: widget.queue!.length,
                title: widget.queue![_queueIndex].title,
                done: _bulkDone,
                onSkip: _bulkWaiting && !_bulkDone ? () => _advance(skipped: true) : null,
              ),
            Expanded(child: SafeArea(top: false, child: WebViewWidget(controller: _web))),
          ],
        ),
      ),
    );
  }
}

/// Toplu güncellemenin neresinde olunduğunu gösterir. Site giriş ya da
/// doğrulama istediğinde "Atla" ile o ilan geçilebilir.
class _BulkBar extends StatelessWidget {
  const _BulkBar({
    required this.index,
    required this.total,
    required this.title,
    required this.done,
    this.onSkip,
  });

  final int index;
  final int total;
  final String title;
  final bool done;
  final VoidCallback? onSkip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainer,
      child: Column(
        children: [
          LinearProgressIndicator(value: done ? 1 : index / total, minHeight: 3),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    done ? '$total / $total · bitti' : '${index + 1} / $total · $title',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                if (onSkip != null)
                  TextButton(onPressed: onSkip, child: const Text('Bu ilanı atla'))
                else
                  const SizedBox(height: 40),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.status, required this.message, this.onOpenListing});

  final _Status status;
  final String message;
  final VoidCallback? onOpenListing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (Color background, Color foreground, IconData? icon) = switch (status) {
      _Status.loading || _Status.reading => (scheme.surfaceContainerHigh, scheme.onSurface, null),
      _Status.saved => (scheme.primaryContainer, scheme.onPrimaryContainer, Icons.check_circle_outline),
      _Status.removed => (scheme.tertiaryContainer, scheme.onTertiaryContainer, Icons.remove_circle_outline),
      _Status.notFound => (scheme.secondaryContainer, scheme.onSecondaryContainer, Icons.help_outline),
      _Status.error => (scheme.errorContainer, scheme.onErrorContainer, Icons.error_outline),
    };
    return Material(
      color: background,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            if (icon != null)
              Icon(icon, color: foreground, size: 20)
            else
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: foreground),
              ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(message, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: foreground)),
            ),
            if (onOpenListing != null)
              TextButton(
                onPressed: onOpenListing,
                style: TextButton.styleFrom(foregroundColor: foreground),
                child: const Text('İlanı aç'),
              ),
          ],
        ),
      ),
    );
  }
}
