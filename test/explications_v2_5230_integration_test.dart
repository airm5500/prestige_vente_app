// INTÉGRATION (vrai client HTTP de la session contre le faux serveur Prestige) — Prestige Mobile V3 5.23.0 :
// explications des écarts du pointage BL gardées sur le serveur, CONTRAT DÉFINITIF de la demande 89 (23/12, recette
// 1410420ca ; faux serveur fidèle au code Java : outils/explications_v2_fictives.dart) :
//  - bascule SEULEMENT sur `explicationsEcartsV2: true` ; `explicationsEcarts` seul : aucune requête, terminal ;
//  - formes : GET `data` liste, PUT `data` objet (commentaire rendu, auteur, heure), DELETE 200 même sans explication ;
//  - chaque refus (msg tel quel) : 401 SESSION (reconnexion existante puis en attente), 403, 404 BL_INCONNU /
//    LIGNE_INCONNUE, 400 MOTIF / LIGNE_CONFONDUE / COMMENTAIRE / JSON / CLIENT_REF, 409 BL_OCCUPE, 409 CLIENT_REF,
//    500 ECHEC (en attente, même clé au renvoi) ; copie du terminal effacée seulement sur 200 ;
//  - reprise des explications créées sur le terminal avant la bascule ;
//  - serveur ancien (sans V2, paramètres absents) : aucune requête vers les explications, stockage de la 5.22.
// Le commentaire, l'auteur et l'appareil ne sont jamais journalisés. Données fictives.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/api/session_expiree.dart';
import 'package:prestige_vente_app/horsligne/journal/journal_terminal.dart';
import 'package:prestige_vente_app/reception/controle_bl_serveur.dart';
import 'package:prestige_vente_app/reception/explications_ecarts.dart';

import 'outils/explications_ecarts_fictives.dart' show commentaireFictifSecret;
import 'outils/explications_v2_fictives.dart';
import 'outils/faux_serveur_prestige.dart';

const _appareil = 'empreinte-fictive-0123456789abcdef';
const ContexteExplications _ctx = (serveur: 'http://srv-fictif', officine: 'OFF-1');

