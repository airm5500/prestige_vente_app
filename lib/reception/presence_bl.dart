// lib/reception/presence_bl.dart
// 5.17.0 — Pointage BL : un même BL n'est pas ouvert sur deux terminaux en même temps (demande du pharmacien).
//
// Ce que le serveur offre déjà (ReceptionMobileRessource / ReceptionMobileService, D16, table t_reception_session :
// clé BL + utilisateur + appareil) :
//   POST v1/reception/{blId}/presence {appareil, detailId?, numLot?} : enregistre / rafraîchit le signal (dernier_signal
//     = maintenant ; `depuis` repart à maintenant si le signal précédent a plus de 120 s) ; 404 JSON « Ce BL n'existe
//     pas. » pour un BL inconnu ; la réponse {verrou, verrouPar?, msg?} parle du verrou d'une ligne + lot, pas du BL :
//     elle n'est pas lue ici ;
//   GET v1/reception/{blId}/presence → data: [{utilisateurId, utilisateur, appareil, produitEnCours, detailId, numLot,
//     depuis}], signaux de moins de 120 s seulement.
//   Pas de route de libération (un terminal qui quitte le BL disparaît 120 s après son dernier signal).
//
// Règle de l'application (exclusion « douce », en attendant la demande 88 : réservation atomique côté serveur) :
//  - ouverture d'un BL à pointer : POST puis GET ; si un AUTRE appareil (autre couple utilisateur + appareil, le même
//    utilisateur sur un autre terminal compte) a un `depuis` antérieur au mien (égalité : départage par
//    utilisateurId + appareil, le plus petit l'emporte), l'ouverture est refusée : aucune saisie possible,
//    « Réessayer » et « Retour ». Les entrées de MON appareil avec un autre utilisateur sont d'anciennes sessions de ce
//    même appareil (une seule session à la fois) : elles ne comptent pas ;
//  - BL ouvert : signal (POST + GET) toutes les 20 s avec la ligne en cours (detailId), suspendu en arrière-plan,
//    repris au retour avec revérification ; un autre terminal plus ancien qui apparaît (course, coupure) : lecture
//    seule, les quantités déjà enregistrées restent ;
//  - hors ligne, serveur sans ces routes (404 de route), BL inconnu du serveur, erreur réseau : le pointage n'est pas
//    bloqué (comme avant), avis discret « Vérification des autres terminaux impossible » (404 : plus redemandé pour ce
//    BL ; réseau, 5xx : nouvel essai au signal suivant, puis lecture seule si un autre terminal a pris le BL entre-temps) ; session absente (401) :
//    traitement de session existant (IntercepteurSession), rien de plus ici.
// 5.22.0 (demande 88, contrat du serveur du 22/12/2026, migration V9.0.0) — réservation du BL par le serveur, SEULEMENT si
// GET v1/reception/parametres annonce `reservationBl: true` (ControleBlServeur.reservationBl) :
//   POST v1/reception/{blId}/reservation {appareil, detailId?} à l'ouverture puis toutes les 20 s : 200 {detenteur:true,
//     depuis} : saisie possible ; 409 {code:"BL_OCCUPE", utilisateurId, utilisateur, appareil, nomAppareil (null : sans
//     nom), depuis, msg} : refus à l'ouverture, lecture seule ensuite (le `msg` du serveur est affiché tel quel) ;
//     404 BL_INCONNU : comme avant ; 404 de route / 405 / 501 malgré l'annonce : retour à la règle 5.17 pour ce BL ;
//     400, 5xx, réseau : avis discret, nouvel essai au signal suivant ; un refus n'enregistre aucun signal : le terminal
//     refusé ne signale plus (« Réessayer ») ;
//   DELETE v1/reception/{blId}/presence?appareil=… (jamais de corps : Payara refuse en 400 tout DELETE qui en porte un)
//     en quittant l'écran du BL, si ce terminal a tenu la réservation ; 401 sans reconnexion ; échec : l'expiration du
//     serveur (120 s) prend le relais ;
//   pas de GET …/presence ni de v1/appareil/nom dans ce mode (le 409 porte le détenteur et le nom de son appareil) ;
//   pas de « Reprendre » (88.5 non retenue par le serveur).
// Sans l'annonce (serveur actuel des officines) : règle 5.17 ci-dessus, mêmes requêtes qu'en 5.21.
// Identifiant de l'appareil : l'empreinte de l'appareil (64 hexadécimaux, SHA-256 d'ANDROID_ID + paquet, calculée par
// le code natif ; celle de X-Appareil de la messagerie, de la synchro des terminaux et de v1/appareil/nom), à défaut
// l'identifiant du journal du terminal (T-XXXXXX, tiré une fois). Aucune donnée personnelle. Rien n'est journalisé :
// ni nom d'utilisateur, ni identifiant d'appareil.
// 5.24.0 (demande 90 : le serveur libère, sur DELETE …/presence?appareil=…, la réservation de l'UTILISATEUR CONNECTÉ sur
// cet appareil) — libération sous la bonne session au changement d'utilisateur :
//  - déconnexion et connexion d'un autre compte (AuthProvider.logout / login) : AVANT de fermer ou remplacer la session,
//    [GardePresenceBl.libererAvantFermetureSession] arrête le signal de chaque BL ouvert et, si ce terminal détient la
//    réservation, envoie le DELETE sous la session encore ouverte et attend sa réponse au plus
//    [delaiLiberationChangementSession] (requête annulée au-delà) ; une demande de réservation encore en vol est
//    attendue dans le même délai ;
//  - sans réponse dans ce délai (erreur, délai dépassé) : rien n'est renvoyé, ni sous cette session ni sous la suivante ;
//    la réservation expire seule (120 s) ;
//  - session déjà fermée (expiration sans reconnexion, 409 sessionChangee, 401 reçu par la garde) :
//    [GardePresenceBl.fermerSansLiberer], aucun DELETE ;
//  - l'écran qui se ferme ensuite n'envoie plus rien (garde fermée) ; et, en toute circonstance, aucun DELETE ne part si
//    l'utilisateur de la session au moment de l'envoi n'est pas celui qui a obtenu la réservation (comparaison locale :
//    l'identifiant n'est jamais ajouté aux requêtes de présence ni journalisé).
// Serveur sans réservation (règle 5.17) : aucun DELETE, comme avant ; seul le signal s'arrête au début de la fermeture
// de session au lieu de la fermeture de l'écran.
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/api/session_expiree.dart';
import 'package:prestige_vente_app/api/utilisateur_session.dart';
import 'package:prestige_vente_app/horsligne/horsligne.dart';
import 'package:prestige_vente_app/horsligne/journal/journal_terminal.dart';
import 'package:prestige_vente_app/reception/controle_bl_serveur.dart';
import 'package:prestige_vente_app/services/fingerprint_service.dart';

