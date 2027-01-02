import 'package:flutter/material.dart';

import '../core/money.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../data/services.dart';
import 'actions.dart';
import 'listing_page.dart';
import 'widgets.dart';

/// Takipteki ilanların filtrelenebilir listesi. [searchId] verilirse yalnızca
/// o aramadan kaydedilen ilanlar gösterilir.
class ListingList extends StatefulWidget {
  const ListingList({super.key, this.searchId, this.realEstate, required this.emptyState});

  final int? searchId;

  /// true: yalnızca emlak ilanları; false: geri kalanlar (araçlar ve türü
  /// bilinmeyenler); null: hepsi (listenin görünümü çoğunluğa göre seçilir).
  final bool? realEstate;
  final Widget emptyState;

  @override
  State<ListingList> createState() => _ListingListState();
}

class _ListingListState extends State<ListingList> {
  final _services = Services.instance;
  final _queryController = TextEditingController();
  ListingFilter _filter = ListingFilter.all;

  /// Seçilen sıralama ekranlar arasında (uygulama kapanana kadar) korunur.
  /// Araç ve emlak listelerinin sıralaması ayrı tutulur.
  static final _sorts = {false: ListingSort.recent, true: ListingSort.recent};

  /// Liste emlak görünümünde mi? (Sıralama seçenekleri, gruplama ve satırlar.)
  late bool _realEstateMode = widget.realEstate ?? false;

  ListingSort get _sort => _sorts[_realEstateMode]!;
  set _sort(ListingSort value) => _sorts[_realEstateMode] = value;

  List<ListingGroup> _groups(List<Listing> items) =>
      groupListings([...items], byDistrict: _sort == ListingSort.district);
  List<Listing>? _items;
  int _loadSeq = 0;

  /// Seçerek silme: açıkken satıra dokunmak ilanı açmaz, seçer.
  bool _selecting = false;
  final _selected = <String>{};

  void _startSelecting([String? id]) => setState(() {
        _selecting = true;
        if (id != null) _selected.add(id);
      });

  void _stopSelecting() => setState(() {
        _selecting = false;
        _selected.clear();
      });

  void _toggle(String id) => setState(() {
        if (!_selected.remove(id)) _selected.add(id);
      });

  Future<void> _deleteSelected() async {
    if (await confirmAndDeleteListings(context, {..._selected}) && mounted) _stopSelecting();
  }

  /// Seçilen ilanları sırayla açıp günceller.
  Future<void> _updateSelected() async {
    final chosen = [for (final l in _items ?? const <Listing>[]) if (_selected.contains(l.id)) l];
    if (await startBulkUpdate(context, chosen, chooseScope: false) && mounted) _stopSelecting();
  }

  static const _filterLabels = {
    ListingFilter.all: 'Tümü',
    ListingFilter.priceChanged: 'Fiyatı değişen',
    ListingFilter.removed: 'Kaldırılan',
    ListingFilter.missingDetail: 'Bilgisi eksik',
  };

  @override
  void initState() {
    super.initState();
    _services.revision.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    _services.revision.removeListener(_load);
    _queryController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final seq = ++_loadSeq;
    final items = await _services.repo.listListings(
      filter: _filter,
      sort: _sort,
      query: _queryController.text,
      searchId: widget.searchId,
      realEstate: widget.realEstate,
    );
    if (!mounted || seq != _loadSeq) return;
    // Karışık listede (arama sayfası) görünüm çoğunluğa göre seçilir.
    if (widget.realEstate == null && items.isNotEmpty) {
      final mode = items.where((l) => l.isRealEstate).length * 2 > items.length;
      if (mode != _realEstateMode) {
        setState(() => _realEstateMode = mode);
        return _load();
      }
    }
    setState(() {
      _items = items;
      // Listeden çıkan (silinen, filtreye takılan) ilanlar seçili kalmasın.
      _selected.retainAll({for (final l in items) l.id});
    });
  }

