// 5.20.0 — Explications des écarts du pointage BL : corrections préparant le contrat de la demande 89 (réponse du
// serveur du 22/12, demande pas encore réalisée côté serveur).
//  1. identifiant du terminal : `appareil` dans le corps du PUT, `?appareil=` dans l'URL du DELETE, DELETE SANS corps
//     (Payara refuse en 400) ; même identifiant que la présence BL 5.17.0 ; renvois en attente compris ;
//  2. 409 `BL_OCCUPE` (BL tenu par un autre terminal) : refus « BL ouvert sur un autre terminal », RIEN effacé,
//     l'entrée en attente reste en attente ; 409 sans code reconnu : refus sans effacement ; seul `BL_CLOS` efface ;
//  3. modifiable / effaçable après entrée en stock ; clé X-Client-Ref neuve par modification, même clé au renvoi ;
//     copie locale effacée dès 200.
// Données fictives uniquement.
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/api/session_expiree.dart';
import 'package:prestige_vente_app/reception/controle_bl_serveur.dart';
import 'package:prestige_vente_app/reception/explications_ecarts.dart';

import 'outils/explications_ecarts_fictives.dart';
import 'outils/faux_serveur_prestige.dart';

const ContexteExplications _ctx = (serveur: 'http://srv-fictif:8080/prestige/api/v1', officine: 'OFF-FICTIVE-1');
const _appareil = 'a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f90';

ExplicationEcart _e(String id, {MotifEcart motif = MotifEcart.autre, String commentaire = 'carton ouvert'}) =>
    ExplicationEcart(detailId: id, motif: motif, commentaire: commentaire, auteur: 'Agent Essai', le: DateTime(2026, 12, 22, 10));

