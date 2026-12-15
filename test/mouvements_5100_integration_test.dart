// INTÉGRATION (vrais clients HTTP contre un faux serveur) — 5.10.0, demande 81 : quantités vendue et entrée du
// pointage BL et du contrôle réserve. Contrat proposé au serveur (docs/serveur/TRANSMISSION_SERVEUR_2026-10-15.md) :
//   GET v1/reception/parametres → `mouvementsPointageBl: true` (capacité) ;
//   GET v1/commande/bon/{blId}/mouvements?reference=THEORIQUE|MACHINE[&depuis=][&detailId=] ;
//   GET v1/suggestion-reserve/{id}/mouvements?depuis=[&detailId=] ;
//   → {success:true, lignes:[{<id de ligne>, lg_FAMILLE_ID, depuis, qteVendue, qteEntree}]}.
// Serveur actuel (route absente 404), panne 500, réponse illisible : indicateurs masqués, jamais d'exception, aucune
// reconnexion. Données fictives.
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/reception/controle_bl_serveur.dart';
import 'package:prestige_vente_app/reception/mouvements_pointage.dart';
import 'package:prestige_vente_app/reserve/reserve_api.dart';
import 'package:prestige_vente_app/serveur/client_prestige.dart';

import 'outils/faux_serveur_prestige.dart';

