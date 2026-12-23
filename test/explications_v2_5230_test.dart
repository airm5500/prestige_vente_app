// 5.23.0 — Explications des écarts du pointage BL gardées sur le serveur (demande 89, contrat définitif du 23/12) :
// règles du service, sans HTTP (client en mémoire sur le faux serveur du contrat, outils/explications_v2_fictives.dart) :
//  - issues : 409 CLIENT_REF distinct, 404 BL_INCONNU / LIGNE_INCONNUE par leur code ; lecture du serveur : commentaire
//    RENDU gardé tel quel ;
//  - serveur V2 : plus de troncature locale ; sans V2 : troncature de la 5.22 ;
//  - copie du terminal effacée seulement sur 200 ; entrée en attente refusée pour de bon : gardée, marquée refusée,
//    plus renvoyée ; 409 BL_OCCUPE : reste en attente ; 500 : même clé au renvoi ;
//  - DELETE envoyé aussi pour une entrée en attente (200 même sans explication) ;
//  - reprise des explications du terminal créées avant la bascule : une clé par entrée, le serveur fait foi ;
//  - aucun effacement global hors d'un 409 BL_CLOS explicite (statut du BL ignoré avec V2) ;
//  - clé X-Client-Ref : 40 caractères (≤ 64) ; rien de saisi dans toString.
// Données fictives uniquement.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/models/bon_livraison.dart';
import 'package:prestige_vente_app/api/models/bon_livraison_item.dart';
import 'package:prestige_vente_app/providers/bl_control_provider.dart';
import 'package:prestige_vente_app/reception/controle_bl_serveur.dart';
import 'package:prestige_vente_app/reception/explications_ecarts.dart';

import 'outils/explications_v2_fictives.dart';

const ContexteExplications _ctx = (serveur: 'http://srv-fictif:8080/prestige/api/v1', officine: 'OFF-FICTIVE-1');
const _appareil = 'a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f90';

ExplicationEcart _e(String id, {MotifEcart motif = MotifEcart.autre, String commentaire = 'carton ouvert', String? confondu}) => ExplicationEcart(
    detailId: id, motif: motif, detailConfonduId: confondu, commentaire: commentaire, auteur: 'Agent Essai', le: DateTime(2026, 12, 22, 10));

