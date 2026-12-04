// INTÉGRATION — 5.8.0 (Réserve) : client du contrôle PAR POINTAGE contre un serveur local en VRAI HTTP, réglé comme le
// code du serveur (plan/03122026, b8898d03 : SuggestionReserveRessource.pointage / controler,
// SuggestionReserveServiceImpl, PointageControle) — cas de la notice § 5 :
//  - « réserve → rayon » et « rayon → réserve » : théorique de la bonne destination ;
//  - sorti > 1, réel à 0, égal, supérieur, inférieur ; corps en NOMBRES ;
//  - vente entre l'ouverture et la validation : rapport au théorique relu à la validation ;
//  - appel forcé avec un produit non pointé : refus « Stock réel non saisi » tel quel ;
//  - deux appareils : le second reçoit « déjà contrôlée » ;
//  - contrôle d'avant le 03/12 : rapport sans pointage ;
//  - après la validation : aucun mouvement (stocks rayon et réserve identiques, aucune autre route appelée) ;
//  - serveur sans la route : 404 reconnu (ancien contrôle) ; 403 « Voir les suggestions » : suggestions plus proposées.
// Données fictives.
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/droits/droits_modules.dart';
import 'package:prestige_vente_app/reserve/reserve_api.dart';
import 'package:prestige_vente_app/reserve/reserve_models.dart';
import 'package:prestige_vente_app/serveur/client_prestige.dart';

import 'outils/reserve_580_fictive.dart';
import 'outils/serveur_json_local.dart';

