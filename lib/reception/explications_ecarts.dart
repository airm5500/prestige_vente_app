// lib/reception/explications_ecarts.dart
// 5.19.0 — Pointage BL : « Expliquer l'écart » (demande du pharmacien du 22/12).
//
// Sur une ligne en écart, un motif parmi une liste fermée ([MotifEcart]), le produit confondu (motif « Confusion avec
// un autre produit » : une autre ligne du même BL) et un commentaire court facultatif (200 caractères depuis 5.20.0, « pas de nom de
// patient »). Modifiable et supprimable. Affiché sous la ligne et dans le rapport PDF (colonne « Motif », section
// « Remarques du pointage »).
//
// Stockage :
//  - serveur SANS la demande 89 (cas actuel : aucune route ne garde une explication de ligne de pointage ; la route
//    v1/reception/anomalies de la réception, D13, n'a ni modification, ni suppression, ni ligne de BL) : sur le
//    TERMINAL, chiffré (flutter_secure_storage : Keystore Android), une entrée par ligne, clé = empreinte SHA-256 de
//    serveur + officine + BL + ligne ([cleExplication]) ; effacée après [dureeConservationExplications] (60 jours), au
//    changement de serveur ou d'officine, et dès que le serveur (demande 89) a répondu 200 à son envoi. 5.20.0
//    (réponse du serveur du 22/12) : une explication reste MODIFIABLE et EFFAÇABLE après l'entrée en stock (aucun
//    `pointageClos`) ; un 409 `BL_CLOS` (que le serveur n'enverra pas) garde par prudence l'effacement des copies du BL ;
//    les statuts CLOS / CLOTURE / VALIDE d'un BL (aucun aujourd'hui) aussi ;
//  - serveur AVEC la demande 89 (capacité `explicationsEcarts: true` dans GET v1/reception/parametres, lue par
//    ControleBlServeur) : lecture et écriture sur le serveur ([DioExplicationsEcartsApi]) :
//      GET    v1/reception/{blId}/explications
//      PUT    v1/reception/{blId}/explications/{detailId}  {motif, detailConfonduId?, commentaire, appareil}  + X-Client-Ref
//      DELETE v1/reception/{blId}/explications/{detailId}?appareil=…  (SANS corps : Payara le refuse)  + X-Client-Ref
//    `appareil` (5.20.0) : même identifiant que la présence du pointage BL (5.17.0, identifiantAppareilPresence :
//    empreinte FingerprintService.empreinteAppareil), aussi pour les renvois en attente. Clé `X-Client-Ref` neuve à
//    chaque modification ou suppression, la même à chaque renvoi d'une entrée en attente. 409 `BL_OCCUPE` (BL tenu par
//    un autre terminal, demande 88) : refus affiché « BL ouvert sur un autre terminal », RIEN effacé, l'entrée en
//    attente reste en attente ; autre 409 sans code reconnu : refus sans effacement.
//    hors ligne ou serveur injoignable : enregistrement local en secours (même chiffrement), envoyé ensuite avec la
//    même clé `X-Client-Ref` (idempotente : un nouvel essai ne crée jamais un doublon) ; route absente (404 / 405 /
//    501) : retour au stockage du terminal.
// 5.23.0 — contrat définitif du serveur (23/12, docs/serveur/CONTRAT_SERVEUR_2026-12-23_demande89.md, recette 1410420ca) :
//  - bascule sur le serveur SEULEMENT si GET v1/reception/parametres annonce `explicationsEcartsV2: true` ; le nom de
//    départ `explicationsEcarts` n'active plus rien (le serveur ne l'annonce pas) ; sans V2 : stockage du terminal,
//    appels et écrans de la 5.22 à l'identique ;
//  - GET : `data` liste ; PUT : `data` objet (commentaire RENDU par le serveur, auteur de la session, heure `le` du
//    serveur, affichés sous la ligne et dans le PDF) ; DELETE : 200 même sans explication (donc envoyé pour toute
//    explication affichée, même jamais confirmée) ;
//  - commentaire : plus de troncature locale avec V2 (la saisie reste limitée à 200, compteur) ; 400 COMMENTAIRE :
//    `msg` du serveur affiché ;
//  - refus (`msg` tel quel) : 403, 404 BL_INCONNU / LIGNE_INCONNUE, 400, 409 BL_OCCUPE, 409 CLIENT_REF : rien n'est
//    effacé ; une entrée en attente refusée pour de bon (400, 403, 404, 409 CLIENT_REF) reste sur le terminal, marquée
//    « refusée » avec le message ([ExplicationEcart.refus]), sans renvoi automatique : « Modifier l'explication »
//    (clé neuve) ou « Supprimer » ; 409 BL_OCCUPE : reste en attente ; 401 : traitement de session existant
//    (reconnexion et requête rejouée par l'intercepteur), puis en attente ; 500 / réseau : en attente, renvoyée plus
//    tard avec la MÊME clé. La copie du terminal n'est effacée que sur un 200 (et sur un 409 BL_CLOS explicite,
//    traitement gardé, jamais envoyé) ;
//  - reprise des explications créées sur le terminal avant la bascule (5.19 à 5.22) : à la première ouverture du BL
//    avec V2, lecture du serveur, puis envoi de chacune (une clé neuve par entrée, gardée pour les renvois) ; si le
//    serveur a déjà une explication pour la même ligne, LE SERVEUR FAIT FOI : celle du serveur est gardée et la copie
//    du terminal effacée (aucun écrasement d'une saisie faite ailleurs, peut-être plus récente) ;
//  - clé `X-Client-Ref` : « BLE- » + UUID v4 = 40 caractères (le serveur en accepte 64).
// 5.25.0 — Une explication saisie par un utilisateur ne part jamais sous la session d'un autre utilisateur :
//  - chaque explication gardée sur le terminal porte l'identifiant LOCAL de son auteur ([ExplicationEcart.saisiPar] :
//    UtilisateurSession.id à la saisie ; jamais envoyé au serveur, jamais journalisé ; stocké seulement dans le coffre
//    chiffré du terminal) ;
//  - envoi automatique (ouverture du BL : reprise et envoi des entrées en attente) seulement si l'utilisateur connecté
//    est l'auteur (vérifié ici, puis à l'envoi de la requête : UtilisateurSession.sousAuteur) ; sinon l'entrée reste,
//    non envoyée, affichée « Saisie par un autre utilisateur : non envoyée » ; elle repart quand l'auteur se reconnecte ;
//  - entrée sans auteur (créée par la 5.24 ou avant) : plus jamais envoyée automatiquement ; affichée « Auteur
//    inconnu : non envoyée » ; envoi manuel seulement après la confirmation « Envoyer sous votre nom ? »
//    ([ExplicationsEcarts.adopter]) ; rien n'est effacé sans action.
// Jamais de correction automatique du stock ni de la quantité. Sécurité : le commentaire n'est JAMAIS journalisé (ni
// debugPrint, ni journal du terminal, ni message d'erreur) ; il ne quitte le terminal que vers le serveur de la session.
import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/api/utilisateur_session.dart';
import 'package:prestige_vente_app/horsligne/horsligne.dart';
import 'package:prestige_vente_app/reception/controle_bl_serveur.dart';
import 'package:prestige_vente_app/reception/presence_bl.dart' show PresencePointageBl;
import 'package:uuid/uuid.dart';

