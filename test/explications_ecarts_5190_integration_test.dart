// INTÉGRATION (vrai client HTTP de la session contre le faux serveur Prestige) — Prestige Mobile V3 5.19.0 :
// explications des écarts du pointage BL, routes proposées au serveur (demande 89) :
//   GET v1/reception/{blId}/explications ; PUT / DELETE v1/reception/{blId}/explications/{detailId} + X-Client-Ref ;
//   capacité `explicationsEcarts: true` dans GET v1/reception/parametres ; 409 BL_CLOS ; 400 ; 404 de route ≠ 404 JSON.
// Le code est prêt pour le jour où le serveur aura la demande 89 ; sans elle, rien n'est demandé. Le commentaire n'est
// jamais journalisé. Données fictives.
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/api/session_expiree.dart';
import 'package:prestige_vente_app/horsligne/journal/journal_terminal.dart';
import 'package:prestige_vente_app/reception/controle_bl_serveur.dart';
import 'package:prestige_vente_app/reception/explications_ecarts.dart';

import 'outils/explications_ecarts_fictives.dart';
import 'outils/faux_serveur_prestige.dart';

void main() {
  late FauxServeurPrestige srv;
  late ApiService api;
  late TableExplicationsFictive table;
  late List<String> console;
  late DebugPrintCallback avant;

  setUp(() => avecVraiHttp(() async {
        SessionExpiree.instance = SessionExpiree();
        srv = FauxServeurPrestige();
        await srv.demarrer();
        await DioClient.cookieJar.deleteAll();
        api = ApiService(baseUrl: srv.base);
        expect(await api.login(DonneesFictives.login, DonneesFictives.motDePasse), isNotNull);
        table = TableExplicationsFictive()..installer(srv, 'bl1');
        console = [];
        avant = debugPrint;
        debugPrint = (String? m, {int? wrapWidth}) => console.add(m ?? '');
        JournalTerminal.instance = JournalTerminal();
        ControleBlServeur.instance.oublier();
      }));
  tearDown(() => avecVraiHttp(() async {
        debugPrint = avant;
        SessionExpiree.instance = SessionExpiree();
        ControleBlServeur.instance.oublier();
        await srv.arreter();
        await DioClient.cookieJar.deleteAll();
      }));

  Future<void> rienJournalise() async {
    await JournalTerminal.instance.idle;
    expect(JournalTerminal.instance.ajouts, 0);
    for (final l in console) {
      expect(l, isNot(contains('FICTIF-7Q2')));
    }
  }

  ExplicationEcart e(String id, {MotifEcart motif = MotifEcart.confusion, String? confondu = 'd2'}) => ExplicationEcart(
      detailId: id, motif: motif, detailConfonduId: confondu, commentaire: commentaireFictifSecret, auteur: 'Agent Essai', le: DateTime(2026, 12, 22));

  test('PUT : motif, produit confondu, commentaire et X-Client-Ref ; GET : explications du serveur ; DELETE', () => avecVraiHttp(() async {
        final c = DioExplicationsEcartsApi(() => api.dio);
        final w = await c.ecrire('bl1', e('d1'), clientRef: 'BLE-fictif-1');
        expect(w.issue, IssueExplication.ok);
        expect(w.explications.single.auteur, 'AGENT FICTIF UN');
        final r = srv.recuesSur('/reception/bl1/explications/d1').single;
        expect(r.methode, 'PUT');
        expect(r.clientRef, 'BLE-fictif-1');
        expect(r.corps, contains('"motif":"CONFUSION"'));
        expect(r.corps, contains('"detailConfonduId":"d2"'));
        expect(r.corps, contains('FICTIF-7Q2'));
        expect(r.corps, isNot(contains('auteur')), reason: 'l\'auteur est l\'utilisateur de la session (serveur)');
        final l = await c.lire('bl1');
        expect(l.issue, IssueExplication.ok);
        expect(l.explications.single.detailId, 'd1');
        expect(l.explications.single.commentaire, commentaireFictifSecret);
        expect(l.explications.single.le, table.maintenant.toLocal());
        final d = await c.supprimer('bl1', 'd1', clientRef: 'BLE-fictif-2');
        expect(d.issue, IssueExplication.ok);
        expect(srv.recuesSur('/reception/bl1/explications/d1').last.methode, 'DELETE');
        expect(srv.recuesSur('/reception/bl1/explications/d1').last.clientRef, 'BLE-fictif-2');
        expect((await c.lire('bl1')).explications, isEmpty);
        await rienJournalise();
      }));

  test('même X-Client-Ref envoyée deux fois : une seule écriture côté serveur', () => avecVraiHttp(() async {
        final c = DioExplicationsEcartsApi(() => api.dio);
        await c.ecrire('bl1', e('d1'), clientRef: 'BLE-fictif-3');
        await c.ecrire('bl1', e('d1'), clientRef: 'BLE-fictif-3');
        expect(table.appliquees, 1);
      }));

  test('refus : BL clos (409), motif refusé (400), BL inconnu (404 JSON), route absente (404 HTML / 405)', () => avecVraiHttp(() async {
        final c = DioExplicationsEcartsApi(() => api.dio);
        table.clos.add('bl1');
        expect((await c.ecrire('bl1', e('d1'), clientRef: 'BLE-x1')).issue, IssueExplication.blClos);
        table.clos.clear();
        srv.routes['PUT /reception/bl1/explications/d3'] =
            (_) => const ReponseLocale({'success': false, 'code': 'MOTIF', 'msg': 'Motif inconnu.'}, statut: 400);
        final refus = await c.ecrire('bl1', e('d3'), clientRef: 'BLE-x2');
        expect(refus.issue, IssueExplication.refusee);
        expect(refus.message, 'Motif inconnu.');
        srv.routes['GET /reception/bl9/explications'] = (_) => const ReponseLocale({'success': false, 'msg': 'Ce BL n\'existe pas.'}, statut: 404);
        expect((await c.lire('bl9')).issue, IssueExplication.refusee);
        srv.routes['GET /reception/bl8/explications'] = (_) => const ReponseLocale('<html><body>Not Found</body></html>', statut: 404);
        expect((await c.lire('bl8')).issue, IssueExplication.routeAbsente);
        srv.routes['DELETE /reception/bl7/explications/d1'] = (_) => const ReponseLocale('', statut: 405);
        expect((await c.supprimer('bl7', 'd1', clientRef: 'BLE-x3')).issue, IssueExplication.routeAbsente);
        srv.routes['GET /reception/bl6/explications'] = (_) => const ReponseLocale({'success': true}, statut: 200);
        expect((await c.lire('bl6')).issue, IssueExplication.erreur, reason: 'réponse sans data : illisible');
      }));

  // 5.23.0 : capacité `explicationsEcartsV2` (contrat définitif du 23/12) ; `explicationsEcarts` seul : garde_5230 /
  // explications_v2_5230_integration_test.
  test('capacité `explicationsEcartsV2` lue dans GET v1/reception/parametres ; service : serveur avec elle, terminal sans elle',
      () => avecVraiHttp(() async {
            srv.routes['GET /reception/parametres'] = (_) => const ReponseLocale({'success': true, 'controleBlCentralise': true, 'explicationsEcartsV2': true});
            await ControleBlServeur.instance.actualiser(api.dio);
            expect(ControleBlServeur.instance.explicationsEcarts, isTrue);
            final coffre = CoffreExplicationsMemoire();
            final s = ExplicationsEcarts(coffre: coffre, horsLigne: () => false)..api = () => DioExplicationsEcartsApi(() => api.dio);
            const ctx = (serveur: 'http://srv-fictif', officine: 'OFF-1');
            final r = await s.enregistrer(ctx, 'bl1', e('d1'));
            expect(r.issue, IssueEnregistrement.serveur);
            expect(coffre.entrees, isEmpty);
            expect((await s.charger(ctx, 'bl1')).keys, ['d1']);
            // Ancien serveur : capacité absente → aucune requête, terminal.
            srv.routes['GET /reception/parametres'] = (_) => const ReponseLocale({'success': true, 'controleBlCentralise': true});
            await ControleBlServeur.instance.actualiser(api.dio);
            expect(ControleBlServeur.instance.explicationsEcarts, isFalse);
            final avantRequetes = srv.recues.where((r) => r.chemin.contains('/explications')).length;
            final t = await s.enregistrer(ctx, 'bl1', e('d2', motif: MotifEcart.autre, confondu: null));
            expect(t.issue, IssueEnregistrement.terminal);
            expect(srv.recues.where((r) => r.chemin.contains('/explications')).length, avantRequetes);
            expect(coffre.entrees, hasLength(1));
            await rienJournalise();
          }));
}