void main() {
  late ServeurJsonLocal srv;
  late ReserveApi api;
  late SimulationPointage sim;
  setUp(() => avecVraiHttp(() async {
        srv = ServeurJsonLocal();
        sim = SimulationPointage()..brancher(srv);
        await srv.demarrer();
        api = ReserveApi(ClientPrestige(() => srv.base, delaiConnexion: const Duration(seconds: 2), delaiReponse: const Duration(seconds: 2)));
        DroitsModules.instance.fixer(reserveDedie: true, reserveSuggestions: true);
      }));
  tearDown(() => avecVraiHttp(() async {
        await srv.arreter();
        DroitsModules.instance.oublier();
      }));

  test('les deux sens : théorique de la destination (rayon / réserve)', () => avecVraiHttp(() async {
        final r = await api.pointage('S-PT-1');
        expect(srv.recues.single.methode, 'GET');
        expect(srv.recues.single.chemin, endsWith('/suggestion-reserve/S-PT-1/pointage'));
        expect(r.sens, SensReserve.versRayon);
        expect([for (final l in r.lignes) l.theorique], [9, 5, 0]);
        final s = await api.pointage('S-PT-2');
        expect(s.destination, 'réserve');
        expect(s.lignes.single.theorique, 20);
      }));

  test('validation : nombres envoyés, réels 0 / égal / plus / moins, message et rapport', () => avecVraiHttp(() async {
        final r = await api.controlerPointage('S-PT-1', {'D1': 12, 'D2': 0, 'D3': 0}, observation: ' RAS ');
        final corps = srv.recuesSur('/controler').single.json;
        expect(corps, {
          'observation': 'RAS',
          'lignes': [
            {'lg_SUGGESTION_RESERVE_DETAIL_ID': 'D1', 'int_STOCK_REEL': 12},
            {'lg_SUGGESTION_RESERVE_DETAIL_ID': 'D2', 'int_STOCK_REEL': 0},
            {'lg_SUGGESTION_RESERVE_DETAIL_ID': 'D3', 'int_STOCK_REEL': 0},
          ]
        });
        expect(r.message, 'Contrôle enregistré : 3 produit(s), 1 conforme(s), 2 en écart (écart total -2, stock non ajusté).');
        expect(r.bilan!.totalEcart, -2);
        final p = await api.pointage('S-PT-1');
        expect([for (final l in p.lignes) (l.theorique, l.reel, l.ecartRapport)], [(9, 12, 3), (5, 0, -5), (0, 0, 0)]);
        expect(p.lignes.first.qteSortie, 4);
        expect(p.bilan!.texte, '3 produits : 1 conforme, 2 en écart, total −2');
      }));

  test('vente entre l\'ouverture et la validation : théorique relu à la validation', () => avecVraiHttp(() async {
        final avant = await api.pointage('S-PT-1');
        expect(avant.lignes.first.theorique, 9);
        sim.vendre('FA', 3);
        await api.controlerPointage('S-PT-1', {'D1': 9, 'D2': 5, 'D3': 0});
        final p = await api.pointage('S-PT-1');
        expect(p.lignes.first.theorique, 6);
        expect(p.lignes.first.ecartRapport, 3);
      }));

  test('appel forcé avec un produit non pointé : « Stock réel non saisi » tel quel, rien d\'enregistré', () => avecVraiHttp(() async {
        await expectLater(api.controlerPointage('S-PT-1', {'D1': 9, 'D2': 5}),
            throwsA(isA<RefusMetier>().having((e) => e.message, 'message', 'Stock réel non saisi. Produit 3400930000038 SMECTA FICTIF.')));
        expect((await api.pointage('S-PT-1')).controlee, isFalse);
      }));

  test('deux appareils : le second reçoit « déjà contrôlée » ; le premier contrôleur est gardé', () => avecVraiHttp(() async {
        await api.controlerPointage('S-PT-2', {'E1': 20});
        sim.controleurCourant = 'Second Poste Fictif';
        await expectLater(api.controlerPointage('S-PT-2', {'E1': 18}),
            throwsA(isA<RefusMetier>().having((e) => e.message, 'message', 'Cette suggestion a deja ete controlee par Contrôleur Fictif le 03/12/2026 17:42.')));
        expect((await api.pointage('S-PT-2')).lignes.single.reel, 20);
      }));

  test('contrôle d\'avant le 03/12 : rapport sans pointage', () => avecVraiHttp(() async {
        final p = await api.pointage('S-PT-3');
        expect((p.controlee, p.pointage, p.bilan), (true, false, null));
        expect(p.texteControleur, 'Contrôlée par Ancien Contrôleur le 28/11/2026 15:40');
      }));

  test('aucun mouvement de stock : stocks identiques, seules les routes du pointage appelées', () => avecVraiHttp(() async {
        final rayon = {...sim.rayon}, reserve = {...sim.reserve};
        await api.pointage('S-PT-1');
        await api.controlerPointage('S-PT-1', {'D1': 1, 'D2': 2, 'D3': 3});
        await api.pointage('S-PT-1');
        expect(sim.rayon, rayon);
        expect(sim.reserve, reserve);
        expect([for (final r in srv.recues) '${r.methode} ${r.chemin.split('/suggestion-reserve').last}'],
            ['GET /S-PT-1/pointage', 'PUT /S-PT-1/controler', 'GET /S-PT-1/pointage']);
      }));

  test('serveur sans la route : 404 reconnu ; identifiant inconnu : refus tel quel ; 403 voir', () => avecVraiHttp(() async {
        Object? e;
        try {
          await api.pointage('S-INCONNUE');
        } catch (x) {
          e = x;
        }
        expect(routePointageAbsente(e), isTrue);
        srv.routes['GET /S-AUTRE/pointage'] = (_) => const ReponseLocale({'success': false, 'message': 'Suggestion introuvable.'});
        await expectLater(api.pointage('S-AUTRE'), throwsA(isA<RefusMetier>().having((e) => e.message, 'message', 'Suggestion introuvable.')));
        srv.routes['GET /S-INTERDITE/pointage'] =
            (_) => const ReponseLocale({'success': false, 'interdit': true, 'msg': 'Droit manquant : Voir les suggestions de réserve'}, statut: 403);
        await expectLater(api.pointage('S-INTERDITE'), throwsA(isA<ErreurHttp>()));
        expect(DroitsModules.instance.reserveSuggestions, isFalse);
      }));
}
