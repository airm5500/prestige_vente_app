// lib/rh/mobile_api.dart
// Voie A — l'employé pointe avec SON téléphone : API `v1/mobile` de Prestige (jeton Bearer).
//
// Sécurité (cahier serveur, § 4) :
// - client Dio SÉPARÉ : ni cookies de la session de l'appli, ni journal des requêtes / réponses ;
// - le jeton est gardé dans le stockage sécurisé du téléphone (flutter_secure_storage : Keystore Android),
//   jamais en clair, jamais dans les journaux ; le mot de passe n'est JAMAIS conservé ;
// - 401 {"expire": true} : jeton effacé, retour à la connexion (pas de rafraîchissement : 12 h par défaut).
// Pas de pointage hors ligne : l'heure est celle du serveur et le QR change chaque minute.
//
// 4.4.0 (décision du pharmacien, proposition a) : le jeton du téléphone est LIÉ AU COMPTE CONNECTÉ À L'APPLICATION
// ([lier]). Un jeton d'un autre compte (ex. NEMA alors que l'appli est ouverte par EMMANUEL) est effacé tout de
// suite, aucune connexion v1/mobile n'est acceptée pour un autre identifiant, et chaque appel revérifie le lien :
// jamais de pointage au nom d'un autre compte.
//
// 4.6.0 (demande 51, réponse du serveur du 19/10/2026) : « Mon pointage » passe par la SESSION de l'application quand le
// serveur a les routes `GET v1/rh/moi`, `GET v1/rh/moi/pointages`, `POST v1/rh/moi/pointages` (+ `X-Client-Ref`) :
// plus de seconde connexion ni de jeton v1/mobile (un jeton gardé est effacé), le pointage va toujours au compte de la
// session. Serveur sans ces routes (404) : voie v1/mobile ci-dessus, inchangée (avec la liaison au compte de la 4.4.0).
// Les réglages de l'officine s'appellent KEY_RH_MOBILE_QR / KEY_RH_MOBILE_GPS / KEY_RH_MOBILE_POINTAGE (connexion des
// téléphones à jeton : KEY_MOBILE_ACTIF) ; l'application ne les lit pas directement (`moi` → pointage.qr / gps).
//
// Mobile 5.8.0 / Prestige Pointage 1.5.0 (plan du serveur du 03/12, point 21 ; code lu sur PRES-/plan0312-lot-f-facture-
// ca-500136 : RhRessource.appareil, MobileServiceImpl.enregistrerAppareil / etatAppareil / pointer) : chaque appel
// `v1/rh/moi*` porte `X-Appareil` (identifiant STABLE, ≤ 80 caractères, la même valeur que l'« appareil » de
// v1/mobile/connexion) et `X-Appareil-Nom` (nom lisible, ≤ 80, en ASCII : le serveur lit l'en-tête tel quel, sans
// décodage) ; nulle part ailleurs. Un nouvel appareil arrive « en attente » : `moi` rend `appareil` (statut,
// autorise, message) et le pointage est refusé `{success:false, msg, appareil}` (message affiché tel quel, rien n'est
// gardé pour un nouvel envoi). L'identifiant n'est jamais journalisé.
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:prestige_vente_app/rh/rh_api.dart';
import 'package:uuid/uuid.dart';
import 'package:prestige_vente_app/rh/rh_models.dart';
import 'package:prestige_vente_app/serveur/horloge_serveur.dart';
import 'package:prestige_vente_app/serveur/panne_serveur.dart';
import 'package:prestige_vente_app/api/utilisateur_session.dart';

// ---------------------------------------------------------------------------
// Stockage du jeton
// ---------------------------------------------------------------------------

/// Coffre du jeton mobile (remplaçable pour les tests).
abstract class CoffreJeton {
  Future<String?> lire();
  Future<void> ecrire(String valeur);
  Future<void> effacer();
}

/// Stockage sécurisé du téléphone (Keystore Android / Keychain iOS).
class CoffreJetonSecurise implements CoffreJeton {
  static const _cle = 'prestige_rh_session_mobile_v1';
  final FlutterSecureStorage _stockage;
  const CoffreJetonSecurise([this._stockage = const FlutterSecureStorage(aOptions: AndroidOptions(encryptedSharedPreferences: true))]);

