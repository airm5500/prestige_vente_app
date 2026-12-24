// lib/api/utilisateur_session.dart
// 4.5.1 — Demande du serveur du 19/10/2026 (sécurité des ventes, docs/serveur/DEMANDE_SERVEUR_DROITS_VENTE_2026-10-19.md) :
//
// - En-tête `X-Prestige-Utilisateur` = `str_USER_ID` reçu à la connexion, sur CHAQUE requête de tous les clients HTTP
//   de l'application ([IntercepteurUtilisateur]). Le serveur (filtre UtilisateurOngletFilter) le compare au compte de
//   la session : si la session a changé de compte entre-temps, il répond 409 `{success:false, sessionChangee:true,
//   msg}` SANS RIEN EXÉCUTER. Sans en-tête (avant la connexion, serveur ancien), rien ne change.
// - 409 `sessionChangee` : [SessionChangee] prévient l'application une seule fois par rafale (message affiché, compte
//   et droits relus, retour à l'accueil, panier du compte précédent effacé ; files hors ligne gardées), branché par
//   lib/connexion/changement_utilisateur.dart. L'appel refusé échoue normalement chez l'appelant : rien n'a été fait.
// - 403 `interdit` (droit manquant) : jamais une déconnexion (seul 401 = session absente) ; [refusDeDroit] lit le
//   message du serveur.
// Valeurs en MÉMOIRE seulement (jamais sur disque).
//
// 5.25.0 — Une écriture saisie par un utilisateur ne part jamais sous la session d'un autre utilisateur :
// - [UtilisateurSession.sousAuteur] : une écriture en attente (quantité non enregistrée, explication en attente,
//   quantité en cours à la fermeture de l'écran) est envoyée dans une zone qui porte l'identifiant local de son auteur ;
//   [IntercepteurUtilisateur] REFUSE la requête sans rien envoyer (DioException `cancel`) si l'utilisateur connecté au
//   moment de l'envoi n'est pas cet auteur (l'appelant la garde comme non enregistrée / en attente) ;
// - [UtilisateurSession.cleOrigine] : utilisateur sous lequel une requête est partie (extra de la requête, local), lu
//   par l'intercepteur de session (lib/api/session_expiree.dart) : jamais de rejeu sous un autre utilisateur.
// L'identifiant reste sur le téléphone : il n'est ajouté à aucune requête (l'en-tête X-Prestige-Utilisateur est
// inchangé : utilisateur connecté) et n'est jamais journalisé.
//
// 5.27.0 — Relecture du compte après un 409 `sessionChangee` (AuthProvider.relireSessionChangee) : pendant la relecture,
// l'identifiant est vide. Aucune requête ne part alors avec un identifiant vide : une requête lancée pendant la
// relecture attend sa fin ([UtilisateurSession.attendreRelecture], au plus [UtilisateurSession.delaiRelecture]), puis
// part avec l'utilisateur relu ; relecture échouée ou trop longue : refusée sur le téléphone, sans rien envoyer
// ([RelectureCompte]). Seule la lecture du compte elle-même ([UtilisateurSession.cleRelecture]) part sans en-tête.
// L'intercepteur de session attend de même la fin de la relecture avant de décider d'un rejeu.
import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:prestige_vente_app/api/session_expiree.dart' show routeSansSession;

class UtilisateurSession {
  UtilisateurSession._();

  /// Nom de l'en-tête lu par le serveur (filtre UtilisateurOngletFilter).
  static const entete = 'X-Prestige-Utilisateur';

  /// `str_USER_ID` du compte connecté (null : personne, ou déconnecté).
  static String? id;

  /// 5.25.0 — Extra (local) d'une requête : utilisateur sous lequel elle est partie (en-tête posé, ou null).
  static const cleOrigine = 'utilisateur_origine';

  static final Object _cleZone = Object();

