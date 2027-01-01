import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../core/links.dart';
import '../core/share_channel.dart';
import '../data/backup.dart';
import '../data/models.dart';
import '../data/services.dart';
import 'actions.dart';
import 'ai_prompt_page.dart';
import 'capture_page.dart';
import 'listing_list.dart';
import 'search_page.dart';
import 'widgets.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _services = Services.instance;
  int _tab = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    ShareChannel.listen(_handleSharedText);
    ShareChannel.initialText().then((text) {
      if (text != null) _handleSharedText(text);
    });
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  void _handleSharedText(String text) {
    if (!mounted) return;
    final link = parseSharedText(text);
    if (link == null) {
      _toast('Paylaşılan metinde sahibinden.com linki bulunamadı.');
      return;
    }
    _openCapture(link.uri);
  }

  void _openCapture(Uri uri) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CapturePage(initialUrl: uri)));
  }

  Future<void> _addLink() async {
    final clip = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (!mounted) return;
    final initial = parseSharedText(clip)?.uri.toString() ?? '';
    final controller = TextEditingController(text: initial);
    String? error;
    final uri = await showDialog<Uri>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Link ekle'),
          content: TextField(
            controller: controller,
            autofocus: true,
            keyboardType: TextInputType.url,
            maxLines: 3,
            minLines: 1,
            decoration: InputDecoration(
              hintText: 'İlan ya da arama linkini yapıştır',
              errorText: error,
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
            FilledButton(
              onPressed: () {
                final link = parseSharedText(controller.text);
                if (link == null) {
                  setDialogState(() => error = 'Geçerli bir sahibinden.com linki değil.');
                } else {
                  Navigator.pop(context, link.uri);
                }
              },
              child: const Text('Aç'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (uri != null && mounted) _openCapture(uri);
  }

  Future<void> _bulkUpdate() async {
    final listings = await _services.repo.listListings();
    if (mounted) await startBulkUpdate(context, listings);
  }

  Future<void> _backup() async {
    setState(() => _busy = true);
    try {
      final file = await createBackup(_services);
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: 'application/zip')]));
    } catch (e) {
      _toast('Yedek oluşturulamadı: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Yedekten geri yükle'),
        content: const Text(
          'Seçeceğin yedekteki veri, telefondaki mevcut verinin yerine geçer. '
          'Şu anki ilanlar, geçmiş ve fotoğraflar silinir ve geri alınamaz.\n\n'
          'Emin değilsen önce "Yedekle" ile mevcut veriyi kaydet.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Yedek seç')),
        ],
      ),
    );
    if (ok != true) return;
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['zip']);
    final path = files.isEmpty ? null : files.first.path;
    if (path == null) return;
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      await restoreBackup(_services, path);
      _toast('Yedek geri yüklendi.');
    } on FormatException catch (e) {
      _toast(e.message);
    } catch (e) {
      _toast('Geri yüklenemedi, mevcut veri korundu: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('İlan Takip'),
        actions: [
          PopupMenuButton<String>(
            enabled: !_busy,
            onSelected: (value) => switch (value) {
              'bulk' => _bulkUpdate(),
              'questions' => AiPromptPage.open(context),
              'backup' => _backup(),
              _ => _restore(),
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'bulk', child: Text('İlanları topluca güncelle')),
              PopupMenuItem(value: 'questions', child: Text('Yapay zekâ soruları')),
              PopupMenuDivider(),
              PopupMenuItem(value: 'backup', child: Text('Yedekle')),
              PopupMenuItem(value: 'restore', child: Text('Yedekten geri yükle')),
            ],
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(3),
          child: _busy ? const LinearProgressIndicator(minHeight: 3) : const SizedBox(height: 3),
        ),
      ),
      body: IndexedStack(
        index: _tab,
        children: const [
          ListingList(
            emptyState: EmptyState(
              icon: Icons.bookmark_add_outlined,
              title: 'Henüz takipte ilan yok',
              message: 'Sahibinden uygulamasında bir ilanda ya da arama sonucunda '
                  '"Paylaş"a basıp İlan Takip\'i seç.\n\n'
                  'Ya da aşağıdaki "Link ekle" ile linki yapıştır.',
            ),
          ),
          _SearchesTab(),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addLink,
        icon: const Icon(Icons.add_link),
        label: const Text('Link ekle'),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.directions_car_outlined),
            selectedIcon: Icon(Icons.directions_car),
            label: 'İlanlar',
          ),
          NavigationDestination(
            icon: Icon(Icons.manage_search_outlined),
            selectedIcon: Icon(Icons.manage_search),
            label: 'Aramalar',
          ),
        ],
      ),
    );
  }
}

class _SearchesTab extends StatefulWidget {
  const _SearchesTab();

  @override
  State<_SearchesTab> createState() => _SearchesTabState();
}

class _SearchesTabState extends State<_SearchesTab> {
  final _services = Services.instance;
  List<SavedSearch>? _searches;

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
    final searches = await _services.repo.listSearches();
    if (mounted) setState(() => _searches = searches);
  }

  @override
  Widget build(BuildContext context) {
    final searches = _searches;
    if (searches == null) return const Center(child: CircularProgressIndicator());
    if (searches.isEmpty) {
      return const EmptyState(
        icon: Icons.manage_search,
        title: 'Kayıtlı arama yok',
        message: 'Bir arama sonucunu paylaştığında arama burada saklanır. '
            'Sonra tek dokunuşla yeniden açıp listedeki tüm fiyatları güncelleyebilirsin.',
      );
    }
    return ListView.separated(
      padding: EdgeInsets.only(bottom: 96 + MediaQuery.paddingOf(context).bottom),
      itemCount: searches.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final s = searches[i];
        // Sağa kaydırınca silme: bırakınca onay sorulur.
        return Dismissible(
          key: ValueKey(s.id),
          direction: DismissDirection.startToEnd,
          background: const DeleteSwipeBackground(),
          confirmDismiss: (_) => confirmAndDeleteSearch(context, s),
          onDismissed: (_) => setState(() => _searches?.removeWhere((x) => x.id == s.id)),
          child: ListTile(
            leading: const Icon(Icons.manage_search),
            title: Text(s.displayTitle, maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: Text(
              [
                '${s.listingCount} ilan',
                if (s.lastCapturedAt != null) 'son kayıt ${formatDateTime(s.lastCapturedAt!)}',
              ].join(' · '),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => SearchPage(searchId: s.id)),
            ),
          ),
        );
      },
    );
  }
}