  @override
  Future<String?> lire() async {
    try {
      return await _stockage.read(key: _cle);
    } catch (_) {
      // Coffre illisible (sauvegarde restaurée sur un autre appareil…) : nouvelle connexion.
      return null;
    }
  }

  @override
  Future<void> ecrire(String valeur) => _stockage.write(key: _cle, value: valeur);

  @override
  Future<void> effacer() async {
    try {
      await _stockage.delete(key: _cle);
    } catch (_) {}
  }
}

/// Coffre en mémoire (tests).
class CoffreJetonMemoire implements CoffreJeton {
  String? valeur;
  CoffreJetonMemoire([this.valeur]);
  @override
  Future<String?> lire() async => valeur;
  @override
  Future<void> ecrire(String v) async => valeur = v;
  @override
  Future<void> effacer() async => valeur = null;
}

// ---------------------------------------------------------------------------
// Transport (remplaçable pour les tests)
// ---------------------------------------------------------------------------

/// Réponse brute : code HTTP et corps JSON (null si illisible).
typedef ReponseHttp = ({int status, Map<String, dynamic>? body});

/// Appel HTTP de la voie A. Lève [MobileHorsLigne] si le serveur ne répond pas.
abstract class TransportMobile {
  Future<ReponseHttp> envoyer(String methode, String chemin, {Map<String, dynamic>? corps, String? jeton});
}

/// 4.6.0 (demande 51) : appel sous la session de l'application (`v1/rh/moi…`). Lève [MobileHorsLigne] si le serveur
/// ne répond pas.
abstract class TransportSession {
  /// [entetes] (5.8.0) : X-Appareil et X-Appareil-Nom sur `v1/rh/moi*`.
  Future<ReponseHttp> envoyer(String methode, String chemin, {Map<String, dynamic>? corps, String? clientRef, Map<String, String>? entetes});
}

/// Transport de session sur le client RH de l'application (cookies, en-tête X-Prestige-Utilisateur) ; [chemin] relatif
/// à `v1/rh/` (« moi », « moi/pointages »).
class TransportSessionRh implements TransportSession {
  final RhRequete? Function() serveur;
  TransportSessionRh(this.serveur);

  @override
  Future<ReponseHttp> envoyer(String methode, String chemin, {Map<String, dynamic>? corps, String? clientRef, Map<String, String>? entetes}) async {
    final s = serveur();
    if (s == null) return (status: 404, body: null);
    try {
      return await s.requete(methode, '/rh/$chemin', corps: corps, clientRef: clientRef, entetes: entetes);
    } on RhHorsLigne catch (e) {
      throw MobileHorsLigne(e.panne);
    }
  }
}

/// Dio dédié : base `<serveur>/api/v1/mobile/`, sans cookies ni journal (le jeton ne doit jamais être écrit).
class DioTransportMobile implements TransportMobile {
  final String Function() baseUrl;
  Dio? _dio;
  DioTransportMobile(this.baseUrl);

  Dio get _client {
    final d = _dio ??= Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      sendTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 20),
      validateStatus: (_) => true,
      responseType: ResponseType.plain,
    ));
    avecDeploiement(d);
    IntercepteurUtilisateur.brancher(d);
    d.options.baseUrl = '${baseUrl().replaceAll(RegExp(r'/+$'), '')}/mobile/';
    return d;
  }

  @override
  Future<ReponseHttp> envoyer(String methode, String chemin, {Map<String, dynamic>? corps, String? jeton}) async {
    try {
      final r = await _client.request<String>(
        chemin,
        data: corps == null ? null : jsonEncode(corps),
        options: Options(method: methode, headers: {
          if (corps != null) 'Content-Type': 'application/json',
          if (jeton != null) 'Authorization': 'Bearer $jeton',
        }),
      );
      if (reponseIndisponible(r)) throw const MobileHorsLigne(PanneServeur.indisponible);
      Map<String, dynamic>? body;
      try {
        final o = jsonDecode(r.data ?? '');
        if (o is Map) body = Map<String, dynamic>.from(o);
      } catch (_) {}
      return (status: r.statusCode ?? 0, body: body);
    } on DioException catch (e) {
      if (e.response == null) throw const MobileHorsLigne();
      if (reponseIndisponible(e.response)) throw const MobileHorsLigne(PanneServeur.indisponible);
      return (status: e.response?.statusCode ?? 0, body: null);
    }
  }
}