/// Durée de vie d'un signal côté serveur (au-delà, le terminal n'est plus compté).
const Duration dureeVieSignalPresence = Duration(seconds: 120);

/// 5.24.0 (demande 90) : délai maximal de la libération envoyée avant la fermeture de la session (déconnexion,
/// connexion d'un autre compte) ; au-delà, la session est fermée quand même et rien n'est renvoyé.
const Duration delaiLiberationChangementSession = Duration(milliseconds: 2500);

/// Avis discret quand la vérification n'a pas pu se faire.
const String avisPresenceImpossible = 'Vérification des autres terminaux impossible';

/// 5.22.0 : refus du serveur pour une session précédente de CE terminal (autre utilisateur) : explication en plus.
const String texteSessionPrecedentePresence =
    'Il s\'agit d\'une session précédente sur ce terminal : le serveur libère le BL au plus tard 2 minutes après son '
    'dernier signal. Touchez « Réessayer » ensuite.';

// ---------------------------------------------------------------------------
// Modèle et règles (sans réseau)
// ---------------------------------------------------------------------------

/// Un terminal présent sur le BL (entrée de GET v1/reception/{blId}/presence).
@immutable
class PresenceTerminal {
  const PresenceTerminal({
    required this.utilisateurId,
    this.utilisateur = '',
    required this.appareil,
    this.produitEnCours = '',
    this.detailId = '',
    this.numLot = '',
    this.depuis,
  });

  final String utilisateurId;
  final String utilisateur;
  final String appareil;
  final String produitEnCours;
  final String detailId;
  final String numLot;

  /// Début de la présence continue (heure du serveur) ; null : non donnée.
  final DateTime? depuis;

  /// Clé de départage (égalité de `depuis`).
  String get cle => '$utilisateurId|$appareil';

  static String _texte(Object? v) => v == null ? '' : '$v'.trim();

  static PresenceTerminal? lire(Object? o) {
    if (o is! Map) return null;
    final appareil = _texte(o['appareil']);
    if (appareil.isEmpty) return null;
    return PresenceTerminal(
      utilisateurId: _texte(o['utilisateurId']),
      utilisateur: _texte(o['utilisateur']),
      appareil: appareil,
      produitEnCours: _texte(o['produitEnCours']),
      detailId: _texte(o['detailId']),
      numLot: _texte(o['numLot']),
      depuis: lireDepuisPresence(o['depuis']),
    );
  }
}

/// `depuis` du serveur : millisecondes, ISO 8601 ou « AAAA-MM-JJ HH:MM:SS » (heure du serveur) ; null si illisible.
DateTime? lireDepuisPresence(Object? v) {
  if (v == null) return null;
  if (v is num) return DateTime.fromMillisecondsSinceEpoch(v.toInt());
  final t = '$v'.trim();
  if (t.isEmpty) return null;
  final n = int.tryParse(t);
  if (n != null) return DateTime.fromMillisecondsSinceEpoch(n);
  return DateTime.tryParse(t.contains('T') ? t : t.replaceFirst(' ', 'T'));
}

int _comparer(PresenceTerminal a, PresenceTerminal b) {
  final da = a.depuis ?? DateTime.fromMillisecondsSinceEpoch(0);
  final db = b.depuis ?? DateTime.fromMillisecondsSinceEpoch(0);
  final c = da.compareTo(db);
  return c != 0 ? c : a.cle.compareTo(b.cle);
}