/// Longueur maximale du commentaire (caractères).
const int longueurMaxCommentaireEcart = 200; // 5.20.0 : 120 → 200 (décision du pharmacien)

/// Durée de conservation d'une explication sur le terminal.
const Duration dureeConservationExplications = Duration(days: 60);

/// Indication sous le champ du commentaire.
const String indicationCommentaireEcart = 'Facultatif · pas de nom de patient';

/// Motif d'un écart (liste fermée, la même que celle proposée au serveur, demande 89).
enum MotifEcart {
  confusion('CONFUSION', 'Confusion avec un autre produit', 'Confusion'),
  erreurVente('ERREUR_VENTE', 'Erreur à la vente', 'Vente'),
  erreurLivraison('ERREUR_LIVRAISON', 'Erreur de livraison / réception', 'Livraison'),
  cassePerime('CASSE_PERIME', 'Casse ou périmé', 'Casse/pér.'),
  autre('AUTRE', 'Autre', 'Autre');

  const MotifEcart(this.code, this.libelle, this.court);

  /// Code échangé avec le serveur et gardé sur le terminal.
  final String code;

  /// Libellé complet (écran, section « Remarques du pointage »).
  final String libelle;

  /// Libellé court (colonne « Motif » du PDF).
  final String court;

  static MotifEcart? deCode(Object? code) {
    final c = '${code ?? ''}'.trim().toUpperCase();
    for (final m in values) {
      if (m.code == c) return m;
    }
    return null;
  }
}

