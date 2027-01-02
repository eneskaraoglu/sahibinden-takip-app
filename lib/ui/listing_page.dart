import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../core/ai_prompt.dart';
import '../core/links.dart';
import '../core/money.dart';
import '../data/models.dart';
import '../data/services.dart';
import '../parse/parsed.dart';
import 'actions.dart';
import 'ai_prompt_page.dart';
import 'capture_page.dart';
import 'change_timeline.dart';
import 'price_chart.dart';
import 'widgets.dart';

class _ListingData {
  _ListingData(this.listing, this.photos, this.changes, this.prices);

  final Listing listing;
  final List<PhotoRow> photos;
  final List<ChangeRecord> changes;
  final List<PricePoint> prices;
}

/// Bir ilanın kayıtlı son hali ve geçmişi.
class ListingPage extends StatefulWidget {
  const ListingPage({super.key, required this.listingId});

  final String listingId;

  @override
  State<ListingPage> createState() => _ListingPageState();
}

class _ListingPageState extends State<ListingPage> {
  final _services = Services.instance;
  _ListingData? _data;
  bool _missing = false;
  int _loadSeq = 0;

  @override
  void initState() {
    super.initState();
    _services.revision.addListener(_load);
    _services.photos.downloading.addListener(_onDownloadingChanged);
    _load();
  }

  @override
  void dispose() {
    _services.revision.removeListener(_load);
    _services.photos.downloading.removeListener(_onDownloadingChanged);
    super.dispose();
  }