/// Terminal qui tient le BL avant moi, ou null si c'est moi (ou personne d'autre).
///
/// [appareil] : identifiant de MON appareil. Les entrées de mon appareil sont les miennes (une seule session à la fois
/// sur un appareil : une entrée d'un autre utilisateur de cet appareil est une ancienne session). Mon entrée absente
/// de la liste (signal pas encore lu) : tout autre terminal présent est plus ancien que moi.
PresenceTerminal? occupantPlusAncien(List<PresenceTerminal> liste, {required String appareil}) {
  final autres = liste.where((p) => p.appareil != appareil).toList()..sort(_comparer);
  if (autres.isEmpty) return null;
  final miennes = liste.where((p) => p.appareil == appareil).toList()..sort(_comparer);
  if (miennes.isEmpty) return autres.first;
  // Ma présence : la plus récente de mon appareil (celle de la session en cours).
  final moi = miennes.last;
  return _comparer(autres.first, moi) < 0 ? autres.first : null;
}

/// Libellé de l'appareil d'un autre terminal : son nom (v1/appareil/nom) s'il est connu ; sinon l'identifiant du
/// journal (T-XXXXXX) tel quel ; sinon les 6 derniers caractères seulement (l'empreinte n'est jamais affichée entière).
String libelleAppareilPresence(String appareil, {String? nom}) {
  final n = (nom ?? '').trim();
  if (n.isNotEmpty) return n;
  final a = appareil.trim();
  if (a.isEmpty) return 'inconnu';
  if (RegExp(r'^T-[0-9A-Z]{6}$').hasMatch(a)) return a;
  return 'terminal …${a.substring(a.length > 6 ? a.length - 6 : 0).toUpperCase()}';
}

String _deuxChiffres(int n) => n.toString().padLeft(2, '0');

/// « Ce BL est déjà ouvert par X sur l'appareil Y depuis HH:MM. »
String messageBlOccupe(PresenceTerminal o, {String? nomAppareil}) {
  final qui = o.utilisateur.trim().isEmpty ? 'un autre utilisateur' : o.utilisateur.trim();
  final d = o.depuis?.toLocal();
  final depuis = d == null ? '' : ' depuis ${_deuxChiffres(d.hour)}:${_deuxChiffres(d.minute)}';
  return 'Ce BL est déjà ouvert par $qui sur l\'appareil ${libelleAppareilPresence(o.appareil, nom: nomAppareil)}$depuis.';
}

// ---------------------------------------------------------------------------
// Client HTTP
// ---------------------------------------------------------------------------

/// Issue d'un appel aux routes de présence.
enum IssuePresence {
  ok,

  /// 404 JSON du serveur : « Ce BL n'existe pas. »
  blInconnu,

  /// Route absente (404 de Payara / HTML, 405, 501) : serveur sans ces routes.
  routeAbsente,

  /// Session absente (401 après le traitement de session existant).
  session,

  /// Réseau, délai, 5xx, réponse illisible.
  erreur,

  /// 5.22.0 (demande 88) : 409 BL_OCCUPE, un autre couple utilisateur + appareil tient la réservation.
  occupe,
}

/// 5.22.0 (demande 88) : réponse de POST v1/reception/{blId}/reservation (ou 409 BL_OCCUPE d'une écriture).
@immutable
class ReponseReservation {
  const ReponseReservation(this.issue, {this.occupant, this.nomAppareil, this.message});

  final IssuePresence issue;

  /// Détenteur de la réservation (409 BL_OCCUPE).
  final PresenceTerminal? occupant;

  /// Nom de l'appareil du détenteur (`nomAppareil`) ; null : sans nom.
  final String? nomAppareil;

  /// `msg` du serveur (409), affiché tel quel ; null : absent.
  final String? message;

  /// 409 BL_OCCUPE lu dans [corps] (réservation ou écriture des quantités) ; null : autre réponse.
  static ReponseReservation? occupeDe(int statut, Object? corps) {
    if (statut != 409) return null;
    final j = corpsJson(corps);
    if (j == null || j['code'] != 'BL_OCCUPE') return null;
    String? texte(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;
    final occupant = PresenceTerminal(
      utilisateurId: texte(j['utilisateurId']) ?? '',
      utilisateur: texte(j['utilisateur']) ?? '',
      appareil: texte(j['appareil']) ?? '',
      depuis: lireDepuisPresence(j['depuis']),
    );
    return ReponseReservation(IssuePresence.occupe, occupant: occupant, nomAppareil: texte(j['nomAppareil']), message: texte(j['msg']));
  }
}

/// Routes de présence d'un BL (remplaçable pour les tests).
abstract class PresenceBlApi {
  Future<IssuePresence> signaler(String blId, {required String appareil, String? detailId, String? numLot});
  Future<({IssuePresence issue, List<PresenceTerminal> presents})> lire(String blId);

  /// Nom d'un appareil (v1/appareil/nom, empreinte de 64 hexadécimaux seulement) ; null : inconnu.
  Future<String?> nomAppareil(String appareil);

  /// 5.22.0 (demande 88) : POST v1/reception/{blId}/reservation (serveur qui annonce `reservationBl`).
  Future<ReponseReservation> reserver(String blId, {required String appareil, String? detailId});

  /// 5.22.0 (demande 88) : DELETE v1/reception/{blId}/presence?appareil=… ; vrai : 200.
  Future<bool> liberer(String blId, {required String appareil});

