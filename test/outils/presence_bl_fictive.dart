// Présence fictive sur les BL (5.17.0) : imitation de t_reception_session (ReceptionMobileService, D16) pour les tests.
//  - signal (POST) : dernier_signal = maintenant ; `depuis` repart à maintenant si le signal précédent a plus de 120 s ;
//  - lecture (GET) : signaux de moins de 120 s ;
//  - clé : BL + utilisateur + appareil.
// 5.22.0 (demande 88, contrat du 22/12/2026, ReservationBl / ReceptionMobileService.reserver du serveur) : réservation
//  - reserver : le détenteur vivant décide seul (lui prolonge, tout autre 409) ; sans détenteur, un autre couple encore
//    présent (signal de moins de 120 s, ancien fonctionnement) refuse aussi, le plus ancien est montré ; un refus
//    n'enregistre aucun signal ; accordée : signal enregistré, réservation à ce couple ;
//  - liberer : signal et réservation de CE couple retirés (jamais ceux d'un autre) ;
//  - écriture : refusée si la réservation vivante est celle d'un autre couple (même utilisateur sans appareil : acceptée).
// Données fictives uniquement (utilisateurs, appareils, BL).
import 'dart:async';
import 'dart:convert';

import 'package:prestige_vente_app/reception/presence_bl.dart';

import 'faux_serveur_prestige.dart';

class _Signal {
  _Signal(this.utilisateurId, this.utilisateur, this.appareil, this.depuis, this.dernier);
  final String utilisateurId;
  final String utilisateur;
  final String appareil;
  DateTime depuis;
  DateTime dernier;
  String detailId = '';
  String numLot = '';
}

class TablePresenceFictive {
  TablePresenceFictive({DateTime? debut}) : _maintenant = debut ?? DateTime(2026, 12, 21, 9, 0, 0);

  DateTime _maintenant;
  DateTime get maintenant => _maintenant;
  void avancer(Duration d) => _maintenant = _maintenant.add(d);

  /// BL connus (les autres : 404 « Ce BL n'existe pas. »).
  final Set<String> bls = {'bl1'};

  final Map<String, Map<String, _Signal>> _table = {};

  /// Signal reçu ; false si le BL est inconnu.
  bool signaler(String blId, {required String utilisateurId, required String utilisateur, required String appareil, String? detailId, String? numLot}) {
    if (!bls.contains(blId)) return false;
    final t = _table.putIfAbsent(blId, () => {});
    final cle = '$utilisateurId|$appareil';
    final s = t[cle];
    if (s == null) {
      t[cle] = _Signal(utilisateurId, utilisateur, appareil, _maintenant, _maintenant);
    } else {
      if (_maintenant.difference(s.dernier) > dureeVieSignalPresence) s.depuis = _maintenant;
      s.dernier = _maintenant;
    }
    t[cle]!
      ..detailId = detailId ?? ''
      ..numLot = numLot ?? '';
    return true;
  }

  /// 5.22.0 : détenteur de la réservation par BL (clé du couple utilisateur|appareil).
  final Map<String, String> _reserve = {};

  /// Noms des appareils (t_appareil_nom), pour `nomAppareil` du 409.
  final Map<String, String> nomsAppareils = {};

  bool _vivant(_Signal s) => _maintenant.difference(s.dernier) <= dureeVieSignalPresence;

  List<_Signal> _vivants(String blId) {
    final l = [for (final s in (_table[blId] ?? const <String, _Signal>{}).values) if (_vivant(s)) s];
    l.sort((a, b) {
      final c = a.depuis.compareTo(b.depuis);
      return c != 0 ? c : '${a.utilisateurId}|${a.appareil}'.compareTo('${b.utilisateurId}|${b.appareil}');
    });
    return l;
  }

  static String _cle(String u, String a) => '${u.toLowerCase()}|${a.toLowerCase()}';

  /// Détenteur vivant de la réservation du BL (clé), null sinon.
  String? detenteur(String blId) {
    final r = _reserve[blId];
    if (r == null) return null;
    return _vivants(blId).any((s) => _cle(s.utilisateurId, s.appareil) == r) ? r : null;
  }

  Map<String, dynamic> _occupe(_Signal s) {
    final nom = nomsAppareils[s.appareil.toLowerCase()];
    final d = s.depuis;
    String deux(int n) => n.toString().padLeft(2, '0');
    final ou = nom != null ? 'l\'appareil $nom' : (RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(s.appareil) ? 'un autre appareil' : 'l\'appareil ${s.appareil}');
    final iso = '${d.year}-${deux(d.month)}-${deux(d.day)}T${deux(d.hour)}:${deux(d.minute)}:${deux(d.second)}';
    return {
      'success': false,
      'code': 'BL_OCCUPE',
      'msg': 'Ce BL est déjà ouvert par ${s.utilisateur} sur $ou depuis ${deux(d.hour)}:${deux(d.minute)}.',
      'utilisateurId': s.utilisateurId,
      'utilisateur': s.utilisateur,
      'appareil': s.appareil,
      'nomAppareil': nom,
      'depuis': iso,
    };
  }