// ---------------------------------------------------------------------------
// Erreurs
// ---------------------------------------------------------------------------

/// Serveur injoignable : la voie A n'existe qu'en ligne.
class MobileHorsLigne implements Exception {
  /// 4.3.3 : serveur injoignable ≠ Prestige indisponible (démarrage / redéploiement).
  final PanneServeur panne;
  const MobileHorsLigne([this.panne = PanneServeur.injoignable]);
  static const message = MessagesServeur.injoignable;

  /// Message de cette panne.
  String get texte => MessagesServeur.message(panne);
  @override
  String toString() => texte;
}

/// Jeton refusé ou expiré (401) : le téléphone doit se reconnecter.
class MobileSessionExpiree implements Exception {
  final String message;
  const MobileSessionExpiree([this.message = 'Session du téléphone expirée : reconnectez-vous.']);
  @override
  String toString() => message;
}

/// Le serveur ne connaît pas l'API des téléphones (version plus ancienne : 404).
class MobileIndisponible implements Exception {
  const MobileIndisponible();
  static const message = 'Le pointage par téléphone n\'existe pas sur cette version du serveur Prestige.';
  @override
  String toString() => message;
}

/// Résultat d'un appel : succès, ou refus du serveur (message affiché tel quel).
class ResultatMobile<T> {
  final T? valeur;
  final String? refus;

  /// Connexion des téléphones désactivée par l'officine (KEY_MOBILE_ACTIF = 0).
  final bool moduleInactif;

  /// 5.8.0 : pointage refusé pour l'appareil (champ `appareil` du refus : EN_ATTENTE, REVOQUE, '' pour null).
  final String? refusAppareil;
  const ResultatMobile.ok(T this.valeur)
      : refus = null,
        moduleInactif = false,
        refusAppareil = null;
  const ResultatMobile.refus(String this.refus, {this.moduleInactif = false, this.refusAppareil}) : valeur = null;
  bool get ok => refus == null;
}

/// Message affiché quand l'officine a désactivé la connexion des téléphones.
const String messageModuleMobileInactif = 'Pointage mobile non activé sur le serveur.';

/// Refus « connexion des téléphones désactivée » (KEY_MOBILE_ACTIF = 0).
bool estModuleMobileInactif(String message) {
  final m = message.toLowerCase();
  return m.contains('téléphones est désactivée') || m.contains('telephones est desactivee');
}

// ---------------------------------------------------------------------------
// API
// ---------------------------------------------------------------------------

/// Résultat d'un pointage accepté : sens et heure DU SERVEUR.
class PointageAccepte {
  final SensPointage? sens;
  final String heure;
  final String message;
  const PointageAccepte({this.sens, required this.heure, required this.message});
}

class MobileApi extends ChangeNotifier {
  final TransportMobile transport;
  final CoffreJeton coffre;
  final DateTime Function() _clock;

  /// Identifiant STABLE de l'appareil (≤ 80 caractères) et nom affiché dans Prestige.
  final String Function() appareil;
  final String Function() nomAppareil;

  /// 4.6.0 (demande 51) : voie de la session de l'application (null : voie v1/mobile seulement, comme avant).
  final TransportSession? transportSession;

  MobileApi({
    required this.transport,
    CoffreJeton? coffre,
    required this.appareil,
    required this.nomAppareil,
    DateTime Function()? clock,
    this.transportSession,
  })  : coffre = coffre ?? const CoffreJetonSecurise(),
        _clock = clock ?? DateTime.now;

