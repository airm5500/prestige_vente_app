// lib/prestigepointage/employe/session_employe.dart
// Prestige Pointage 1.3.0 — TÉLÉPHONE DE L'EMPLOYÉ (retour du pharmacien du 30/11 : « une application de pointage
// seule, installée sur le téléphone de chaque employé, juste pour pointer »).
//
// L'employé se connecte avec SES identifiants Prestige (POST v1/user/auth, session de l'application comme Prestige
// Mobile), puis pointe pour SON compte par les routes de la demande 51 (serveur RhRessource, sans droit RH
// particulier, 401 sans session) :
//   GET  v1/rh/moi             → compte, employé rattaché, droits.pointage (KEY_RH_MOBILE_POINTAGE), pointage.qr / gps ;
//   POST v1/rh/moi/pointages   → {sens?, code?} + X-Client-Ref (même clé = même réponse, un seul pointage) ; l'heure
//                                est TOUJOURS celle du serveur ; refus {success:false, message} ; 423 horlogeBloquee
//                                (heure du serveur fausse) : `msgAppli` affiché (demande 73) ;
//   GET  v1/rh/moi/pointages   → mes pointages des 16 dernières heures (heure HH:mm, sens, source ; 1.4.1 : date
//                                yyyy-MM-dd, demande 76 ; motif quand il est rempli, demande 78).
// L'heure du serveur affichée vient de l'en-tête HTTP `Date` de ses réponses (aucune route de plus).
//
// Envoi sans réponse (réseau coupé) : le pointage reste EN ATTENTE sur le téléphone avec sa clé X-Client-Ref et il est
// renvoyé automatiquement avec la MÊME clé (jamais deux pointages). Le serveur date le pointage à la réception (la
// route n'accepte pas d'heure du téléphone) : l'attente est donc limitée à [attenteMax] et l'écran le dit ; au-delà,
// le pointage est abandonné avec un message (« pointez à nouveau »). Le refus 423 (heure du serveur fausse) garde le
// pointage en attente, comme les files de l'application (même clé, renvoyé après correction).
//
// Mot de passe : « Retenir le mot de passe » (coché par défaut) le garde dans le stockage sécurisé d'Android
// (Keystore) ; jamais en clair, jamais journalisé ; effacé à la déconnexion.
//
// 1.4.0 (retours du pharmacien du 01/12) :
//  - CONNEXION AUTOMATIQUE à l'ouverture avec l'identifiant et le mot de passe retenus ([demarrer]) ; mot de passe
//    refusé par le serveur (changé) → il est effacé, l'écran de connexion est pré-rempli avec l'identifiant et le
//    message du serveur ; serveur qui ne répond pas → mot de passe GARDÉ, message « hors du réseau de la pharmacie »
//    ([PanneConnexionEmploye.horsReseau], lib/prestigepointage/employe/telephone_employe.dart), nouvel essai
//    automatique quand le serveur répond de nouveau ;
//  - SORTIE MOMENTANÉE (pause, course…) : POST v1/rh/moi/pointages {sens: SORTIE, motif: « Sortie momentanée »},
//    puis RETOUR {sens: ENTREE}. Le serveur actuel ignore `motif` (MobileServiceImpl.pointer) et compte les paires
//    ENTREE / SORTIE de la journée (AnalysePresence : présence = somme des paires, arrivée = 1re entrée, départ =
//    dernière sortie) : une sortie momentanée sans retour compte comme le départ. Le téléphone retient l'heure de ses
//    sorties momentanées (rien d'autre) pour proposer « Pointer mon retour » ; demande 78 : motif gardé et
//    rendu par le serveur ;
//  - BADGE : le badge de l'employé, tel que le web l'imprime, lu sur le serveur à chaque affichage ([monBadge],
//    `GET v1/rh/moi/badge`, demande 77) ; gardé en mémoire le temps de l'affichage seulement, jamais écrit ni journalisé ;
//  - « Se déconnecter » ferme la session SANS effacer le mot de passe retenu (décision du pharmacien) : l'écran de
//    connexion revient pré-rempli, un appui sur « Se connecter » suffit ; pas de connexion automatique tant que
//    l'employé ne s'est pas reconnecté (l'application est sur le téléphone personnel de l'employé).
//
// 1.4.1 (serveur : demandes 76, 77 et 78 livrées, branche PRES-/demandes-76-77-pointage, acdf470) :
//  - DEMANDE 76 : chaque pointage de GET v1/rh/moi/pointages porte `date` (yyyy-MM-dd) : l'historique garde les 16 h
//    et dit « hier » / « le 28/11 » pour ce qui n'est pas du jour (du serveur) ([jourDe]) ; sans `date` : comme avant ;
//  - DEMANDE 78 : le serveur garde `motif` (≤ 60 caractères) et le rend quand il est rempli : l'état « en sortie
//    momentanée » (« Pointer mon retour ») se déduit du DERNIER pointage du serveur (SORTIE au motif « Sortie
//    momentanée », du jour), juste même après réinstallation ; la mémoire du téléphone reste un complément (serveur
//    sans motif), limitée au même jour ;
//  - DEMANDE 77 : refus `{success:false, message}` affichés tels quels ; « Trop d'affichages du badge. Réessayez
//    dans 30 s. » (10 affichages en 15 min) : [IssueBadgeType.tropDAffichages], attente lue dans le message, aucune
//    relecture automatique ; « Badge à réimprimer par l'administrateur. » : [IssueBadgeType.refusServeur], sans
//    « Réessayer » (une relecture ne changerait rien et compterait dans la limite) ; `expiration` (date ou null) n'est
//    pas utilisée.
//
// 1.5.0 (plan du serveur du 03/12, point 21 ; code lu sur PRES-/plan0312-lot-f-facture-ca-500136) :
//  - APPAREIL AUTORISÉ : chaque appel v1/rh/moi* porte X-Appareil = empreinte SHA-256(ANDROID_ID + ":" + paquet)
//    (FingerprintService.empreinteAppareil, la même que v1/appareil/nom ; à défaut, un identifiant tiré une fois et
//    gardé sur le téléphone) et X-Appareil-Nom = nom de l'appareil (NomAppareil) ; jamais journalisés. `moi.appareil`
//    dit si le téléphone peut pointer (ACTIF) ; pointage refusé pour l'appareil : message tel quel, l'état est relu,
//    rien n'est gardé pour un nouvel envoi. Serveur sans l'objet `appareil` : comme avant ;
//  - MES DEMANDES (v1/rh/moi/demandes, mes_demandes.dart) : lecture, envoi (X-Client-Ref : une demande = une clé, la
//    même en cas de nouvel essai après une coupure), retrait d'une demande en attente.
import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/api/utilisateur_session.dart';
import 'package:prestige_vente_app/prestigepointage/employe/mes_demandes.dart';
import 'package:prestige_vente_app/prestigepointage/employe/telephone_employe.dart';
import 'package:prestige_vente_app/rh/mobile_api.dart';
import 'package:prestige_vente_app/rh/rh_models.dart';
import 'package:prestige_vente_app/serveur/horloge_serveur.dart';
import 'package:prestige_vente_app/serveur/nom_appareil.dart';
import 'package:prestige_vente_app/serveur/panne_serveur.dart';
import 'package:prestige_vente_app/services/fingerprint_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// Identifiants gardés (« Rester connecté sur ce téléphone »).
abstract class CoffreEmploye {
  Future<({String login, String motDePasse})?> lire();
  Future<void> ecrire(String login, String motDePasse);
  Future<void> effacer();
}

