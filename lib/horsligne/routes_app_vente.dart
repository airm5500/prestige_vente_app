// lib/horsligne/routes_app_vente.dart
import 'package:prestige_vente_app/droits/droits_vente.dart';
import 'package:prestige_vente_app/horsligne/synchro_officine.dart';
import 'package:prestige_vente_app/services/ticket_serveur.dart';
// Routes des patchs serveur de l'appli de vente (H4 clé client, H5 catalogue différentiel, O4 corrections
// d'ordonnances, O5 lecture avancée) et détection de leur préfixe.
//
// Les patchs serveur actuels (docs/serveur/*.patch, 11/10/2026) servent ces routes sous `v1/app-vente/…`, avec la
// session habituelle de l'appli : le préfixe `v1/mobile/` est réservé, sur la branche serveur à jour, à l'API mobile à
// jeton Bearer. Les premières versions des patchs (encore installées sur le serveur de test) utilisaient
// `v1/mobile/…` : l'appli reste compatible avec elles.
//
// Détection ([lireCapacites]) : GET /app-vente/capacites ; s'il répond 404 (route inconnue de ce serveur), repli sur
// l'ancien GET /mobile/capacites. Le préfixe de la route qui a répondu 200 est retenu pour ce serveur
// ([prefixePour]) et sert aux autres routes (client-ref, catalogue/changements, ordonnances/…). Aucune des deux :
// la réponse du repli est rendue telle quelle (404, ou 401 « expire » de l'API à jeton = capacité absente).
// Toute autre réponse du nouveau chemin (401 de session, 500…) est rendue sans repli : « indéterminé ».

/// 5.16.0 — Annonce de la messagerie dans GET v1/app-vente/capacites (lot serveur S1, cahier § 6.2) :
/// `messagerie: true|false`, `messagerieVersion: 1`. Absente (serveur actuel) : `annoncee` nul, la lecture du profil
/// de la messagerie décide.
abstract final class AnnonceMessagerie {
  static final Map<String, ({bool? annoncee, int version})> _annonces = {};

  static void noter(String serveur, Object? corps) {
    if (corps is! Map) return;
    final m = corps['messagerie'];
    final v = corps['messagerieVersion'];
    _annonces[serveur] = (annoncee: m is bool ? m : null, version: v is num ? v.toInt() : 0);
  }

  static ({bool? annoncee, int version}) pour(String serveur) => _annonces[serveur] ?? (annoncee: null, version: 0);

  static void vider() => _annonces.clear();
}

/// Lecture brute d'une route (code HTTP et corps, sans lever d'exception pour un 401 / 404).
typedef LectureRoute = Future<({int status, Object? body})> Function(String chemin);

abstract final class RoutesAppVente {
  /// Préfixe actuel des patchs serveur (`v1/app-vente/`).
  static const String prefixe = '/app-vente';

  /// Ancien préfixe (premières versions des patchs, serveur de test).
  static const String ancienPrefixe = '/mobile';

  static String capacites([String p = prefixe]) => '$p/capacites';
  static String clientRef(String ref, [String p = prefixe]) => '$p/client-ref/${Uri.encodeComponent(ref)}';
  static String catalogueChangements([String p = prefixe]) => '$p/catalogue/changements';
  static String ordonnancesCorrections([String p = prefixe]) => '$p/ordonnances/corrections';
  static String lectureAvancee([String p = prefixe]) => '$p/ordonnances/lecture-avancee';

  /// 5.9.0 : annonce de la file hors ligne (synchronisations des terminaux, `v1/app-vente/` seulement).
  static String synchronisationEtat([String p = prefixe]) => '$p/synchronisation/etat';

  static final Map<String, String> _prefixes = {};

  /// 5.9.0 : heure de la dernière réponse claire des capacités par serveur (200, ou 404 des deux préfixes).
  static final Map<String, DateTime> _lues = {};

  /// Les capacités de [serveur] ont été lues depuis moins de [age] (synchronisations : pas de lecture en double).
  static bool luesRecemment(String serveur, Duration age) {
    final l = _lues[serveur];
    return l != null && DateTime.now().difference(l) < age;
  }

  /// Préfixe détecté pour [serveur] (adresse) ; le préfixe actuel tant que rien n'a été détecté.
  static String prefixePour(String serveur) => _prefixes[serveur] ?? prefixe;

  /// Un préfixe a été détecté pour [serveur].
  static bool connu(String serveur) => _prefixes.containsKey(serveur);

  /// Oublie tout (tests).
  static void vider() {
    _prefixes.clear();
    _lues.clear();
    AnnonceMessagerie.vider();
  }

  /// Capacités de [serveur] : nouveau chemin, puis l'ancien si le nouveau répond 404. Retient le préfixe trouvé.
  /// `prefixe` : celui de la réponse 200, null sinon. Les exceptions (réseau) de [lire] remontent.
  static Future<({int status, Object? body, String? prefixe})> lireCapacites(String serveur, LectureRoute lire) async {
    final a = await lire(capacites(prefixe));
    if (a.status == 200 && a.body is Map) {
      _prefixes[serveur] = prefixe;
      // 4.6.0 : serveur qui annonce le contrôle de P_BL_MOBILE_SCANNER (demandé au serveur, TRANSMISSION § 2) : le
      // scan des BL est masqué d'emblée pour un compte sans ce droit (sinon seulement après un premier refus).
      if ((a.body as Map)['droitScannerBl'] == true) DroitsVente.instance.controleConstate(DroitsVente.scannerBlDroit);
      // 5.9.0 : identité de l'officine (synchronisations des terminaux) ; ancien serveur : aucune.
      SynchroOfficine.instance.noterCapacites(serveur, a.body);
      // 5.10.0 : total dans le ticket de prévente assurance du serveur (demande 81, point B) ; sinon gabarit local.
      TicketServeur.noterCapacites(serveur, a.body);
      // 5.16.0 : annonce éventuelle de la messagerie (cahier § 6.2 : `messagerie`, `messagerieVersion`).
      AnnonceMessagerie.noter(serveur, a.body);
      _lues[serveur] = DateTime.now();
      return (status: a.status, body: a.body, prefixe: prefixe);
    }
    if (a.status != 404) return (status: a.status, body: a.body, prefixe: null);
    final b = await lire(capacites(ancienPrefixe));
    if (b.status == 200 && b.body is Map) {
      _prefixes[serveur] = ancienPrefixe;
      // Premières versions des patchs : jamais les synchronisations (ancien serveur).
      SynchroOfficine.instance.noterCapacites(serveur, const {});
      _lues[serveur] = DateTime.now();
      return (status: b.status, body: b.body, prefixe: ancienPrefixe);
    }
    // Aucune route de capacités (serveur d'avant les patchs) : ancien serveur.
    if (b.status == 404) {
      SynchroOfficine.instance.noterCapacites(serveur, const {});
      _lues[serveur] = DateTime.now();
    }
    return (status: b.status, body: b.body, prefixe: null);
  }
}
