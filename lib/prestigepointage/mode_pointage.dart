// lib/prestigepointage/mode_pointage.dart
// Usage de l'appareil enregistré par Prestige Pointage 1.3.0 à 1.4.1 (SharedPreferences `prestigepointage_usage_v1`) :
// « employe » (par défaut) ou « borne » (choisi par l'administrateur). 1.4.2 : l'application est UNIQUEMENT celle de
// l'employé ; cette valeur n'est plus lue que par la migration d'une ancienne borne (ancienne_borne.dart), qui la remet
// à « employe ». Elle ne décide plus de l'écran d'ouverture.
import 'package:shared_preferences/shared_preferences.dart';

class ModePointage {
  ModePointage._();

  static const cle = 'prestigepointage_usage_v1';
  static const employe = 'employe';
  static const borne = 'borne';

  /// Usage enregistré (« employe » si rien ou illisible).
  static Future<String> lire() async {
    try {
      final p = await SharedPreferences.getInstance();
      return p.getString(cle) == borne ? borne : employe;
    } catch (_) {
      return employe;
    }
  }

  static Future<void> remettreEmploye() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(cle, employe);
    } catch (_) {}
  }
}
