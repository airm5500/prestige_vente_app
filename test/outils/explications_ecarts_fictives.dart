// Explications des écarts du pointage BL fictives (5.19.0) : imitation de la demande 89 au serveur pour les tests.
//  - une explication par ligne de BL (motif d'une liste fermée, ligne confondue facultative, commentaire ≤ 200 (5.20.0),
//    auteur = utilisateur de la session, date du serveur) ;
//  - X-Client-Ref : même clé = même réponse, rien n'est rejoué (compteur [appliquees]) ;
//  - BL clos : 409 `BL_CLOS` ; motif inconnu ou commentaire trop long : 400 ; BL inconnu : 404 JSON ;
//  - 5.20.0 : BL tenu par un autre terminal : 409 `BL_OCCUPE` (champs de la demande 88) ; appareil reçu noté.
// Données fictives uniquement (BL, lignes, utilisateurs).
import 'dart:convert';

import 'package:prestige_vente_app/reception/explications_ecarts.dart';

import 'faux_serveur_prestige.dart';

class TableExplicationsFictive {
  TableExplicationsFictive({this.auteur = 'AGENT FICTIF UN'});

  /// Utilisateur de la session (auteur des explications écrites).
  String auteur;
  DateTime maintenant = DateTime.utc(2026, 12, 22, 10, 30);

  /// BL connus et BL clos.
  final Set<String> bls = {'bl1'};
  final Set<String> clos = {};

  /// 5.20.0 — BL tenus par un autre terminal (409 BL_OCCUPE) ; appareils reçus (corps du PUT, URL du DELETE).
  final Set<String> occupes = {};
  final List<String?> appareils = [];

  /// BL → ligne → explication au format du serveur.
  final Map<String, Map<String, Map<String, dynamic>>> table = {};

  /// Réponses déjà données par clé X-Client-Ref.
  final Map<String, (int, Map<String, dynamic>)> _deja = {};

  /// Écritures réellement appliquées (une par clé).
  int appliquees = 0;
  final List<String> refs = [];

  static const _occupe = (409, {
    'success': false,
    'code': 'BL_OCCUPE',
    'utilisateurId': 'U-FICT-2',
    'utilisateur': 'AGENT FICTIF DEUX',
    'appareil': 'empreinte-fictive-2',
    'nomAppareil': 'TERMINAL FICTIF 2',
    'depuis': '2026-12-22T10:00:00Z',
    'msg': 'Ce BL est ouvert sur un autre terminal.',
  });

  (int, Map<String, dynamic>) _une(String ref, (int, Map<String, dynamic>) Function() f) {
    if (ref.isNotEmpty) refs.add(ref);
    if (occupes.isNotEmpty) {
      // Refus sans effet : jamais mémorisé pour la clé (le renvoi, une fois le BL libre, est appliqué).
      final r = f();
      return r;
    }
    if (ref.isNotEmpty && _deja.containsKey(ref)) return _deja[ref]!;
    final r = f();
    if (ref.isNotEmpty) _deja[ref] = r;
    return r;
  }

  (int, Map<String, dynamic>) lire(String bl) {
    if (!bls.contains(bl)) return (404, {'success': false, 'msg': 'Ce BL n\'existe pas.'});
    return (200, {'success': true, 'data': (table[bl] ?? const {}).values.toList()});
  }

  (int, Map<String, dynamic>) ecrire(String bl, String detail, Map<String, dynamic> corps, String ref) => _une(ref, () {
        if (!bls.contains(bl)) return (404, {'success': false, 'msg': 'Ce BL n\'existe pas.'});
        if (clos.contains(bl)) return (409, {'success': false, 'code': 'BL_CLOS', 'msg': 'Ce BL est clos.'});
        if (occupes.contains(bl)) return _occupe;
        final motif = MotifEcart.deCode(corps['motif']);
        final commentaire = '${corps['commentaire'] ?? ''}';
        if (motif == null) return (400, {'success': false, 'code': 'MOTIF', 'msg': 'Motif inconnu.'});
        if (commentaire.runes.length > longueurMaxCommentaireEcart) return (400, {'success': false, 'code': 'COMMENTAIRE', 'msg': 'Commentaire trop long.'});
        appliquees++;
        final e = {
          'detailId': detail,
          'motif': motif.code,
          'detailConfonduId': corps['detailConfonduId'],
          'commentaire': commentaire,
          'auteur': auteur,
          'le': maintenant.toIso8601String(),
        };
        table.putIfAbsent(bl, () => {})[detail] = e;
        return (200, {'success': true, 'data': e});
      });