  void _onDownloadingChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    final seq = ++_loadSeq;
    final repo = _services.repo;
    final id = widget.listingId;
    final listing = await repo.getListing(id);
    if (listing == null) {
      if (mounted && seq == _loadSeq) setState(() => _missing = true);
      return;
    }
    final data = _ListingData(
      listing,
      await repo.photosFor(id),
      await repo.changesFor(id),
      await repo.priceHistory(id),
    );
    if (!mounted || seq != _loadSeq) return;
    setState(() => _data = data);
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  void _refresh(Listing listing) {
    final uri = listing.url == null ? null : Uri.tryParse(listing.url!);
    if (uri == null) {
      _toast('Bu ilanın linki kayıtlı değil.');
      return;
    }
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CapturePage(initialUrl: uri)));
  }

  /// Sitenin kendi fiyat tarihçesi sayfasını açar; sayfa yüklenince geçmiş
  /// kaydedilir.
  void _importSiteHistory(Listing listing) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => CapturePage(initialUrl: priceHistoryUri(listing.id))),
    );
  }

  Future<void> _downloadPhotos() async {
    final failed = await _services.photos.downloadPhotos(widget.listingId);
    if (!mounted) return;
    _toast(failed == 0 ? 'Fotoğraflar telefonda.' : '$failed fotoğraf indirilemedi.');
  }

  /// İlanın tüm metnini hazır sorularla birlikte paylaş menüsüne verir;
  /// kullanıcı oradan istediği yapay zekâ uygulamasını seçer.
  Future<void> _askAi(_ListingData data) async {
    final prompt = await _aiPrompt(data);
    await SharePlus.instance.share(ShareParams(text: prompt, subject: data.listing.displayTitle));
  }

  /// Kullanıcının düzenlediği sorularla birlikte gönderilecek metin.
  Future<String> _aiPrompt(_ListingData data) async {
    final texts = await Services.instance.aiPrompts.load();
    return buildAiPrompt(data.listing, data.changes, texts: texts, prices: data.prices);
  }

  Future<void> _toggleStatus(Listing listing) async {
    final next = listing.isRemoved ? ListingStatus.active : ListingStatus.removed;
    await _services.repo.setStatus(listing.id, next);
  }

  Future<void> _delete(Listing listing) async {
    if (await confirmAndDeleteListing(context, listing) && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (_missing) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(
          icon: Icons.search_off,
          title: 'İlan bulunamadı',
          message: 'Bu ilan takip listesinden silinmiş.',
        ),
      );
    }
    if (data == null) {
      return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    }
    final listing = data.listing;
    final downloading = _services.photos.downloading.value.contains(listing.id);

    return Scaffold(
      appBar: AppBar(
        title: Text('İlan ${listing.id}'),
        actions: [
          IconButton(
            tooltip: 'Güncelle (sayfayı aç)',
            icon: const Icon(Icons.sync),
            onPressed: () => _refresh(listing),
          ),
          PopupMenuButton<String>(
            onSelected: (value) async {
              switch (value) {
                case 'ai':
                  await _askAi(data);
                case 'prompt':
                  await Clipboard.setData(ClipboardData(text: await _aiPrompt(data)));
                  if (mounted) _toast('Soru metni kopyalandı; yapay zekâ uygulamasına yapıştırabilirsin.');
                case 'questions':
                  if (context.mounted) await AiPromptPage.open(context);
                case 'history':
                  _importSiteHistory(listing);
                case 'copy':
                  await Clipboard.setData(ClipboardData(text: listing.url ?? listing.id));
                  if (mounted) _toast('Link kopyalandı.');
                case 'photos':
                  await _downloadPhotos();
                case 'status':
                  await _toggleStatus(listing);
                case 'delete':
                  await _delete(listing);
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'ai', child: Text('Yapay zekâya yorumlat')),
              const PopupMenuItem(value: 'prompt', child: Text('Soru metnini kopyala')),
              const PopupMenuItem(value: 'questions', child: Text('Soruları düzenle')),
              const PopupMenuDivider(),
              const PopupMenuItem(value: 'history', child: Text('Sitedeki fiyat geçmişini al')),
              const PopupMenuItem(value: 'copy', child: Text('Linki kopyala')),
              const PopupMenuItem(value: 'photos', child: Text('Eksik fotoğrafları indir')),
              PopupMenuItem(
                value: 'status',
                child: Text(listing.isRemoved ? 'Yayında olarak işaretle' : 'Kaldırıldı olarak işaretle'),
              ),
              const PopupMenuItem(value: 'delete', child: Text('İlanı sil')),
            ],
          ),
        ],
      ),
      body: ListView(
        // Açıkça padding verildiğinde ListView sistem çubuğu payını kendisi
        // eklemez; son satır gezinme çubuğunun altında kalmasın diye eklenir.
        padding: EdgeInsets.only(bottom: 32 + MediaQuery.paddingOf(context).bottom),
        children: [
          _PhotoStrip(photos: data.photos, fallbackUrl: listing.thumbUrl, fallbackPath: listing.thumbPath),
          if (downloading) const LinearProgressIndicator(minHeight: 2),
          _Header(listing: listing),
          if (!listing.hasDetail) _DetailHint(onOpen: () => _refresh(listing)),
          const _SectionTitle('Fiyat geçmişi'),
          if (data.prices.length > 1) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 20, 0),
              child: PriceChart(points: data.prices, until: listing.lastSeen, currency: listing.currency),
            ),
            _PriceList(points: data.prices, currency: listing.currency),
          ],
          _SiteHistoryRow(listing: listing, onImport: () => _importSiteHistory(listing)),
          const _SectionTitle('Değişiklikler'),
          if (data.changes.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'Henüz değişiklik kaydedilmedi. İlanı yeniden paylaştığında ya da '
                '"Güncelle"ye bastığında farklar burada görünür.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            )
          else
            ChangeTimeline(changes: data.changes),
          if (listing.plainAttributes.isNotEmpty) ...[
            const _SectionTitle('Özellikler'),
            _AttributeTable(attributes: listing.plainAttributes),
          ],
          if (listing.damage.isNotEmpty) ...[
            const _SectionTitle('Boya ve değişen'),
            _GroupedSection(groups: listing.damage),
          ],
          if (listing.features.isNotEmpty) ...[
            const _SectionTitle('Ayrıntılı özellikler'),
            _GroupedSection(groups: listing.features),
          ],
          if (listing.equipment.isNotEmpty) ...[
            const _SectionTitle('Donanım'),
            _GroupedSection(groups: listing.equipment),
          ],
          if (listing.description != null) ...[
            const _SectionTitle('Açıklama'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SelectableText(listing.description!),
            ),
          ],
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.listing});

  final Listing listing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final first = listing.startPrice;
    final firstLabel = listing.siteFirstPrice != null ? 'Favoriye eklendiğindeki fiyat' : 'İlk görülen fiyat';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(listing.displayTitle, style: theme.textTheme.titleLarge),
          const SizedBox(height: 2),
          for (final line in describeListing(listing)) Text(line, style: theme.textTheme.bodyMedium),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                formatPrice(listing.price, listing.currency),
                style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(width: 8),
              PriceDelta(listing: listing, style: theme.textTheme.titleSmall),
              const Spacer(),
              if (listing.isRemoved) const RemovedChip(),
            ],
          ),
          if (first != null && listing.price != null && first != listing.price)
            Text('$firstLabel: ${formatPrice(first, listing.currency)}', style: muted),
          if (listing.isRealEstate && listing.pricePerSquareMeter != null)
            Text('m² fiyatı: ${formatPrice(listing.pricePerSquareMeter, listing.currency)}', style: muted),
          const SizedBox(height: 8),
          if (listing.location != null) Text(listing.location!, style: muted),
          if (listing.category != null) Text(listing.category!, style: muted),
          Text(
            'İlk kayıt ${formatDateTime(listing.firstSeen)} · son görülme ${formatDateTime(listing.lastSeen)}',
            style: muted,
          ),
        ],
      ),
    );
  }
}

/// Fiyatın bilinen her değeri, eskiden yeniye. Sitenin fiyat tarihçesinden
/// gelen satırlar işaretlenir; onların yalnızca günü bilinir.
class _PriceList extends StatelessWidget {
  const _PriceList({required this.points, this.currency});