  /// Voie de la session : null = pas encore sondée, true = routes `v1/rh/moi` présentes, false = serveur sans elles.
  bool? _voieSession;
  bool get voieSession => _voieSession == true;

  /// Sonde `GET v1/rh/moi` (une fois par liaison) : présente → la session de l'application sert au pointage (jeton
  /// v1/mobile effacé) ; 404 → voie v1/mobile. 401 (session de l'application absente) ou autre réponse : voie v1/mobile
  /// cette fois, sans conclure. Serveur injoignable : [MobileHorsLigne].
  Future<bool> sonderSession() async {
    final t = transportSession;
    if (t == null) return false;
    if (_voieSession != null) return _voieSession!;
    final r = await t.envoyer('GET', 'moi', entetes: entetesAppareil());
    if (r.status == 404 || r.status == 405) {
      _voieSession = false;
      return false;
    }
    final b = r.body;
    if (r.status != 200 || b == null || b['success'] != true) return false;
    _voieSession = true;
    final n = SessionMobile.fromJson(b, jeton: '');
    _session = n;
    _charge = true;
    // Plus de jeton v1/mobile quand la session suffit.
    if (await coffre.lire() != null) await coffre.effacer();
    notifyListeners();
    return true;
  }

  /// Appel de la voie de la session : 401 → session de l'application expirée.
  Future<Map<String, dynamic>> _appelSession(String methode, String chemin, {Map<String, dynamic>? corps, String? clientRef}) async {
    final r = await transportSession!.envoyer(methode, chemin, corps: corps, clientRef: clientRef, entetes: entetesAppareil());
    if (r.status == 401) throw const MobileSessionExpiree('Session de l\'application expirée : reconnectez-vous à l\'application.');
    if (r.status == 404) {
      _voieSession = false;
      throw const MobileIndisponible();
    }
    final b = r.body;
    if (b == null) return {'success': false, 'message': 'Réponse illisible du serveur (${r.status}).'};
    return b;
  }

  /// 5.8.0 : en-têtes de l'appareil des appels `v1/rh/moi*` (vides : aucun en-tête).
  Map<String, String> entetesAppareil() {
    final a = _borne(appareil().trim(), 80);
    final n = _borne(nomAsciiAppareil(nomAppareil()), 80).trim();
    return {if (a.isNotEmpty) enteteAppareil: a, if (n.isNotEmpty) enteteNomAppareil: n};
  }

  /// Appel brut de la voie de la session sur `v1/rh/<chemin>` avec les en-têtes de l'appareil (demandes RH de
  /// Prestige Pointage 1.5.0) : le statut (404 : route absente, 401…) est laissé à l'appelant.
  Future<ReponseHttp> envoyerSession(String methode, String chemin, {Map<String, dynamic>? corps, String? clientRef}) {
    final t = transportSession;
    if (t == null) return Future.value((status: 404, body: null));
    return t.envoyer(methode, chemin, corps: corps, clientRef: clientRef, entetes: entetesAppareil());
  }

  /// Clé client d'un pointage (X-Client-Ref) : un renvoi ne crée jamais deux pointages.
  static String nouvelleCle() => 'PT-${const Uuid().v4()}';

  SessionMobile? _session;
  bool _charge = false;

  /// Compte de l'application auquel le téléphone est lié (4.4.0) ; null : pas de lien (tests, ancien appel).
  String? _compte;
  String? get compte => _compte;

  /// Identifiant du compte dont le jeton vient d'être effacé par [lier] (affiché une fois), sinon null.
  String? jetonEfface;

  static String _norme(String s) => s.trim().toLowerCase();

  /// Le jeton appartient-il à un autre compte que [compte] ?
  bool _autreCompte(SessionMobile s) {
    final c = _compte;
    return c != null && c.trim().isNotEmpty && _norme(s.login) != _norme(c);
  }