  (int, Map<String, dynamic>) supprimer(String bl, String detail, String ref) => _une(ref, () {
        if (!bls.contains(bl)) return (404, {'success': false, 'msg': 'Ce BL n\'existe pas.'});
        if (clos.contains(bl)) return (409, {'success': false, 'code': 'BL_CLOS', 'msg': 'Ce BL est clos.'});
        if (occupes.contains(bl)) return _occupe;
        appliquees++;
        table[bl]?.remove(detail);
        return (200, {'success': true});
      });

  /// Routes du faux serveur HTTP pour [bl] et ses lignes [details].
  void installer(FauxServeurPrestige srv, String bl, {List<String> details = const ['d1', 'd2', 'd3']}) {
    srv.routes['GET /reception/$bl/explications'] = (_) {
      final (s, c) = lire(bl);
      return ReponseLocale(c, statut: s);
    };
    for (final m in ['PUT', 'DELETE']) {
      for (final d in details) {
      srv.routes['$m /reception/$bl/explications/${Uri.encodeComponent(d)}'] = (r) {
        final detail = Uri.decodeComponent(r.chemin.split('/').last);
        if (m == 'DELETE' && r.corps.isNotEmpty) {
          // Payara refuse un DELETE avec corps.
          return const ReponseLocale({'success': false, 'msg': 'DELETE avec corps refusé.'}, statut: 400);
        }
        final corps = m == 'PUT' && r.corps.isNotEmpty ? Map<String, dynamic>.from(jsonDecode(r.corps) as Map) : const <String, dynamic>{};
        appareils.add(m == 'PUT' ? corps['appareil'] as String? : r.query['appareil']);
        final (s, c) = m == 'PUT' ? ecrire(bl, detail, corps, r.clientRef) : supprimer(bl, detail, r.clientRef);
        return ReponseLocale(c, statut: s);
      };
      }
    }
  }
}

/// Client en mémoire sur une [TableExplicationsFictive] (issues forcées possibles : hors réseau, route absente…).
class FauxExplicationsApi implements ExplicationsEcartsApi {
  FauxExplicationsApi(this.table);
  final TableExplicationsFictive table;

  /// Issue forcée (null : réponse de la table).
  IssueExplication? force;
  final List<String> appels = [];

  ReponseExplications _rep((int, Map<String, dynamic>) r) {
    final issue = DioExplicationsEcartsApi.issueDe(r.$1, r.$2);
    final d = r.$2['data'];
    final liste = issue != IssueExplication.ok
        ? const <ExplicationEcart>[]
        : d is List
            ? d.map(ExplicationEcart.lire).whereType<ExplicationEcart>().toList()
            : [if (ExplicationEcart.lire(d) case final e?) e];
    return (issue: issue, explications: liste, message: issue == IssueExplication.blOccupe ? messageBlOccupe(r.$2) : r.$2['msg'] as String?);
  }

  ReponseExplications _forcee() => (issue: force!, explications: const <ExplicationEcart>[], message: null);

  @override
  Future<ReponseExplications> lire(String blId) async {
    appels.add('GET $blId');
    return force != null ? _forcee() : _rep(table.lire(blId));
  }

  @override
  Future<ReponseExplications> ecrire(String blId, ExplicationEcart e, {required String clientRef, String? appareil}) async {
    appels.add('PUT $blId/${e.detailId} $clientRef');
    table.appareils.add(appareil);
    if (force != null) return _forcee();
    return _rep(table.ecrire(blId, e.detailId, {'motif': e.motif.code, 'detailConfonduId': e.detailConfonduId, 'commentaire': e.commentaire}, clientRef));
  }

  @override
  Future<ReponseExplications> supprimer(String blId, String detailId, {required String clientRef, String? appareil}) async {
    appels.add('DELETE $blId/$detailId $clientRef');
    table.appareils.add(appareil);
    return force != null ? _forcee() : _rep(table.supprimer(blId, detailId, clientRef));
  }
}

/// Commentaire fictif repérable dans les journaux (il ne doit jamais y apparaître).
const String commentaireFictifSecret = 'Carton FICTIF-7Q2 abimé';