void main() {
  late FauxServeurPrestige srv;
  late ApiService api;
  late ServeurExplicationsV2 v2;
  late CoffreExplicationsMemoire coffre;
  late List<String> console;
  late DebugPrintCallback avant;

  setUp(() => avecVraiHttp(() async {
        SessionExpiree.instance = SessionExpiree();
        srv = FauxServeurPrestige();
        await srv.demarrer();
        await DioClient.cookieJar.deleteAll();
        api = ApiService(baseUrl: srv.base);
        expect(await api.login(DonneesFictives.login, DonneesFictives.motDePasse), isNotNull);
        v2 = ServeurExplicationsV2()..installer(srv, parametres: {'success': true, 'controleBlCentralise': true, 'explicationsEcartsV2': true});
        coffre = CoffreExplicationsMemoire();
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

  /// Service de l'application : capacité lue par ControleBlServeur (comme en production).
  ExplicationsEcarts service() =>
      ExplicationsEcarts(coffre: coffre, horloge: () => DateTime(2026, 12, 22, 10), horsLigne: () => false, appareil: () async => _appareil)
        ..api = () => DioExplicationsEcartsApi(() => api.dio);

  ExplicationEcart e(String id, {MotifEcart motif = MotifEcart.autre, String commentaire = commentaireFictifSecret, String? confondu}) =>
      ExplicationEcart(detailId: id, motif: motif, detailConfonduId: confondu, commentaire: commentaire, auteur: 'Agent Essai', le: DateTime(2026, 12, 22));

  int requetesExplications() => srv.recues.where((r) => r.chemin.contains('/explications')).length;

  Future<void> rienJournalise() async {
    await JournalTerminal.instance.idle;
    expect(JournalTerminal.instance.ajouts, 0);
    for (final l in console) {
      expect(l, isNot(contains('FICTIF-7Q2')));
      expect(l, isNot(contains('AGENT FICTIF')));
      expect(l, isNot(contains(_appareil)));
    }
  }

  group('bascule', () {
    test('`explicationsEcarts` seul (nom de départ) : rien n\'est activé, aucune requête, terminal', () => avecVraiHttp(() async {
          srv.routes['GET /reception/parametres'] = (_) => const ReponseLocale({'success': true, 'controleBlCentralise': true, 'explicationsEcarts': true});
          await ControleBlServeur.instance.actualiser(api.dio);
          expect(ControleBlServeur.instance.explicationsEcarts, isFalse);
          expect(ControleBlServeur.instance.explicationsEcartsV2, isFalse);
          final s = service();
          expect((await s.enregistrer(_ctx, 'bl1', e('d1'))).issue, IssueEnregistrement.terminal);
          expect((await s.charger(_ctx, 'bl1')).keys, ['d1']);
          expect(requetesExplications(), 0);
          expect(coffre.entrees, hasLength(1));
        }));

    test('`explicationsEcartsV2: true` : serveur ; annonce retirée : terminal de nouveau, aucune requête', () => avecVraiHttp(() async {
          await ControleBlServeur.instance.actualiser(api.dio);
          expect(ControleBlServeur.instance.explicationsEcartsV2, isTrue);
          final s = service();
          expect((await s.enregistrer(_ctx, 'bl1', e('d1'))).issue, IssueEnregistrement.serveur);
          expect(coffre.entrees, isEmpty);
          srv.routes['GET /reception/parametres'] = (_) => const ReponseLocale({'success': true, 'controleBlCentralise': true});
          await ControleBlServeur.instance.actualiser(api.dio);
          final n = requetesExplications();
          expect((await s.enregistrer(_ctx, 'bl1', e('d2'))).issue, IssueEnregistrement.terminal);
          expect(requetesExplications(), n);
        }));
  });

  group('formes du contrat', () {
    test('PUT : corps {motif, detailConfonduId, commentaire, appareil} + X-Client-Ref ; réponse rendue (commentaire, auteur, heure)', () => avecVraiHttp(() async {
          await ControleBlServeur.instance.actualiser(api.dio);
          final r = await service().enregistrer(_ctx, 'bl1', e('d1', motif: MotifEcart.confusion, confondu: 'd2', commentaire: 'Carton FICTIF-7Q2\nabimé 😀'));
          expect(r.issue, IssueEnregistrement.serveur);
          expect(r.explication!.commentaire, 'Carton FICTIF-7Q2 abimé', reason: 'texte RENDU par le serveur (émoji retiré)');
          expect(r.explication!.auteur, 'AGENT FICTIF UN');
          expect(r.explication!.le, DateTime(2026, 12, 22, 21, 5, 9));
          expect(r.explication!.detailConfonduId, 'd2');
          final put = srv.recuesSur('/reception/bl1/explications/d1').single;
          expect(put.methode, 'PUT');
          expect(put.clientRef, matches(RegExp(r'^BLE-[0-9a-f-]{36}$')));
          final corps = jsonDecode(put.corps) as Map;
          expect(corps.keys.toSet(), {'motif', 'detailConfonduId', 'commentaire', 'appareil'});
          expect(corps['appareil'], _appareil);
          await rienJournalise();
        }));

    test('GET : data liste ; DELETE sans corps, ?appareil=, 200 même sans explication', () => avecVraiHttp(() async {
          await ControleBlServeur.instance.actualiser(api.dio);
          final c = DioExplicationsEcartsApi(() => api.dio);
          final vide = await c.lire('bl1');
          expect(vide.issue, IssueExplication.ok);
          expect(vide.explications, isEmpty);
          final d = await c.supprimer('bl1', 'd3', clientRef: 'BLE-fictif-d3', appareil: _appareil);
          expect(d.issue, IssueExplication.ok, reason: 'aucune explication : 200 aussi');
          final req = srv.recuesSur('/reception/bl1/explications/d3').single;
          expect(req.methode, 'DELETE');
          expect(req.corps, isEmpty);
          expect(req.query['appareil'], _appareil);
          await c.ecrire('bl1', e('d1'), clientRef: 'BLE-fictif-1', appareil: _appareil);
          expect((await c.lire('bl1')).explications.single.detailId, 'd1');
        }));
  });

  group('refus (msg tel quel ; copie du terminal jamais effacée)', () {
    Future<(ResultatExplication, int)> essayer(ExplicationsEcarts s, ExplicationEcart x) async {
      final r = await s.enregistrer(_ctx, 'bl1', x);
      return (r, coffre.entrees.length);
    }

    test('403, 404 BL_INCONNU / LIGNE_INCONNUE, 400 LIGNE_CONFONDUE / COMMENTAIRE, 409 BL_OCCUPE', () => avecVraiHttp(() async {
          await ControleBlServeur.instance.actualiser(api.dio);
          final s = service();
          // Entrée en attente d'une autre ligne (réseau perdu) : doit survivre à tous les refus.
          v2.echecs = 1;
          expect((await s.enregistrer(_ctx, 'bl1', e('d3'))).issue, IssueEnregistrement.enAttente);
          v2.sansDroit = true;
          var (r, n) = await essayer(s, e('d1'));
          expect((r.issue, r.message, n), (IssueEnregistrement.refusee, 'Vous n\'avez pas le droit de modifier le pointage des BL.', 1));
          v2.sansDroit = false;
          (r, n) = await essayer(s, e('dX'));
          expect((r.issue, r.message, n), (IssueEnregistrement.refusee, 'Cette ligne de BL n\'existe pas.', 1));
          final b = await s.enregistrer(_ctx, 'bl9', e('dX'));
          expect((b.issue, b.message), (IssueEnregistrement.refusee, 'Ce BL n\'existe pas.'));
          (r, n) = await essayer(s, e('d1', motif: MotifEcart.confusion, confondu: 'd1'));
          expect((r.issue, r.message, n), (IssueEnregistrement.refusee, 'Le produit confondu doit être une autre ligne de ce BL.', 1));
          (r, n) = await essayer(s, e('d1', commentaire: 'y' * 201));
          expect((r.issue, r.message, n), (IssueEnregistrement.refusee, 'Commentaire trop long : 200 caractères au plus.', 1));
          expect(jsonDecode(srv.recuesSur('/reception/bl1/explications/d1').last.corps)['commentaire'], 'y' * 201, reason: 'jamais tronqué');
          (r, n) = await essayer(s, e('d1', commentaire: '😀😀'));
          expect((r.issue, r.message), (IssueEnregistrement.refusee, 'Les émojis et symboles spéciaux ne sont pas acceptés dans le commentaire.'));
          v2.occupes.add('bl1');
          (r, n) = await essayer(s, e('d1'));
          expect((r.issue, r.message, n), (IssueEnregistrement.refusee, 'BL ouvert par AGENT FICTIF DEUX sur TERMINAL FICTIF 2 depuis 10:00.', 1));
          v2.occupes.clear();
          expect(v2.table, isEmpty);
          await rienJournalise();
        }));

    test('400 MOTIF, JSON, CLIENT_REF (clé > 64) et 409 CLIENT_REF : refus, msg du serveur', () => avecVraiHttp(() async {
          await ControleBlServeur.instance.actualiser(api.dio);
          final c = DioExplicationsEcartsApi(() => api.dio);
          final longue = await c.ecrire('bl1', e('d1'), clientRef: 'K' * 65);
          expect((longue.issue, longue.message), (IssueExplication.refusee, 'Clé client trop longue.'));
          expect((await c.ecrire('bl1', e('d1'), clientRef: 'BLE-fictif-a')).issue, IssueExplication.ok);
          final autreLigne = await c.ecrire('bl1', e('d2'), clientRef: 'BLE-fictif-a');
          expect((autreLigne.issue, autreLigne.message), (IssueExplication.cleClient, 'Clé client déjà utilisée pour une autre ligne.'));
          final autreOp = await c.supprimer('bl1', 'd1', clientRef: 'BLE-fictif-a');
          expect(autreOp.issue, IssueExplication.cleClient);
          for (final (code, msg) in [('MOTIF', 'Motif de l\'écart inconnu.'), ('JSON', 'Demande illisible.')]) {
            srv.routes['PUT /reception/bl1/explications/d3'] = (_) => ReponseLocale({'success': false, 'code': code, 'msg': msg}, statut: 400);
            final r = await service().enregistrer(_ctx, 'bl1', e('d3'));
            expect((r.issue, r.message), (IssueEnregistrement.refusee, msg), reason: code);
          }
          // Service : 409 CLIENT_REF à l'écriture → refus, rien effacé.
          srv.routes['PUT /reception/bl1/explications/d3'] =
              (_) => const ReponseLocale({'success': false, 'code': 'CLIENT_REF', 'msg': 'Clé client déjà utilisée pour une autre ligne.'}, statut: 409);
          final r = await service().enregistrer(_ctx, 'bl1', e('d3'));
          expect((r.issue, r.message), (IssueEnregistrement.refusee, 'Clé client déjà utilisée pour une autre ligne.'));
          expect(coffre.entrees, isEmpty);
        }));

    test('500 ECHEC : en attente, renvoyée à l\'ouverture suivante avec la MÊME clé, effacée après le 200', () => avecVraiHttp(() async {
          await ControleBlServeur.instance.actualiser(api.dio);
          final s = service();
          v2.echecs = 1;
          final r = await s.enregistrer(_ctx, 'bl1', e('d1'));
          expect(r.issue, IssueEnregistrement.enAttente);
          expect(coffre.entrees, hasLength(1));
          final lues = await s.charger(_ctx, 'bl1');
          final cles = srv.recuesSur('/reception/bl1/explications/d1').map((q) => q.clientRef).toList();
          expect(cles, [r.explication!.clientRef, r.explication!.clientRef]);
          expect(coffre.entrees, isEmpty);
          expect(lues['d1']!.auteur, 'AGENT FICTIF UN');
          expect(v2.appliquees, 1);
        }));

    test('401 SESSION : traitement de session existant (reconnexion, requête rejouée), puis en attente ; même clé ensuite', () => avecVraiHttp(() async {
          await ControleBlServeur.instance.actualiser(api.dio);
          final s = service();
          SessionExpiree.instance = SessionExpiree()
            ..connecte = (() => true)
            ..reconnecter = (() async => true);
          v2.sansSession = true;
          final r = await s.enregistrer(_ctx, 'bl1', e('d1'));
          expect(SessionExpiree.instance.reconnexions, 1, reason: 'reconnexion de l\'intercepteur de session');
          expect(srv.recuesSur('/reception/bl1/explications/d1'), hasLength(2), reason: 'requête rejouée une fois');
          expect(r.issue, IssueEnregistrement.enAttente);
          v2.sansSession = false;
          await s.charger(_ctx, 'bl1');
          expect(srv.recuesSur('/reception/bl1/explications/d1').map((q) => q.clientRef).toSet(), {r.explication!.clientRef});
          expect(coffre.entrees, isEmpty);
        }));
  });

  test('reprise : explications du terminal (avant la bascule) envoyées une par une, sans écraser celle du serveur', () => avecVraiHttp(() async {
        final s = service();
        // Avant la bascule (serveur sans V2) : sur le terminal.
        await s.enregistrer(_ctx, 'bl1', e('d1', motif: MotifEcart.cassePerime));
        await s.enregistrer(_ctx, 'bl1', e('d2', motif: MotifEcart.erreurVente));
        expect(requetesExplications(), 0);
        v2.auteur = 'AGENT FICTIF TROIS';
        v2.ecrire('bl1', 'd2', jsonEncode({'motif': 'ERREUR_LIVRAISON'}), '');
        v2.auteur = 'AGENT FICTIF UN';
        await ControleBlServeur.instance.actualiser(api.dio);
        final lues = await s.charger(_ctx, 'bl1');
        expect(srv.recuesSur('/reception/bl1/explications/d2'), isEmpty, reason: 'le serveur fait foi');
        expect(srv.recuesSur('/reception/bl1/explications/d1').single.methode, 'PUT');
        expect(lues['d1']!.motif, MotifEcart.cassePerime);
        expect(lues['d2']!.motif, MotifEcart.erreurLivraison);
        expect(lues['d2']!.auteur, 'AGENT FICTIF TROIS');
        expect(coffre.entrees, isEmpty);
        await rienJournalise();
      }));

  test('serveur ancien (paramètres sans V2, puis route des paramètres absente) : aucune requête d\'explication, terminal 5.22', () => avecVraiHttp(() async {
        for (final p in [
          (_) => const ReponseLocale({'success': true, 'controleBlCentralise': true, 'reservationBl': true}),
          (_) => const ReponseLocale('<html>Not Found</html>', statut: 404),
        ]) {
          srv.routes['GET /reception/parametres'] = p;
          await ControleBlServeur.instance.actualiser(api.dio);
          expect(ControleBlServeur.instance.explicationsEcarts, isFalse);
          final s = service();
          final r = await s.enregistrer(_ctx, 'bl1', e('d1', commentaire: 'z' * 230));
          expect(r.issue, IssueEnregistrement.terminal);
          expect(r.explication!.commentaire, 'z' * 200, reason: 'troncature de la 5.22');
          expect((await s.charger(_ctx, 'bl1')).keys, ['d1']);
          expect((await s.supprimer(_ctx, 'bl1', 'd1', existante: r.explication)).issue, IssueEnregistrement.terminal);
          expect(coffre.entrees, isEmpty);
        }
        expect(requetesExplications(), 0);
      }));
}