  /// 5.25.0 — Exécute [envoi] (une écriture en attente de [auteur]) : toute requête Prestige lancée dans cette zone
  /// est refusée sans être envoyée si l'utilisateur connecté au moment de l'envoi n'est pas [auteur].
  static Future<T> sousAuteur<T>(String? auteur, Future<T> Function() envoi) =>
      runZoned(envoi, zoneValues: {_cleZone: AuteurAttendu(auteur)});

  /// 5.25.0 — Auteur attendu de la zone courante (null : aucune exigence).
  static AuteurAttendu? get auteurAttendu {
    final a = Zone.current[_cleZone];
    return a is AuteurAttendu ? a : null;
  }

  /// 5.27.0 — Extra (local) de la lecture du compte pendant la relecture : elle seule part sans attendre.
  static const cleRelecture = 'relecture_compte';

  /// 5.27.0 — Attente maximale de la fin d'une relecture du compte (même valeur que le délai de réponse du client de la
  /// session, lib/api/dio_client.dart).
  static Duration delaiRelecture = const Duration(seconds: 10);

  static Completer<bool>? _relecture;

  /// 5.27.0 — Une relecture du compte est en cours (identifiant vide un court instant).
  static bool get relectureEnCours => _relecture != null;

  /// 5.27.0 — Début de la relecture du compte ; [terminerRelecture] doit suivre (réussie ou non).
  static void commencerRelecture() {
    _relecture ??= Completer<bool>();
  }

  /// 5.27.0 — Fin de la relecture : [reussie] (compte relu, identifiant posé) ou non (session fermée).
  static void terminerRelecture(bool reussie) {
    final c = _relecture;
    _relecture = null;
    if (c != null && !c.isCompleted) c.complete(reussie);
  }

  /// 5.27.0 — Attend la fin de la relecture en cours : true si aucune relecture, ou relecture réussie ; false si elle a
  /// échoué ou dépasse [delaiRelecture].
  static Future<bool> attendreRelecture() async {
    final c = _relecture;
    if (c == null) return true;
    try {
      return await c.future.timeout(delaiRelecture, onTimeout: () => false);
    } catch (_) {
      return false;
    }
  }
}

/// 5.27.0 — Requête refusée sur le téléphone : lancée pendant la relecture du compte, et la relecture a échoué ou a
/// dépassé le délai. Rien n'est envoyé (jamais d'identifiant vide).
class RelectureCompte implements Exception {
  const RelectureCompte();
  @override
  String toString() => 'RelectureCompte';
}

/// 5.25.0 — Auteur (identifiant local) d'une écriture en attente ; [id] null : saisie sans utilisateur connecté.
class AuteurAttendu {
  const AuteurAttendu(this.id);
  final String? id;
}

/// 5.25.0 — Requête refusée sur le téléphone : l'utilisateur connecté n'est pas l'auteur de l'écriture. Rien n'est
/// envoyé. Le message ne contient aucun identifiant.
class AutreUtilisateur implements Exception {
  const AutreUtilisateur();
  static const message = 'Saisie par un autre utilisateur : non envoyée';
  @override
  String toString() => 'AutreUtilisateur';
}

/// Corps JSON d'une réponse (texte ou objet), null s'il n'est pas un objet.
Map<String, dynamic>? corpsJson(Object? corps) {
  Object? j = corps;
  if (j is String) {
    final t = j.trim();
    if (!t.startsWith('{')) return null;
    try {
      j = jsonDecode(t);
    } catch (_) {
      return null;
    }
  }
  return j is Map ? Map<String, dynamic>.from(j) : null;
}

bool _vrai(Object? v) => v == true || v == 'true';

/// Message d'un refus de droit (HTTP 403 `{interdit:true, msg}`), null sinon (autre 403, 401…).
String? refusDeDroit(int? statut, Object? corps) {
  if (statut != 403) return null;
  final j = corpsJson(corps);
  if (j == null || !_vrai(j['interdit'])) return null;
  final m = '${j['msg'] ?? j['message'] ?? ''}'.trim();
  return m.isEmpty ? 'Action non autorisée pour ce compte : demandez le droit à l\'administrateur de Prestige.' : m;
}