  /// POST …/reservation : (statut, corps).
  (int, Map<String, dynamic>) reserver(String blId, {required String utilisateurId, required String utilisateur, required String appareil, String? detailId}) {
    if (appareil.trim().isEmpty) return (400, {'success': false, 'code': 'APPAREIL', 'msg': 'Appareil non précisé.'});
    if (!bls.contains(blId)) return (404, {'success': false, 'code': 'BL_INCONNU', 'msg': 'Ce BL n\'existe pas.'});
    final moi = _cle(utilisateurId, appareil);
    final vivants = _vivants(blId);
    final r = _reserve[blId];
    _Signal? bloquant;
    final det = vivants.where((s) => _cle(s.utilisateurId, s.appareil) == r).firstOrNull;
    if (det != null) {
      if (_cle(det.utilisateurId, det.appareil) != moi) bloquant = det;
    } else {
      bloquant = vivants.where((s) => _cle(s.utilisateurId, s.appareil) != moi).firstOrNull;
    }
    if (bloquant != null) return (409, _occupe(bloquant));
    signaler(blId, utilisateurId: utilisateurId, utilisateur: utilisateur, appareil: appareil, detailId: detailId);
    _reserve[blId] = moi;
    final s = _table[blId]!['$utilisateurId|$appareil']!;
    final d = s.depuis;
    String deux(int n) => n.toString().padLeft(2, '0');
    return (200, {'success': true, 'detenteur': true, 'depuis': '${d.year}-${deux(d.month)}-${deux(d.day)}T${deux(d.hour)}:${deux(d.minute)}:${deux(d.second)}'});
  }

  /// DELETE …/presence?appareil= : signal et réservation de ce couple seulement.
  void liberer(String blId, {required String utilisateurId, required String appareil}) {
    if (_reserve[blId] == _cle(utilisateurId, appareil)) _reserve.remove(blId);
    _table[blId]?.remove('$utilisateurId|$appareil');
  }

  /// Écriture d'une quantité : corps 409 si la réservation vivante est celle d'un autre couple, null sinon.
  Map<String, dynamic>? ecritureRefusee(String blId, {required String utilisateurId, String? appareil}) {
    final r = detenteur(blId);
    if (r == null) return null;
    final s = _vivants(blId).firstWhere((x) => _cle(x.utilisateurId, x.appareil) == r);
    if (s.utilisateurId.toLowerCase() != utilisateurId.toLowerCase()) return _occupe(s);
    final a = (appareil ?? '').trim();
    if (a.isNotEmpty && a.toLowerCase() != s.appareil.toLowerCase()) return _occupe(s);
    return null;
  }

  /// Entrées vivantes (moins de 120 s), au format du serveur.
  List<Map<String, dynamic>> lire(String blId) => [
        for (final s in (_table[blId] ?? const <String, _Signal>{}).values)
          if (_maintenant.difference(s.dernier) <= dureeVieSignalPresence)
            {
              'utilisateurId': s.utilisateurId,
              'utilisateur': s.utilisateur,
              'appareil': s.appareil,
              'produitEnCours': s.detailId.isEmpty ? null : 'PRODUIT FICTIF',
              'detailId': s.detailId.isEmpty ? null : s.detailId,
              'numLot': s.numLot.isEmpty ? null : s.numLot,
              'depuis': s.depuis.toIso8601String(),
            }
      ];

  /// Routes du faux serveur HTTP pour [blId] ; l'utilisateur de la session est [utilisateurId] / [utilisateur].
  void installer(FauxServeurPrestige srv, String blId, {String utilisateurId = 'U-FICTIF-1', String utilisateur = 'AGENT FICTIF UN'}) {
    srv.routes['POST /reception/$blId/presence'] = (r) {
      final j = r.corps.isNotEmpty ? jsonDecode(r.corps) as Map : const {};
      final ok = signaler(blId,
          utilisateurId: utilisateurId,
          utilisateur: utilisateur,
          appareil: '${j['appareil'] ?? ''}',
          detailId: j['detailId'] as String?,
          numLot: j['numLot'] as String?);
      if (!ok) return const ReponseLocale({'success': false, 'msg': 'Ce BL n\'existe pas.'}, statut: 404);
      return const ReponseLocale({'verrou': false});
    };
    srv.routes['GET /reception/$blId/presence'] = (_) => ReponseLocale({'success': true, 'data': lire(blId)});
  }

