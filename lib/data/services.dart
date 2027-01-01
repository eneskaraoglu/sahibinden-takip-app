import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import 'ai_prompt_store.dart';
import 'photo_store.dart';
import 'repository.dart';
import 'storage.dart';

/// Uygulama genelinde paylaşılan nesneler.
class Services {
  Services._(this.storage);

  static late Services instance;

  final AppStorage storage;

  /// Veri her değiştiğinde artar; veritabanı yeniden açılsa da aynı kalır.
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  late Database _db;
  late Repository repo;
  late final PhotoStore photos = PhotoStore(() => repo, storage);
  late final AiPromptStore aiPrompts = AiPromptStore(storage);

  static Future<Services> init() async {
    final services = Services._(await AppStorage.open());
    await services._openDb();
    instance = services;
    return services;
  }

  Future<void> _openDb() async {
    _db = await openDatabase(
      storage.dbPath,
      version: schemaVersion,
      onCreate: createSchema,
      onUpgrade: upgradeSchema,
    );
    repo = Repository(_db, revision: revision);
  }

  /// Yedekleme ve geri yükleme sırasında dosyalar tutarlı olsun diye
  /// veritabanını kapatıp işlemi çalıştırır, sonra yeniden açar.
  Future<T> withDatabaseClosed<T>(Future<T> Function() action) async {
    await _db.close();
    try {
      return await action();
    } finally {
      await _openDb();
      revision.value++;
    }
  }
}