class CoffreEmployeSecurise implements CoffreEmploye {
  static const _cle = 'prestigepointage_employe_v1';
  final FlutterSecureStorage _s;
  const CoffreEmployeSecurise([this._s = const FlutterSecureStorage(aOptions: AndroidOptions(encryptedSharedPreferences: true))]);

  @override
  Future<({String login, String motDePasse})?> lire() async {
    try {
      final v = await _s.read(key: _cle);
      if (v == null || v.isEmpty) return null;
      final j = jsonDecode(v);
      if (j is! Map || '${j['l'] ?? ''}'.isEmpty) return null;
      return (login: '${j['l']}', motDePasse: '${j['m'] ?? ''}');
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> ecrire(String login, String motDePasse) async {
    try {
      await _s.write(key: _cle, value: jsonEncode({'l': login, 'm': motDePasse}));
    } catch (_) {}
  }

  @override
  Future<void> effacer() async {
    try {
      await _s.delete(key: _cle);
    } catch (_) {}
  }
}

/// Pointage envoyé sans réponse, gardé pour être renvoyé avec la même clé.
class PointageEnAttente {
  final String cle;
  final SensPointage sens;
  final DateTime tapeA;
  final String? code;
  final String? motif;

  /// 1.4.0 : sortie momentanée (pause, course…), envoyée avec le motif [SessionEmploye.motifMomentanee].
  final bool momentanee;
  const PointageEnAttente({required this.cle, required this.sens, required this.tapeA, this.code, this.motif, this.momentanee = false});

  PointageEnAttente avecMotif(String? m) => PointageEnAttente(cle: cle, sens: sens, tapeA: tapeA, code: code, motif: m, momentanee: momentanee);

  Map<String, dynamic> toJson() => {
        'cle': cle,
        'sens': sens.code,
        'tapeA': tapeA.toIso8601String(),
        if (code != null) 'code': code,
        if (motif != null) 'motif': motif,
        if (momentanee) 'momentanee': true,
      };

  static PointageEnAttente? fromJson(Object? o) {
    if (o is! Map) return null;
    final sens = sensDepuisCode(o['sens']);
    final t = DateTime.tryParse('${o['tapeA'] ?? ''}');
    final cle = '${o['cle'] ?? ''}';
    if (sens == null || t == null || cle.isEmpty) return null;
    return PointageEnAttente(
        cle: cle,
        sens: sens,
        tapeA: t,
        code: o['code'] == null ? null : '${o['code']}',
        motif: o['motif'] == null ? null : '${o['motif']}',
        momentanee: o['momentanee'] == true);
  }
}

/// Transport de la session de l'employé : `v1/rh/<chemin>`, cookies de la session, en-têtes X-Poste et
/// X-Prestige-Utilisateur, X-Client-Ref ; lit l'heure du serveur (en-tête Date).
class TransportSessionEmploye implements TransportSession {
  final Dio dio;
  final void Function(DateTime heureServeur) surHeure;
  TransportSessionEmploye(this.dio, this.surHeure);

  @override
  Future<ReponseHttp> envoyer(String methode, String chemin, {Map<String, dynamic>? corps, String? clientRef, Map<String, String>? entetes}) async {
    try {
      final r = await dio.request<String>('/rh/$chemin',
          data: corps == null ? null : jsonEncode(corps),
          options: Options(method: methode, headers: {
            if (corps != null) 'Content-Type': 'application/json',
            if (clientRef != null) 'X-Client-Ref': clientRef,
            ...?entetes,
          }));
      if (reponseIndisponible(r)) throw const MobileHorsLigne(PanneServeur.indisponible);
      SessionEmploye.lireDate(r.headers.value('date'), surHeure);
      Map<String, dynamic>? body;
      try {
        final o = jsonDecode(r.data ?? '');
        if (o is Map) body = Map<String, dynamic>.from(o);
      } catch (_) {}
      return (status: r.statusCode ?? 0, body: body);
    } on DioException catch (e) {
      if (e.response == null) throw MobileHorsLigne(panneDe(e) ?? PanneServeur.injoignable);
      if (reponseIndisponible(e.response)) throw const MobileHorsLigne(PanneServeur.indisponible);
      return (status: e.response?.statusCode ?? 0, body: null);
    }
  }
}

/// v1/mobile n'est pas utilisé par le téléphone de l'employé (session de l'application seulement).
class _SansVoieJeton implements TransportMobile {
  @override
  Future<ReponseHttp> envoyer(String methode, String chemin, {Map<String, dynamic>? corps, String? jeton}) async => (status: 404, body: null);
}

/// État de l'écran de l'employé.
enum EtatEmploye { connexion, pret }

/// 1.4.0 : pourquoi la connexion a échoué (le message dit quoi faire).
enum PanneConnexionEmploye {
  /// Le serveur a refusé l'identifiant ou le mot de passe (message du serveur).
  identifiants,

  /// Le serveur ne répond pas (délai, hôte injoignable, réseau différent) : hors du réseau de la pharmacie.
  horsReseau,

  /// Le serveur répond mais Prestige démarre ou se redéploie.
  indisponible,

  /// Serveur sans les routes v1/rh/moi (demande 51).
  routes,

  /// Autre (session expirée, réponse illisible…).
  autre,
}

class EchecConnexion {
  final PanneConnexionEmploye panne;
  final String message;

  /// Connexion automatique (mot de passe retenu) : refusée → le mot de passe a sans doute changé.
  final bool automatique;
  const EchecConnexion(this.panne, this.message, {this.automatique = false});
}

/// 1.4.0 : où en est la journée de l'employé (d'après ses pointages des 16 h et ses sorties momentanées).
enum EtatJournee {
  /// Aucune entrée ouverte : « Pointer mon arrivée ».
  absent,

  /// Arrivé : « Sortie momentanée » ou « Pointer mon départ ».
  present,

  /// Sorti momentanément : « Pointer mon retour ».
  sortieMomentanee,
}

/// Badge à présenter au lecteur d'un poste (gardé en mémoire le temps de l'affichage).
class BadgeAffiche {
  /// Contenu à coder (jamais affiché en clair, jamais journalisé ni écrit).
  final String contenu;
  final Duration duree;

  /// « QR » (format QR du serveur) ou « CODE128 » (format CODE_BARRES : Code 128 du numéro, comme BadgePdf).
  final String symbologie;

  /// Numéro du badge (imprimé en clair sur la carte du web ; '' s'il n'est pas donné).
  final String numero;

  /// Le paramètre de l'officine demande le code PIN du badge au poste (`pinDemande`).
  final bool pinDemande;

  /// 1.5.2 (demande 79) : la carte n'a encore jamais été imprimée sur le web (`imprime` présent et null). Simple
  /// mention à l'écran : ne change jamais le format (seul `format` décide). Voir [BadgeAffiche.pasEncoreImprimeDe].
  final bool pasEncoreImprime;
  const BadgeAffiche(this.contenu, this.duree, this.symbologie, {this.numero = '', this.pinDemande = false, this.pasEncoreImprime = false});

  /// Demande 79 : vrai SEULEMENT si la clé `imprime` est présente et vaut null (badge jamais imprimé, servi en QR avec
  /// un premier secret). Clé absente (serveur plus ancien), "QR", "CODE128" ou toute autre valeur : faux.
  static bool pasEncoreImprimeDe(Map<String, dynamic> j) => j.containsKey('imprime') && j['imprime'] == null;

  @override
  String toString() => 'BadgeAffiche(***)';
}

/// 1.4.1 : [refusServeur] = `{success:false, message}` du serveur (badge à réimprimer…), affiché tel quel sans
/// « Réessayer » ; [tropDAffichages] = limite des affichages atteinte (attente dans [IssueBadge.attente]).
enum IssueBadgeType { affiche, pasDeBadge, routeAbsente, horsReseau, refus, refusServeur, tropDAffichages }

class IssueBadge {
  final IssueBadgeType type;
  final BadgeAffiche? badge;
  final String message;

  /// 1.4.1 : attente annoncée par le serveur (« Réessayez dans 30 s. ») ; null : aucune.
  final Duration? attente;
  const IssueBadge(this.type, this.message, [this.badge, this.attente]);

  /// Attente lue dans le message du serveur (« … dans 30 s. », « … dans 2 min. ») ; 30 s si elle n'est pas lisible.
  static Duration attenteDe(String message) {
    final m = RegExp(r'(\d+)\s*(min|s)\b').firstMatch(message);
    final n = m == null ? null : int.tryParse(m[1]!);
    if (n == null || n <= 0) return const Duration(seconds: 30);
    return m![2] == 'min' ? Duration(minutes: n) : Duration(seconds: n);
  }

  /// Refus du serveur pour trop d'affichages (RhRessource.monBadge : « Trop d'affichages du badge. … »).
  static bool estTropDAffichages(String message) => message.toLowerCase().startsWith('trop d');

  static const routeAbsente = 'Disponible avec une version plus récente du serveur.';
  static const pasDeBadge = 'Aucun badge créé pour votre compte : demandez-le à l\'administrateur.';

  @override
  String toString() => 'IssueBadge(${type.name})';
}

/// Résultat d'un appui sur « Pointer ».
class IssuePointage {
  final bool ok;
  final bool enAttente;
  final String message;
  const IssuePointage(this.ok, this.message, {this.enAttente = false});
}

class SessionEmploye extends ChangeNotifier {
  SessionEmploye({required this.baseUrl, CoffreEmploye? coffre, DateTime Function()? horloge, this.attenteMax = const Duration(minutes: 30)})
      : coffre = coffre ?? const CoffreEmployeSecurise(),
        _maintenant = horloge ?? DateTime.now;

  /// Racine de l'API (…/api/v1).
  final String Function() baseUrl;
  final CoffreEmploye coffre;
  final DateTime Function() _maintenant;

  /// Au-delà, un pointage sans réponse est abandonné (le serveur le daterait à sa réception).
  final Duration attenteMax;

  static const prefAttente = 'prestigepointage_employe_attente_v1';
  static const prefLogin = 'prestigepointage_employe_login_v1';

  /// 1.4.0 : heures (HH:mm) des sorties momentanées enregistrées depuis ce téléphone, gardées 20 h.
  static const prefMomentanees = 'prestigepointage_employe_momentanees_v1';

  /// 1.4.0 : l'employé s'est déconnecté lui-même : pas de connexion automatique à l'ouverture (mot de passe gardé).
  static const prefDeconnecte = 'prestigepointage_employe_deconnecte_v1';

  /// Motif envoyé avec une sortie momentanée (demande 78 : gardé et rendu par le serveur à jour ; ignoré par un
  /// serveur plus ancien).
  static const motifMomentanee = 'Sortie momentanée';

  /// Adresse du serveur affichée dans le message « hors réseau » (« 192.168.1.50 »).
  String get hote {
    try {
      final h = Uri.parse(baseUrl()).host;
      return h.isEmpty ? baseUrl() : h;
    } catch (_) {
      return baseUrl();
    }
  }

  /// Délais du serveur (au-delà : hors du réseau de la pharmacie). Tests : raccourcis.
  static Duration delaiConnexion = const Duration(seconds: 10);
  static Duration delaiReponse = const Duration(seconds: 20);

  Dio? _dio;
  String _base = '';
  Dio get dio {
    final b = baseUrl();
    if (_dio == null || b != _base) {
      _base = b;
      final d = Dio(BaseOptions(
        connectTimeout: delaiConnexion,
        sendTimeout: delaiConnexion,
        receiveTimeout: delaiReponse,
        validateStatus: (_) => true,
        responseType: ResponseType.plain,
      ));
      d.interceptors.add(CookieManager(DioClient.cookieJar));
      IntercepteurUtilisateur.brancher(d);
      avecDeploiement(d);
      d.options.baseUrl = b;
      _dio = d;
      _api = null;
    }
    return _dio!;
  }

  MobileApi? _api;
  MobileApi get api => _api ??= MobileApi(
        transport: _SansVoieJeton(),
        coffre: CoffreJetonMemoire(),
        appareil: () => _appareil,
        nomAppareil: () => NomAppareil.instance.effectif ?? '',
        transportSession: TransportSessionEmploye(dio, _noterHeure),
      );

  // --- appareil (1.5.0) ---------------------------------------------------------------------

  /// Empreinte de l'appareil (64 hexadécimaux, code natif), lue une fois au lancement par [chargerEmpreinte]
  /// (lib/main_pointage.dart) ; null : inconnue (identifiant de repli). Tests : posée directement.
  static String? empreinteConnue;

  /// Lecture de l'empreinte au lancement (canal natif, 3 s au plus) ; jamais d'exception, jamais journalisée.
  static Future<void> chargerEmpreinte([Future<String?> Function() lire = FingerprintService.empreinteAppareil]) async {
    try {
      final e = await lire().timeout(const Duration(seconds: 3), onTimeout: () => null);
      if (e != null && e.isNotEmpty) empreinteConnue = e;
    } catch (_) {}
  }

  /// Identifiant de repli (empreinte indisponible), tiré une fois et gardé sur le téléphone.
  static const prefAppareil = 'prestigepointage_appareil_v1';

  String _appareil = '';

  /// Identifiant envoyé dans X-Appareil (jamais affiché en entier ni journalisé).
  @visibleForTesting
  String get identifiantAppareil => _appareil;

  Future<void> _chargerAppareil() async {
    final e = empreinteConnue;
    if (e != null && e.isNotEmpty) {
      _appareil = e.length > 80 ? e.substring(0, 80) : e;
      return;
    }
    if (_appareil.isNotEmpty) return;
    try {
      final p = await SharedPreferences.getInstance();
      var id = p.getString(prefAppareil) ?? '';
      if (id.isEmpty) {
        id = 'PP-${const Uuid().v4()}';
        await p.setString(prefAppareil, id);
      }
      _appareil = id;
    } catch (_) {}
  }

  /// État de l'appareil rendu par le serveur ; null : serveur sans l'objet (comportement d'avant).
  EtatAppareil? get appareil => _moi?.appareil;

  /// Le serveur dit que ce téléphone ne peut pas pointer (en attente, retiré, non enregistré).
  bool get appareilBloque => _moi?.appareilBloque ?? false;

  /// « Vérifier de nouveau » : relit l'état de l'appareil (GET v1/rh/moi) et mes pointages.
  Future<void> verifierAppareil() => actualiser();

  // --- mes demandes (1.5.0) -----------------------------------------------------------------

  /// Nombre de demandes en cours (dernière lecture) ; null : inconnu (pas encore lu, route absente).
  int? _demandesEnCours;
  int? get demandesEnCours => _demandesEnCours;

  late final MesDemandesApi mesDemandes = MesDemandesApi(
    envoyer: (m, c, {corps, clientRef}) => api.envoyerSession(m, c, corps: corps, clientRef: clientRef),
    horsReseau: (e) async => e.panne == PanneServeur.injoignable ? await HorsReseau.expliquer(hote) : e.texte,
    reouvrir: () => _reouvrir(),
    surLecture: (n) {
      _demandesEnCours = n;
      notifyListeners();
    },
  );

  // --- heure du serveur -------------------------------------------------------------------
  Duration? _ecartServeur;

  /// Heure du serveur (en-tête Date de sa dernière réponse, avancée avec l'horloge du téléphone) ; null : inconnue.
  DateTime? get heureServeur => _ecartServeur == null ? null : _maintenant().add(_ecartServeur!);

  void _noterHeure(DateTime serveur) => _ecartServeur = serveur.difference(_maintenant());

  static void lireDate(String? date, void Function(DateTime) f) {
    if (date == null || date.isEmpty) return;
    try {
      f(HttpDateLecture.lire(date).toLocal());
    } catch (_) {}
  }

  // --- état ------------------------------------------------------------------------------
  EtatEmploye _etat = EtatEmploye.connexion;
  EtatEmploye get etat => _etat;

  SessionMobile? _moi;
  SessionMobile? get moi => _moi;

  List<PointageMobile> _pointages = const [];
  List<PointageMobile> get pointages => _pointages;

  PointageEnAttente? _attente;
  PointageEnAttente? get attente => _attente;

  String _login = '';
  String get login => _login;

  bool _occupe = false;
  bool get occupe => _occupe;

  /// Dernier échec de connexion (null : aucun).
  EchecConnexion? _echec;
  EchecConnexion? get echec => _echec;

  /// Identifiant et mot de passe retenus sur ce téléphone (connexion automatique possible).
  bool _retenu = false;
  bool get motDePasseRetenu => _retenu;

  /// Heures des sorties momentanées enregistrées depuis ce téléphone ({heure HH:mm, tapé à}).
  List<({String heure, DateTime t})> _momentanees = const [];

  /// Sens proposé par le gros bouton : départ si le dernier pointage (16 h) est une entrée, sinon arrivée.
  SensPointage get sensPropose {
    final a = _attente;
    if (a != null) return a.sens.inverse;
    for (final p in _pointages.reversed) {
      if (p.sens != null) return p.sens == SensPointage.entree ? SensPointage.sortie : SensPointage.entree;
    }
    return SensPointage.entree;
  }

  /// Ce pointage est-il une sortie momentanée ? Motif rendu par le serveur (demande 78), sinon heure retenue sur ce
  /// téléphone (serveur sans motif) ; 1.4.1 : la mémoire du téléphone ne vaut que pour le même jour quand le serveur
  /// date les pointages (demande 76).
  bool estMomentanee(PointageMobile p) {
    if (p.sens != SensPointage.sortie) return false;
    if (p.motif.toLowerCase().contains('momentan')) return true;
    final d = _date(p);
    return _momentanees.any((m) => m.heure == p.heure && (d.isEmpty || d == _jour(m.t)));
  }

  /// 1.4.1 : jour du serveur (yyyy-MM-dd ; horloge du téléphone si l'heure du serveur est inconnue).
  String get jourServeur => _jour(heureServeur ?? _maintenant());

  static String _jour(DateTime t) =>
      '${t.year.toString().padLeft(4, '0')}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

  /// 1.4.1 (demande 76) : jour d'un pointage pour l'historique : '' (du jour, ou date non donnée), « hier » ou
  /// « le 28/11 ».
  String jourDe(PointageMobile p) {
    final j = _date(p);
    final d = DateTime.tryParse(j);
    if (j.isEmpty || d == null || j == jourServeur) return '';
    final a = DateTime.parse(jourServeur);
    if (DateTime(a.year, a.month, a.day - 1) == DateTime(d.year, d.month, d.day)) return 'hier';
    return 'le ${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
  }

  /// 1.4.1 : le pointage est du jour (ou non daté : serveur sans la demande 76).
  bool duJour(PointageMobile p) {
    final j = _date(p);
    return j.isEmpty || j == jourServeur;
  }

  /// Date du pointage au format du serveur (yyyy-MM-dd) ; '' si absente ou d'un autre format (ignorée).
  static String _date(PointageMobile p) => _formatDate.hasMatch(p.date) ? p.date : '';
  static final _formatDate = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  /// 1.4.0 : état de la journée (dernier pointage des 16 h, pointage en attente compris).
  EtatJournee get etatJournee {
    final a = _attente;
    if (a != null) {
      if (a.sens == SensPointage.entree) return EtatJournee.present;
      return a.momentanee ? EtatJournee.sortieMomentanee : EtatJournee.absent;
    }
    for (final p in _pointages.reversed) {
      if (p.sens == null) continue;
      if (p.sens == SensPointage.entree) return EtatJournee.present;
      // 1.4.1 : sortie momentanée d'un autre jour : la journée est finie (elle a compté comme le départ).
      return estMomentanee(p) && duJour(p) ? EtatJournee.sortieMomentanee : EtatJournee.absent;
    }
    return EtatJournee.absent;
  }

  /// Heure de la sortie momentanée en cours ('' : inconnue).
  String get heureSortieMomentanee {
    if (_attente?.momentanee ?? false) return _hm(_attente!.tapeA);
    for (final p in _pointages.reversed) {
      if (p.sens != null) return estMomentanee(p) && duJour(p) ? p.heure : '';
    }
    return '';
  }

  Future<void> _lireMomentanees() async {
    try {
      final p = await SharedPreferences.getInstance();
      final v = p.getString(prefMomentanees);
      final l = v == null ? const [] : jsonDecode(v);
      final limite = _maintenant().subtract(const Duration(hours: 20));
      _momentanees = [
        if (l is List)
          for (final x in l)
            if (x is Map && DateTime.tryParse('${x['t'] ?? ''}') != null && DateTime.parse('${x['t']}').isAfter(limite))
              (heure: '${x['h'] ?? ''}', t: DateTime.parse('${x['t']}')),
      ];
    } catch (_) {
      _momentanees = const [];
    }
  }

  Future<void> _noterMomentanee(String heure) async {
    if (heure.isEmpty) return;
    await _lireMomentanees();
    _momentanees = [..._momentanees, (heure: heure, t: _maintenant())];
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(
          prefMomentanees,
          jsonEncode([
            for (final m in _momentanees) {'h': m.heure, 't': m.t.toIso8601String()}
          ]));
    } catch (_) {}
  }

  void _occ(bool v) {
    _occupe = v;
    notifyListeners();
  }

  /// Ouverture de l'application : identifiant mémorisé, pointage en attente, CONNEXION AUTOMATIQUE avec le mot de
  /// passe retenu (1.4.0). Mot de passe refusé (changé) : effacé, [echec] porte le message du serveur ; serveur
  /// injoignable : gardé, [echec] = hors réseau (nouvel essai par [connexionRetenue]).
  Future<void> demarrer() async {
    try {
      final p = await SharedPreferences.getInstance();
      _login = p.getString(prefLogin) ?? '';
      final a = p.getString(prefAttente);
      _attente = a == null ? null : PointageEnAttente.fromJson(jsonDecode(a));
    } catch (_) {}
    await _lireMomentanees();
    await _chargerAppareil();
    var deconnecte = false;
    try {
      deconnecte = (await SharedPreferences.getInstance()).getBool(prefDeconnecte) ?? false;
    } catch (_) {}
    final c = await coffre.lire();
    _retenu = c != null && c.motDePasse.isNotEmpty;
    if (c != null) _login = c.login;
    notifyListeners();
    if (_retenu && !deconnecte) {
      try {
        await connexionRetenue();
      } catch (_) {}
    }
    notifyListeners();
  }

  /// Connexion avec l'identifiant et le mot de passe retenus ; null = connecté (ou rien de retenu : message).
  Future<String?> connexionRetenue() async {
    final c = await coffre.lire();
    if (c == null || c.motDePasse.isEmpty) {
      _retenu = false;
      notifyListeners();
      return 'Saisissez votre mot de passe.';
    }
    return connexion(c.login, c.motDePasse, garder: true, automatique: true);
  }

  Future<String?> _echouer(PanneConnexionEmploye p, String m, {bool automatique = false}) async {
    _echec = EchecConnexion(p, m, automatique: automatique);
    notifyListeners();
    return m;
  }

  /// Le message de l'échec précédent n'a plus lieu d'être (le serveur répond de nouveau).
  void oublierEchec() {
    _echec = null;
    notifyListeners();
  }

  /// Connexion avec les identifiants de l'employé ; null = connecté, sinon message ([echec] dit pourquoi).
  /// [automatique] : mot de passe retenu ; refusé par le serveur → effacé (l'employé le ressaisit).
  Future<String?> connexion(String login, String motDePasse, {bool garder = true, bool automatique = false}) async {
    final l = login.trim();
    if (l.isEmpty || motDePasse.isEmpty) {
      return _echouer(PanneConnexionEmploye.identifiants, 'Saisissez votre identifiant et votre mot de passe Prestige.');
    }
    _occ(true);
    try {
      await _chargerAppareil();
      await DioClient.cookieJar.deleteAll();
      UtilisateurSession.id = null;
      final Response<String> r;
      try {
        r = await dio.post<String>('/user/auth', data: jsonEncode({'login': l, 'password': motDePasse}), options: Options(contentType: 'application/json'));
      } on DioException catch (e) {
        if (panneDe(e) == PanneServeur.indisponible) return _echouer(PanneConnexionEmploye.indisponible, MessagesServeur.indisponible);
        return _echouer(PanneConnexionEmploye.horsReseau, await HorsReseau.expliquer(hote));
      }
      if (reponseIndisponible(r)) return _echouer(PanneConnexionEmploye.indisponible, MessagesServeur.indisponible);
      Map<String, dynamic>? j;
      try {
        final o = jsonDecode(r.data ?? '');
        if (o is Map) j = Map<String, dynamic>.from(o);
      } catch (_) {}
      if (r.statusCode != 200 || j == null || j['success'] != true) {
        final m = '${j?['msg'] ?? j?['message'] ?? ''}'.trim();
        // Trop d'essais (attente du serveur) : le mot de passe retenu n'est pas en cause.
        final attente = j?['attente'] != null;
        if (automatique && !attente) {
          await coffre.effacer();
          _retenu = false;
          _login = l;
        }
        return _echouer(PanneConnexionEmploye.identifiants, m.isEmpty ? 'Identifiant ou mot de passe incorrect.' : m, automatique: automatique);
      }
      lireDate(r.headers.value('date'), _noterHeure);
      final id = '${j['str_USER_ID'] ?? ''}'.trim(); // même champ que Prestige Mobile (User.fromJson)
      UtilisateurSession.id = id.isEmpty ? null : id;
      _login = l;
      try {
        final p = await SharedPreferences.getInstance();
        await p.setString(prefLogin, l);
      } catch (_) {}
      if (garder) {
        await coffre.ecrire(l, motDePasse);
      } else {
        await coffre.effacer();
      }
      _retenu = garder;
      // Routes de la demande 51 (pointage sous la session) : obligatoires pour le téléphone de l'employé.
      final bool voie;
      try {
        voie = await api.sonderSession();
      } on MobileHorsLigne catch (e) {
        if (e.panne == PanneServeur.indisponible) return _echouer(PanneConnexionEmploye.indisponible, e.texte);
        return _echouer(PanneConnexionEmploye.horsReseau, await HorsReseau.expliquer(hote));
      }
      if (!voie) {
        return _echouer(
            PanneConnexionEmploye.routes,
            'Ce serveur Prestige ne permet pas encore de pointer avec le téléphone de l\'employé (routes v1/rh/moi absentes) : '
            'demandez la mise à jour du serveur.');
      }
      _echec = null;
      try {
        await (await SharedPreferences.getInstance()).remove(prefDeconnecte);
      } catch (_) {}
      _moi = api.session;
      _etat = EtatEmploye.pret;
      await actualiser();
      unawaited(renvoyerAttente());
      return null;
    } finally {
      _occ(false);
    }
  }

  /// Relit le compte et les pointages des 16 dernières heures (jamais d'exception).
  Future<void> actualiser() async {
    try {
      _moi = await api.moi();
      _pointages = await api.mesPointages();
    } on MobileSessionExpiree {
      if (!await _reouvrir()) return;
      try {
        _moi = await api.moi();
        _pointages = await api.mesPointages();
      } catch (_) {}
    } catch (_) {
      // Réseau : dernière lecture gardée.
    }
    notifyListeners();
  }

  /// Session expirée : reconnexion avec le mot de passe gardé ; sinon retour à la connexion.
  Future<bool> _reouvrir() async {
    final c = await coffre.lire();
    if (c != null && c.motDePasse.isNotEmpty) {
      final m = await connexion(c.login, c.motDePasse, garder: true, automatique: true);
      if (m == null) return true;
    }
    _etat = EtatEmploye.connexion;
    notifyListeners();
    return false;
  }

  /// Appui sur le gros bouton : envoie le pointage [sens] (code du QR de l'officine si elle l'exige). Toujours une
  /// issue avec un message : jamais d'appui sans réaction.
  /// [momentanee] : sortie momentanée (pause, course…), envoyée SORTIE avec le motif [motifMomentanee].
  Future<IssuePointage> pointer(SensPointage sens, {String? code, bool momentanee = false}) async {
    if (_occupe) return const IssuePointage(false, 'Envoi en cours, patientez…');
    if (_attente != null) {
      return IssuePointage(false, 'Un pointage (${_libelle(_attente!).toLowerCase()}) attend encore l\'envoi : il part dès que le réseau revient.',
          enAttente: true);
    }
    // 1.5.0 : téléphone pas (encore) autorisé par l'officine : message du serveur, rien n'est envoyé ni gardé.
    final app = appareil;
    if (app != null && !app.autorise) {
      return IssuePointage(false, app.message.isNotEmpty ? app.message : 'Ce téléphone n\'est pas autorisé à pointer : voyez le responsable.');
    }
    final a =
        PointageEnAttente(cle: MobileApi.nouvelleCle(), sens: sens, tapeA: _maintenant(), code: code, momentanee: momentanee && sens == SensPointage.sortie);
    return _envoyer(a);
  }

  /// « Entrée », « Sortie momentanée », « Retour », « Départ » (selon l'état de la journée au moment de l'appui).
  String _libelle(PointageEnAttente a) => a.momentanee ? 'Sortie momentanée' : a.sens.label;

  /// Message d'un pointage accepté : celui du serveur pour l'arrivée ; sinon le nom du geste et l'heure du serveur.
  String _messageAccepte(PointageEnAttente a, PointageAccepte v, EtatJournee avant) {
    final h = v.heure.trim();
    if (h.isEmpty) return v.message;
    if (a.momentanee) return 'Sortie momentanée enregistrée à $h. Touchez « Pointer mon retour » en revenant.';
    if (a.sens == SensPointage.entree && avant == EtatJournee.sortieMomentanee) return 'Retour enregistré à $h.';
    if (a.sens == SensPointage.sortie && avant == EtatJournee.present) return 'Départ enregistré à $h.';
    return v.message;
  }

  Future<IssuePointage> _envoyer(PointageEnAttente a, {bool deuxieme = false}) async {
    _occ(true);
    // État avant ce pointage (sans lui) : retour / départ.
    final enAttente = _attente;
    _attente = null;
    final avant = etatJournee;
    _attente = enAttente;
    try {
      final ResultatMobile<PointageAccepte> r;
      try {
        r = await api.pointer(sens: a.sens, code: a.code, clientRef: a.cle, motif: a.momentanee ? motifMomentanee : null);
      } on MobileHorsLigne catch (e) {
        final texte = e.panne == PanneServeur.injoignable ? await HorsReseau.expliquer(hote) : e.texte;
        await _garder(a.avecMotif(texte));
        return IssuePointage(false, '$texte Pointage gardé : il sera envoyé dès que le serveur répond (heure retenue : celle de la réception par Prestige).',
            enAttente: true);
      } on MobileSessionExpiree {
        if (!deuxieme && await _reouvrir()) return await _envoyer(a, deuxieme: true);
        await _garder(a.avecMotif('Session expirée'));
        return const IssuePointage(false, 'Session expirée : reconnectez-vous. Le pointage sera envoyé après la connexion.', enAttente: true);
      } on MobileIndisponible {
        return const IssuePointage(false, MobileIndisponible.message);
      }
      if (r.ok) {
        await _garder(null);
        final v = r.valeur!;
        if (a.momentanee) await _noterMomentanee(v.heure.trim());
        await actualiser();
        return IssuePointage(true, _messageAccepte(a, v, avant));
      }
      final m = r.refus!;
      // 1.5.0 : refus pour l'appareil (en attente, retiré, inconnu) : message tel quel, rien n'est gardé (aucun nouvel
      // envoi en boucle) ; l'état de l'appareil est relu pour le bandeau.
      if (r.refusAppareil != null) {
        await _garder(null);
        await actualiser();
        return IssuePointage(false, m);
      }
      // 423 : heure du serveur fausse : gardé (même clé), comme les files de l'application.
      if (HorlogeServeur.instance.bloquee || m == messageHorlogeParDefaut) {
        await _garder(a.avecMotif(m));
        return IssuePointage(false, m, enAttente: true);
      }
      await _garder(null);
      return IssuePointage(false, m);
    } finally {
      _occ(false);
    }
  }

  /// Renvoie le pointage en attente (même clé). Plus de [attenteMax] : abandonné, message. null : rien à faire.
  Future<IssuePointage?> renvoyerAttente() async {
    final a = _attente;
    if (a == null || _occupe || _etat != EtatEmploye.pret) return null;
    if (_maintenant().difference(a.tapeA) > attenteMax) {
      await _garder(null);
      return IssuePointage(false, 'Le pointage de ${_hm(a.tapeA)} n\'a pas pu être envoyé à temps (réseau) : il n\'est PAS enregistré. Pointez à nouveau.');
    }
    return _envoyer(a);
  }

  Future<void> _garder(PointageEnAttente? a) async {
    _attente = a;
    notifyListeners();
    try {
      final p = await SharedPreferences.getInstance();
      if (a == null) {
        await p.remove(prefAttente);
      } else {
        await p.setString(prefAttente, jsonEncode(a.toJson()));
      }
    } catch (_) {}
  }

  /// Déconnexion : session fermée ; identifiant et mot de passe retenus GARDÉS (décision du pharmacien du 01/12 :
  /// l'écran de connexion revient pré-rempli, « Se connecter » suffit) ; pas de connexion automatique à l'ouverture
  /// tant que l'employé ne s'est pas reconnecté. Un pointage en attente est abandonné (il appartient à ce compte).
  Future<void> deconnecter() async {
    try {
      await dio.post<String>('/user/logout');
    } catch (_) {}
    try {
      await (await SharedPreferences.getInstance()).setBool(prefDeconnecte, true);
    } catch (_) {}
    _echec = null;
    await DioClient.cookieJar.deleteAll();
    UtilisateurSession.id = null;
    await _garder(null);
    _momentanees = const [];
    try {
      await (await SharedPreferences.getInstance()).remove(prefMomentanees);
    } catch (_) {}
    _moi = null;
    _pointages = const [];
    _demandesEnCours = null;
    _etat = EtatEmploye.connexion;
    notifyListeners();
  }

  // --- badge (demande 77) ---------------------------------------------------------------------

  /// Route de la demande 77 : le badge de l'employé connecté, EXACTEMENT tel que le web l'imprime
  /// (RhBadgeService.pourImpression / BadgePdf) : `{success, badge, format: "QR"|"CODE_BARRES", contenu, numero,
  /// expiration, pinDemande, pinDefini}` ; demande 79 : `imprime` ("QR" | "CODE128" | null = jamais imprimé).
  /// QR : `PRESTIGE-BADGE|1|numéro|login|secret` (util.BadgeQr) tel quel ;
  /// CODE_BARRES : le numéro seul (Code 128, comme BadgePdf).
  static const routeMonBadge = '/rh/moi/badge';

  /// Lit le badge de l'employé connecté à chaque affichage. Le contenu n'est ni écrit, ni journalisé : il est rendu à
  /// l'écran d'affichage, qui l'oublie à la fermeture. Jamais d'exception.
  Future<IssueBadge> monBadge({bool deuxieme = false}) async {
    final Response<String> r;
    try {
      r = await dio.get<String>(routeMonBadge);
    } on DioException catch (e) {
      if (panneDe(e) == PanneServeur.indisponible) return const IssueBadge(IssueBadgeType.horsReseau, MessagesServeur.indisponible);
      return IssueBadge(IssueBadgeType.horsReseau, await HorsReseau.expliquer(hote));
    } catch (_) {
      return const IssueBadge(IssueBadgeType.refus, 'Le badge n\'a pas pu être lu : réessayez.');
    }
    if (reponseIndisponible(r)) return const IssueBadge(IssueBadgeType.horsReseau, MessagesServeur.indisponible);
    final code = r.statusCode ?? 0;
    if (code == 401) {
      if (!deuxieme && await _reouvrir()) return monBadge(deuxieme: true);
      return const IssueBadge(IssueBadgeType.refus, 'Session expirée : reconnectez-vous.');
    }
    if (code == 404 || code == 405) return const IssueBadge(IssueBadgeType.routeAbsente, IssueBadge.routeAbsente);
    Map<String, dynamic>? j;
    try {
      final o = jsonDecode(r.data ?? '');
      if (o is Map) j = Map<String, dynamic>.from(o);
    } catch (_) {}
    if (j == null) return IssueBadge(IssueBadgeType.refus, 'Réponse illisible du serveur ($code).');
    if (j['success'] != true) {
      // Demande 77 : clé `message` (repli : `msg`) ; affiché tel quel.
      final m = '${j['message'] ?? j['msg'] ?? ''}'.trim();
      if (IssueBadge.estTropDAffichages(m)) return IssueBadge(IssueBadgeType.tropDAffichages, m, null, IssueBadge.attenteDe(m));
      return IssueBadge(IssueBadgeType.refusServeur, m.isEmpty ? 'Badge refusé par le serveur.' : m);
    }
    final contenu = '${j['contenu'] ?? ''}'.trim();
    if (j['badge'] != true || contenu.isEmpty) return const IssueBadge(IssueBadgeType.pasDeBadge, IssueBadge.pasDeBadge);
    final barres = '${j['format'] ?? 'QR'}'.toUpperCase() == 'CODE_BARRES';
    return IssueBadge(
        IssueBadgeType.affiche,
        '',
        BadgeAffiche(contenu, const Duration(seconds: 60), barres ? 'CODE128' : 'QR',
            numero: '${j['numero'] ?? ''}'.trim(), pinDemande: j['pinDemande'] == true, pasEncoreImprime: BadgeAffiche.pasEncoreImprimeDe(j)));
  }

  static String _hm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

/// Lecture d'une date HTTP (RFC 1123, « Mon, 30 Nov 2026 08:02:00 GMT »).
class HttpDateLecture {
  HttpDateLecture._();
  static const _mois = {'Jan': 1, 'Feb': 2, 'Mar': 3, 'Apr': 4, 'May': 5, 'Jun': 6, 'Jul': 7, 'Aug': 8, 'Sep': 9, 'Oct': 10, 'Nov': 11, 'Dec': 12};
  static DateTime lire(String s) {
    final m = RegExp(r'(\d{1,2}) (\w{3}) (\d{4}) (\d{2}):(\d{2}):(\d{2})').firstMatch(s);
    if (m == null) throw const FormatException('date HTTP');
    return DateTime.utc(
        int.parse(m[3]!), _mois[m[2]!] ?? (throw const FormatException('mois')), int.parse(m[1]!), int.parse(m[4]!), int.parse(m[5]!), int.parse(m[6]!));
  }
}