  /// 5.22.0 : routes de la demande 88 (réservation, libération, écriture des quantités contrôlée) et annonce
  /// `reservationBl` dans GET v1/reception/parametres.
  void installerReservation(FauxServeurPrestige srv, String blId, {String utilisateurId = 'U-FICTIF-1', String utilisateur = 'AGENT FICTIF UN', bool annonce = true}) {
    installer(srv, blId, utilisateurId: utilisateurId, utilisateur: utilisateur);
    srv.routes['GET /reception/parametres'] = (_) => ReponseLocale({'success': true, 'controleBlCentralise': false, if (annonce) 'reservationBl': true});
    srv.routes['POST /reception/$blId/reservation'] = (r) {
      final j = r.corps.isNotEmpty ? jsonDecode(r.corps) as Map : const {};
      final (st, corps) = reserver(blId, utilisateurId: utilisateurId, utilisateur: utilisateur, appareil: '${j['appareil'] ?? ''}', detailId: j['detailId'] as String?);
      return ReponseLocale(corps, statut: st);
    };
    srv.routes['DELETE /reception/$blId/presence'] = (r) {
      // Payara : tout DELETE qui porte un corps est refusé en 400, avant le code de Prestige.
      if (r.corps.isNotEmpty) return const ReponseLocale('<html><body>400 Bad Request</body></html>', statut: 400);
      liberer(blId, utilisateurId: utilisateurId, appareil: r.query['appareil'] ?? '');
      return const ReponseLocale({'success': true});
    };
    srv.routes['POST /commande/bon/items/checked-quantities'] = (r) {
      final j = r.corps.isNotEmpty ? jsonDecode(r.corps) as Map : const {};
      final refus = ecritureRefusee(blId, utilisateurId: utilisateurId, appareil: j['appareil'] as String?);
      if (refus != null) return ReponseLocale(refus, statut: 409);
      return const ReponseLocale('', statut: 202);
    };
  }
}

/// Client en mémoire sur une [TablePresenceFictive], pour l'utilisateur [utilisateurId] de cet appareil.
class FauxPresenceApi implements PresenceBlApi {
  FauxPresenceApi(this.table, {this.utilisateurId = 'U-FICTIF-1', this.utilisateur = 'AGENT FICTIF UN'});
  final TablePresenceFictive table;
  final String utilisateurId;
  final String utilisateur;

  /// Issue forcée des appels (null : réponse normale de la table).
  IssuePresence? force;

  /// Noms des appareils (v1/appareil/nom).
  final Map<String, String> noms = {};

  final List<({String bl, String appareil, String? detailId})> signaux = [];
  int lectures = 0;

  @override
  Future<IssuePresence> signaler(String blId, {required String appareil, String? detailId, String? numLot}) async {
    signaux.add((bl: blId, appareil: appareil, detailId: detailId));
    if (force != null) return force!;
    return table.signaler(blId, utilisateurId: utilisateurId, utilisateur: utilisateur, appareil: appareil, detailId: detailId, numLot: numLot)
        ? IssuePresence.ok
        : IssuePresence.blInconnu;
  }

  @override
  Future<({IssuePresence issue, List<PresenceTerminal> presents})> lire(String blId) async {
    lectures++;
    if (force != null) return (issue: force!, presents: const <PresenceTerminal>[]);
    return (issue: IssuePresence.ok, presents: table.lire(blId).map(PresenceTerminal.lire).whereType<PresenceTerminal>().toList());
  }

  @override
  Future<String?> nomAppareil(String appareil) async => noms[appareil];

  /// 5.22.0 : réservations demandées et libérations (appareil).
  final List<({String bl, String appareil, String? detailId})> reservations = [];
  final List<({String bl, String appareil})> liberations = [];

  @override
  Future<ReponseReservation> reserver(String blId, {required String appareil, String? detailId}) async {
    reservations.add((bl: blId, appareil: appareil, detailId: detailId));
    if (force != null) return ReponseReservation(force!);
    final (st, corps) = table.reserver(blId, utilisateurId: utilisateurId, utilisateur: utilisateur, appareil: appareil, detailId: detailId);
    if (st == 200) return const ReponseReservation(IssuePresence.ok);
    return ReponseReservation.occupeDe(st, corps) ?? ReponseReservation(DioPresenceBlApi.issueDe(st, corps));
  }

  @override
  Future<bool> liberer(String blId, {required String appareil}) async {
    liberations.add((bl: blId, appareil: appareil));
    table.liberer(blId, utilisateurId: utilisateurId, appareil: appareil);
    return true;
  }

  /// 5.24.0 : délais reçus par [libererSousDelai] ; réponse retenue tant que [retenirLiberation] n'est pas complété.
  final List<Duration> delaisLiberation = [];
  Completer<void>? retenirLiberation;

  @override
  Future<bool> libererSousDelai(String blId, {required String appareil, required Duration delai}) async {
    delaisLiberation.add(delai);
    liberations.add((bl: blId, appareil: appareil));
    final r = retenirLiberation;
    if (r != null) await r.future;
    table.liberer(blId, utilisateurId: utilisateurId, appareil: appareil);
    return true;
  }
}

/// Empreintes fictives (64 hexadécimaux).
final String empreinteFictiveA = 'a' * 60 + '0a01';
final String empreinteFictiveB = 'b' * 60 + '0b02';
