import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/services.dart';
import 'capture_page.dart';

/// Onay alıp ilanı tüm kayıtları ve dosyalarıyla siler. Silindiyse true döner.
Future<bool> confirmAndDeleteListing(BuildContext context, Listing listing) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('İlan silinsin mi?'),
      content: const Text(
        'Bu ilanın kayıtlı tüm bilgileri, fiyat geçmişi ve indirilen fotoğrafları '
        'telefondan kalıcı olarak silinir. Bu işlem geri alınamaz.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Vazgeç')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Sil')),
      ],
    ),
  );
  if (ok != true) return false;
  final services = Services.instance;
  await services.repo.deleteListing(listing.id);
  await services.storage.deleteListingFiles(listing.id);
  return true;
}

/// Onay alıp seçilen ilanları tüm kayıtları ve dosyalarıyla siler. Silindiyse
/// true döner.
Future<bool> confirmAndDeleteListings(BuildContext context, Set<String> ids) async {
  if (ids.isEmpty) return false;
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('${ids.length} ilan silinsin mi?'),
      content: const Text(
        'Seçilen ilanların kayıtlı tüm bilgileri, fiyat geçmişi ve indirilen fotoğrafları '
        'telefondan kalıcı olarak silinir. Bu işlem geri alınamaz.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Vazgeç')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: Text('${ids.length} ilanı sil')),
      ],
    ),
  );
  if (ok != true) return false;
  final services = Services.instance;
  await services.repo.deleteListings(ids);
  for (final id in ids) {
    await services.storage.deleteListingFiles(id);
  }
  return true;
}

/// Onay alıp arama kaydını siler. Silindiyse true döner.
Future<bool> confirmAndDeleteSearch(BuildContext context, SavedSearch search) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Arama silinsin mi?'),
      content: const Text('Yalnızca arama kaydı silinir. Bu aramadan kaydedilen ilanlar takipte kalır.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Vazgeç')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Sil')),
      ],
    ),
  );
  if (ok != true) return false;
  await Services.instance.repo.deleteSearch(search.id);
  return true;
}

/// Aramanın adını ve açıklamasını düzenleme penceresi.
Future<void> editSearchDetails(BuildContext context, SavedSearch search) async {
  final title = TextEditingController(text: search.title ?? '');
  final note = TextEditingController(text: search.note ?? '');
  final save = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Aramayı düzenle'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: title,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Ad', hintText: 'Örn. Octavia 2018+ otomatik'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: note,
              autofocus: (search.note ?? '').isEmpty,
              minLines: 2,
              maxLines: 5,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Açıklama',
                hintText: 'Bu arama ne için? Örn. 1.650.000 TL altı, 25 bin km altı, 2020 ve sonrası',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Vazgeç')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Kaydet')),
      ],
    ),
  );
  if (save == true) {
    await Services.instance.repo.editSearch(search.id, title: title.text, note: note.text);
  }
  title.dispose();
  note.dispose();
}

/// Sağa kaydırınca görünen "Sil" zemini.
class DeleteSwipeBackground extends StatelessWidget {
  const DeleteSwipeBackground({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ColoredBox(
      color: scheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Row(
          children: [
            Icon(Icons.delete_outline, color: scheme.onErrorContainer),
            const SizedBox(width: 8),
            Text('Sil', style: TextStyle(color: scheme.onErrorContainer, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

enum _BulkScope { missing, all }

/// [listings] içindeki yayındaki ilanları sırayla açıp güncellemeyi başlatır.
/// Önce neyin yapılacağını anlatıp onay ister. [chooseScope] false ise (ilanları
/// kullanıcı tek tek seçtiyse) "yalnızca eksikler / tümü" seçimi sorulmaz.
/// Güncelleme başlatıldıysa, bitince ya da durdurulunca true döner.
Future<bool> startBulkUpdate(BuildContext context, List<Listing> listings, {bool chooseScope = true}) async {
  final open = [
    for (final l in listings)
      if (!l.isRemoved && l.url != null && Uri.tryParse(l.url!) != null) l,
  ];
  final missing = [for (final l in open) if (!l.hasDetail) l];
  if (open.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Güncellenecek yayında ilan yok.')),
    );
    return false;
  }
  var scope = missing.isEmpty || !chooseScope ? _BulkScope.all : _BulkScope.missing;
  final chosen = await showDialog<List<Listing>>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) {
        final selected = scope == _BulkScope.missing ? missing : open;
        final minutes = (selected.length * 12 / 60).ceil();
        return AlertDialog(
          title: const Text('İlanları topluca güncelle'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (chooseScope && missing.isNotEmpty && missing.length < open.length)
                  RadioGroup<_BulkScope>(
                    groupValue: scope,
                    onChanged: (value) => setDialogState(() => scope = value ?? scope),
                    child: Column(
                      children: [
                        RadioListTile<_BulkScope>(
                          contentPadding: EdgeInsets.zero,
                          value: _BulkScope.missing,
                          title: Text('Yalnızca bilgisi eksik olanlar (${missing.length})'),
                          subtitle: const Text('Arama listesinden gelen, sayfası hiç açılmamış ilanlar'),
                        ),
                        RadioListTile<_BulkScope>(
                          contentPadding: EdgeInsets.zero,
                          value: _BulkScope.all,
                          title: Text('Yayındaki tüm ilanlar (${open.length})'),
                        ),
                      ],
                    ),
                  )
                else
                  Text('${selected.length} ilan güncellenecek.'),
                const SizedBox(height: 12),
                Text(
                  'İlanlar uygulama içi tarayıcıda sırayla açılıp kaydedilir; favorilerindeki ilanların '
                  'sitedeki fiyat geçmişi de alınır. Yaklaşık $minutes dakika sürer, bu sırada ekran açık kalmalı.\n\n'
                  'Site giriş ya da doğrulama isterse güncelleme bekler; sen tamamlayınca kaldığı yerden sürer. '
                  'Çok sayıda sayfayı art arda açmak sitenin doğrulama istemesine yol açabilir.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
            FilledButton(onPressed: () => Navigator.pop(context, selected), child: const Text('Başlat')),
          ],
        );
      },
    ),
  );
  if (chosen == null || chosen.isEmpty || !context.mounted) return false;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => CapturePage.bulk([
        for (final l in chosen) BulkItem(listingId: l.id, uri: Uri.parse(l.url!), title: l.displayTitle),
      ]),
    ),
  );
  return true;
}