  /// Lie le téléphone au compte de l'application [login] : un jeton gardé pour un AUTRE compte est effacé
  /// (renvoie true). Login vide : pas de lien.
  Future<bool> lier(String? login) async {
    final l = (login ?? '').trim();
    _compte = l.isEmpty ? null : l;
    jetonEfface = null;
    _voieSession = null;
    if (transportSession != null) {
      try {
        if (await sonderSession()) return false;
      } on MobileHorsLigne {
        // Hors ligne : la voie sera sondée à la prochaine ouverture ; reprise du jeton comme avant.
      }
    }
    await reprendre();
    final s = _session;
    if (s != null && _autreCompte(s)) {
      jetonEfface = s.login.trim().isEmpty ? '?' : s.login.trim();
      await deconnecter();
      return true;
    }
    return false;
  }

  /// Session en cours (null : connexion demandée).
  SessionMobile? get session => _session;

  /// Session reprise du coffre (null si absente ou expirée : le coffre est alors vidé).
  Future<SessionMobile?> reprendre() async {
    if (_voieSession == true) return _session;
    if (_charge) return _valide(_session);
    _charge = true;
    final brut = await coffre.lire();
    if (brut != null && brut.isNotEmpty) {
      try {
        final j = jsonDecode(brut);
        if (j is Map) {
          final m = Map<String, dynamic>.from(j);
          _session = SessionMobile.fromJson(m, jeton: '${m['jeton'] ?? ''}');
        }
      } catch (_) {
        _session = null;
      }
    }
    final s = _valide(_session);
    if (s == null && _session != null) await deconnecter();
    return s;
  }

  SessionMobile? _valide(SessionMobile? s) => s == null || s.jeton.isEmpty || s.expireA(_clock()) ? null : s;

  /// Message quand un autre identifiant que le compte de l'application est demandé (rien n'est envoyé).
  static String messageAutreCompte(String compte) =>
      'Ce téléphone pointe pour le compte connecté à l\'application (« $compte ») : pour pointer avec un autre compte, '
      'connectez l\'application avec ce compte.';

  /// POST connexion. Le mot de passe n'est utilisé que pour cet appel, jamais conservé.
  /// Téléphone lié ([lier]) : seul le compte de l'application peut se connecter.
  Future<ResultatMobile<SessionMobile>> connexion(String login, String motDePasse) async {
    final c = _compte;
    if (c != null && _norme(login) != _norme(c)) return ResultatMobile.refus(messageAutreCompte(c));
    final app = appareil().trim();
    final r = await transport.envoyer('POST', 'connexion', corps: {
      'login': login.trim(),
      'motDePasse': motDePasse,
      'appareil': app.length > 80 ? app.substring(0, 80) : app,
      'nomAppareil': _borne(nomAppareil(), 80),
    });
    if (r.status == 404) throw const MobileIndisponible();
    final b = r.body;
    if (b == null) return ResultatMobile.refus('Réponse illisible du serveur (${r.status}).');
    if (b['success'] != true) {
      final m = _message(b, 'Connexion refusée.');
      return ResultatMobile.refus(estModuleMobileInactif(m) ? messageModuleMobileInactif : m, moduleInactif: estModuleMobileInactif(m));
    }
    final s = SessionMobile.fromJson(b);
    if (s.jeton.isEmpty) return const ResultatMobile.refus('Le serveur n\'a pas délivré de jeton.');
    // Le serveur a rendu la session d'un autre compte : jamais gardée.
    if (c != null && s.login.trim().isNotEmpty && _autreCompte(s)) return ResultatMobile.refus(messageAutreCompte(c));
    _session = s;
    _charge = true;
    await coffre.ecrire(jsonEncode(s.toJson()));
    notifyListeners();
    return ResultatMobile.ok(s);
  }

  /// Le serveur connaît-il l'API des téléphones, et la connexion y est-elle active ?
  /// (POST connexion SANS identifiants : aucun appareil n'est enregistré, le serveur répond par un refus.)
  /// null : serveur injoignable.
  Future<({bool existe, bool actif})?> sonder() async {
    try {
      // 4.6.0 : routes de la session présentes → « Mon pointage » disponible (KEY_MOBILE_ACTIF ne concerne que les jetons).
      if (await sonderSession()) return (existe: true, actif: true);
      final r = await transport.envoyer('POST', 'connexion', corps: const {});
      if (r.status == 404) return (existe: false, actif: false);
      final m = r.body == null ? '' : _message(r.body!, '');
      return (existe: true, actif: !estModuleMobileInactif(m));
    } on MobileHorsLigne {
      return null;
    }
  }

