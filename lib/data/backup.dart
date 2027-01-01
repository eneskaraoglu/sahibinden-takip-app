import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'services.dart';
import 'storage.dart';

/// Tüm veriyi (veritabanı, fotoğraflar, ham sayfalar) tek bir zip dosyasına paketler.
Future<File> createBackup(Services services) async {
  final tmp = await getTemporaryDirectory();
  final stamp = DateFormat('yyyyMMdd-HHmm').format(DateTime.now());
  final out = File(p.join(tmp.path, 'ilan-takip-yedek-$stamp.zip'));
  if (await out.exists()) await out.delete();
  await services.withDatabaseClosed(
    () => ZipFileEncoder().zipDirectory(services.storage.dataDir, filename: out.path),
  );
  return out;
}

/// Yedekteki veriyi mevcut verinin yerine koyar. Yedek geçersizse ya da
/// açılamazsa mevcut veri olduğu gibi kalır.
Future<void> restoreBackup(Services services, String zipPath) async {
  final input = InputFileStream(zipPath);
  try {
    final archive = ZipDecoder().decodeStream(input);
    if (!archive.files.any((f) => f.name == AppStorage.dbFileName)) {
      throw const FormatException('Bu dosya bir İlan Takip yedeği değil.');
    }
  } finally {
    await input.close();
  }

  await services.withDatabaseClosed(() async {
    final data = services.storage.dataDir;
    final old = Directory('${data.path}_eski');
    if (await old.exists()) await old.delete(recursive: true);
    await data.rename(old.path);
    try {
      await data.create(recursive: true);
      await extractFileToDisk(zipPath, data.path);
      await old.delete(recursive: true);
    } catch (_) {
      if (await data.exists()) await data.delete(recursive: true);
      await old.rename(data.path);
      rethrow;
    }
  });
}
