// lib/prestigepointage/employe/telephone_employe.dart
// Prestige Pointage 1.4.0 — ce que le téléphone de l'employé sait de lui-même, sans nouvelle permission :
//  - [ReseauTelephone] : type du réseau actif (canal natif « prestige/ecran », méthode « reseau » : ConnectivityManager,
//    permission normale ACCESS_NETWORK_STATE déjà déclarée) et adresses IPv4 du téléphone (dart:io, aucune permission) ;
//  - [HorsReseau] : message « Vous n'êtes pas sur le réseau de la pharmacie… » quand le serveur NE RÉPOND PAS (délai,
//    hôte injoignable, réseau différent), précisé par le réseau du téléphone quand il est connu (données mobiles, autre
//    Wi-Fi, même Wi-Fi mais PC serveur éteint). Distinct d'un mot de passe refusé, d'un refus du serveur, de Prestige
//    indisponible (redéploiement) et du refus 423 (heure du serveur), qui gardent leurs messages ;
//  - [EcranTelephone] : écran protégé (FLAG_SECURE) et luminosité pendant l'affichage du badge.
// Sans canal natif (tests, autre plateforme) : tout est « inconnu » et rien n'échoue.
import 'dart:io';

import 'package:flutter/services.dart';

const _canal = MethodChannel('prestige/ecran');

enum TypeReseau { wifi, cellulaire, ethernet, aucun, inconnu }

class ReseauTelephone {
  ReseauTelephone._();

  /// Type du réseau actif (remplaçable dans les tests).
  static Future<TypeReseau> Function() type = _typeNatif;

  /// Adresses IPv4 du téléphone (remplaçable dans les tests).
  static Future<List<String>> Function() adresses = _adressesLocales;

  static Future<TypeReseau> _typeNatif() async {
    try {
      final v = await _canal.invokeMethod<String>('reseau').timeout(const Duration(seconds: 2));
      return switch (v) {
        'wifi' => TypeReseau.wifi,
        'cellulaire' => TypeReseau.cellulaire,
        'ethernet' => TypeReseau.ethernet,
        'aucun' => TypeReseau.aucun,
        _ => TypeReseau.inconnu,
      };
    } catch (_) {
      return TypeReseau.inconnu;
    }
  }

  static Future<List<String>> _adressesLocales() async {
    try {
      final l = await NetworkInterface.list(type: InternetAddressType.IPv4).timeout(const Duration(seconds: 2));
      return [
        for (final i in l)
          for (final a in i.addresses)
            if (!a.isLoopback) a.address
      ];
    } catch (_) {
      return const [];
    }
  }

  static void reinitialiser() {
    type = _typeNatif;
    adresses = _adressesLocales;
  }
}

class HorsReseau {
  HorsReseau._();

  static const titre = 'Hors du réseau de la pharmacie';

  /// « Vous n'êtes pas sur le réseau de la pharmacie : connectez le téléphone au Wi-Fi de l'officine (serveur
  /// 192.168.1.50 injoignable). »
  static String message(String hote) =>
      'Vous n\'êtes pas sur le réseau de la pharmacie : connectez le téléphone au Wi-Fi de l\'officine (serveur $hote injoignable).';

  /// Même Wi-Fi que le serveur (adresse du même réseau local), mais aucune réponse.
  static String memeReseau(String hote) =>
      'Le téléphone est bien sur le Wi-Fi de l\'officine, mais le serveur $hote ne répond pas : vérifiez que le PC serveur '
      'est allumé, puis touchez « Réessayer ».';

  /// Message complet selon le réseau du téléphone (jamais d'exception, 4 s au plus).
  static Future<String> expliquer(String hote) async {
    TypeReseau t = TypeReseau.inconnu;
    List<String> locales = const [];
    try {
      final r = await Future.wait([ReseauTelephone.type(), ReseauTelephone.adresses()]).timeout(const Duration(seconds: 4));
      t = r[0] as TypeReseau;
      locales = r[1] as List<String>;
    } catch (_) {}
    if ((t == TypeReseau.wifi || t == TypeReseau.ethernet) && memeReseauLocal(hote, locales)) return memeReseau(hote);
    final base = message(hote);
    return switch (t) {
      TypeReseau.cellulaire => '$base Le téléphone utilise les données mobiles.',
      TypeReseau.aucun => '$base Le téléphone n\'est connecté à aucun réseau.',
      TypeReseau.wifi when locales.isNotEmpty && _privee(hote) => '$base Le téléphone est connecté à un autre Wi-Fi.',
      _ => base,
    };
  }

  /// Une adresse du téléphone est-elle sur le même réseau local (/24) que [hote] (adresse IPv4 privée) ?
  static bool memeReseauLocal(String hote, List<String> locales) {
    if (!_privee(hote)) return false;
    final p = hote.split('.');
    final prefixe = '${p[0]}.${p[1]}.${p[2]}.';
    return locales.any((a) => a.startsWith(prefixe));
  }

  static bool _privee(String h) {
    final m = RegExp(r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$').firstMatch(h);
    if (m == null) return false;
    final a = int.parse(m[1]!), b = int.parse(m[2]!);
    return a == 10 || (a == 192 && b == 168) || (a == 172 && b >= 16 && b <= 31);
  }
}

/// Écran protégé et luminosité (affichage du badge). Remplaçable dans les tests ([appels] les garde).
class EcranTelephone {
  EcranTelephone._();

  static Future<void> Function(String methode, Map<String, Object> args) envoyer = _natif;

  static Future<void> _natif(String methode, Map<String, Object> args) async {
    try {
      await _canal.invokeMethod<bool>(methode, args).timeout(const Duration(seconds: 2));
    } catch (_) {}
  }

  /// FLAG_SECURE : aucune capture d'écran ni enregistrement, aperçu masqué dans les applications récentes.
  static Future<void> proteger(bool actif) => envoyer('proteger', {'actif': actif});

  /// Luminosité de la fenêtre : 1 = maximum ; null = réglage du téléphone.
  static Future<void> luminosite(double? v) => envoyer('luminosite', {'valeur': v ?? -1.0});

  static void reinitialiser() => envoyer = _natif;
}