  /// GET moi : droits et réglages relus (ils ont pu changer depuis la connexion).
  Future<SessionMobile> moi() async {
    if (_voieSession == true) {
      final b = await _appelSession('GET', 'moi');
      if (b['success'] != true) throw MobileSessionExpiree(_message(b, 'Compte refusé par le serveur.'));
      final n = SessionMobile.fromJson(b, jeton: '');
      _session = n;
      notifyListeners();
      return n;
    }
    final s = await _exiger();
    final b = await _appel('GET', 'moi', s);
    if (b['success'] != true) throw MobileSessionExpiree(_message(b, 'Session du téléphone refusée.'));
    final n = s.avec(SessionMobile.fromJson(b, jeton: s.jeton, expiration: s.expiration));
    if (n.login.trim().isNotEmpty && _autreCompte(n)) {
      await deconnecter();
      throw MobileSessionExpiree('Le téléphone était connecté au compte « ${n.login} » : jeton effacé. Reconnectez-vous.');
    }
    _session = n;
    await coffre.ecrire(jsonEncode(n.toJson()));
    notifyListeners();
    return n;
  }

  /// POST pointages. [sens] null : le serveur prend l'inverse du dernier pointage (16 h).
  /// 5.7.0 (Prestige Pointage, téléphone de l'employé) : [clientRef] donné = renvoi du MÊME pointage (même clé
  /// X-Client-Ref : jamais deux pointages) ; sinon une clé neuve, comme avant.
  Future<ResultatMobile<PointageAccepte>> pointer({SensPointage? sens, String? code, PositionPointage? position, String? clientRef, String? motif}) async {
    final corps = {
      if (sens != null) 'sens': sens.code,
      // Prestige Pointage 1.4.0 (demande 78) : « Sortie momentanée ». Ignoré par les serveurs qui ne le
      // lisent pas (MobileServiceImpl.pointer ne lit que sens, code, latitude, longitude, precision).
      if (motif != null && motif.trim().isNotEmpty) 'motif': motif.trim(),
      if (code != null && code.trim().isNotEmpty) 'code': code.trim(),
      if (position != null) ...{
        'latitude': position.latitude,
        'longitude': position.longitude,
        if (position.precision != null) 'precision': position.precision,
      },
    };
    final Map<String, dynamic> b;
    if (_voieSession == true) {
      // Toujours au compte de la session (le serveur ignore employeId / login) ; une clé par pointage.
      b = await _appelSession('POST', 'moi/pointages', corps: corps, clientRef: clientRef ?? nouvelleCle());
    } else {
      b = await _appel('POST', 'pointages', await _exiger(), corps: corps);
    }
    return _resultatPointage(b);
  }

  ResultatMobile<PointageAccepte> _resultatPointage(Map<String, dynamic> b) {
    if (b['success'] != true) {
      // 5.8.0 : refus pour l'appareil (avant tout autre contrôle) : `msg` tel quel, statut de l'appareil.
      final app = b.containsKey('appareil') ? (b['appareil'] == null ? '' : '${b['appareil']}'.trim().toUpperCase()) : null;
      return ResultatMobile.refus(_message(b, 'Pointage refusé.'), refusAppareil: app);
    }
    final heure = '${b['heure'] ?? ''}';
    final sensOk = sensDepuisCode(b['sens']);
    return ResultatMobile.ok(PointageAccepte(
      sens: sensOk,
      heure: heure,
      message: '${b['message'] ?? ''}'.trim().isNotEmpty ? '${b['message']}' : '${sensOk?.label ?? 'Pointage'} enregistrée à $heure.',
    ));
  }

  /// GET pointages : mes pointages des 16 dernières heures (toutes sources).
  Future<List<PointageMobile>> mesPointages() async {
    final b = _voieSession == true ? await _appelSession('GET', 'moi/pointages') : await _appel('GET', 'pointages', await _exiger());
    final d = b['data'];
    return [
      if (d is List)
        for (final x in d)
          if (x is Map) PointageMobile.fromJson(Map<String, dynamic>.from(x)),
    ];
  }

