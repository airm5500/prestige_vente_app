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
import 'package:prestige_vente_app/reception/presence_bl.dart' show identifiantAppareilPresence;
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

/// Commentaire nettoyé : caractères de contrôle et retours à la ligne remplacés par une espace, espaces réduites,
/// [longueurMaxCommentaireEcart] caractères au plus.
String normaliserCommentaireEcart(String s) {
  final t = s.replaceAll(RegExp(r'[\x00-\x1F\x7F\u2028\u2029]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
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

  ExplicationEcart copie({bool? aEnvoyer, bool? supprimee, String? clientRef, DateTime? le}) => ExplicationEcart(
        detailId: detailId,
        motif: motif,
        detailConfonduId: detailConfonduId,
        commentaire: commentaire,
        auteur: auteur,
        le: le ?? this.le,
        clientRef: clientRef ?? this.clientRef,
        aEnvoyer: aEnvoyer ?? this.aEnvoyer,
        supprimee: supprimee ?? this.supprimee,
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
      };

  /// Lecture (terminal ou serveur) ; null si illisible (motif inconnu, ligne absente).
  static ExplicationEcart? lire(Object? o) {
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
      commentaire: normaliserCommentaireEcart('${o['commentaire'] ?? ''}'),
      auteur: '${o['auteur'] ?? ''}'.trim(),
      le: le,
      clientRef: '${o['clientRef'] ?? ''}'.trim(),
      aEnvoyer: o['aEnvoyer'] == true,
      supprimee: o['supprimee'] == true,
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
      other.supprimee == supprimee;

  @override
  int get hashCode => Object.hash(detailId, motif, detailConfonduId, commentaire, auteur, le, aEnvoyer, supprimee);

  /// Jamais le commentaire (sécurité : rien de saisi ne part dans un journal par erreur).
  @override
  String toString() => 'ExplicationEcart($detailId, ${motif.code}${aEnvoyer ? ', à envoyer' : ''}${supprimee ? ', supprimée' : ''})';
}

/// Nouvelle clé `X-Client-Ref` d'une écriture d'explication.
String nouvelleCleExplication() => 'BLE-${const Uuid().v4()}';

// ---------------------------------------------------------------------------
// Stockage chiffré du terminal
// ---------------------------------------------------------------------------

/// Préfixe des entrées du stockage sécurisé.
const String prefixeExplications = 'pointage_bl_explication_v1.';

String _h(String s) => sha256.convert(utf8.encode(s)).toString();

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
class CoffreExplicationsSecurise implements CoffreExplications {
  const CoffreExplicationsSecurise([this._s = const FlutterSecureStorage(aOptions: AndroidOptions(encryptedSharedPreferences: true))]);
  final FlutterSecureStorage _s;

  @override
  Future<Map<String, String>> toutLire() async {
    final t = await _s.readAll();
    return {for (final e in t.entries) if (e.key.startsWith(prefixeExplications)) e.key: e.value};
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

  /// 403 : droit manquant (mêmes droits que le pointage).
  interdit,

  /// 400 : refus de la saisie (motif, ligne, commentaire).
  refusee,

  /// 401 : session absente (traitement de session existant).
  session,

  /// Réseau, délai, 5xx, réponse illisible : nouvel essai plus tard.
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
      return IssueExplication.conflit;
    }
    if (statut == 400) return IssueExplication.refusee;
    if (statut == 404) {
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
    if (d is List) return d.map(ExplicationEcart.lire).whereType<ExplicationEcart>().toList();
    if (d is Map) return [if (ExplicationEcart.lire(d) case final e?) e];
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
      final message = issue == IssueExplication.blOccupe ? messageBlOccupe(r.data) : _message(r.data);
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

class ExplicationsEcarts {
  ExplicationsEcarts(
      {CoffreExplications? coffre, this.api, DateTime Function()? horloge, bool Function()? capacite, bool Function()? horsLigne, Future<String?> Function()? appareil})
      : coffre = coffre ?? const CoffreExplicationsSecurise(),
        appareil = appareil ?? identifiantAppareilPresence,
        horloge = horloge ?? DateTime.now,
        capacite = capacite ?? (() => ControleBlServeur.instance.explicationsEcarts),
        horsLigne = horsLigne ?? (() => HorsLigne.instance.offline);

  /// Instance de l'application (remplaçable dans les tests).
  static ExplicationsEcarts instance = ExplicationsEcarts();

  CoffreExplications coffre;

  /// Fabrique du client du serveur ; null : routes de la demande 89 non branchées (terminal seulement).
  ExplicationsEcartsApi Function()? api;
  DateTime Function() horloge;

  /// 5.20.0 — identifiant du terminal envoyé au serveur (même que la présence du pointage BL, 5.17.0).
  Future<String?> Function() appareil;
  bool Function() capacite;
  bool Function() horsLigne;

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

  /// Explications du BL (ligne → explication). Serveur avec la demande 89 : envoi des enregistrements en attente,
  /// puis lecture du serveur (les entrées encore en attente l'emportent) ; sinon (ou en échec) : celles du terminal.
  Future<Map<String, ExplicationEcart>> charger(ContexteExplications ctx, String blId) async {
    if (_serveurPossible) {
      await envoyerEnAttente(ctx, blId);
      if (_serveurPossible) {
        appelsServeur++;
        final r = await api!().lire(blId);
        if (r.issue == IssueExplication.ok) {
          final locales = await _locales(ctx, blId);
          return {
            for (final e in r.explications) e.detailId: e,
            for (final l in locales.values) l.detailId: l,
          }..removeWhere((_, e) => e.supprimee);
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

  /// Enregistre (ou remplace) l'explication [e] de sa ligne.
  Future<ResultatExplication> enregistrer(ContexteExplications ctx, String blId, ExplicationEcart e) async {
    final x = ExplicationEcart(
      detailId: e.detailId,
      motif: e.motif,
      detailConfonduId: e.motif == MotifEcart.confusion ? e.detailConfonduId : null,
      commentaire: normaliserCommentaireEcart(e.commentaire),
      auteur: e.auteur.trim(),
      le: horloge(),
      clientRef: nouvelleCleExplication(),
    );
    if (_serveurPossible) {
      appelsServeur++;
      final r = await api!().ecrire(blId, x, clientRef: x.clientRef, appareil: await _appareil());
      switch (r.issue) {
        case IssueExplication.ok:
          await _oublierLocale(ctx, blId, x.detailId);
          final lu = r.explications.where((s) => s.detailId == x.detailId).firstOrNull;
          return (issue: IssueEnregistrement.serveur, explication: lu ?? x, message: null);
        case IssueExplication.blClos:
          await effacerBl(ctx, blId);
          return (issue: IssueEnregistrement.refusee, explication: null, message: r.message ?? 'Ce BL est clos : explication refusée.');
        case IssueExplication.blOccupe:
        case IssueExplication.conflit:
          // 5.20.0 : rien n'est effacé, rien n'est gardé de cette saisie.
          return (issue: IssueEnregistrement.refusee, explication: null, message: r.message ?? 'BL ouvert sur un autre terminal : explication non enregistrée.');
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
    final connueDuServeur = existante != null && !existante.aEnvoyer;
    if (!connueDuServeur || !(capacite() && api != null)) {
      // Jamais envoyée au serveur : effacée sur le terminal, rien à envoyer.
      await _oublierLocale(ctx, blId, detailId);
      return (issue: IssueEnregistrement.terminal, explication: null, message: null);
    }
    final ref = nouvelleCleExplication();
    if (_serveurPossible) {
      appelsServeur++;
      final r = await api!().supprimer(blId, detailId, clientRef: ref, appareil: await _appareil());
      switch (r.issue) {
        case IssueExplication.ok:
          await _oublierLocale(ctx, blId, detailId);
          return (issue: IssueEnregistrement.serveur, explication: null, message: null);
        case IssueExplication.blClos:
          await effacerBl(ctx, blId);
          return (issue: IssueEnregistrement.refusee, explication: null, message: r.message ?? 'Ce BL est clos : suppression refusée.');
        case IssueExplication.blOccupe:
        case IssueExplication.conflit:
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
    await _garderLocale(ctx, blId, existante.copie(supprimee: true, aEnvoyer: true, clientRef: ref, le: horloge()));
    return (issue: IssueEnregistrement.enAttente, explication: null, message: null);
  }

  /// Envoie au serveur (demande 89) les explications du BL enregistrées sur le terminal ; renvoie le nombre restant.
  /// Même clé `X-Client-Ref` qu'au premier essai pour une entrée en attente (idempotence).
  Future<int> envoyerEnAttente(ContexteExplications ctx, String blId) async {
    final locales = await _locales(ctx, blId);
    if (locales.isEmpty) return 0;
    var restant = locales.length;
    for (final l in locales.values) {
      if (!_serveurPossible) break;
      final ref = l.clientRef.isEmpty ? nouvelleCleExplication() : l.clientRef;
      if (l.clientRef.isEmpty) await _garderLocale(ctx, blId, l.copie(clientRef: ref, aEnvoyer: true));
      appelsServeur++;
      final app = await _appareil();
      final r = l.supprimee
          ? await api!().supprimer(blId, l.detailId, clientRef: ref, appareil: app)
          : await api!().ecrire(blId, l, clientRef: ref, appareil: app);
      switch (r.issue) {
        case IssueExplication.ok:
        case IssueExplication.refusee:
        case IssueExplication.interdit:
          // Envoyée, ou refusée pour de bon (ligne inconnue, saisie refusée, droit) : plus renvoyée.
          await _oublierLocale(ctx, blId, l.detailId);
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
  static void reinitialiser({CoffreExplications? coffre, ExplicationsEcartsApi Function()? api, DateTime Function()? horloge, Future<String?> Function()? appareil}) {
    instance = ExplicationsEcarts(coffre: coffre ?? CoffreExplicationsMemoire(), horloge: horloge, appareil: appareil)..api = api;
  }
}

/// Branche les routes de la demande 89 sur le client de la session (Prestige Mobile, lib/main.dart). Utilisées
/// seulement quand le serveur annonce la capacité `explicationsEcarts`.
void activerExplicationsEcarts() {
  ExplicationsEcarts.instance.api = () => DioExplicationsEcartsApi();
}

/// Statuts de BL qui valent clôture du pointage (aucun aujourd'hui sur le serveur : TERMINE = toutes les lignes
/// pointées, encore modifiables). 5.20.0 (réponse du serveur du 22/12) : pas de `pointageClos`, l'explication reste
/// modifiable après l'entrée en stock ; [pointageClos] est gardé pour compatibilité (jamais envoyé par le serveur).
bool blClosPourExplications({required String statutTraitement, bool pointageClos = false}) =>
    pointageClos || const {'CLOS', 'CLOTURE', 'VALIDE'}.contains(statutTraitement.trim().toUpperCase());