  final List<PricePoint> points;
  final String? currency;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        children: [
          for (var i = 0; i < points.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        text: formatDate(points[i].at),
                        children: [if (points[i].fromSite) TextSpan(text: '  site', style: muted)],
                      ),
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  if (i > 0) ...[
                    Text(
                      formatPercentChange(points[i - 1].amount, points[i].amount),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: priceChangeColor(context, points[i - 1].amount, points[i].amount),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Text(
                    formatPrice(points[i].amount, currency),
                    style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Sitenin kendi fiyat tarihçesini alma kısayolu ve son alım bilgisi.
class _SiteHistoryRow extends StatelessWidget {
  const _SiteHistoryRow({required this.listing, required this.onImport});

  final Listing listing;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final at = listing.sitePricesAt;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            at == null
                ? 'Favorilerine eklediğin ilanlarda site, eklediğin günden beri olan fiyat '
                    'değişikliklerini tutar. Bunları buraya alabilirsin.'
                : '"site" yazan satırlar sitenin fiyat tarihçesinden, en son ${formatDateTime(at)} alındı.',
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: onImport,
              icon: const Icon(Icons.history),
              label: Text(at == null ? 'Sitedeki fiyat geçmişini al' : 'Site geçmişini yeniden al'),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailHint extends StatelessWidget {
  const _DetailHint({required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Material(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Bu ilan arama listesinden kaydedildi; yalnızca fiyatı ve başlığı izleniyor. '
                  'Açıklama, özellikler ve fotoğraflar için ilan sayfasını bir kez aç.',
                  style: TextStyle(color: scheme.onSecondaryContainer),
                ),
              ),
              TextButton(onPressed: onOpen, child: const Text('Aç')),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 28, 16, 8),
        child: Text(text, style: Theme.of(context).textTheme.titleMedium),
      );
}

class _AttributeTable extends StatelessWidget {
  const _AttributeTable({required this.attributes});

  final Map<String, String> attributes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Table(
        columnWidths: const {0: FlexColumnWidth(2), 1: FlexColumnWidth(3)},
        children: [
          for (final e in attributes.entries)
            TableRow(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Text(
                    e.key,
                    style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Text(e.value, style: theme.textTheme.bodyMedium),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Başlık ve altında madde listesi olan bölümler (donanım, boya/değişen).
class _GroupedSection extends StatelessWidget {
  const _GroupedSection({required this.groups});

  final Map<String, String> groups;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final e in groups.entries) ...[
            Text(e.key, style: theme.textTheme.titleSmall),
            const SizedBox(height: 2),
            for (final item in AttributeGroup.items(e.value))
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text('•  $item', style: theme.textTheme.bodyMedium),
              ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

class _PhotoStrip extends StatefulWidget {
  const _PhotoStrip({required this.photos, this.fallbackUrl, this.fallbackPath});

  final List<PhotoRow> photos;
  final String? fallbackUrl;
  final String? fallbackPath;

  @override
  State<_PhotoStrip> createState() => _PhotoStripState();
}

class _PhotoStripState extends State<_PhotoStrip> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final photos = widget.photos;
    if (photos.isEmpty) {
      if (widget.fallbackUrl == null && widget.fallbackPath == null) return const SizedBox.shrink();
      return AspectRatio(
        aspectRatio: 4 / 3,
        child: StoredImage(localPath: widget.fallbackPath, networkUrl: widget.fallbackUrl),
      );
    }
    final index = _index.clamp(0, photos.length - 1);
    final current = photos[index];
    return AspectRatio(
      aspectRatio: 4 / 3,
      child: Stack(
        fit: StackFit.expand,
        children: [
          PageView.builder(
            itemCount: photos.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (context, i) => GestureDetector(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => _PhotoViewer(photos: photos, initialIndex: i)),
              ),
              child: StoredImage(localPath: photos[i].localPath, networkUrl: photos[i].mediumUrl),
            ),
          ),
          Positioned(
            right: 8,
            bottom: 8,
            child: _Badge('${index + 1} / ${photos.length}'),
          ),
          if (current.removedAt != null)
            Positioned(
              left: 8,
              bottom: 8,
              child: _Badge('İlandan çıkarıldı · ${formatDate(current.removedAt!)}'),
            )
          else if (current.localPath == null)
            const Positioned(left: 8, bottom: 8, child: _Badge('Henüz indirilmedi')),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(8)),
        child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 12)),
      );
}

class _PhotoViewer extends StatelessWidget {
  const _PhotoViewer({required this.photos, required this.initialIndex});

  final List<PhotoRow> photos;
  final int initialIndex;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
      body: PageView.builder(
        controller: PageController(initialPage: initialIndex),
        itemCount: photos.length,
        itemBuilder: (context, i) => InteractiveViewer(
          maxScale: 5,
          child: StoredImage(
            localPath: photos[i].localPath,
            networkUrl: photos[i].largeUrl,
            fit: BoxFit.contain,
          ),
        ),
      ),
    );
  }
}