  /// Efface le jeton du téléphone (déconnexion, ou jeton refusé).
  Future<void> deconnecter() async {
    _session = null;
    await coffre.effacer();
    notifyListeners();
  }

  Future<SessionMobile> _exiger() async {
    final s = await reprendre();
    if (s == null) throw const MobileSessionExpiree('Connectez-vous pour pointer.');
    // Défense en profondeur : aucun appel avec le jeton d'un autre compte que celui de l'application.
    if (_autreCompte(s)) {
      await deconnecter();
      throw MobileSessionExpiree('Le téléphone était connecté au compte « ${s.login} » : jeton effacé. Reconnectez-vous.');
    }
    return s;
  }

  Future<Map<String, dynamic>> _appel(String methode, String chemin, SessionMobile s, {Map<String, dynamic>? corps}) async {
    final r = await transport.envoyer(methode, chemin, corps: corps, jeton: s.jeton);
    if (r.status == 401) {
      await deconnecter();
      throw MobileSessionExpiree(_message(r.body ?? const {}, 'Session du téléphone expirée : reconnectez-vous.'));
    }
    if (r.status == 404) throw const MobileIndisponible();
    final b = r.body;
    if (b == null) return {'success': false, 'message': 'Réponse illisible du serveur (${r.status}).'};
    return b;
  }

  /// 5.6.1 (demande 73) : refus 423 `horlogeBloquee` : `msgAppli` s'il est présent et non vide, sinon `msg`.
  static String _message(Map<String, dynamic> b, String defaut) {
    final h = messageHorlogeDuCorps(b);
    if (h != null) return h;
    final m = '${b['message'] ?? b['msg'] ?? ''}'.trim();
    return m.isEmpty ? defaut : m;
  }

  static String _borne(String s, int n) => s.length > n ? s.substring(0, n) : s;
}

/// En-têtes de l'appareil (plan du serveur du 03/12, point 21).
const String enteteAppareil = 'X-Appareil';
const String enteteNomAppareil = 'X-Appareil-Nom';

const Map<String, String> _sansAccents = {
  'à': 'a', 'â': 'a', 'ä': 'a', 'á': 'a', 'ã': 'a', 'ç': 'c', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', 'î': 'i', 'ï': 'i',
  'í': 'i', 'ì': 'i', 'ô': 'o', 'ö': 'o', 'ó': 'o', 'ò': 'o', 'õ': 'o', 'ù': 'u', 'û': 'u', 'ü': 'u', 'ú': 'u', 'ÿ': 'y',
  'ñ': 'n', 'œ': 'oe', 'æ': 'ae', 'À': 'A', 'Â': 'A', 'Ä': 'A', 'Á': 'A', 'Ç': 'C', 'É': 'E', 'È': 'E', 'Ê': 'E',
  'Ë': 'E', 'Î': 'I', 'Ï': 'I', 'Ô': 'O', 'Ö': 'O', 'Ù': 'U', 'Û': 'U', 'Ü': 'U', 'Ÿ': 'Y', 'Ñ': 'N', 'Œ': 'OE', 'Æ': 'AE',
};

/// Nom de l'appareil pour l'en-tête X-Appareil-Nom : le serveur le lit tel quel (sans décodage) et un en-tête HTTP ne
/// porte sûrement que de l'ASCII : accents retirés (« Téléphone de la caisse » → « Telephone de la caisse »), autres
/// caractères hors ASCII imprimable retirés, espaces réduites.
String nomAsciiAppareil(String nom) {
  final b = StringBuffer();
  for (final r in nom.runes) {
    final c = String.fromCharCode(r);
    final m = _sansAccents[c];
    if (m != null) {
      b.write(m);
    } else if (r >= 0x20 && r < 0x7F) {
      b.write(c);
    } else if (r == 0x09 || r == 0xA0) {
      b.write(' ');
    }
  }
  return b.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}
