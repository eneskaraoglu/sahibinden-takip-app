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
  const ListingList({super.key, this.searchId, required this.emptyState});

  final int? searchId;
  final Widget emptyState;

  @override
  State<ListingList> createState() => _ListingListState();
}

class _ListingListState extends State<ListingList> {
  final _services = Services.instance;
  final _queryController = TextEditingController();
  ListingFilter _filter = ListingFilter.all;

  /// Seçilen sıralama ekranlar arasında (uygulama kapanana kadar) korunur.
  static ListingSort _sort = ListingSort.recent;
  List<Listing>? _items;
  int _loadSeq = 0;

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
    );
    if (!mounted || seq != _loadSeq) return;
    setState(() => _items = items);
  }

  bool get _isFiltered => _filter != ListingFilter.all || _queryController.text.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final items = _items;
    if (items == null) return const Center(child: CircularProgressIndicator());
    if (items.isEmpty && !_isFiltered) return widget.emptyState;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: TextField(
            controller: _queryController,
            onChanged: (_) => _load(),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Başlık, konum ya da ilan no ara',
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
        Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(12, 8, 0, 8),
                child: Row(
                  children: [
                    for (final (filter, label) in const [
                      (ListingFilter.all, 'Tümü'),
                      (ListingFilter.priceChanged, 'Fiyatı değişen'),
                      (ListingFilter.removed, 'Kaldırılan'),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(label),
                          selected: _filter == filter,
                          onSelected: (_) {
                            setState(() => _filter = filter);
                            _load();
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
            PopupMenuButton<ListingSort>(
              tooltip: 'Sırala',
              icon: Badge(
                isLabelVisible: _sort != ListingSort.recent,
                child: const Icon(Icons.sort),
              ),
              initialValue: _sort,
              onSelected: (sort) {
                setState(() => _sort = sort);
                _load();
              },
              itemBuilder: (_) => [
                for (final sort in ListingSort.values)
                  CheckedPopupMenuItem(value: sort, checked: sort == _sort, child: Text(sort.label)),
              ],
            ),
            const SizedBox(width: 4),
          ],
        ),
        if (_sort != ListingSort.recent)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Sıralama: ${_sort.label}',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            ),
          ),
        Expanded(
          child: items.isEmpty
              ? const EmptyState(
                  icon: Icons.filter_alt_off_outlined,
                  title: 'Eşleşen ilan yok',
                  message: 'Aramayı ya da filtreyi değiştir.',
                )
              : ListView.separated(
                  padding: EdgeInsets.only(bottom: 96 + MediaQuery.paddingOf(context).bottom),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const Divider(height: 1, indent: 112),
                  itemBuilder: (context, i) {
                    final listing = items[i];
                    // Sağa kaydırınca silme: bırakınca onay sorulur.
                    return Dismissible(
                      key: ValueKey(listing.id),
                      direction: DismissDirection.startToEnd,
                      background: const DeleteSwipeBackground(),
                      confirmDismiss: (_) => confirmAndDeleteListing(context, listing),
                      onDismissed: (_) => setState(() => _items?.removeWhere((l) => l.id == listing.id)),
                      child: ListingTile(listing: listing),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class ListingTile extends StatelessWidget {
  const ListingTile({super.key, required this.listing});

  final Listing listing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final detail = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return InkWell(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => ListingPage(listingId: listing.id)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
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
                  Text(
                    listing.displayTitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  for (final line in describeListing(listing))
                    Text(line, maxLines: 1, overflow: TextOverflow.ellipsis, style: detail),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Text(
                        formatPrice(listing.price, listing.currency),
                        style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(width: 6),
                      PriceDelta(listing: listing),
                      const Spacer(),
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
