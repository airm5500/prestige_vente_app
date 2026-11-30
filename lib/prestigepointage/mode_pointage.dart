// lib/prestigepointage/mode_pointage.dart
// Prestige Pointage 1.3.0 — usage de l'appareil :
//  - « employe » (par défaut) : téléphone de l'employé, il pointe pour SON compte (lib/prestigepointage/employe) ;
//  - « borne » : borne de l'officine (terminal partagé, enrôlement HMAC par un administrateur, badge / empreinte),
//    inchangée depuis 1.2.1. Choisie seulement par l'administrateur (code administrateur de l'appareil, menu
//    « Borne de l'officine (administrateur) »). Une borne DÉJÀ enrôlée reste une borne (mise à jour sans changement).
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ModePointage {
  ModePointage._();

  static const cle = 'prestigepointage_usage_v1';
  static const employe = 'employe';
  static const borne = 'borne';

  static final ValueNotifier<String> usage = ValueNotifier<String>(employe);

  static bool get estBorne => usage.value == borne;

  static Future<void> charger() async {
    try {
      final p = await SharedPreferences.getInstance();
      usage.value = p.getString(cle) == borne ? borne : employe;
    } catch (_) {
      usage.value = employe;
    }
  }

  static Future<void> choisir(String u) async {
    usage.value = u == borne ? borne : employe;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(cle, usage.value);
    } catch (_) {}
  }
}