void main() {
  late CoffreExplicationsMemoire coffre;
  late TableExplicationsFictive table;
  late FauxExplicationsApi api;
  var horsLigne = false;

  ExplicationsEcarts service() => ExplicationsEcarts(
      coffre: coffre, horloge: () => DateTime(2026, 12, 22, 10), capacite: () => true, horsLigne: () => horsLigne, appareil: () async => _appareil)
    ..api = () => api;

  setUp(() {
    coffre = CoffreExplicationsMemoire();
    table = TableExplicationsFictive();
    api = FauxExplicationsApi(table);
    horsLigne = false;
    ControleBlServeur.instance.oublier();
  });

  group('issues', () {
    test('409 : BL_CLOS seul garde l\'effacement ; BL_OCCUPE et 409 sans code : refus distincts', () {
      expect(DioExplicationsEcartsApi.issueDe(409, {'code': 'BL_CLOS'}), IssueExplication.blClos);
      expect(DioExplicationsEcartsApi.issueDe(409, {'success': false, 'code': 'BL_OCCUPE'}), IssueExplication.blOccupe);
      expect(DioExplicationsEcartsApi.issueDe(409, {'success': false}), IssueExplication.conflit);
      expect(DioExplicationsEcartsApi.issueDe(409, '<html>Conflict</html>'), IssueExplication.conflit);
      expect(messageBlOccupe({'utilisateur': 'AGENT FICTIF DEUX', 'nomAppareil': 'TERMINAL FICTIF 2'}),
          'BL ouvert sur un autre terminal (AGENT FICTIF DEUX, appareil TERMINAL FICTIF 2) : explication non enregistrée.');
      expect(messageBlOccupe(null), startsWith('BL ouvert sur un autre terminal'));
    });
  });

  group('BL tenu par un autre terminal (409 BL_OCCUPE)', () {
    test('enregistrement : refus affiché, rien effacé (copies en attente gardées), rien de gardé de la saisie', () async {
      final s = service();
      horsLigne = true;
      expect((await s.enregistrer(_ctx, 'bl1', _e('d3'))).issue, IssueEnregistrement.enAttente);
      horsLigne = false;
      table.occupes.add('bl1');
      final r = await s.enregistrer(_ctx, 'bl1', _e('d1'));
      expect(r.issue, IssueEnregistrement.refusee);
      expect(r.message, contains('BL ouvert sur un autre terminal'));
      expect(coffre.entrees, hasLength(1), reason: 'l\'entrée d3 en attente n\'est pas effacée');
    });

    test('renvoi des entrées en attente : elles restent en attente, même clé au renvoi une fois le BL libre', () async {
      final s = service();
      horsLigne = true;
      await s.enregistrer(_ctx, 'bl1', _e('d3'));
      horsLigne = false;
      table.occupes.add('bl1');
      expect(await s.envoyerEnAttente(_ctx, 'bl1'), 1);
      expect(coffre.entrees, hasLength(1));
      expect(table.table['bl1'], isNull);
      final cle1 = api.appels.last.split(' ').last;
      table.occupes.clear();
      expect(await s.envoyerEnAttente(_ctx, 'bl1'), 0);
      expect(api.appels.last.split(' ').last, cle1, reason: 'même X-Client-Ref au renvoi');
      expect(coffre.entrees, isEmpty, reason: 'copie locale effacée dès 200');
      expect(table.table['bl1']!.keys, ['d3']);
    });

    test('suppression : refus, l\'explication reste (rien effacé)', () async {
      final s = service();
      final w = await s.enregistrer(_ctx, 'bl1', _e('d1'));
      table.occupes.add('bl1');
      final r = await s.supprimer(_ctx, 'bl1', 'd1', existante: w.explication);
      expect(r.issue, IssueEnregistrement.refusee);
      expect(r.message, contains('autre terminal'));
      expect(table.table['bl1']!.keys, ['d1']);
    });

    test('409 sans code reconnu : refus sans effacement ; BL_CLOS (jamais envoyé) : effacement gardé', () async {
      final s = service();
      horsLigne = true;
      await s.enregistrer(_ctx, 'bl1', _e('d3'));
      horsLigne = false;
      api.force = IssueExplication.conflit;
      expect((await s.enregistrer(_ctx, 'bl1', _e('d1'))).issue, IssueEnregistrement.refusee);
      expect(await s.envoyerEnAttente(_ctx, 'bl1'), 1);
      expect(coffre.entrees, hasLength(1));
      api.force = IssueExplication.blClos;
      await s.envoyerEnAttente(_ctx, 'bl1');
      expect(coffre.entrees, isEmpty);
    });
  });

  group('clés et modifications', () {
    test('clé X-Client-Ref neuve à chaque modification ; explication modifiable puis effaçable (après entrée en stock)', () async {
      final s = service();
      await s.enregistrer(_ctx, 'bl1', _e('d1', commentaire: 'premier'));
      final w = await s.enregistrer(_ctx, 'bl1', _e('d1', commentaire: 'modifie'));
      final d = await s.supprimer(_ctx, 'bl1', 'd1', existante: w.explication);
      expect(d.issue, IssueEnregistrement.serveur);
      final cles = api.appels.map((a) => a.split(' ').last).toList();
      expect(cles.toSet(), hasLength(3), reason: 'une clé par modification / suppression');
      expect(table.appliquees, 3);
      expect(table.appareils, [_appareil, _appareil, _appareil]);
    });
  });

  group('HTTP (faux serveur Prestige)', () {
    late FauxServeurPrestige srv;
    late ApiService apiSession;
    setUp(() => avecVraiHttp(() async {
          SessionExpiree.instance = SessionExpiree();
          srv = FauxServeurPrestige();
          await srv.demarrer();
          await DioClient.cookieJar.deleteAll();
          apiSession = ApiService(baseUrl: srv.base);
          expect(await apiSession.login(DonneesFictives.login, DonneesFictives.motDePasse), isNotNull);
          table.installer(srv, 'bl1');
        }));
    tearDown(() => avecVraiHttp(() async {
          SessionExpiree.instance = SessionExpiree();
          await srv.arreter();
          await DioClient.cookieJar.deleteAll();
        }));

    test('appareil dans le corps du PUT, dans l\'URL du DELETE ; DELETE sans corps', () => avecVraiHttp(() async {
          final c = DioExplicationsEcartsApi(() => apiSession.dio);
          expect((await c.ecrire('bl1', _e('d1'), clientRef: 'BLE-fictif-1', appareil: _appareil)).issue, IssueExplication.ok);
          final put = srv.recuesSur('/reception/bl1/explications/d1').single;
          expect(put.corps, contains('"appareil":"$_appareil"'));
          expect(put.query, isEmpty);
          expect((await c.supprimer('bl1', 'd1', clientRef: 'BLE-fictif-2', appareil: _appareil)).issue, IssueExplication.ok);
          final del = srv.recuesSur('/reception/bl1/explications/d1').last;
          expect(del.methode, 'DELETE');
          expect(del.query['appareil'], _appareil);
          expect(del.corps, isEmpty, reason: 'Payara refuse un DELETE avec corps (400)');
          expect(del.clientRef, 'BLE-fictif-2');
        }));

    test('409 BL_OCCUPE en vrai HTTP : issue distincte, message « BL ouvert sur un autre terminal »', () => avecVraiHttp(() async {
          table.occupes.add('bl1');
          final c = DioExplicationsEcartsApi(() => apiSession.dio);
          final r = await c.ecrire('bl1', _e('d1'), clientRef: 'BLE-fictif-3', appareil: _appareil);
          expect(r.issue, IssueExplication.blOccupe);
          // 5.23.0 (contrat définitif) : `msg` du serveur affiché tel quel ; sans `msg` : message de la 5.20 (messageBlOccupe).
          expect(r.message, 'Ce BL est ouvert sur un autre terminal.');
          final d = await c.supprimer('bl1', 'd1', clientRef: 'BLE-fictif-4', appareil: _appareil);
          expect(d.issue, IssueExplication.blOccupe);
        }));
  });
}