  /// Sağa kaydırınca silme (bırakınca onay sorulur); uzun basınca seçim başlar.
  Widget _tile(BuildContext context, Listing listing, {String? badge}) {
    if (_selecting) {
      return ListingTile(
        key: ValueKey(listing.id),
        listing: listing,
        badge: badge,
        selected: _selected.contains(listing.id),
        onTap: () => _toggle(listing.id),
      );
    }
    return Dismissible(
      key: ValueKey(listing.id),
      direction: DismissDirection.startToEnd,
      background: const DeleteSwipeBackground(),
      confirmDismiss: (_) => confirmAndDeleteListing(context, listing),
      onDismissed: (_) => setState(() => _items?.removeWhere((l) => l.id == listing.id)),
      child: ListingTile(listing: listing, badge: badge, onLongPress: () => _startSelecting(listing.id)),
    );
  }

  /// Seçim sırasında arama ve filtre satırlarının yerini alan çubuk.
  Widget _selectionBar(BuildContext context, List<Listing> items) {
    final theme = Theme.of(context);
    final allSelected = items.isNotEmpty && _selected.length == items.length;
    return Material(
      color: theme.colorScheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
        child: Row(
          children: [
            IconButton(tooltip: 'Seçimi kapat', icon: const Icon(Icons.close), onPressed: _stopSelecting),
            Expanded(
              child: Text(
                '${_selected.length} ilan seçildi',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall,
              ),
            ),
            TextButton(
              onPressed: () => setState(() {
                if (allSelected) {
                  _selected.clear();
                } else {
                  _selected.addAll(items.map((l) => l.id));
                }
              }),
              child: Text(allSelected ? 'Hiçbiri' : 'Tümü'),
            ),
            IconButton.filledTonal(
              tooltip: 'Seçilenleri güncelle',
              onPressed: _selected.isEmpty ? null : _updateSelected,
              icon: const Icon(Icons.sync),
            ),
            const SizedBox(width: 4),
            IconButton.filled(
              tooltip: 'Seçilenleri sil',
              onPressed: _selected.isEmpty ? null : _deleteSelected,
              style: IconButton.styleFrom(
                backgroundColor: theme.colorScheme.error,
                foregroundColor: theme.colorScheme.onError,
              ),
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildList(BuildContext context, List<Listing> items) {
    final padding = EdgeInsets.only(bottom: 96 + MediaQuery.paddingOf(context).bottom);
    if (!_sort.isGrouped) {
      return ListView.separated(
        padding: padding,
        itemCount: items.length,
        separatorBuilder: (_, _) => const Divider(height: 1, indent: 112),
        itemBuilder: (context, i) => _tile(context, items[i]),
      );
    }

    // Marka/model sıralamasında ilanlar gruplanır; her grubun başında fiyat
    // özeti durur. Başlığa dokununca grubun ilanları kapanır ya da açılır.
    final rows = <(ListingGroup, Listing?)>[
      for (final group in _groups(items)) ...[
        (group, null),
        if (!_collapsed.contains(_groupKey(group)))
          for (final listing in group.listings) (group, listing),
      ],
    ];
    return ListView.separated(
      padding: padding,
      itemCount: rows.length,
      separatorBuilder: (_, i) => rows[i].$2 != null && rows[i + 1].$2 != null
          ? const Divider(height: 1, indent: 112)
          : const SizedBox.shrink(),
      itemBuilder: (context, i) {
        final (group, listing) = rows[i];
        if (listing == null) {
          final key = _groupKey(group);
          return _GroupHeader(
            group: group,
            byDistrict: _sort == ListingSort.district,
            collapsed: _collapsed.contains(key),
            onTap: () => setState(() {
              if (!_collapsed.remove(key)) _collapsed.add(key);
            }),
          );
        }
        return _tile(
          context,
          listing,
          badge: group.isCheapest(listing)
              ? 'En düşük'
              : group.isPriciest(listing)
                  ? 'En yüksek'
                  : null,
        );
      },
    );
  }

  /// Kapatılmış gruplar; sıralama gibi ekranlar arasında korunur.
  static final _collapsed = <String>{};

  static String _groupKey(ListingGroup group) => group.name ?? '';

  /// Görünen grupların hepsi kapalıysa açar, değilse hepsini kapatır.
  void _toggleAllGroups(List<Listing> items) {
    final keys = {for (final group in _groups(items)) _groupKey(group)};
    setState(() {
      if (_collapsed.containsAll(keys)) {
        _collapsed.removeAll(keys);
      } else {
        _collapsed.addAll(keys);
      }
    });
  }

  bool _allGroupsCollapsed(List<Listing> items) =>
      items.isNotEmpty && _groups(items).every((group) => _collapsed.contains(_groupKey(group)));

  bool get _isFiltered => _filter != ListingFilter.all || _queryController.text.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final items = _items;
    if (items == null) return const Center(child: CircularProgressIndicator());
    if (items.isEmpty && !_isFiltered) return widget.emptyState;

    if (_selecting) {
      // Geri tuşu önce seçimi kapatır.
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _stopSelecting();
        },
        child: Column(
          children: [
            _selectionBar(context, items),
            Expanded(child: _buildList(context, items)),
          ],
        ),
      );
    }

    final filtered = _filter != ListingFilter.all;
    final sorted = _sort != ListingSort.recent;
    return Column(
      children: [
        // Arama alanı ile filtre, seçim ve sıralama düğmeleri tek satırda.
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _queryController,
                  onChanged: (_) => _load(),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'İlan ara',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _queryController.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Temizle',
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _queryController.clear();
                              _load();
                            },
                          ),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              PopupMenuButton<ListingFilter>(
                tooltip: 'Filtrele',
                icon: Badge(isLabelVisible: filtered, child: const Icon(Icons.filter_list)),
                initialValue: _filter,
                onSelected: (filter) {
                  setState(() => _filter = filter);
                  _load();
                },
                itemBuilder: (_) => [
                  for (final filter in ListingFilter.values)
                    CheckedPopupMenuItem(value: filter, checked: filter == _filter, child: Text(_filterLabels[filter]!)),
                ],
              ),
              IconButton(
                tooltip: 'Seç (toplu güncelle ya da sil)',
                icon: const Icon(Icons.checklist),
                onPressed: items.isEmpty ? null : _startSelecting,
              ),
              PopupMenuButton<ListingSort>(
                tooltip: 'Sırala',
                icon: Badge(isLabelVisible: sorted, child: const Icon(Icons.sort)),
                initialValue: _sort,
                onSelected: (sort) {
                  setState(() => _sort = sort);
                  _load();
                },
                itemBuilder: (_) => [
                  for (final sort in ListingSort.forKind(realEstate: _realEstateMode))
                    CheckedPopupMenuItem(value: sort, checked: sort == _sort, child: Text(sort.label)),
                ],
              ),
            ],
          ),
        ),
        if (filtered || sorted)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 2),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    [
                      if (filtered) 'Filtre: ${_filterLabels[_filter]}',
                      if (_sort.isGrouped)
                        _sort == ListingSort.district ? 'İlçeye göre gruplandı' : 'Modele göre gruplandı'
                      else if (sorted)
                        'Sıralama: ${_sort.label}',
                    ].join(' · '),
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                ),
                if (_sort.isGrouped && items.isNotEmpty)
                  TextButton(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: () => _toggleAllGroups(items),
                    child: Text(_allGroupsCollapsed(items) ? 'Tümünü aç' : 'Tümünü kapat'),
                  )
                else
                  const SizedBox(height: 28),
              ],
            ),
          ),
        Expanded(
          child: items.isEmpty
              ? const EmptyState(
                  icon: Icons.filter_alt_off_outlined,
                  title: 'Eşleşen ilan yok',
                  message: 'Aramayı ya da filtreyi değiştir.',
                )
              : _buildList(context, items),
        ),
      ],
    );
  }
}

