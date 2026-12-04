// RÉSEAU — 5.8.0 (Réserve) : contrôle PAR POINTAGE en VRAI HTTP (serveur local réglé comme le code du serveur),
// données FICTIVES : serveur lent (attendu), réponse tronquée ou illisible à la validation (échec lisible, jamais
// « enregistré », une seule requête, aucune relance), serveur coupé (injoignable), session expirée (401), 404 de
// Payara (page HTML) sur un serveur ancien : ancien contrôle.
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/reserve/reserve_api.dart';
import 'package:prestige_vente_app/serveur/client_prestige.dart';

import '../outils/reserve_580_fictive.dart';
import '../outils/serveur_json_local.dart';

void main() {
  late ServeurJsonLocal srv;
  late ReserveApi api;
  setUp(() => avecVraiHttp(() async {
        srv = ServeurJsonLocal();
        SimulationPointage().brancher(srv);
        await srv.demarrer();
        api = ReserveApi(ClientPrestige(() => srv.base, delaiConnexion: const Duration(seconds: 2), delaiReponse: const Duration(seconds: 3)));
      }));
  tearDown(() => avecVraiHttp(() => srv.arreter()));

  test('serveur lent : pointage et validation attendus', () => avecVraiHttp(() async {
        final g = srv.routes['GET /suggestion-reserve/S-PT-2/pointage']!, p = srv.routes['PUT /suggestion-reserve/S-PT-2/controler']!;
        srv.routes['GET /suggestion-reserve/S-PT-2/pointage'] = (r) async {
          final x = await g(r);
          return ReponseLocale(x.corps, delai: const Duration(milliseconds: 1500));
        };
        srv.routes['PUT /suggestion-reserve/S-PT-2/controler'] = (r) async {
          final x = await p(r);
          return ReponseLocale(x.corps, delai: const Duration(milliseconds: 1500));
        };
        expect((await api.pointage('S-PT-2')).lignes.single.theorique, 20);
        expect((await api.controlerPointage('S-PT-2', {'E1': 20})).bilan!.conformes, 1);
      }));

  test('réponse tronquée / illisible : échec, jamais « enregistré » ; une seule requête', () => avecVraiHttp(() async {
        srv.routes['PUT /suggestion-reserve/S-PT-2/controler'] =
            (_) => const ReponseLocale('{"success":tr', entetes: {'content-type': 'application/json; charset=utf-8'});
        await expectLater(api.controlerPointage('S-PT-2', {'E1': 20}), throwsA(isA<ErreurPrestige>()));
        srv.routes['GET /suggestion-reserve/S-PT-2/pointage'] = (_) => const ReponseLocale('<html>Erreur</html>', entetes: {'content-type': 'text/html'});
        await expectLater(api.pointage('S-PT-2'), throwsA(isA<ErreurPrestige>()));
        expect(srv.recuesSur('/controler'), hasLength(1), reason: 'aucune relance automatique');
      }));

  test('serveur coupé : injoignable ; session expirée : 401', () => avecVraiHttp(() async {
        srv.routes['GET /suggestion-reserve/S-PT-1/pointage'] = (_) => const ReponseLocale('Veuillez vous connecter', statut: 401);
        await expectLater(api.pointage('S-PT-1'), throwsA(isA<SessionExpiree>()));
        await srv.arreter();
        await expectLater(api.controlerPointage('S-PT-1', {'D1': 1}), throwsA(isA<ServeurInjoignable>()));
      }));

  test('serveur ancien : 404 de Payara (page HTML) avec Prestige déployé → ancien contrôle', () => avecVraiHttp(() async {
        srv.routes['GET /officine'] = (_) => const ReponseLocale({'success': true, 'nom': 'Officine fictive'});
        srv.routes['GET /suggestion-reserve/S-PT-1/pointage'] =
            (_) => const ReponseLocale('<html><body>HTTP Status 404 - Not Found</body></html>', statut: 404, entetes: {'content-type': 'text/html'});
        Object? e;
        try {
          await api.pointage('S-PT-1');
        } catch (x) {
          e = x;
        }
        expect(routePointageAbsente(e), isTrue);
      }));
}