  /// 5.24.0 (demande 90) : même DELETE, abandonné au bout de [delai] (fermeture de session) ; vrai : 200 dans le délai.
  Future<bool> libererSousDelai(String blId, {required String appareil, required Duration delai});
}

/// Client de la session (cookies, X-Prestige-Utilisateur, session expirée : intercepteurs existants).
class DioPresenceBlApi implements PresenceBlApi {
  DioPresenceBlApi([Dio Function()? dio]) : _dio = dio ?? (() => DioClient.session);
  final Dio Function() _dio;

  static const Duration delai = Duration(seconds: 8);

  static Options get _options => Options(validateStatus: (_) => true, sendTimeout: delai, receiveTimeout: delai);

  static String _chemin(String blId) => '/reception/${Uri.encodeComponent(blId)}/presence';

  /// Issue d'une réponse autre que 200.
  static IssuePresence issueDe(int statut, Object? corps) {
    if (statut == 200) return IssuePresence.ok;
    if (statut == 401) return IssuePresence.session;
    if (statut == 404) {
      // 404 du service (« Ce BL n'existe pas. ») : BL inconnu ; page de Payara, réponse vide ou autre message : route
      // absente. Dans les deux cas, plus rien n'est demandé pour ce BL (le pointage n'est pas bloqué).
      final j = corpsJson(corps);
      final m = j == null ? '' : '${j['msg'] ?? j['message'] ?? ''}';
      return RegExp(r'\bBL\b').hasMatch(m) ? IssuePresence.blInconnu : IssuePresence.routeAbsente;
    }
    if (statut == 405 || statut == 501) return IssuePresence.routeAbsente;
    return IssuePresence.erreur;
  }

  @override
  Future<IssuePresence> signaler(String blId, {required String appareil, String? detailId, String? numLot}) async {
    try {
      final r = await _dio().post<dynamic>(_chemin(blId),
          data: {
            'appareil': appareil,
            if (detailId != null && detailId.isNotEmpty) 'detailId': detailId,
            if (numLot != null && numLot.isNotEmpty) 'numLot': numLot,
          },
          options: _options);
      return issueDe(r.statusCode ?? 0, r.data);
    } catch (_) {
      return IssuePresence.erreur;
    }
  }

  @override
  Future<({IssuePresence issue, List<PresenceTerminal> presents})> lire(String blId) async {
    try {
      final r = await _dio().get<dynamic>(_chemin(blId), options: _options);
      final s = r.statusCode ?? 0;
      if (s != 200) return (issue: issueDe(s, r.data), presents: const <PresenceTerminal>[]);
      final j = corpsJson(r.data);
      final d = j?['data'];
      if (d is! List) return (issue: IssuePresence.erreur, presents: const <PresenceTerminal>[]);
      return (issue: IssuePresence.ok, presents: d.map(PresenceTerminal.lire).whereType<PresenceTerminal>().toList());
    } catch (_) {
      return (issue: IssuePresence.erreur, presents: const <PresenceTerminal>[]);
    }
  }

  static String _cheminReservation(String blId) => '/reception/${Uri.encodeComponent(blId)}/reservation';

  @override
  Future<ReponseReservation> reserver(String blId, {required String appareil, String? detailId}) async {
    try {
      final r = await _dio().post<dynamic>(_cheminReservation(blId),
          data: {'appareil': appareil, if (detailId != null && detailId.isNotEmpty) 'detailId': detailId}, options: _options);
      final s = r.statusCode ?? 0;
      final occupe = ReponseReservation.occupeDe(s, r.data);
      if (occupe != null) return occupe;
      if (s == 200) {
        final j = corpsJson(r.data);
        return ReponseReservation(j != null && j['success'] == true ? IssuePresence.ok : IssuePresence.erreur);
      }
      return ReponseReservation(issueDe(s, r.data));
    } catch (_) {
      return const ReponseReservation(IssuePresence.erreur);
    }
  }

  /// 5.24.0 : annulation de la libération en cours ([libererSousDelai]), lue au départ de la requête.
  CancelToken? _annulation;

  @override
  Future<bool> libererSousDelai(String blId, {required String appareil, required Duration delai}) async {
    final annulation = CancelToken();
    // Délai dépassé : requête annulée (sa réponse tardive n'est plus traitée), jamais renvoyée.
    final minuteur = Timer(delai, () => annulation.cancel());
    _annulation = annulation;
    final f = liberer(blId, appareil: appareil);
    _annulation = null;
    try {
      return await f;
    } finally {
      minuteur.cancel();
    }
  }

  @override
  Future<bool> liberer(String blId, {required String appareil}) async {
    try {
      // Appareil en paramètre d'URL, jamais de corps ; un 401 (déconnexion en cours) ne relance aucune reconnexion.
      final r = await _dio().delete<dynamic>(_chemin(blId),
          queryParameters: {'appareil': appareil},
          cancelToken: _annulation,
          options: Options(
              validateStatus: (_) => true,
              sendTimeout: delai,
              receiveTimeout: delai,
              extra: {IntercepteurSession.cleRejouee: true}));
      return r.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<String?> nomAppareil(String appareil) async {
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(appareil)) return null;
    try {
      final r = await _dio().get<dynamic>('/appareil/nom', queryParameters: {'empreinte': appareil}, options: _options);
      final j = corpsJson(r.data);
      if (r.statusCode != 200 || j == null || j['success'] != true) return null;
      final n = j['nom'];
      return n is String && n.trim().isNotEmpty ? n.trim() : null;
    } catch (_) {
      return null;
    }
  }
}

// ---------------------------------------------------------------------------
// Réglage de l'application
// ---------------------------------------------------------------------------

/// Branchement de la vérification (lib/main.dart). Non branchée (tests d'autres écrans, autres saveurs) : le Pointage
/// BL s'ouvre comme avant, sans requête de plus.
class PresencePointageBl {
  PresencePointageBl._();

