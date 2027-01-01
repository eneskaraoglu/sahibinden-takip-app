import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/services.dart';
import 'actions.dart';
import 'capture_page.dart';
import 'listing_list.dart';
import 'widgets.dart';

/// Kayıtlı bir arama ve o aramadan kaydedilen ilanlar.
class SearchPage extends StatefulWidget {
  const SearchPage({super.key, required this.searchId});

  final int searchId;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _services = Services.instance;
  SavedSearch? _search;

  @override
  void initState() {
    super.initState();
    _services.revision.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    _services.revision.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final search = await _services.repo.getSearch(widget.searchId);
    if (mounted) setState(() => _search = search);
  }

  void _refresh(SavedSearch search) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CapturePage(initialUrl: Uri.parse(search.url), searchId: search.id),
      ),
    );
  }

  Future<void> _rename(SavedSearch search) async {
    final controller = TextEditingController(text: search.title ?? '');
    final title = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Aramayı adlandır'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Örn. Octavia 2018+ otomatik'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(context, controller.text.trim()), child: const Text('Kaydet')),
        ],
      ),
    );
    controller.dispose();
    if (title != null && title.isNotEmpty) await _services.repo.renameSearch(search.id, title);
  }

  Future<void> _delete(SavedSearch search) async {
    if (await confirmAndDeleteSearch(context, search) && mounted) Navigator.of(context).pop();
  }

  Future<void> _bulkUpdate() async {
    final listings = await _services.repo.listListings(searchId: widget.searchId);
    if (mounted) await startBulkUpdate(context, listings);
  }

  @override
  Widget build(BuildContext context) {
    final search = _search;
    return Scaffold(
      appBar: AppBar(
        title: Text(search?.displayTitle ?? 'Arama', maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (search != null) ...[
            IconButton(
              tooltip: 'Güncelle (aramayı aç)',
              icon: const Icon(Icons.sync),
              onPressed: () => _refresh(search),
            ),
            PopupMenuButton<String>(
              onSelected: (value) => switch (value) {
                'bulk' => _bulkUpdate(),
                'rename' => _rename(search),
                _ => _delete(search),
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'bulk', child: Text('İlanları topluca güncelle')),
                PopupMenuItem(value: 'rename', child: Text('Yeniden adlandır')),
                PopupMenuItem(value: 'delete', child: Text('Aramayı sil')),
              ],
            ),
          ],
        ],
      ),
      body: ListingList(
        searchId: widget.searchId,
        emptyState: const EmptyState(
          icon: Icons.manage_search,
          title: 'Bu aramadan ilan kaydedilmemiş',
          message: 'Sağ üstteki güncelle düğmesiyle aramayı açıp listedeki ilanları kaydet.',
        ),
      ),
    );
  }
}
