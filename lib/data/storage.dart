import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Uygulamanın tüm kalıcı verisi tek bir klasörde durur (veritabanı,
/// fotoğraflar, ham sayfalar). Yedekleme bu klasörü olduğu gibi paketler;
/// veritabanındaki dosya yolları da bu klasöre görelidir.
class AppStorage {
  AppStorage(this.dataDir);

  final Directory dataDir;

  static const dbFileName = 'ilan_takip.db';

  /// [reset] verilirse klasör boşaltılarak açılır (yalnızca örnek veri için).
  static Future<AppStorage> open({String folder = 'data', bool reset = false}) async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, folder));
    if (reset && await dir.exists()) await dir.delete(recursive: true);
    await dir.create(recursive: true);
    return AppStorage(dir);
  }

  String get dbPath => p.join(dataDir.path, dbFileName);

  /// Göreli yol ("photos/123/abc.jpg") için dosya.
  File file(String relative) => File(p.joinAll([dataDir.path, ...relative.split('/')]));

  static String photoPath(String listingId, String key) => 'photos/$listingId/$key.jpg';
  static String thumbPath(String listingId) => 'thumbs/$listingId.jpg';

  Future<void> writeBytes(String relative, List<int> bytes) async {
    final f = file(relative);
    await f.parent.create(recursive: true);
    await f.writeAsBytes(bytes, flush: true);
  }

  /// İlan sayfasının ham halini sıkıştırıp saklar; göreli yolu döner.
  Future<String> saveRawHtml(String listingId, DateTime at, String html) async {
    final relative = 'raw/$listingId/${at.millisecondsSinceEpoch}.html.gz';
    await writeBytes(relative, gzip.encode(utf8.encode(html)));
    return relative;
  }

  Future<void> deleteListingFiles(String listingId) async {
    for (final dir in [file('photos/$listingId'), file('raw/$listingId')]) {
      final d = Directory(dir.path);
      if (await d.exists()) await d.delete(recursive: true);
    }
    final thumb = file(thumbPath(listingId));
    if (await thumb.exists()) await thumb.delete();
  }
}