  /// Fabrique du client ; null : vérification non branchée.
  static PresenceBlApi Function()? api;

  /// Identifiant stable de cet appareil ; null : inconnu (vérification impossible).
  static Future<String?> Function() appareil = identifiantAppareilPresence;

  /// Intervalle du signal (BL ouvert, premier plan).
  static Duration intervalle = const Duration(seconds: 20);

  /// Hors ligne (mode hors ligne de l'application) : rien n'est demandé au serveur.
  static bool Function() horsLigne = () => HorsLigne.instance.offline;

  /// 5.22.0 (demande 88) : le serveur annonce la réservation du BL (`reservationBl: true`).
  static bool Function() reservation = () => ControleBlServeur.instance.reservationBl;

  /// 5.24.0 (demande 90) : utilisateur de la session (comparaison locale avant tout DELETE ; jamais envoyé par ces
  /// routes ni journalisé).
  static String? Function() utilisateur = () => UtilisateurSession.id;

  /// 5.22.0 : appareil à joindre à l'écriture d'une quantité pointée (`appareil` du corps), null : rien de plus (serveur
  /// sans la réservation, ou vérification non branchée) : corps d'avant.
  static Future<String?> appareilEcriture() async {
    if (api == null || !reservation()) return null;
    try {
      final a = await appareil();
      return a == null || a.isEmpty ? null : a;
    } catch (_) {
      return null;
    }
  }

  @visibleForTesting
  static void reinitialiser() {
    api = null;
    appareil = identifiantAppareilPresence;
    intervalle = const Duration(seconds: 20);
    horsLigne = () => HorsLigne.instance.offline;
    reservation = () => ControleBlServeur.instance.reservationBl;
    utilisateur = () => UtilisateurSession.id;
    _empreinte = null;
  }

  static String? _empreinte;
}

/// Branche la vérification sur le client de la session (Prestige Mobile, lib/main.dart).
void activerPresencePointageBl() {
  PresencePointageBl.api = () => DioPresenceBlApi();
}

/// Empreinte de l'appareil (lue une fois), à défaut identifiant du journal du terminal ; null : aucun.
Future<String?> identifiantAppareilPresence() async {
  var e = PresencePointageBl._empreinte;
  if (e == null) {
    try {
      e = await FingerprintService.empreinteAppareil().timeout(const Duration(seconds: 3), onTimeout: () => null);
    } catch (_) {
      e = null;
    }
    if (e != null && RegExp(r'^[0-9a-f]{64}$').hasMatch(e)) PresencePointageBl._empreinte = e;
  }
  final emp = PresencePointageBl._empreinte;
  if (emp != null) return emp;
  final t = JournalTerminal.instance.terminalId.trim();
  return t.isEmpty || t == 'terminal' ? null : t;
}

// ---------------------------------------------------------------------------
// Garde d'un BL ouvert
// ---------------------------------------------------------------------------

enum EtatPresenceBl {
  /// Première vérification en cours : saisie pas encore possible.
  verification,

  /// Personne d'autre (ou je suis le plus ancien) : saisie possible.
  libre,

  /// Un autre terminal tenait le BL avant moi à l'ouverture : aucune saisie.
  refuse,

  /// Un autre terminal plus ancien est apparu BL ouvert (course) : lecture seule, saisies enregistrées gardées.
  lectureSeule,

  /// Vérification impossible (hors ligne, routes absentes, BL inconnu, réseau) : saisie possible, avis discret.
  indisponible,
}

/// Présence de ce terminal sur un BL ouvert en pointage.
class GardePresenceBl extends ChangeNotifier {
  GardePresenceBl({
    required this.blId,
    required PresenceBlApi api,
    Future<String?> Function()? appareil,
    Duration? intervalle,
    bool Function()? horsLigne,
    bool Function()? reservation,
    Future<void> Function()? capacites,
    String? Function()? utilisateur,
  })  : _api = api,
        _appareil = appareil ?? PresencePointageBl.appareil,
        intervalle = intervalle ?? PresencePointageBl.intervalle,
        _horsLigne = horsLigne ?? PresencePointageBl.horsLigne,
        _reservation = reservation ?? PresencePointageBl.reservation,
        _capacites = capacites,
        _utilisateur = utilisateur ?? PresencePointageBl.utilisateur {
    _ouvertes.add(this);
  }

  /// 5.24.0 : gardes vivantes (écrans de BL ouverts), fermées avant toute fermeture de session.
  static final Set<GardePresenceBl> _ouvertes = {};

  /// 5.24.0 : libération de fermeture de session en cours (une connexion l'attend avant d'ouvrir la suivante).
  static Future<void>? _liberationEnCours;