void main() {
  setUp(ControleBlServeur.instance.oublier);
  tearDown(ControleBlServeur.instance.oublier);

  group('pointage BL (ApiService)', () {
    late FauxServeurPrestige srv;
    late ApiService api;
    setUp(() => avecVraiHttp(() async {
          srv = FauxServeurPrestige();
          await srv.demarrer();
          await DioClient.cookieJar.deleteAll();
          api = ApiService(baseUrl: srv.base);
          expect(await api.login(DonneesFictives.login, DonneesFictives.motDePasse), isNotNull);
        }));
    tearDown(() => avecVraiHttp(() async {
          await srv.arreter();
          await DioClient.cookieJar.deleteAll();
        }));

    test('capacité lue dans GET v1/reception/parametres ; absente : rien', () => avecVraiHttp(() async {
          srv.routes['GET /reception/parametres'] = (_) => FauxServeurPrestige.ok({'controleBlCentralise': false, 'mouvementsPointageBl': true});
          await ControleBlServeur.instance.actualiser(api.dio);
          expect(ControleBlServeur.instance.mouvementsPointage, isTrue);
          srv.routes['GET /reception/parametres'] = (_) => FauxServeurPrestige.ok({'controleBlCentralise': true, 'comparaisonStockBl': 'MACHINE'});
          await ControleBlServeur.instance.actualiser(api.dio);
          expect(ControleBlServeur.instance.mouvementsPointage, isFalse);
          expect(ControleBlServeur.instance.comparaison, 'machine', reason: 'le reste de la réponse est lu comme avant');
        }));

    test('théorique : référence THEORIQUE sans heure ; machine : heure de la lecture des lignes ; une seule ligne', () => avecVraiHttp(() async {
          srv.routes['GET /commande/bon/BL-1/mouvements'] = (_) => FauxServeurPrestige.ok({
                'success': true,
                'reference': 'THEORIQUE',
                'lignes': [
                  {'lg_BON_LIVRAISON_DETAIL': 'D1', 'lg_FAMILLE_ID': 'F1', 'depuis': '2026-12-15T07:58:12Z', 'qteVendue': 5, 'qteEntree': 3},
                  {'lg_BON_LIVRAISON_DETAIL': 'D2', 'lg_FAMILLE_ID': 'F2', 'depuis': '2026-12-15T07:58:12Z', 'qteVendue': 0, 'qteEntree': 0},
                ],
              });
          final t = await api.getMouvementsPointageBl('BL-1', comparaison: 'theorique', lignesLuesLe: DateTime.utc(2026, 12, 15, 9));
          expect(t, {'D1': const MouvementsLigne(vendu: 5, entre: 3), 'D2': const MouvementsLigne()});
          expect(srv.recuesSur('/commande/bon/BL-1/mouvements').last.query, {'reference': 'THEORIQUE'});
          await api.getMouvementsPointageBl('BL-1', comparaison: 'machine', lignesLuesLe: DateTime.utc(2026, 12, 15, 9, 0, 30), detailId: 'D1');
          expect(srv.recuesSur('/commande/bon/BL-1/mouvements').last.query,
              {'reference': 'MACHINE', 'depuis': '2026-12-15T09:00:30Z', 'detailId': 'D1'});
        }));

    test('serveur actuel (404) : null et capacité retirée ; 500 ou réponse illisible : null, capacité gardée', () => avecVraiHttp(() async {
          ControleBlServeur.instance.fixer(centralise: false, mouvements: true);
          srv.routes['GET /commande/bon/BL-1/mouvements'] = (_) => const ReponseLocale('<html>500</html>', statut: 500);
          expect(await api.getMouvementsPointageBl('BL-1', comparaison: 'theorique'), isNull);
          expect(ControleBlServeur.instance.mouvementsPointage, isTrue);
          srv.routes['GET /commande/bon/BL-1/mouvements'] = (_) => FauxServeurPrestige.ok({'success': false, 'msg': 'BL inconnu'});
          expect(await api.getMouvementsPointageBl('BL-1', comparaison: 'theorique'), isNull);
          srv.routes.remove('GET /commande/bon/BL-1/mouvements');
          srv.routes['GET /commande/bon/BL-1/mouvements'] = (_) => const ReponseLocale('<html>404</html>', statut: 404);
          expect(await api.getMouvementsPointageBl('BL-1', comparaison: 'theorique'), isNull);
          expect(ControleBlServeur.instance.mouvementsPointage, isFalse);
        }));

    test('401 : null, aucune reconnexion', () => avecVraiHttp(() async {
          srv.routes['GET /commande/bon/BL-1/mouvements'] = (_) => const ReponseLocale({'success': false}, statut: 401);
          final avant = srv.recuesSur('/user/auth').length;
          expect(await api.getMouvementsPointageBl('BL-1', comparaison: 'theorique'), isNull);
          expect(srv.recuesSur('/user/auth').length, avant);
        }));
  });

  group('contrôle réserve (ReserveApi)', () {
    late ServeurJsonLocal srv;
    late ReserveApi api;
    setUp(() => avecVraiHttp(() async {
          srv = ServeurJsonLocal();
          await srv.demarrer();
          api = ReserveApi(ClientPrestige(() => srv.base, delaiConnexion: const Duration(seconds: 2), delaiReponse: const Duration(seconds: 2)));
        }));
    tearDown(() => avecVraiHttp(() => srv.arreter()));

    test('depuis la lecture du théorique ; une ligne ; 404 / 403 / 500 : null sans exception', () => avecVraiHttp(() async {
          srv.routes['GET /suggestion-reserve/S-1/mouvements'] = (_) => const ReponseLocale({
                'success': true,
                'lignes': [
                  {'lg_SUGGESTION_RESERVE_DETAIL_ID': 'R1', 'lg_FAMILLE_ID': 'F1', 'depuis': '2026-12-15T10:00:00Z', 'qteVendue': 2, 'qteEntree': 0},
                ],
              });
          final m = await api.mouvements('S-1', depuis: '2026-12-15T10:00:00Z', detailId: 'R1');
          expect(m, {'R1': const MouvementsLigne(vendu: 2)});
          expect(srv.recues.last.query, {'depuis': '2026-12-15T10:00:00Z', 'detailId': 'R1'});
          for (final statut in [404, 403, 500]) {
            srv.routes['GET /suggestion-reserve/S-1/mouvements'] = (_) => ReponseLocale({'success': false, 'interdit': statut == 403, 'msg': 'Refus'}, statut: statut);
            expect(await api.mouvements('S-1', depuis: '2026-12-15T10:00:00Z'), isNull, reason: '$statut');
          }
        }));
  });
}
