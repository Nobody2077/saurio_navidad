import 'package:shared_preferences/shared_preferences.dart';

/// Recuerda qué esferas ya salieron del cofre en el diciembre de cada año.
///
/// Vive en una clave propia (`december_revealed_<año>`): nunca toca la lista de
/// recuerdos. Si se borrara, lo peor que pasa es que la animación se repite.
class RevealStore {
  static String _key(int year) => 'december_revealed_$year';

  Future<Set<String>> load(int year) async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_key(year)) ?? const []).toSet();
  }

  static String _finaleKey(int year) => 'gran_final_shown_$year';

  Future<bool> grandFinaleShown(int year) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_finaleKey(year)) ?? false;
  }

  Future<void> markGrandFinale(int year) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_finaleKey(year), true);
  }

  Future<void> add(int year, Iterable<String> ids) async {
    final prefs = await SharedPreferences.getInstance();
    final current = (prefs.getStringList(_key(year)) ?? const []).toSet()
      ..addAll(ids);
    await prefs.setStringList(_key(year), current.toList());
  }
}