  /// 5.24.0 (demande 90) — Déconnexion ou connexion d'un autre compte, AVANT de fermer ou remplacer la session :
  /// signal arrêté sur chaque BL ouvert ; si [sessionActive] et que ce terminal détient la réservation, DELETE envoyé
  /// sous la session encore ouverte, réponse attendue au plus [delai] (aucun renvoi ensuite). Attend aussi une
  /// libération déjà en cours (déconnexion suivie aussitôt d'une connexion). Jamais d'exception.
  static Future<void> libererAvantFermetureSession({required bool sessionActive, Duration delai = delaiLiberationChangementSession}) {
    final avant = _liberationEnCours;
    final f = Future.wait<void>([
      if (avant != null) avant,
      for (final g in List.of(_ouvertes)) g._fermerPourSession(envoyer: sessionActive, delai: delai),
    ]).then<void>((_) {}, onError: (Object _) {});
    _liberationEnCours = f;
    unawaited(f.whenComplete(() {
      if (identical(_liberationEnCours, f)) _liberationEnCours = null;
    }));
    return f;
  }

  /// 5.24.0 — Session déjà fermée ou remplacée (expiration sans reconnexion, 409 sessionChangee) : chaque garde est
  /// fermée sans rien envoyer (la réservation expire seule en 120 s).
  static void fermerSansLiberer() {
    for (final g in List.of(_ouvertes)) {
      unawaited(g._fermerPourSession(envoyer: false, delai: Duration.zero));
    }
  }

  /// Tests : gardes encore ouvertes.
  @visibleForTesting
  static int get ouvertes => _ouvertes.length;

  final String blId;
  final PresenceBlApi _api;
  final Future<String?> Function() _appareil;
  final bool Function() _horsLigne;
  final Duration intervalle;

  /// 5.22.0 : le serveur annonce la réservation du BL (relu à chaque vérification, aucune requête).
  final bool Function() _reservation;

  /// 5.22.0 : lecture des capacités (GET v1/reception/parametres) attendue avant la première vérification ; null : rien.
  final Future<void> Function()? _capacites;

  /// 5.24.0 : utilisateur de la session (comparé à celui qui a obtenu la réservation avant tout DELETE).
  final String? Function() _utilisateur;

  /// 5.24.0 : utilisateur de la session au départ de la demande de réservation accordée.
  String? _utilisateurReservation;

  /// 5.24.0 : garde fermée par une fermeture de session : plus aucun DELETE ne part d'elle ensuite.
  bool _fermeeParSession = false;
  bool get fermeeParSession => _fermeeParSession;

  /// 5.24.0 : vérification en cours (demande de réservation en vol), attendue par la fermeture de session.
  Future<void>? _verificationEnCours;

  EtatPresenceBl _etat = EtatPresenceBl.verification;
  EtatPresenceBl get etat => _etat;

  PresenceTerminal? _occupant;

  /// Terminal qui tient le BL (refus, lecture seule).
  PresenceTerminal? get occupant => _occupant;

  final Map<String, String?> _noms = {};

  /// 5.22.0 : `msg` du 409 BL_OCCUPE (affiché tel quel) ; null : message de l'application.
  String? _messageServeur;

  /// 5.22.0 : le refus ou la lecture seule viennent d'un 409 BL_OCCUPE du serveur (et non de la règle 5.17).
  bool _refusServeur = false;

  /// Message du refus / de la lecture seule ; null sinon.
  String? get message {
    final o = _occupant;
    if (o == null || (_etat != EtatPresenceBl.refuse && _etat != EtatPresenceBl.lectureSeule)) return null;
    return _messageServeur ?? messageBlOccupe(o, nomAppareil: _noms[o.appareil]);
  }

  /// 5.22.0 : le détenteur est CE terminal sous un autre utilisateur (session précédente, application arrêtée sans
  /// libérer le BL) : le serveur le compte comme un autre détenteur jusqu'à 120 s après son dernier signal.
  bool get occupantSurCeTerminal {
    final o = _occupant;
    final a = _appareilUtilise;
    return o != null && a != null && _refusServeur && o.appareil.toLowerCase() == a.toLowerCase();
  }

  /// 5.22.0 : la réservation du serveur est utilisée pour ce BL (annonce présente, route répondue).
  bool get modeReservation => _reservation() && !_reservationAbsente;

  /// Diagnostic (tests) : réservations demandées, libérations envoyées.
  int reservations = 0;
  int liberations = 0;

  /// 5.24.0 — Diagnostic (tests) : libérations écartées (session fermée, autre utilisateur, session absente).
  int liberationsEcartees = 0;

  /// Ce terminal a obtenu la réservation (200) et ne l'a pas perdue depuis (409) : libérée en quittant le BL.
  bool _detenteur = false;
  bool get detenteur => _detenteur;
  String? _appareilUtilise;
  bool _reservationAbsente = false;

  /// Aucune saisie possible.
  bool get saisieBloquee =>
      _etat == EtatPresenceBl.verification || _etat == EtatPresenceBl.refuse || _etat == EtatPresenceBl.lectureSeule;

  /// Passage en lecture seule pas encore signalé à l'utilisateur (fenêtre d'avertissement, une fois).
  bool courseASignaler = false;

  /// Ligne en cours de saisie (detailId envoyé avec le signal).
  String? ligneEnCours;

  /// Diagnostic (tests) : signaux envoyés, lectures faites.
  int signaux = 0;
  int lectures = 0;

