// RÉSEAU — 5.6.0 (Réserve) : contrôle des suggestions en VRAI HTTP (serveur local), données FICTIVES : serveur lent
// (réponse attendue), réponse tronquée ou illisible (échec lisible, jamais « contrôle enregistré »), serveur coupé
// (« injoignable »), session expirée (401) ; aucun stock ne bouge et rien n'est relancé automatiquement.
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/reserve/reserve_api.dart';
import 'package:prestige_vente_app/serveur/client_prestige.dart';

import '../outils/reserve_560_fictive.dart';
import '../outils/serveur_json_local.dart';

void main() {
  late ServeurJsonLocal srv;
  late ReserveApi api;
  setUp(() => avecVraiHttp(() async {
        srv = ServeurJsonLocal();
        await srv.demarrer();
        api = ReserveApi(ClientPrestige(() => srv.base, delaiConnexion: const Duration(seconds: 2), delaiReponse: const Duration(seconds: 3)));
      }));
  tearDown(() => avecVraiHttp(() => srv.arreter()));

  test('serveur lent : liste et contrôle attendus', () => avecVraiHttp(() async {
        srv.routes['GET /suggestion-reserve/liste'] = (_) => ReponseLocale({'total': 1, 'results': [enteteFictif()]}, delai: const Duration(milliseconds: 1500));
        srv.routes['PUT /S-CTL-1/controler'] = (_) => const ReponseLocale(
            {'success': true, 'str_USER_CONTROLE': 'Contrôleur Fictif', 'dt_CONTROLE': '28/11/2026 15:40'},
            delai: Duration(milliseconds: 1500));
        expect((await api.suggestionsControle(controlees: false)).suggestions, hasLength(1));
        expect((await api.controler('S-CTL-1')).controleur, 'Contrôleur Fictif');
      }));

  test('réponse tronquée / illisible : échec, jamais « enregistré » ; une seule requête envoyée', () => avecVraiHttp(() async {
        srv.routes['PUT /S-CTL-1/controler'] =
            (_) => const ReponseLocale('{"success":tr', entetes: {'content-type': 'application/json; charset=utf-8'});
        await expectLater(api.controler('S-CTL-1'), throwsA(isA<ErreurPrestige>()));
        srv.routes['GET /suggestion-reserve/liste'] = (_) => const ReponseLocale('<html>Erreur</html>', entetes: {'content-type': 'text/html'});
        await expectLater(api.suggestionsControle(controlees: true), throwsA(isA<ErreurPrestige>()));
        expect(srv.recuesSur('/controler'), hasLength(1), reason: 'aucune relance automatique');
      }));

  test('serveur coupé : injoignable ; session expirée : 401', () => avecVraiHttp(() async {
        srv.routes['GET /suggestion-reserve/S-CTL-1'] = (_) => const ReponseLocale('Veuillez vous connecter', statut: 401);
        await expectLater(api.detail('S-CTL-1'), throwsA(isA<ErreurPrestige>()));
        await srv.arreter();
        await expectLater(api.controler('S-CTL-1'), throwsA(isA<ServeurInjoignable>()));
      }));
}