/// 5.23.0 — Commentaire nettoyé SANS limite de longueur (serveur V2 : un commentaire trop long y est refusé en 400
/// COMMENTAIRE, jamais tronqué) : caractères de contrôle et retours à la ligne remplacés par une espace, espaces réduites.
String nettoyerCommentaireEcart(String s) =>
    s.replaceAll(RegExp(r'[\x00-\x1F\x7F\u2028\u2029]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

/// Commentaire nettoyé : caractères de contrôle et retours à la ligne remplacés par une espace, espaces réduites,
/// [longueurMaxCommentaireEcart] caractères au plus.
String normaliserCommentaireEcart(String s) {
  final t = nettoyerCommentaireEcart(s);
  final r = t.runes.toList();
  return r.length <= longueurMaxCommentaireEcart ? t : String.fromCharCodes(r.take(longueurMaxCommentaireEcart)).trim();
}

/// Explication de l'écart d'une ligne du BL.
@immutable
class ExplicationEcart {
  const ExplicationEcart({
    required this.detailId,
    required this.motif,
    this.detailConfonduId,
    this.commentaire = '',
    this.auteur = '',
    required this.le,
    this.clientRef = '',
    this.aEnvoyer = false,
    this.supprimee = false,
    this.refus = '',
    this.reprise = false,
    this.saisiPar,
    this.locale = false,
  });

  /// Ligne du BL (lg_BON_LIVRAISON_DETAIL).
  final String detailId;
  final MotifEcart motif;

  /// Ligne confondue (motif [MotifEcart.confusion]) ; null sinon.
  final String? detailConfonduId;
  final String commentaire;
  final String auteur;
  final DateTime le;

  /// Clé `X-Client-Ref` de la dernière modification (gardée pour un nouvel essai).
  final String clientRef;

  /// Enregistrée sur le terminal seulement, à envoyer au serveur quand il a la demande 89.
  final bool aEnvoyer;

  /// Suppression à envoyer au serveur (entrée locale « pierre tombale »).
  final bool supprimee;

  /// 5.23.0 — Entrée en attente refusée pour de bon par le serveur V2 (400, 403, 404, 409 CLIENT_REF) : message du
  /// serveur ; gardée sur le terminal (jamais effacée sans un 200), plus renvoyée automatiquement. Vide sinon.
  final String refus;

  /// 5.23.0 — Explication créée sur le terminal avant la bascule (5.19 à 5.22), en cours de reprise par le serveur V2 :
  /// jamais envoyée si le serveur a déjà une explication pour la même ligne (le serveur fait foi).
  final bool reprise;

  /// 5.25.0 — Auteur LOCAL de l'entrée gardée sur le terminal (UtilisateurSession.id à la saisie ; '' : saisie sans
  /// utilisateur connecté) ; null : entrée sans auteur (5.24 ou avant) ou explication lue sur le serveur. Jamais envoyé
  /// au serveur, jamais journalisé, hors de [==] (comparaison des explications affichées).
  final String? saisiPar;

  /// 5.25.0 — Entrée lue dans le coffre du terminal (et non sur le serveur). Non gardée, hors de [==].
  final bool locale;

  ExplicationEcart copie({bool? aEnvoyer, bool? supprimee, String? clientRef, DateTime? le, String? refus, bool? reprise, String? saisiPar}) => ExplicationEcart(
        detailId: detailId,
        motif: motif,
        detailConfonduId: detailConfonduId,
        commentaire: commentaire,
        auteur: auteur,
        le: le ?? this.le,
        clientRef: clientRef ?? this.clientRef,
        aEnvoyer: aEnvoyer ?? this.aEnvoyer,
        supprimee: supprimee ?? this.supprimee,
        refus: refus ?? this.refus,
        reprise: reprise ?? this.reprise,
        saisiPar: saisiPar ?? this.saisiPar,
        locale: locale,
      );

  Map<String, dynamic> versJson() => {
        'detailId': detailId,
        'motif': motif.code,
        if (detailConfonduId != null) 'detailConfonduId': detailConfonduId,
        'commentaire': commentaire,
        'auteur': auteur,
        'le': le.toUtc().toIso8601String(),
        if (clientRef.isNotEmpty) 'clientRef': clientRef,
        if (aEnvoyer) 'aEnvoyer': true,
        if (supprimee) 'supprimee': true,
        if (refus.isNotEmpty) 'refus': refus,
        if (reprise) 'reprise': true,
        if (saisiPar != null) 'saisiPar': saisiPar,
      };

  /// Lecture (terminal ou serveur) ; null si illisible (motif inconnu, ligne absente). 5.23.0 : [serveur] : réponse
  /// du serveur V2, commentaire RENDU par lui gardé tel quel (aucun nettoyage ni troncature locale) ; terminal :
  /// nettoyé sans troncature (les entrées des versions précédentes ont été tronquées à l'écriture).
  static ExplicationEcart? lire(Object? o, {bool serveur = false}) {
    if (o is! Map) return null;
    final id = '${o['detailId'] ?? ''}'.trim();
    final motif = MotifEcart.deCode(o['motif']);
    if (id.isEmpty || motif == null) return null;
    final confondu = '${o['detailConfonduId'] ?? ''}'.trim();
    final le = DateTime.tryParse('${o['le'] ?? o['date'] ?? ''}'.trim())?.toLocal() ?? DateTime.fromMillisecondsSinceEpoch(0);
    return ExplicationEcart(
      detailId: id,
      motif: motif,
      detailConfonduId: motif == MotifEcart.confusion && confondu.isNotEmpty ? confondu : null,
      commentaire: serveur
          ? (o['commentaire'] is String ? o['commentaire'] as String : '')
          : nettoyerCommentaireEcart('${o['commentaire'] ?? ''}'),
      auteur: '${o['auteur'] ?? ''}'.trim(),
      le: le,
      clientRef: '${o['clientRef'] ?? ''}'.trim(),
      aEnvoyer: o['aEnvoyer'] == true,
      supprimee: o['supprimee'] == true,
      refus: serveur ? '' : '${o['refus'] ?? ''}'.trim(),
      reprise: !serveur && o['reprise'] == true,
      saisiPar: !serveur && o['saisiPar'] is String ? o['saisiPar'] as String : null,
      locale: !serveur,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ExplicationEcart &&
      other.detailId == detailId &&
      other.motif == motif &&
      other.detailConfonduId == detailConfonduId &&
      other.commentaire == commentaire &&
      other.auteur == auteur &&
      other.le == le &&
      other.aEnvoyer == aEnvoyer &&
      other.supprimee == supprimee &&
      other.refus == refus &&
      other.reprise == reprise;

  @override
  int get hashCode => Object.hash(detailId, motif, detailConfonduId, commentaire, auteur, le, aEnvoyer, supprimee, refus, reprise);

  /// Jamais le commentaire, l'auteur (ni [saisiPar]) ni le message de refus (sécurité : rien de saisi ne part dans un journal).
  @override
  String toString() =>
      'ExplicationEcart($detailId, ${motif.code}${aEnvoyer ? ', à envoyer' : ''}${supprimee ? ', supprimée' : ''}${refus.isNotEmpty ? ', refusée' : ''})';
}

/// Nouvelle clé `X-Client-Ref` d'une écriture d'explication : « BLE- » + UUID v4, 40 caractères (5.23.0 : le serveur
/// en accepte [longueurMaxCleExplication]).
String nouvelleCleExplication() => 'BLE-${const Uuid().v4()}';

/// 5.23.0 — Longueur maximale d'une clé `X-Client-Ref` acceptée par le serveur (400 CLIENT_REF au-delà).
const int longueurMaxCleExplication = 64;

// ---------------------------------------------------------------------------
// Stockage chiffré du terminal
// ---------------------------------------------------------------------------

/// Préfixe des entrées du stockage sécurisé.
const String prefixeExplications = 'pointage_bl_explication_v1.';

String _h(String s) => sha256.convert(utf8.encode(s)).toString();

/// 5.27.0 — Empreinte SHA-256 (hexadécimal) utilisée dans les clés du coffre (aucun identifiant lisible dans une clé).
String empreinteCoffre(String s) => _h(s);

/// Préfixe des entrées d'un BL : empreinte de serveur + officine + BL.
String prefixeExplicationsBl(String serveur, String officine, String blId) => '$prefixeExplications${_h('$serveur|$officine|$blId').substring(0, 32)}.';

/// Clé d'une explication : serveur + officine + BL + ligne (empreintes : aucun identifiant lisible dans la clé).
String cleExplication(String serveur, String officine, String blId, String detailId) =>
    '${prefixeExplicationsBl(serveur, officine, blId)}${_h(detailId).substring(0, 32)}';

/// Stockage sûr (remplaçable dans les tests).
abstract class CoffreExplications {
  Future<Map<String, String>> toutLire();
  Future<void> ecrire(String cle, String valeur);
  Future<void> effacer(String cle);
}

/// flutter_secure_storage (Keystore Android, exclu des sauvegardes comme les identifiants).
/// 5.27.0 : [prefixe] : entrées lues par ce coffre (explications par défaut ; quantités non enregistrées :
/// lib/providers/quantites_gardees.dart, même stockage chiffré, autre préfixe).
class CoffreExplicationsSecurise implements CoffreExplications {
  const CoffreExplicationsSecurise([this._s = stockageParDefaut, this.prefixe = prefixeExplications]);
  final FlutterSecureStorage _s;

  /// Stockage chiffré des explications (et, 5.27.0, des quantités non enregistrées).
  static const FlutterSecureStorage stockageParDefaut = FlutterSecureStorage(aOptions: AndroidOptions(encryptedSharedPreferences: true));

  /// Préfixe des clés lues par [toutLire].
  final String prefixe;

  @override
  Future<Map<String, String>> toutLire() async {
    final t = await _s.readAll();
    return {for (final e in t.entries) if (e.key.startsWith(prefixe)) e.key: e.value};
  }

  @override
  Future<void> ecrire(String cle, String valeur) => _s.write(key: cle, value: valeur);
  @override
  Future<void> effacer(String cle) => _s.delete(key: cle);
}

/// Coffre en mémoire (tests, ou stockage sûr indisponible).
class CoffreExplicationsMemoire implements CoffreExplications {
  final Map<String, String> entrees = {};
  @override
  Future<Map<String, String>> toutLire() async => Map.of(entrees);
  @override
  Future<void> ecrire(String cle, String valeur) async => entrees[cle] = valeur;
  @override
  Future<void> effacer(String cle) async => entrees.remove(cle);
}

// ---------------------------------------------------------------------------
// Client du serveur (demande 89)
// ---------------------------------------------------------------------------

/// Issue d'un appel aux routes de la demande 89.
enum IssueExplication {
  ok,

  /// Route absente (404 sans JSON du service, 405, 501) : serveur sans la demande 89.
  routeAbsente,

  /// 409 `BL_CLOS` : le BL est clos, plus d'explication possible (le serveur dit qu'il ne l'enverra jamais).
  blClos,

  /// 5.20.0 — 409 `BL_OCCUPE` : BL tenu par un autre terminal (demande 88) ; rien n'est effacé.
  blOccupe,

  /// 5.20.0 — 409 sans code reconnu : refus, rien n'est effacé.
  conflit,

  /// 5.23.0 — 409 `CLIENT_REF` : clé déjà utilisée pour un autre BL, une autre ligne ou une autre opération ; refus,
  /// rien n'est effacé (une entrée en attente avec cette clé est marquée refusée : la même clé échouerait toujours).
  cleClient,

  /// 403 : droit manquant (mêmes droits que le pointage).
  interdit,

  /// 400 : refus de la saisie (motif, ligne, commentaire, JSON, clé trop longue) ; 404 du service (BL_INCONNU,
  /// LIGNE_INCONNUE).
  refusee,

  /// 401 : session absente (traitement de session existant).
  session,

  /// Réseau, délai, 5xx (500 ECHEC : rien enregistré), réponse illisible : nouvel essai plus tard, même clé.
  erreur,
}

typedef ReponseExplications = ({IssueExplication issue, List<ExplicationEcart> explications, String? message});

/// Routes de la demande 89 (remplaçables pour les tests).
abstract class ExplicationsEcartsApi {
  Future<ReponseExplications> lire(String blId);
  /// [appareil] (5.20.0) : identifiant du terminal, dans le corps.
  Future<ReponseExplications> ecrire(String blId, ExplicationEcart e, {required String clientRef, String? appareil});

  /// [appareil] (5.20.0) : identifiant du terminal, en paramètre d'URL ; jamais de corps.
  Future<ReponseExplications> supprimer(String blId, String detailId, {required String clientRef, String? appareil});
}

/// 5.20.0 — message d'un 409 `BL_OCCUPE` (utilisateur et appareil du détenteur s'ils sont donnés).
String messageBlOccupe(Object? corps) {
  final j = corpsJson(corps);
  String t(Object? v) => v == null || '$v' == 'null' ? '' : '$v'.trim();
  final qui = t(j?['utilisateur']);
  final ou = t(j?['nomAppareil']).isNotEmpty ? t(j?['nomAppareil']) : '';
  final detail = [if (qui.isNotEmpty) qui, if (ou.isNotEmpty) 'appareil $ou'].join(', ');
  return 'BL ouvert sur un autre terminal${detail.isEmpty ? '' : ' ($detail)'} : explication non enregistrée.';
}

/// Client de la session (cookies, X-Prestige-Utilisateur, session expirée : intercepteurs existants).
class DioExplicationsEcartsApi implements ExplicationsEcartsApi {
  DioExplicationsEcartsApi([Dio Function()? dio]) : _dio = dio ?? (() => DioClient.session);
  final Dio Function() _dio;

  static const Duration delai = Duration(seconds: 8);

  static Options _options([String? clientRef]) => Options(
      validateStatus: (_) => true,
      sendTimeout: delai,
      receiveTimeout: delai,
      headers: {if (clientRef != null) 'X-Client-Ref': clientRef});

  static String chemin(String blId, [String? detailId]) =>
      '/reception/${Uri.encodeComponent(blId)}/explications${detailId == null ? '' : '/${Uri.encodeComponent(detailId)}'}';

  /// Issue d'une réponse (statut + corps).
  static IssueExplication issueDe(int statut, Object? corps) {
    final j = corpsJson(corps);
    if (statut == 200 || statut == 201 || statut == 204) return j != null && j['success'] == false ? IssueExplication.erreur : IssueExplication.ok;
    if (statut == 401) return IssueExplication.session;
    if (statut == 403) return IssueExplication.interdit;
    if (statut == 409) {
      final code = '${j?['code'] ?? ''}'.trim().toUpperCase();
      if (code == 'BL_CLOS') return IssueExplication.blClos;
      if (code == 'BL_OCCUPE') return IssueExplication.blOccupe;
      if (code == 'CLIENT_REF') return IssueExplication.cleClient;
      return IssueExplication.conflit;
    }
    if (statut == 400) return IssueExplication.refusee;
    if (statut == 404) {
      // 5.23.0 : codes du contrat définitif.
      final code = '${j?['code'] ?? ''}'.trim().toUpperCase();
      if (code == 'BL_INCONNU' || code == 'LIGNE_INCONNUE') return IssueExplication.refusee;
      // 404 du service (« Ce BL n'existe pas. », ligne inconnue) : refus ; page de Payara, réponse vide ou autre
      // message : route absente (serveur sans la demande 89).
      final m = j == null ? '' : '${j['code'] ?? ''} ${j['msg'] ?? j['message'] ?? ''}';
      return RegExp(r'\bBL\b|ligne|LIGNE|INCONNU').hasMatch(m) ? IssueExplication.refusee : IssueExplication.routeAbsente;
    }
    if (statut == 405 || statut == 501) return IssueExplication.routeAbsente;
    return IssueExplication.erreur;
  }

  static String? _message(Object? corps) {
    final j = corpsJson(corps);
    final m = j == null ? '' : '${j['msg'] ?? j['message'] ?? j['errors'] ?? ''}'.trim();
    return m.isEmpty ? null : m;
  }

  static List<ExplicationEcart> _liste(Object? corps) {
    final j = corpsJson(corps);
    final d = j?['data'];
    if (d is List) return d.map((o) => ExplicationEcart.lire(o, serveur: true)).whereType<ExplicationEcart>().toList();
    if (d is Map) return [if (ExplicationEcart.lire(d, serveur: true) case final e?) e];
    return const [];
  }

  Future<ReponseExplications> _appel(Future<Response<dynamic>> Function() f, {bool lecture = false}) async {
    try {
      final r = await f();
      final s = r.statusCode ?? 0;
      final issue = issueDe(s, r.data);
      if (lecture && issue == IssueExplication.ok && corpsJson(r.data)?['data'] is! List) {
        return (issue: IssueExplication.erreur, explications: const <ExplicationEcart>[], message: null);
      }
      // 5.23.0 : `msg` du serveur affiché tel quel (BL_OCCUPE compris) ; sans `msg` : message de la 5.20.
      final message = _message(r.data) ?? (issue == IssueExplication.blOccupe ? messageBlOccupe(r.data) : null);
      return (issue: issue, explications: issue == IssueExplication.ok ? _liste(r.data) : const <ExplicationEcart>[], message: message);
    } catch (_) {
      return (issue: IssueExplication.erreur, explications: const <ExplicationEcart>[], message: null);
    }
  }

  @override
  Future<ReponseExplications> lire(String blId) => _appel(() => _dio().get<dynamic>(chemin(blId), options: _options()), lecture: true);

  @override
  Future<ReponseExplications> ecrire(String blId, ExplicationEcart e, {required String clientRef, String? appareil}) => _appel(() => _dio().put<dynamic>(
      chemin(blId, e.detailId),
      data: {
        'motif': e.motif.code,
        if (e.detailConfonduId != null) 'detailConfonduId': e.detailConfonduId,
        'commentaire': e.commentaire,
        if (appareil != null && appareil.isNotEmpty) 'appareil': appareil,
      },
      options: _options(clientRef)));

  /// DELETE sans corps (Payara refuse un DELETE avec corps : 400) ; l'appareil part en paramètre d'URL.
  @override
  Future<ReponseExplications> supprimer(String blId, String detailId, {required String clientRef, String? appareil}) => _appel(() => _dio().delete<dynamic>(
      chemin(blId, detailId),
      queryParameters: {if (appareil != null && appareil.isNotEmpty) 'appareil': appareil},
      options: _options(clientRef)));
}

// ---------------------------------------------------------------------------
// Service : serveur (demande 89) ou terminal
// ---------------------------------------------------------------------------

/// Serveur et officine de la session : partie de la clé du stockage.
typedef ContexteExplications = ({String serveur, String officine});

/// Issue d'une écriture vue par l'écran.
enum IssueEnregistrement {
  /// Enregistrée sur le serveur (demande 89).
  serveur,

  /// Enregistrée sur ce terminal (serveur sans la demande 89).
  terminal,

  /// Enregistrée sur ce terminal en attendant le serveur (hors ligne, réseau) : envoyée plus tard.
  enAttente,

  /// Refusée (BL clos, BL ouvert sur un autre terminal, droit manquant, saisie refusée) : rien n'est gardé.
  refusee,
}

typedef ResultatExplication = ({IssueEnregistrement issue, ExplicationEcart? explication, String? message});

/// 5.25.0 — Pourquoi une explication gardée sur le terminal n'est pas envoyée automatiquement.
enum BlocageExplication {
  /// Rien ne la retient (envoyée par les règles d'avant, ou rien à envoyer).
  aucun,

  /// Saisie par un autre utilisateur que celui connecté : gardée, repart quand l'auteur se reconnecte.
  autreUtilisateur,

  /// Entrée sans auteur (5.24 ou avant) : envoi manuel seulement, après confirmation.
  auteurInconnu;

  /// Texte affiché sous la ligne (jamais de nom).
  String get texte => switch (this) {
        aucun => '',
        autreUtilisateur => 'Saisie par un autre utilisateur : non envoyée',
        auteurInconnu => 'Auteur inconnu : non envoyée',
      };
}

class ExplicationsEcarts {
  ExplicationsEcarts(
      {CoffreExplications? coffre,
      this.api,
      DateTime Function()? horloge,
      bool Function()? capacite,
      bool Function()? horsLigne,
      Future<String?> Function()? appareil,
      String? Function()? utilisateur})
      : coffre = coffre ?? const CoffreExplicationsSecurise(),
        utilisateur = utilisateur ?? (() => UtilisateurSession.id),
        appareil = appareil ?? (() => PresencePointageBl.appareil()),
        horloge = horloge ?? DateTime.now,
        capacite = capacite ?? (() => ControleBlServeur.instance.explicationsEcarts),
        horsLigne = horsLigne ?? (() => HorsLigne.instance.offline);

  /// Instance de l'application (remplaçable dans les tests).
  static ExplicationsEcarts instance = ExplicationsEcarts();

  CoffreExplications coffre;

  /// Fabrique du client du serveur ; null : routes de la demande 89 non branchées (terminal seulement).
  ExplicationsEcartsApi Function()? api;
  DateTime Function() horloge;

  /// 5.20.0 — identifiant du terminal envoyé au serveur (même que la présence du pointage BL, 5.17.0 ; 5.23.0 : même
  /// source que la réservation, demande 88 : PresencePointageBl.appareil).
  Future<String?> Function() appareil;
  bool Function() capacite;
  bool Function() horsLigne;

  /// 5.25.0 — Utilisateur connecté (identifiant local, jamais envoyé ni journalisé).
  String? Function() utilisateur;

  /// 5.25.0 — Auteur local d'une nouvelle saisie ('' : aucun utilisateur connecté).
  String get _auteurActuel => utilisateur() ?? '';

  /// 5.25.0 — Une entrée du terminal (en attente, ou à reprendre par le serveur V2) qui ne doit pas partir
  /// automatiquement : saisie par un autre utilisateur, ou sans auteur (5.24 ou avant). Explication du serveur, entrée
  /// refusée (jamais renvoyée automatiquement) ou serveur sans V2 (rien n'est envoyé) : [BlocageExplication.aucun].
  BlocageExplication blocage(ExplicationEcart e) {
    if (!e.locale || e.refus.isNotEmpty || !_serveurV2) return BlocageExplication.aucun;
    final a = e.saisiPar;
    if (a == null) return BlocageExplication.auteurInconnu;
    return a == _auteurActuel ? BlocageExplication.aucun : BlocageExplication.autreUtilisateur;
  }

  /// 5.25.0 — Envoi d'une entrée en attente sous son auteur : refusé sans rien envoyer si un autre utilisateur est
  /// connecté au moment de la requête.
  Future<ReponseExplications> _sousAuteur(String? saisiPar, Future<ReponseExplications> Function() envoi) =>
      UtilisateurSession.sousAuteur(saisiPar == null || saisiPar.isEmpty ? null : saisiPar, envoi);

  /// Le stockage sûr a échoué (Keystore indisponible…) : explications gardées en mémoire pour la session.
  final CoffreExplicationsMemoire _secours = CoffreExplicationsMemoire();
  bool _coffreEnPanne = false;
  bool get coffreEnPanne => _coffreEnPanne;

  /// Diagnostic (tests) : appels au serveur.
  int appelsServeur = 0;

  CoffreExplications get _c => _coffreEnPanne ? _secours : coffre;

  Future<Map<String, String>> _toutLire() async {
    try {
      return await _c.toutLire();
    } catch (_) {
      _coffreEnPanne = true;
      return _secours.toutLire();
    }
  }

  Future<void> _ecrire(String cle, String v) async {
    try {
      await _c.ecrire(cle, v);
    } catch (_) {
      _coffreEnPanne = true;
      await _secours.ecrire(cle, v);
    }
  }

  Future<void> _effacer(String cle) async {
    try {
      await _c.effacer(cle);
    } catch (_) {}
    await _secours.effacer(cle);
  }

  bool get _serveurPossible => capacite() && !horsLigne() && api != null;

  /// 5.23.0 — Serveur V2 annoncé et routes branchées (en ligne ou non).
  bool get _serveurV2 => capacite() && api != null;

  /// Entrées locales d'un BL (ligne → explication), après la purge (60 jours, autre serveur / officine).
  Future<Map<String, ExplicationEcart>> _locales(ContexteExplications ctx, String blId) async {
    final tout = await _toutLire();
    final prefixe = prefixeExplicationsBl(ctx.serveur, ctx.officine, blId);
    final limite = horloge().subtract(dureeConservationExplications);
    final r = <String, ExplicationEcart>{};
    for (final e in tout.entries) {
      Map<String, dynamic>? j;
      try {
        final d = jsonDecode(e.value);
        j = d is Map ? Map<String, dynamic>.from(d) : null;
      } catch (_) {
        j = null;
      }
      final x = j == null ? null : ExplicationEcart.lire(j['explication']);
      final memeSession = j != null && j['serveur'] == ctx.serveur && j['officine'] == ctx.officine;
      final ecrit = DateTime.tryParse('${j?['ecrit'] ?? ''}');
      // Illisible, plus de 60 jours, ou autre serveur / officine : effacée.
      if (x == null || !memeSession || ecrit == null || ecrit.isBefore(limite)) {
        await _effacer(e.key);
        continue;
      }
      if (e.key.startsWith(prefixe) && j['bl'] == blId) r[x.detailId] = x;
    }
    return r;
  }

  Future<void> _garderLocale(ContexteExplications ctx, String blId, ExplicationEcart e) => _ecrire(
      cleExplication(ctx.serveur, ctx.officine, blId, e.detailId),
      jsonEncode({
        'serveur': ctx.serveur,
        'officine': ctx.officine,
        'bl': blId,
        'ecrit': horloge().toUtc().toIso8601String(),
        'explication': e.versJson(),
      }));

  Future<void> _oublierLocale(ContexteExplications ctx, String blId, String detailId) =>
      _effacer(cleExplication(ctx.serveur, ctx.officine, blId, detailId));

  void _routeAbsente() => ControleBlServeur.instance.explicationsAbsentes();

  Future<String?> _appareil() async {
    try {
      return await appareil();
    } catch (_) {
      return null;
    }
  }

  /// Explications du BL (ligne → explication). Serveur V2 : reprise des explications créées sur le terminal avant la
  /// bascule ([_reprendre]), envoi des enregistrements en attente, puis lecture du serveur (les entrées encore en
  /// attente ou refusées l'emportent, sauf une suppression refusée) ; sinon (ou en échec) : celles du terminal.
  Future<Map<String, ExplicationEcart>> charger(ContexteExplications ctx, String blId) async {
    if (_serveurPossible) {
      final repris = await _reprendre(ctx, blId);
      if (repris) await envoyerEnAttente(ctx, blId);
      if (repris && _serveurPossible) {
        appelsServeur++;
        final r = await api!().lire(blId);
        if (r.issue == IssueExplication.ok) {
          final locales = await _locales(ctx, blId);
          final m = {for (final e in r.explications) e.detailId: e};
          for (final l in locales.values) {
            // Suppression refusée pour de bon : l'explication du serveur reste affichée.
            if (l.supprimee && l.refus.isNotEmpty) continue;
            m[l.detailId] = l;
          }
          return m..removeWhere((_, e) => e.supprimee);
        }
        if (r.issue == IssueExplication.routeAbsente) _routeAbsente();
        if (r.issue == IssueExplication.blClos) {
          await effacerBl(ctx, blId);
          return {};
        }
      }
    }
    final locales = await _locales(ctx, blId);
    return locales..removeWhere((_, e) => e.supprimee);
  }

  /// 5.23.0 — Reprise des explications créées sur le terminal avant la bascule (5.19 à 5.22 : ni « à envoyer », ni
  /// refusées), et de celles dont la reprise n'a pas encore abouti : lecture du serveur d'abord ; ligne déjà expliquée
  /// sur le serveur → le serveur fait foi, copie du terminal effacée ; sinon → entrée « à envoyer » avec une clé neuve
  /// (gardée pour les renvois). Faux si la lecture a échoué (rien n'est envoyé : nouvel essai à la prochaine ouverture).
  Future<bool> _reprendre(ContexteExplications ctx, String blId) async {
    final locales = await _locales(ctx, blId);
    final aReprendre = [
      for (final l in locales.values)
        // 5.25.0 : seulement celles de l'utilisateur connecté (les autres restent telles quelles, rien n'est effacé).
        if ((!l.aEnvoyer || l.reprise) && !l.supprimee && l.refus.isEmpty && blocage(l) == BlocageExplication.aucun) l,
    ];
    if (aReprendre.isEmpty) return true;
    appelsServeur++;
    final r = await api!().lire(blId);
    if (r.issue != IssueExplication.ok) {
      if (r.issue == IssueExplication.routeAbsente) _routeAbsente();
      if (r.issue == IssueExplication.blClos) await effacerBl(ctx, blId);
      return false;
    }
    final surLeServeur = {for (final e in r.explications) e.detailId};
    for (final l in aReprendre) {
      if (surLeServeur.contains(l.detailId)) {
        await _oublierLocale(ctx, blId, l.detailId);
      } else if (!l.reprise || l.clientRef.isEmpty) {
        await _garderLocale(ctx, blId, l.copie(aEnvoyer: true, reprise: true, clientRef: l.clientRef.isEmpty || !l.aEnvoyer ? nouvelleCleExplication() : l.clientRef));
      }
    }
    return true;
  }

  /// Enregistre (ou remplace) l'explication [e] de sa ligne.
  Future<ResultatExplication> enregistrer(ContexteExplications ctx, String blId, ExplicationEcart e) async {
    final x = ExplicationEcart(
      detailId: e.detailId,
      motif: e.motif,
      detailConfonduId: e.motif == MotifEcart.confusion ? e.detailConfonduId : null,
      // 5.23.0 : serveur V2 : nettoyé sans troncature (trop long : 400 COMMENTAIRE du serveur, affiché) ; sinon : 5.22.
      commentaire: _serveurV2 ? nettoyerCommentaireEcart(e.commentaire) : normaliserCommentaireEcart(e.commentaire),
      auteur: e.auteur.trim(),
      le: horloge(),
      clientRef: nouvelleCleExplication(),
      // 5.25.0 : auteur local (gardé sur le terminal seulement).
      saisiPar: _auteurActuel,
    );
    if (_serveurPossible) {
      appelsServeur++;
      final app = await _appareil();
      final r = await _sousAuteur(x.saisiPar, () => api!().ecrire(blId, x, clientRef: x.clientRef, appareil: app));
      switch (r.issue) {
        case IssueExplication.ok:
          await _oublierLocale(ctx, blId, x.detailId);
          // 5.23.0 : explication RENDUE par le serveur (commentaire nettoyé, auteur de la session, heure du serveur).
          final lu = r.explications.where((s) => s.detailId == x.detailId).firstOrNull;
          return (issue: IssueEnregistrement.serveur, explication: lu ?? x, message: null);
        case IssueExplication.blClos:
          await effacerBl(ctx, blId);
          return (issue: IssueEnregistrement.refusee, explication: null, message: r.message ?? 'Ce BL est clos : explication refusée.');
        case IssueExplication.blOccupe:
        case IssueExplication.conflit:
          // 5.20.0 : rien n'est effacé, rien n'est gardé de cette saisie.
          return (issue: IssueEnregistrement.refusee, explication: null, message: r.message ?? 'BL ouvert sur un autre terminal : explication non enregistrée.');
        case IssueExplication.cleClient:
          // 5.23.0 : 409 CLIENT_REF : refus, rien n'est effacé.
          return (issue: IssueEnregistrement.refusee, explication: null, message: r.message ?? 'Explication refusée par le serveur.');
        case IssueExplication.interdit:
          return (issue: IssueEnregistrement.refusee, explication: null, message: r.message ?? 'Action non autorisée pour ce compte.');
        case IssueExplication.refusee:
          return (issue: IssueEnregistrement.refusee, explication: null, message: r.message ?? 'Explication refusée par le serveur.');
        case IssueExplication.routeAbsente:
          _routeAbsente();
          break;
        case IssueExplication.session:
        case IssueExplication.erreur:
          final attente = x.copie(aEnvoyer: true);
          await _garderLocale(ctx, blId, attente);
          return (issue: IssueEnregistrement.enAttente, explication: attente, message: null);
      }
    }
    // Serveur avec la demande 89 mais hors ligne : en attente d'envoi ; serveur sans elle : terminal seulement.
    final local = x.copie(aEnvoyer: capacite() && api != null);
    await _garderLocale(ctx, blId, local);
    return (issue: local.aEnvoyer ? IssueEnregistrement.enAttente : IssueEnregistrement.terminal, explication: local, message: null);
  }

  /// Supprime l'explication de la ligne [detailId] ([existante] : celle affichée, pour savoir si le serveur la connaît).
  Future<ResultatExplication> supprimer(ContexteExplications ctx, String blId, String detailId, {ExplicationEcart? existante}) async {
    // 5.23.0 : serveur V2 : DELETE répond 200 même sans explication : envoyé pour toute explication affichée (même
    // une entrée en attente, peut-être reçue par le serveur malgré une réponse perdue). Sans V2 : règle de la 5.22.
    final connueDuServeur = existante != null && (!existante.aEnvoyer || _serveurV2);
    if (!connueDuServeur || !_serveurV2) {
      // Jamais envoyée au serveur : effacée sur le terminal, rien à envoyer.
      await _oublierLocale(ctx, blId, detailId);
      return (issue: IssueEnregistrement.terminal, explication: null, message: null);
    }
    final ref = nouvelleCleExplication();
    // 5.25.0 : la suppression est une écriture de l'utilisateur connecté.
    final auteur = _auteurActuel;
    if (_serveurPossible) {
      appelsServeur++;
      final app = await _appareil();
      final r = await _sousAuteur(auteur, () => api!().supprimer(blId, detailId, clientRef: ref, appareil: app));
      switch (r.issue) {
        case IssueExplication.ok:
          await _oublierLocale(ctx, blId, detailId);
          return (issue: IssueEnregistrement.serveur, explication: null, message: null);
        case IssueExplication.blClos:
          await effacerBl(ctx, blId);
          return (issue: IssueEnregistrement.refusee, explication: null, message: r.message ?? 'Ce BL est clos : suppression refusée.');
        case IssueExplication.blOccupe:
        case IssueExplication.conflit:
        case IssueExplication.cleClient:
        case IssueExplication.interdit:
        case IssueExplication.refusee:
          return (issue: IssueEnregistrement.refusee, explication: null, message: r.message ?? 'Suppression refusée par le serveur.');
        case IssueExplication.routeAbsente:
          _routeAbsente();
          await _oublierLocale(ctx, blId, detailId);
          return (issue: IssueEnregistrement.terminal, explication: null, message: null);
        case IssueExplication.session:
        case IssueExplication.erreur:
          break;
      }
    }
    await _garderLocale(
        ctx, blId, existante.copie(supprimee: true, aEnvoyer: true, clientRef: ref, le: horloge(), refus: '', reprise: false, saisiPar: auteur));
    return (issue: IssueEnregistrement.enAttente, explication: null, message: null);
  }

  /// Envoie au serveur (demande 89) les explications du BL enregistrées sur le terminal ; renvoie le nombre restant.
  /// Même clé `X-Client-Ref` qu'au premier essai pour une entrée en attente (idempotence). 5.23.0 : une entrée
  /// refusée pour de bon (400, 403, 404, 409 CLIENT_REF) est marquée refusée et gardée (effacée seulement sur un 200) ;
  /// les entrées refusées ne sont plus renvoyées automatiquement.
  /// 5.25.0 : seulement les entrées de l'utilisateur connecté ; celles d'un autre utilisateur ou sans auteur restent
  /// (comptées dans le nombre restant), non envoyées.
  Future<int> envoyerEnAttente(ContexteExplications ctx, String blId) async {
    final locales = (await _locales(ctx, blId)).values.where((l) => l.refus.isEmpty).toList();
    if (locales.isEmpty) return 0;
    var restant = locales.length;
    for (final l in locales) {
      if (!_serveurPossible) break;
      if (blocage(l) != BlocageExplication.aucun) continue;
      final ref = l.clientRef.isEmpty ? nouvelleCleExplication() : l.clientRef;
      if (l.clientRef.isEmpty) await _garderLocale(ctx, blId, l.copie(clientRef: ref, aEnvoyer: true));
      appelsServeur++;
      final app = await _appareil();
      final r = await _sousAuteur(
          l.saisiPar,
          () => l.supprimee
              ? api!().supprimer(blId, l.detailId, clientRef: ref, appareil: app)
              : api!().ecrire(blId, l.copie(clientRef: ref), clientRef: ref, appareil: app));
      switch (r.issue) {
        case IssueExplication.ok:
          await _oublierLocale(ctx, blId, l.detailId);
          restant--;
        case IssueExplication.refusee:
        case IssueExplication.interdit:
        case IssueExplication.cleClient:
          // 5.23.0 : refusée pour de bon : gardée, marquée refusée (message du serveur), plus renvoyée.
          await _garderLocale(
              ctx, blId, l.copie(clientRef: ref, aEnvoyer: true, refus: r.message ?? 'Refusée par le serveur.'));
          restant--;
        case IssueExplication.blClos:
          await effacerBl(ctx, blId);
          return 0;
        case IssueExplication.blOccupe:
        case IssueExplication.conflit:
          // 5.20.0 : BL tenu par un autre terminal (ou conflit inconnu) : rien n'est effacé, l'entrée reste en attente.
          return restant;
        case IssueExplication.routeAbsente:
          _routeAbsente();
          return restant;
        case IssueExplication.session:
        case IssueExplication.erreur:
          return restant;
      }
    }
    return restant;
  }

  /// 5.25.0 — Envoi manuel d'une entrée SANS AUTEUR (5.24 ou avant), après la confirmation « Envoyer sous votre nom ? » :
  /// elle devient une saisie de l'utilisateur connecté, puis part par les règles habituelles (reprise, envoi en attente :
  /// [charger]). Faux si l'entrée n'existe plus ou a déjà un auteur (rien n'est changé). Jamais une entrée d'un autre
  /// utilisateur.
  Future<bool> adopter(ContexteExplications ctx, String blId, String detailId) async {
    final l = (await _locales(ctx, blId))[detailId];
    if (l == null || l.saisiPar != null || utilisateur() == null) return false;
    await _garderLocale(ctx, blId, l.copie(saisiPar: _auteurActuel));
    return true;
  }

  /// BL clos ou validé : ses explications locales sont effacées.
  Future<void> effacerBl(ContexteExplications ctx, String blId) async {
    final prefixe = prefixeExplicationsBl(ctx.serveur, ctx.officine, blId);
    for (final k in (await _toutLire()).keys) {
      if (k.startsWith(prefixe)) await _effacer(k);
    }
  }

  /// Changement de serveur (ou d'officine) : toutes les explications du terminal sont effacées.
  Future<void> toutEffacer() async {
    for (final k in (await _toutLire()).keys) {
      if (k.startsWith(prefixeExplications)) await _effacer(k);
    }
  }

  @visibleForTesting
  static void reinitialiser(
      {CoffreExplications? coffre,
      ExplicationsEcartsApi Function()? api,
      DateTime Function()? horloge,
      Future<String?> Function()? appareil,
      String? Function()? utilisateur}) {
    instance = ExplicationsEcarts(coffre: coffre ?? CoffreExplicationsMemoire(), horloge: horloge, appareil: appareil, utilisateur: utilisateur)
      ..api = api;
  }
}

/// Branche les routes de la demande 89 sur le client de la session (Prestige Mobile, lib/main.dart). Utilisées
/// seulement quand le serveur annonce la capacité `explicationsEcartsV2` (5.23.0 ; `explicationsEcarts` seul : rien).
void activerExplicationsEcarts() {
  ExplicationsEcarts.instance.api = () => DioExplicationsEcartsApi();
}

/// 5.23.0 — « Par Prénom Nom · 22/12 21:05 » (auteur et heure rendus par le serveur V2) ; vide si aucun des deux.
String auteurHeureExplication(ExplicationEcart e) {
  final h = e.le.millisecondsSinceEpoch == 0 ? '' : _heureExplication(e.le);
  final a = e.auteur.trim();
  return [if (a.isNotEmpty) 'Par $a', if (h.isNotEmpty) h].join(' · ');
}

String _heureExplication(DateTime d) {
  String n(int v) => v.toString().padLeft(2, '0');
  return '${n(d.day)}/${n(d.month)} ${n(d.hour)}:${n(d.minute)}';
}

/// Statuts de BL qui valent clôture du pointage (aucun aujourd'hui sur le serveur : TERMINE = toutes les lignes
/// pointées, encore modifiables). 5.20.0 (réponse du serveur du 22/12) : pas de `pointageClos`, l'explication reste
/// modifiable après l'entrée en stock ; [pointageClos] est gardé pour compatibilité (jamais envoyé par le serveur).
bool blClosPourExplications({required String statutTraitement, bool pointageClos = false}) =>
    pointageClos || const {'CLOS', 'CLOTURE', 'VALIDE'}.contains(statutTraitement.trim().toUpperCase());