  Timer? _timer;
  bool _premierPlan = true;
  bool _ferme = false;
  bool _enCours = false;
  bool _routeAbsente = false;
  bool _sessionAbsente = false;

  /// Le signal périodique tourne.
  bool get signalActif => _timer != null;

  /// Ouverture du BL.
  Future<void> ouvrir() => _verifier(ouverture: true);

  /// « Réessayer » (refus ou lecture seule).
  Future<void> reessayer() {
    if (_etat == EtatPresenceBl.refuse) _definir(EtatPresenceBl.verification);
    return _verifier(ouverture: true);
  }

  /// Application au premier plan ou non (cycle de vie) : signal suspendu en arrière-plan, revérifié au retour.
  void premierPlan(bool visible) {
    if (_ferme || visible == _premierPlan) return;
    _premierPlan = visible;
    if (!visible) {
      _arreter();
    } else if (_etat == EtatPresenceBl.libre || _etat == EtatPresenceBl.indisponible) {
      unawaited(_verifier(ouverture: false));
    }
  }

  void _definir(EtatPresenceBl e, {PresenceTerminal? occupant}) {
    _etat = e;
    _occupant = occupant;
    if (!_ferme) notifyListeners();
  }

  void _arreter() {
    _timer?.cancel();
    _timer = null;
  }

  void _planifier() {
    final actif = !_ferme &&
        _premierPlan &&
        !_routeAbsente &&
        !_sessionAbsente &&
        (_etat == EtatPresenceBl.libre || _etat == EtatPresenceBl.indisponible);
    if (!actif) {
      _arreter();
    } else {
      _timer ??= Timer.periodic(intervalle, (_) {
        if (!_enCours) unawaited(_verifier(ouverture: false));
      });
    }
  }

  void _impossible() {
    if (_etat != EtatPresenceBl.lectureSeule && _etat != EtatPresenceBl.refuse) _definir(EtatPresenceBl.indisponible);
  }

  bool _capacitesLues = false;

  Future<void> _verifier({required bool ouverture}) {
    if (_ferme || _enCours) return Future<void>.value();
    final f = _verifierUneFois(ouverture: ouverture);
    _verificationEnCours = f;
    return f;
  }

  Future<void> _verifierUneFois({required bool ouverture}) async {
    _enCours = true;
    try {
      // Jamais de notification pendant l'appel (initState de l'écran) : la suite part au prochain tour.
      await Future<void>.value();
      final c = _capacites;
      if (c != null && !_capacitesLues) {
        _capacitesLues = true;
        try {
          await c();
        } catch (_) {}
        if (_ferme) return;
      }
      await _verification(ouverture: ouverture);
    } finally {
      _enCours = false;
      _verificationEnCours = null;
      _planifier();
    }
  }

  bool _traiterIssue(IssuePresence i) {
    switch (i) {
      case IssuePresence.ok:
        return true;
      case IssuePresence.session:
        // Traitement de session existant (reconnexion ou écran de connexion) : plus de signal.
        _sessionAbsente = true;
        if (_etat == EtatPresenceBl.verification) _definir(EtatPresenceBl.indisponible);
        return false;
      case IssuePresence.routeAbsente:
      case IssuePresence.blInconnu:
        // Réponse définitive (serveur sans ces routes, BL inconnu du serveur) : plus redemandé pour ce BL.
        _routeAbsente = true;
        _impossible();
        return false;
      case IssuePresence.erreur:
      case IssuePresence.occupe:
        _impossible();
        return false;
    }
  }

  Future<void> _verification({required bool ouverture}) async {
    if (_horsLigne() || _routeAbsente) {
      _impossible();
      return;
    }
    String? app;
    try {
      app = await _appareil();
    } catch (_) {
      app = null;
    }
    if (_ferme) return;
    if (app == null || app.isEmpty) {
      _impossible();
      return;
    }
    _sessionAbsente = false;
    _appareilUtilise = app;
    if (modeReservation) {
      await _verificationReservation(app, ouverture: ouverture);
      return;
    }
    _messageServeur = null;
    _refusServeur = false;
    final s = await _api.signaler(blId, appareil: app, detailId: ligneEnCours);
    signaux++;
    if (_ferme || !_traiterIssue(s)) return;
    final l = await _api.lire(blId);
    lectures++;
    if (_ferme || !_traiterIssue(l.issue)) return;
    final o = occupantPlusAncien(l.presents, appareil: app);
    if (o == null) {
      courseASignaler = false;
      _definir(EtatPresenceBl.libre);
      return;
    }
    final avant = _etat;
    if (ouverture && (avant == EtatPresenceBl.verification || avant == EtatPresenceBl.refuse)) {
      _definir(EtatPresenceBl.refuse, occupant: o);
    } else {
      if (avant != EtatPresenceBl.lectureSeule) courseASignaler = true;
      _definir(EtatPresenceBl.lectureSeule, occupant: o);
    }
    unawaited(_resoudreNom(o.appareil));
  }