/// Marka/model grubunun başlığı: kaç ilan olduğu ve fiyat aralığı.
class _GroupHeader extends StatelessWidget {
  const _GroupHeader({
    required this.group,
    required this.byDistrict,
    required this.collapsed,
    required this.onTap,
  });

  final ListingGroup group;

  /// Emlak listesinde gruplar ilçedir ve özet m² fiyatını da gösterir.
  final bool byDistrict;
  final bool collapsed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final String? prices;
    if (group.minPrice == null) {
      prices = null;
    } else if (!group.hasRange) {
      prices = formatPrice(group.minPrice, group.currency);
    } else {
      prices = '${formatPrice(group.minPrice, group.currency)} – ${formatPrice(group.maxPrice, group.currency)}'
          '${byDistrict && group.averagePricePerM2 != null ? '' : ' · ort. ${formatPrice(group.averagePrice, group.currency)}'}';
    }
    final perM2 = byDistrict && group.averagePricePerM2 != null
        ? 'ort. ${formatPrice(group.averagePricePerM2, group.currency)}/m²'
        : null;
    return Material(
      color: theme.colorScheme.surfaceContainerHigh,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          child: Row(
            children: [
              Expanded(child: _summary(theme, [?prices, ?perM2].join(' · '))),
              Icon(collapsed ? Icons.expand_more : Icons.expand_less, color: theme.colorScheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }

  Widget _summary(ThemeData theme, String prices) {
    return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  group.name ?? (byDistrict ? 'Konumu bilinmeyenler' : 'Markası bilinmeyenler'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              Text('${group.listings.length} ilan', style: theme.textTheme.labelMedium),
            ],
          ),
          if (prices.isNotEmpty)
            Text(
              prices,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
        ],
    );
  }
}

class ListingTile extends StatelessWidget {
  const ListingTile({
    super.key,
    required this.listing,
    this.badge,
    this.selected,
    this.onTap,
    this.onLongPress,
  });

