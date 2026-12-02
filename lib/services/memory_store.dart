import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/memory.dart';

class MemoryStore {
  static const _key = 'saurio_memories';

  /// Copia de la lista tal como estaba antes de quitar las esferas de ejemplo.
  /// Se escribe una sola vez y nunca se borra: es la red de seguridad.
  static const _backupKey = 'saurio_memories_backup_v1_0';

  Future<List<Memory>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = prefs.getString(_key);
    if (encoded == null || encoded.isEmpty) {
      return [];
    }

    final decoded = jsonDecode(encoded);
    if (decoded is! List) {
      return [];
    }

    final items = decoded.whereType<Map>().toList();
    final kept = items.where((item) => !_isUntouchedStarter(item)).toList();

    if (kept.length != items.length) {
      // Se trabaja sobre los mapas originales (no sobre Memory) para que no se
      // pierda ningún campo al volver a guardar.
      if (prefs.getString(_backupKey) == null) {
        await prefs.setString(_backupKey, encoded);
      }
      await prefs.setString(_key, jsonEncode(kept));
    }

    return kept
        .map((item) => Memory.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  Future<void> save(List<Memory> memories) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(
      memories.map((memory) => memory.toJson()).toList(),
    );
    await prefs.setString(_key, encoded);
  }

  /// Una esfera de ejemplo se quita solo si conserva el id, el título y el
  /// texto originales, y no tiene foto ni audio. Si alguien la editó, se queda.
  static bool _isUntouchedStarter(Map item) {
    final id = item['id'];
    if (id is! String || !id.startsWith('starter-')) {
      return false;
    }
    final photo = item['photoPath'];
    final audio = item['audioPath'];
    if ((photo is String && photo.isNotEmpty) ||
        (audio is String && audio.isNotEmpty)) {
      return false;
    }
    for (final starter in legacyStarterMemories()) {
      if (starter.id == id &&
          starter.title == item['title'] &&
          starter.description == item['description']) {
        return true;
      }
    }
    return false;
  }
}