  /// 5.22.0 (demande 88) : réservation demandée au serveur (ouverture et signal périodique).
  Future<void> _verificationReservation(String app, {required bool ouverture}) async {
    final u = _utilisateur();
    final r = await _api.reserver(blId, appareil: app, detailId: ligneEnCours);
    reservations++;
    if (r.issue == IssuePresence.ok) _utilisateurReservation = u;
    if (_ferme) {
      // 5.24.0 : fermeture de session en cours : c'est elle qui libère (dans son délai), jamais cette garde ensuite.
      if (_fermeeParSession) {
        if (r.issue == IssuePresence.ok) _detenteur = true;
        // Réservation perdue (409) ou session absente (401) : plus rien à rendre ; erreur (réseau, 5xx) : inchangé.
        if (r.issue == IssuePresence.occupe || r.issue == IssuePresence.session) _detenteur = false;
        if (r.issue == IssuePresence.session) _sessionAbsente = true;
        return;
      }
      // Écran quitté pendant la demande : la réservation accordée est rendue aussitôt.
      if (r.issue == IssuePresence.ok) _liberer(app);
      return;
    }
    switch (r.issue) {
      case IssuePresence.ok:
        _detenteur = true;
        _messageServeur = null;
        courseASignaler = false;
        _definir(EtatPresenceBl.libre);
      case IssuePresence.occupe:
        _occupe(r, ouverture: ouverture);
      case IssuePresence.routeAbsente:
        // Annonce présente mais route absente : règle 5.17 pour ce BL.
        _reservationAbsente = true;
        _messageServeur = null;
        await _verification(ouverture: ouverture);
      case IssuePresence.blInconnu:
      case IssuePresence.session:
      case IssuePresence.erreur:
        _traiterIssue(r.issue);
    }
  }

  void _occupe(ReponseReservation r, {required bool ouverture}) {
    final o = r.occupant;
    if (o == null) return;
    _detenteur = false;
    _refusServeur = true;
    _messageServeur = r.message;
    if (r.nomAppareil != null) _noms[o.appareil] = r.nomAppareil;
    final avant = _etat;
    if (ouverture && (avant == EtatPresenceBl.verification || avant == EtatPresenceBl.refuse)) {
      _definir(EtatPresenceBl.refuse, occupant: o);
    } else {
      if (avant != EtatPresenceBl.lectureSeule) courseASignaler = true;
      _definir(EtatPresenceBl.lectureSeule, occupant: o);
    }
  }

  /// 5.22.0 : écriture d'une quantité refusée (409 BL_OCCUPE) : lecture seule, fenêtre d'avertissement une fois.
  void refusEcriture(ReponseReservation r) {
    if (_ferme || r.issue != IssuePresence.occupe) return;
    _occupe(r, ouverture: false);
    _planifier();
  }

  /// 5.24.0 : un DELETE peut partir : garde non fermée par une fermeture de session, session non perdue (401), et
  /// utilisateur de la session = celui qui a obtenu la réservation (jamais sous la session d'un autre compte).
  bool get _liberationPermise => !_fermeeParSession && !_sessionAbsente && _utilisateur() == _utilisateurReservation;

  void _liberer(String app) {
    _detenteur = false;
    if (!_liberationPermise) {
      liberationsEcartees++;
      return;
    }
    liberations++;
    unawaited(_api.liberer(blId, appareil: app));
  }

  /// 5.24.0 (demande 90) : fermeture de session. Signal arrêté, garde fermée (l'écran n'enverra plus rien) ; si
  /// [envoyer] : demande de réservation en vol attendue, puis DELETE sous la session encore ouverte si ce terminal
  /// détient le BL, le tout en [delai] au plus. Rien n'est renvoyé après le délai.
  Future<void> _fermerPourSession({required bool envoyer, required Duration delai}) async {
    if (_fermeeParSession) return;
    final chrono = Stopwatch()..start();
    // Avant toute attente : plus de signal, plus de libération par l'écran ou par une réponse tardive.
    final peutEnvoyer = envoyer && !_sessionAbsente;
    _fermeeParSession = true;
    _ferme = true;
    _arreter();
    if (!peutEnvoyer) {
      if (_detenteur) liberationsEcartees++;
      _detenteur = false;
      return;
    }
    final enVol = _verificationEnCours;
    if (enVol != null) {
      try {
        await enVol.timeout(delai);
      } catch (_) {}
    }
    final app = _appareilUtilise;
    final restant = delai - chrono.elapsed;
    final detenait = _detenteur && app != null;
    _detenteur = false;
    if (!detenait) return;
    // Revérifié juste avant l'envoi : utilisateur de la session inchangé, session non perdue entre-temps.
    if (restant <= Duration.zero || _sessionAbsente || _utilisateur() != _utilisateurReservation) {
      liberationsEcartees++;
      return;
    }
    liberations++;
    try {
      await _api.libererSousDelai(blId, appareil: app, delai: restant).timeout(restant);
    } catch (_) {}
  }

  Future<void> _resoudreNom(String appareil) async {
    if (_noms.containsKey(appareil)) return;
    _noms[appareil] = null;
    final n = await _api.nomAppareil(appareil);
    if (_ferme || n == null) return;
    _noms[appareil] = n;
    notifyListeners();
  }

  @override
  void dispose() {
    _ferme = true;
    _ouvertes.remove(this);
    _arreter();
    // 5.22.0 : BL quitté (Retour, rapport, déconnexion) : la réservation de ce terminal est rendue.
    final app = _appareilUtilise;
    if (_detenteur && app != null) _liberer(app);
    super.dispose();
  }
}
