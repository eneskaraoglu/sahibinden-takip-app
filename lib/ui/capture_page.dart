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

enum _Status { loading, reading, saved, removed, notFound, error }

ParsedPage _parseInBackground((String html, String url) input) => parsePage(input.$1, input.$2);

/// Sayfayı uygulama içi tarayıcıda açar ve gösterilen sayfadaki ilanı (ya da
/// arama listesindeki ilanları) kaydeder.
///
/// Tarayıcı sıradan bir tarayıcıdır: sayfayı kullanıcı görür, giriş ya da
/// doğrulama istenirse kullanıcı tamamlar. Uygulama yalnızca yüklenmiş
/// sayfanın HTML'ini okur; arka planda kendi kendine sayfa açmaz.
class CapturePage extends StatefulWidget {
  const CapturePage({super.key, required this.initialUrl, this.searchId});

  final Uri initialUrl;

  /// Kayıtlı bir arama güncelleniyorsa o aramanın kimliği.
  final int? searchId;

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
            // Yalnızca web sayfaları: uygulama açmaya çalışan özel şemaları izleme.
            final scheme = Uri.tryParse(request.url)?.scheme;
            return scheme == 'https' || scheme == 'http' || scheme == 'about'
                ? NavigationDecision.navigate
                : NavigationDecision.prevent;
          },
          onPageStarted: (_) {
            _captureSeq++;
            _setStatus(_Status.loading, 'Sayfa yükleniyor…');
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
      )
      ..loadRequest(widget.initialUrl);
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

  /// Yüklenmiş sayfanın adresini ve HTML'ini ister.
  Future<({String url, String html})> _readHtml() async {
    final id = ++_requestSeq;
    final completer = Completer<Map<String, dynamic>>();
    _requests[id] = completer;
    try {
      await _web.runJavaScript(
        'IlanTakip.postMessage(JSON.stringify('
        '{id: $id, url: location.href, html: document.documentElement.outerHTML}));',
      );
      final data = await completer.future.timeout(const Duration(seconds: 15));
      return (url: data['url'] as String, html: data['html'] as String);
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
    for (final delay in delays) {
      await Future<void>.delayed(Duration(milliseconds: delay));
      if (!mounted || seq != _captureSeq) return;
      final page = await _capture(seq);
      if (page == null) return;
      last = page;
      if (page.kind != PageKind.unknown) return;
    }
    if (mounted && seq == _captureSeq && last != null) _showNotFound(last);
  }

  Future<void> _manualCapture() async {
    final seq = ++_captureSeq;
    final page = await _capture(seq);
    if (page != null && page.kind == PageKind.unknown && mounted && seq == _captureSeq) {
      _showNotFound(page);
    }
  }

  void _showNotFound(ParsedPage page) {
    final uri = Uri.tryParse(page.url);
    if (uri != null && !isSupportedHost(uri.host)) {
      _setStatus(_Status.notFound, 'Bu sayfa sahibinden.com sayfası değil; kaydedilmedi.');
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
  Future<ParsedPage?> _capture(int seq) async {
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

      final page = await compute(_parseInBackground, (raw.html, raw.url));
      if (!mounted || seq != _captureSeq) return null;
      switch (page.kind) {
        case PageKind.detail:
          await _saveDetail(page.detail!, raw.html);
        case PageKind.search:
          await _saveSearch(page);
        case PageKind.removed:
          await _saveRemoved(page.listingId!);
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
    if (added == 0 && priceChanges == 0 && _sessionMessages.containsKey(key)) {
      message = _sessionMessages[key]!;
    } else {
      message = [
        '${results.length} ilan kaydedildi',
        if (added > 0) '$added yeni',
        if (priceChanges > 0) '$priceChanges fiyat değişimi',
        if (added == 0 && priceChanges == 0) 'değişiklik yok',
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
    _setStatus(
      _Status.removed,
      'İlan yayından kalkmış. Kaldırıldı olarak işaretlendi; kayıtlı bilgiler duruyor.',
      listingId: listingId,
    );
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
    if (await _web.canGoBack()) {
      await _web.goBack();
    } else if (mounted) {
      Navigator.of(context).pop();
    }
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
            onPressed: () => Navigator.of(context).pop(),
          ),
          title: const Text('Sayfa kaydı'),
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
              onSelected: (_) => _shareHtml(),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'html', child: Text('Sayfayı HTML olarak paylaş (tanılama)')),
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
            Expanded(child: SafeArea(top: false, child: WebViewWidget(controller: _web))),
          ],
        ),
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