/// Message d'une session qui a changé de compte (HTTP 409 `{sessionChangee:true, msg}`), null sinon.
String? sessionChangeeDe(int? statut, Object? corps) {
  if (statut != 409) return null;
  final j = corpsJson(corps);
  if (j == null || !_vrai(j['sessionChangee'])) return null;
  final m = '${j['msg'] ?? j['message'] ?? ''}'.trim();
  return m.isEmpty ? SessionChangee.messageParDefaut : m;
}

/// Prévient l'application d'un 409 `sessionChangee` (une seule fois par rafale de requêtes refusées).
class SessionChangee {
  SessionChangee();

  static SessionChangee instance = SessionChangee();

  static const messageParDefaut = 'Un autre compte s\'est connecté sur cet appareil. Rien n\'a été enregistré.';

  /// Branché par l'application (lib/connexion/changement_utilisateur.dart).
  Future<void> Function(String message) traiter = (_) async {};

  /// Diagnostic (tests) : 409 reçus, traitements lancés.
  int recus = 0;
  int traitements = 0;

  Future<void>? _enCours;

  void signaler(String message) {
    recus++;
    if (_enCours != null) return;
    traitements++;
    _enCours = Future(() => traiter(message)).catchError((_) {}).whenComplete(() => _enCours = null);
  }

  /// Tests : attendre la fin du traitement en cours.
  Future<void> attendre() => _enCours ?? Future.value();
}

/// Routes où l'en-tête n'a pas de sens (connexion : le compte va changer).
bool _sansEntete(String chemin) {
  var p = chemin;
  final q = p.indexOf('?');
  if (q >= 0) p = p.substring(0, q);
  return p.endsWith('/user/auth') || p.endsWith('/user/auth-badge');
}

/// À ajouter à CHAQUE client Dio qui parle au serveur Prestige.
class IntercepteurUtilisateur extends Interceptor {
  IntercepteurUtilisateur({String? Function()? utilisateur, SessionChangee Function()? session})
      : _utilisateur = utilisateur ?? (() => UtilisateurSession.id),
        _session = session ?? (() => SessionChangee.instance);

  final String? Function() _utilisateur;
  final SessionChangee Function() _session;

  /// Ajoute l'intercepteur s'il n'y est pas déjà.
  static Dio brancher(Dio d) {
    if (!d.interceptors.any((i) => i is IntercepteurUtilisateur)) d.interceptors.add(IntercepteurUtilisateur());
    return d;
  }

  @override
  Future<void> onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    // 5.27.0 : relecture du compte en cours (identifiant vide) : attendre sa fin ; échec ou délai : rien n'est envoyé.
    if (UtilisateurSession.relectureEnCours &&
        options.extra[UtilisateurSession.cleRelecture] != true &&
        !_sansEntete(options.uri.path) &&
        !routeSansSession(options.uri.path)) {
      if (!await UtilisateurSession.attendreRelecture()) {
        return handler.reject(DioException(requestOptions: options, type: DioExceptionType.cancel, error: const RelectureCompte()));
      }
    }
    final id = _utilisateur();
    // 5.25.0 : écriture en attente d'un autre utilisateur (ou d'une session fermée) : jamais envoyée.
    final attendu = UtilisateurSession.auteurAttendu;
    if (attendu != null && attendu.id != id) {
      return handler.reject(DioException(requestOptions: options, type: DioExceptionType.cancel, error: const AutreUtilisateur()));
    }
    options.extra[UtilisateurSession.cleOrigine] = id;
    if (id != null && id.isNotEmpty && !_sansEntete(options.uri.path)) {
      options.headers[UtilisateurSession.entete] = id;
    } else {
      options.headers.remove(UtilisateurSession.entete);
    }
    handler.next(options);
  }

  @override
  void onResponse(Response<dynamic> response, ResponseInterceptorHandler handler) {
    final m = sessionChangeeDe(response.statusCode, response.data);
    if (m != null) _session().signaler(m);
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final m = sessionChangeeDe(err.response?.statusCode, err.response?.data);
    if (m != null) _session().signaler(m);
    handler.next(err);
  }
}
