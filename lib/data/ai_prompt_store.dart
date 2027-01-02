import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../core/ai_prompt.dart';
import 'storage.dart';

/// Kullanıcının düzenlediği yapay zekâ sorularını saklar. Dosya veri
/// klasöründe durduğu için yedeğe de girer. Yalnızca varsayılandan farklı
/// metinler yazılır; böylece dokunulmamış metinler uygulamanın sonraki
/// sürümlerindeki varsayılanı izler.
class AiPromptStore {
  AiPromptStore(this._storage);

  static const fileName = 'yapay_zeka_sorulari.json';

  final AppStorage _storage;

  Future<AiPromptTexts> load() async {
    try {
      final file = _storage.file(fileName);
      if (!await file.exists()) return const AiPromptTexts();
      final json = jsonDecode(await file.readAsString());
      if (json is! Map) return const AiPromptTexts();
      String text(String key, String fallback) {
        final value = json[key];
        return AiPromptTexts.orDefault(value is String ? value : null, fallback);
      }

      return AiPromptTexts(
        vehicle: text('vehicle', AiPromptTexts.defaultVehicle),
        realEstate: text('realEstate', AiPromptTexts.defaultRealEstate),
        generic: text('generic', AiPromptTexts.defaultGeneric),
      );
    } catch (e) {
      debugPrint('Yapay zekâ soruları okunamadı, varsayılan kullanılıyor: $e');
      return const AiPromptTexts();
    }
  }

  Future<void> save(AiPromptTexts texts) async {
    final custom = <String, String>{};
    void put(String key, String value, String fallback) {
      final text = AiPromptTexts.orDefault(value, fallback);
      if (text != fallback) custom[key] = text;
    }

    put('vehicle', texts.vehicle, AiPromptTexts.defaultVehicle);
    put('realEstate', texts.realEstate, AiPromptTexts.defaultRealEstate);
    put('generic', texts.generic, AiPromptTexts.defaultGeneric);

    final file = _storage.file(fileName);
    if (custom.isEmpty) {
      if (await file.exists()) await file.delete();
    } else {
      await _storage.writeBytes(fileName, utf8.encode(jsonEncode(custom)));
    }
  }
}