void main() {
  late CoffreExplicationsMemoire coffre;
  late ServeurExplicationsV2 srv;
  late ClientExplicationsV2 api;
  var horsLigne = false;
  var v2 = true;

  ExplicationsEcarts service() => ExplicationsEcarts(
      coffre: coffre, horloge: () => DateTime(2026, 12, 22, 10), capacite: () => v2, horsLigne: () => horsLigne, appareil: () async => _appareil)
    ..api = () => api;

  setUp(() {
    coffre = CoffreExplicationsMemoire();
    srv = ServeurExplicationsV2();
    api = ClientExplicationsV2(srv);
    horsLigne = false;
    v2 = true;
    ControleBlServeur.instance.oublier();
  });

  group('issues et lecture', () {
    test('409 CLIENT_REF distinct de BL_OCCUPE et du 409 inconnu ; 404 par code (BL_INCONNU, LIGNE_INCONNUE) ; 400 CLIENT_REF', () {
      expect(DioExplicationsEcartsApi.issueDe(409, {'success': false, 'code': 'CLIENT_REF', 'msg': 'x'}), IssueExplication.cleClient);
      expect(DioExplicationsEcartsApi.issueDe(409, {'success': false, 'code': 'BL_OCCUPE'}), IssueExplication.blOccupe);
      expect(DioExplicationsEcartsApi.issueDe(409, {'success': false}), IssueExplication.conflit);
      expect(DioExplicationsEcartsApi.issueDe(404, {'success': false, 'code': 'BL_INCONNU', 'msg': 'Ce BL n\'existe pas.'}), IssueExplication.refusee);
      expect(DioExplicationsEcartsApi.issueDe(404, {'success': false, 'code': 'LIGNE_INCONNUE', 'msg': 'Cette ligne de BL n\'existe pas.'}), IssueExplication.refusee);
      expect(DioExplicationsEcartsApi.issueDe(404, '<html>Not Found</html>'), IssueExplication.routeAbsente);
      expect(DioExplicationsEcartsApi.issueDe(400, {'success': false, 'code': 'CLIENT_REF', 'msg': 'Clé client trop longue.'}), IssueExplication.refusee);
      expect(DioExplicationsEcartsApi.issueDe(500, {'success': false, 'code': 'ECHEC'}), IssueExplication.erreur);
      expect(DioExplicationsEcartsApi.issueDe(500, null), IssueExplication.erreur);
      expect(DioExplicationsEcartsApi.issueDe(401, {'success': false, 'code': 'SESSION'}), IssueExplication.session);
      expect(DioExplicationsEcartsApi.issueDe(403, {'success': false, 'interdit': true, 'msg': 'x'}), IssueExplication.interdit);
    });

    test('réponse du serveur : commentaire RENDU gardé tel quel (aucune troncature), auteur, heure sans zone', () {
      final long = 'a' * 230;
      final e = ExplicationEcart.lire(
          {'detailId': 'd1', 'motif': 'AUTRE', 'detailConfonduId': null, 'commentaire': long, 'auteur': 'AGENT FICTIF UN', 'le': '2026-12-22T21:05:09'},
          serveur: true)!;
      expect(e.commentaire, long);
      expect(e.auteur, 'AGENT FICTIF UN');
      expect(e.le, DateTime(2026, 12, 22, 21, 5, 9));
      expect(auteurHeureExplication(e), 'Par AGENT FICTIF UN · 22/12 21:05');
      expect(auteurHeureExplication(ExplicationEcart(detailId: 'd', motif: MotifEcart.autre, le: DateTime.fromMillisecondsSinceEpoch(0))), '');
      expect(e.refus, '');
      expect(ExplicationEcart.lire({'detailId': 'd1', 'motif': 'AUTRE', 'refus': 'x', 'reprise': true}, serveur: true)!.refus, '',
          reason: 'champs du terminal jamais lus dans une réponse du serveur');
    });

    test('clé X-Client-Ref : « BLE- » + UUID v4, 40 caractères (≤ 64), neuve à chaque appel', () {
      final a = nouvelleCleExplication(), b = nouvelleCleExplication();
      expect(a, matches(RegExp(r'^BLE-[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
      expect(a.length, 40);
      expect(a.length, lessThanOrEqualTo(longueurMaxCleExplication));
      expect(a, isNot(b));
    });

    test('toString : ni commentaire, ni auteur, ni message de refus', () {
      final e = _e('d1', commentaire: 'SECRET-FICTIF').copie(refus: 'Refus FICTIF-REFUS', aEnvoyer: true);
      final ex = ExplicationEcart(detailId: 'd1', motif: MotifEcart.autre, auteur: 'NOM FICTIF', le: DateTime(2026));
      expect('$e', isNot(contains('SECRET')));
      expect('$e', isNot(contains('FICTIF-REFUS')));
      expect('$e', contains('refusée'));
      expect('$ex', isNot(contains('NOM FICTIF')));
    });
  });

  group('commentaire', () {
    test('serveur V2 : 201 caractères envoyés entiers, 400 COMMENTAIRE affiché (msg du serveur), rien gardé ni tronqué', () async {
      final r = await service().enregistrer(_ctx, 'bl1', _e('d1', commentaire: 'x' * 201));
      expect(r.issue, IssueEnregistrement.refusee);
      expect(r.message, 'Commentaire trop long : 200 caractères au plus.');
      expect(coffre.entrees, isEmpty);
      expect(srv.table, isEmpty);
    });

    test('serveur V2 : texte RENDU par le serveur affiché (émojis retirés, retours à la ligne)', () async {
      final r = await service().enregistrer(_ctx, 'bl1', _e('d1', commentaire: 'carton\nouvert 😀  côté'));
      expect(r.issue, IssueEnregistrement.serveur);
      expect(r.explication!.commentaire, 'carton ouvert côté');
      expect(r.explication!.auteur, 'AGENT FICTIF UN');
      expect(r.explication!.le, DateTime(2026, 12, 22, 21, 5, 9));
    });

    test('sans V2 : troncature de la 5.22 (200), sur le terminal', () async {
      v2 = false;
      final r = await service().enregistrer(_ctx, 'bl1', _e('d1', commentaire: 'x' * 201));
      expect(r.issue, IssueEnregistrement.terminal);
      expect(r.explication!.commentaire, 'x' * 200);
      expect(api.appels, isEmpty);
      expect(nettoyerCommentaireEcart('a\nb  c'), 'a b c');
      expect(nettoyerCommentaireEcart('y' * 300).length, 300);
    });
  });

  group('n\'effacer que sur 200', () {
    test('refus à l\'écriture (403, 404, 400, 409 BL_OCCUPE, 409 CLIENT_REF) : l\'entrée en attente d\'une autre ligne reste', () async {
      final s = service();
      horsLigne = true;
      await s.enregistrer(_ctx, 'bl1', _e('d3'));
      horsLigne = false;
      expect(coffre.entrees, hasLength(1));
      srv.sansDroit = true;
      expect((await s.enregistrer(_ctx, 'bl1', _e('d1'))).message, 'Vous n\'avez pas le droit de modifier le pointage des BL.');
      srv.sansDroit = false;
      expect((await s.enregistrer(_ctx, 'bl1', _e('dX'))).message, 'Cette ligne de BL n\'existe pas.');
      expect((await s.enregistrer(_ctx, 'bl1', _e('d1', motif: MotifEcart.confusion, confondu: 'd1'))).message,
          'Le produit confondu doit être une autre ligne de ce BL.');
      srv.occupes.add('bl1');
      final occ = await s.enregistrer(_ctx, 'bl1', _e('d1'));
      expect(occ.issue, IssueEnregistrement.refusee);
      expect(occ.message, 'BL ouvert par AGENT FICTIF DEUX sur TERMINAL FICTIF 2 depuis 10:00.', reason: 'msg tel quel');
      srv.occupes.clear();
      expect(coffre.entrees, hasLength(1), reason: 'aucun refus n\'efface la copie du terminal');
    });

    test('500 ECHEC : en attente ; renvoi plus tard avec la MÊME clé ; effacée après le 200', () async {
      final s = service();
      srv.echecs = 1;
      final r = await s.enregistrer(_ctx, 'bl1', _e('d1'));
      expect(r.issue, IssueEnregistrement.enAttente);
      final cle = r.explication!.clientRef;
      expect(coffre.entrees, hasLength(1));
      final lues = await s.charger(_ctx, 'bl1');
      expect(api.appels.where((a) => a.startsWith('PUT')).map((a) => a.split(' ').last), [cle, cle]);
      expect(coffre.entrees, isEmpty);
      expect(lues['d1']!.auteur, 'AGENT FICTIF UN');
      expect(srv.appliquees, 1);
    });

    test('entrée en attente refusée pour de bon au renvoi (403) : gardée, marquée refusée, plus renvoyée ; « Modifier » : clé neuve, 200', () async {
      final s = service();
      horsLigne = true;
      final attente = await s.enregistrer(_ctx, 'bl1', _e('d1'));
      horsLigne = false;
      srv.sansDroit = true;
      expect(await s.envoyerEnAttente(_ctx, 'bl1'), 0);
      expect(coffre.entrees, hasLength(1), reason: 'jamais effacée sans 200');
      final lues = await s.charger(_ctx, 'bl1');
      expect(lues['d1']!.refus, 'Vous n\'avez pas le droit de modifier le pointage des BL.');
      final puts = api.appels.where((a) => a.startsWith('PUT')).length;
      await s.charger(_ctx, 'bl1');
      expect(api.appels.where((a) => a.startsWith('PUT')).length, puts, reason: 'refusée : plus renvoyée automatiquement');
      srv.sansDroit = false;
      final m = await s.enregistrer(_ctx, 'bl1', _e('d1', commentaire: 'corrige'));
      expect(m.issue, IssueEnregistrement.serveur);
      expect(api.appels.last.split(' ').last, isNot(attente.explication!.clientRef), reason: 'clé neuve à chaque modification');
      expect(coffre.entrees, isEmpty);
    });

    test('409 CLIENT_REF au renvoi : refusée (la même clé échouerait toujours), gardée ; 409 BL_OCCUPE : reste en attente', () async {
      final s = service();
      horsLigne = true;
      final a = await s.enregistrer(_ctx, 'bl1', _e('d1'));
      horsLigne = false;
      srv.occupes.add('bl1');
      expect(await s.envoyerEnAttente(_ctx, 'bl1'), 1, reason: 'BL tenu ailleurs : reste en attente');
      expect((await s.charger(_ctx, 'bl1'))['d1']!.refus, '');
      srv.occupes.clear();
      // La clé de d1 a déjà servi à une autre ligne (cas fabriqué) : 409 CLIENT_REF (contrôlé avant tout le reste).
      srv.ecrire('bl1', 'd2', jsonEncode({'motif': 'AUTRE'}), a.explication!.clientRef);
      expect(await s.envoyerEnAttente(_ctx, 'bl1'), 0);
      final lues = await s.charger(_ctx, 'bl1');
      expect(lues['d1']!.refus, 'Clé client déjà utilisée pour une autre ligne.');
      expect(coffre.entrees, hasLength(1));
    });

    test('suppression : DELETE envoyé même pour une entrée en attente (200 même sans explication) ; refus : rien effacé', () async {
      final s = service();
      horsLigne = true;
      final a = await s.enregistrer(_ctx, 'bl1', _e('d1'));
      horsLigne = false;
      final d = await s.supprimer(_ctx, 'bl1', 'd1', existante: a.explication);
      expect(d.issue, IssueEnregistrement.serveur);
      expect(api.appels.last, startsWith('DELETE bl1/d1 BLE-'));
      expect(coffre.entrees, isEmpty);
      final w = await s.enregistrer(_ctx, 'bl1', _e('d2'));
      srv.occupes.add('bl1');
      final refus = await s.supprimer(_ctx, 'bl1', 'd2', existante: w.explication);
      expect(refus.issue, IssueEnregistrement.refusee);
      expect(srv.table.keys, ['d2']);
    });

    test('sans V2 : suppression d\'une entrée du terminal sans aucun appel (5.22)', () async {
      v2 = false;
      final s = service();
      final a = await s.enregistrer(_ctx, 'bl1', _e('d1'));
      expect((await s.supprimer(_ctx, 'bl1', 'd1', existante: a.explication)).issue, IssueEnregistrement.terminal);
      expect(api.appels, isEmpty);
      expect(coffre.entrees, isEmpty);
    });
  });

  group('reprise des explications créées avant la bascule (5.19 à 5.22)', () {
    test('une clé par entrée ; ligne déjà expliquée sur le serveur : celle du serveur gardée, copie locale effacée', () async {
      v2 = false;
      final avant = service();
      await avant.enregistrer(_ctx, 'bl1', _e('d1', motif: MotifEcart.cassePerime, commentaire: 'boite ecrasee'));
      await avant.enregistrer(_ctx, 'bl1', _e('d2', motif: MotifEcart.erreurVente));
      await avant.enregistrer(_ctx, 'bl1', _e('d3', motif: MotifEcart.autre));
      expect(api.appels, isEmpty);
      // Le serveur a déjà une explication de d2 (écrite ailleurs).
      srv.auteur = 'AGENT FICTIF TROIS';
      srv.ecrire('bl1', 'd2', jsonEncode({'motif': 'ERREUR_LIVRAISON', 'commentaire': 'vue au web'}), '');
      srv.auteur = 'AGENT FICTIF UN';
      v2 = true;
      final lues = await service().charger(_ctx, 'bl1');
      final puts = api.appels.where((a) => a.startsWith('PUT')).toList();
      expect(puts.map((a) => a.split(' ')[1]), ['bl1/d1', 'bl1/d3'], reason: 'd2 jamais envoyée : le serveur fait foi');
      expect(puts.map((a) => a.split(' ').last).toSet(), hasLength(2), reason: 'une clé par entrée');
      expect(api.appels.first, 'GET bl1', reason: 'lecture du serveur avant la reprise');
      expect(lues['d2']!.motif, MotifEcart.erreurLivraison);
      expect(lues['d2']!.auteur, 'AGENT FICTIF TROIS');
      expect(lues['d1']!.commentaire, 'boite ecrasee');
      expect(lues['d1']!.auteur, 'AGENT FICTIF UN', reason: 'auteur de la session du serveur');
      expect(coffre.entrees, isEmpty);
      // Ouverture suivante : rien de plus envoyé.
      final n = api.appels.length;
      await service().charger(_ctx, 'bl1');
      expect(api.appels.sublist(n), ['GET bl1']);
    });

    test('reprise interrompue (500) : même clé au renvoi, de nouveau comparée au serveur', () async {
      v2 = false;
      await service().enregistrer(_ctx, 'bl1', _e('d1'));
      v2 = true;
      srv.echecs = 1;
      await service().charger(_ctx, 'bl1');
      expect(coffre.entrees, hasLength(1));
      final cle1 = api.appels.lastWhere((a) => a.startsWith('PUT')).split(' ').last;
      await service().charger(_ctx, 'bl1');
      final cles = api.appels.where((a) => a.startsWith('PUT')).map((a) => a.split(' ').last).toList();
      expect(cles, [cle1, cle1]);
      expect(coffre.entrees, isEmpty);
      expect(srv.appliquees, 1);
    });

    test('lecture du serveur impossible : rien envoyé, copies gardées et affichées', () async {
      v2 = false;
      await service().enregistrer(_ctx, 'bl1', _e('d1'));
      v2 = true;
      api.reseauCoupe = true;
      final lues = await service().charger(_ctx, 'bl1');
      expect(lues.keys, ['d1']);
      expect(api.appels, ['GET bl1']);
      expect(coffre.entrees, hasLength(1));
    });
  });

  group('effacement global', () {
    BlControlProvider provider(String statut, ExplicationsEcarts s) {
      final p = BlControlProvider(_ApiStatut(statut))..explicationsEcarts = () => s;
      return p;
    }

    test('serveur V2 : statut « CLOS » du BL ignoré (aucun effacement hors 409 BL_CLOS explicite) ; sans V2 : 5.22', () async {
      v2 = false;
      await service().enregistrer(_ctx, 'bl1', _e('d1'));
      v2 = true;
      api.reseauCoupe = true;
      final p = provider('CLOS', service());
      await p.fetchBonsLivraison();
      await p.selectBonLivraison(p.bonsLivraison.first);
      final ctx = p.contexteExplications;
      // Contexte du fournisseur : copie écrite avec son contexte.
      coffre.entrees.clear();
      v2 = false;
      await service().enregistrer(ctx, 'bl1', _e('d1'));
      v2 = true;
      await p.chargerExplications();
      expect(coffre.entrees, hasLength(1), reason: 'V2 : rien effacé par le statut');
      expect(p.explication('d1'), isNotNull);
      v2 = false;
      await p.chargerExplications();
      expect(coffre.entrees, isEmpty, reason: 'sans V2 : effacement par le statut, comme en 5.22');
    });

    test('rapport PDF : explications refusées exclues ; affichées sous la ligne', () async {
      final s = service();
      final p = provider('EN_COURS', s);
      await p.fetchBonsLivraison();
      await p.selectBonLivraison(p.bonsLivraison.first);
      horsLigne = true;
      await p.enregistrerExplication(_e('d1'));
      horsLigne = false;
      srv.sansDroit = true;
      await p.chargerExplications();
      expect(p.explication('d1')!.refus, isNotEmpty);
      expect(p.explications, isEmpty);
    });
  });
}

class _ApiStatut extends ApiService {
  _ApiStatut(this.statut) : super(baseUrl: 'http://srv-fictif.local');
  final String statut;
  @override
  Future<List<BonLivraison>> getBonsLivraison({String query = '', String? dtStart, String? dtEnd}) async => [
        BonLivraison(id: 'bl1', ref: 'BL-FICTIF-1', grossiste: 'GROSSISTE FICTIF', date: '22/12/2026', nbreLignes: 3, montantTotal: 0, statutTraitement: statut, strStatut: ''),
      ];
  @override
  Future<List<BonLivraisonItem>> getBonLivraisonItems(String blId) async => const [];
}