  final Listing listing;

  /// Seçim açıkken ilanın seçili olup olmadığı; seçim kapalıyken null.
  final bool? selected;

  /// Verilmezse dokununca ilan sayfası açılır.
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Fiyatın yanında gösterilen kısa not, örn. gruptaki "En düşük" fiyat.
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final detail = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return InkWell(
      onTap: onTap ??
          () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => ListingPage(listingId: listing.id)),
              ),
      onLongPress: onLongPress,
      child: Container(
        color: selected == true ? theme.colorScheme.secondaryContainer.withValues(alpha: 0.5) : null,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (selected != null)
              Padding(
                padding: const EdgeInsets.only(right: 8, top: 20),
                child: Icon(
                  selected! ? Icons.check_circle : Icons.radio_button_unchecked,
                  color: selected! ? theme.colorScheme.primary : theme.colorScheme.outline,
                ),
              ),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 88,
                height: 66,
                child: Opacity(
                  opacity: listing.isRemoved ? 0.55 : 1,
                  child: StoredImage(
                    localPath: listing.thumbPath,
                    networkUrl: listing.thumbUrl,
                    cacheWidth: 264,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Listeden gelmiş, sayfası henüz açılmamış ilanın başlığı kırmızıdır.
                  Text(
                    listing.displayTitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: listing.hasDetail ? null : theme.colorScheme.error,
                    ),
                  ),
                  for (final line in describeListing(listing))
                    Text(line, maxLines: 1, overflow: TextOverflow.ellipsis, style: detail),
                  const SizedBox(height: 4),
                  // Dar ekranda sığmayan parçalar alt satıra geçer.
                  Wrap(
                    spacing: 8,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        formatPrice(listing.price, listing.currency),
                        style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      PriceDelta(listing: listing),
                      if (listing.isRealEstate && listing.pricePerSquareMeter != null)
                        Text('${formatPrice(listing.pricePerSquareMeter, listing.currency)}/m²', style: muted),
                      if (badge != null)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.secondaryContainer,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            badge!,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSecondaryContainer,
                            ),
                          ),
                        ),
                      if (listing.isRemoved) const RemovedChip(),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      // Dar satıra sığsın diye yalnızca il ve ilçe; mahalle ilan sayfasında.
                      if (listing.location != null) listing.location!.split(' / ').take(2).join(' / '),
                      'son görülme ${formatShortDate(listing.lastSeen)}',
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: muted,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
