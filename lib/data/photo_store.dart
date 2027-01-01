import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'repository.dart';
import 'storage.dart';

/// İlan fotoğraflarını telefona indirir. İlan kaldırıldığında fotoğraflar
/// siteden de gittiği için arşiv yalnızca yerel kopyalardan oluşur.
class PhotoStore {
  PhotoStore(this._repo, this._storage, {http.Client? client}) : _client = client ?? http.Client();

  final Repository Function() _repo;
  final AppStorage _storage;
  final http.Client _client;

  /// Şu anda fotoğrafı indirilen ilanlar.
  final ValueNotifier<Set<String>> downloading = ValueNotifier<Set<String>>(const {});

  static const _parallel = 3;
  static const _timeout = Duration(seconds: 25);

  /// İlanın henüz indirilmemiş fotoğraflarını indirir; indirilemeyen sayısını döner.
  Future<int> downloadPhotos(String listingId) async {
    if (downloading.value.contains(listingId)) return 0;
    downloading.value = {...downloading.value, listingId};
    var failed = 0;
    try {
      final repo = _repo();
      final pending = await repo.photosToDownload(listingId);
      await _forEachParallel(pending, (photo) async {
        final relative = AppStorage.photoPath(listingId, photo.key);
        final ok = await _fetchTo(relative, [photo.fullUrl, photo.mediumUrl]);
        if (!ok) {
          failed++;
          return;
        }
        await repo.setPhotoLocalPath(photo.id, relative);
      });

      final listing = await repo.getListing(listingId);
      if (listing != null && listing.thumbPath == null) {
        final photos = await repo.photosFor(listingId, includeRemoved: false);
        final local = photos.where((p) => p.localPath != null);
        if (local.isNotEmpty) await repo.setThumbPath(listingId, local.first.localPath!);
      }
    } finally {
      downloading.value = {...downloading.value}..remove(listingId);
    }
    return failed;
  }

  /// Arama listesinden gelen ilanların küçük resimlerini indirir.
  Future<void> downloadThumbs(Iterable<String> listingIds) async {
    final repo = _repo();
    final missing = await repo.listingsMissingThumb(listingIds);
    await _forEachParallel(missing, (listing) async {
      final relative = AppStorage.thumbPath(listing.id);
      if (await _fetchTo(relative, [listing.thumbUrl!])) {
        await repo.setThumbPath(listing.id, relative);
      }
    });
  }

  Future<bool> _fetchTo(String relative, List<String> urls) async {
    for (final url in urls) {
      try {
        final res = await _client.get(Uri.parse(url)).timeout(_timeout);
        final type = res.headers['content-type'] ?? '';
        if (res.statusCode == 200 && type.startsWith('image/') && res.bodyBytes.isNotEmpty) {
          await _storage.writeBytes(relative, res.bodyBytes);
          return true;
        }
      } catch (e) {
        debugPrint('Fotoğraf indirilemedi ($url): $e');
      }
    }
    return false;
  }

  Future<void> _forEachParallel<T>(List<T> items, Future<void> Function(T) action) async {
    var next = 0;
    Future<void> worker() async {
      while (next < items.length) {
        final item = items[next++];
        await action(item);
      }
    }

    await Future.wait([for (var i = 0; i < _parallel; i++) worker()]);
  }
}
