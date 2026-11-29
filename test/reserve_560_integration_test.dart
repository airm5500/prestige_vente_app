// INTÉGRATION — 5.6.0 (Réserve) : client des routes du contrôle contre un serveur local en VRAI HTTP, formes exactes du
// serveur (SuggestionReserveRessource / SuggestionReserveServiceImpl, branche plan/24112026, lues dans le code) :
//  - GET v1/suggestion-reserve/liste?statut=TRAITEE&controle=N|O&categorie=… → {total, results} ;
//  - GET v1/suggestion-reserve/{id} → {success, entete, lignes} en LECTURE (aucun verrou pris) ;
//  - PUT v1/suggestion-reserve/{id}/controler {observation} → {success, str_USER_CONTROLE, dt_CONTROLE, message} ;
//    refus HTTP 200 {success:false, message} (« Seule une suggestion traitée… », « déjà contrôlée par… ») affiché tel
//    quel ; 403 « Voir les suggestions de réserve » → suggestions plus proposées ;
//  - GET v1/reserve/articles : emplacement réserve lu s'il est envoyé (demande 74), sinon rien.
// Données fictives.
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/droits/droits_modules.dart';
import 'package:prestige_vente_app/reserve/reserve_api.dart';
import 'package:prestige_vente_app/reserve/reserve_models.dart';
import 'package:prestige_vente_app/serveur/client_prestige.dart';

import 'outils/reserve_560_fictive.dart';
import 'outils/serveur_json_local.dart';

void main() {
  late ServeurJsonLocal srv;
  late ReserveApi api;
  setUp(() => avecVraiHttp(() async {
        srv = ServeurJsonLocal();
        await srv.demarrer();
        api = ReserveApi(ClientPrestige(() => srv.base, delaiConnexion: const Duration(seconds: 2), delaiReponse: const Duration(seconds: 2)));
        DroitsModules.instance.fixer(reserveDedie: true, reserveSuggestions: true);
      }));
  tearDown(() => avecVraiHttp(() async {
        await srv.arreter();
        DroitsModules.instance.oublier();
      }));

  test('liste : TRAITÉES à contrôler / contrôlées, sens, pages', () => avecVraiHttp(() async {
        srv.routes['GET /suggestion-reserve/liste'] = (r) => ReponseLocale({
              'total': 41,
              'results': [enteteFictif()]
            });
        final p = await api.suggestionsControle(controlees: false, sens: SensReserve.versRayon, start: 30);
        expect(p.total, 41);
        expect(p.suggestions.single.aControler, isTrue);
        expect(srv.recuesSur('/liste').single.query, {'statut': 'TRAITEE', 'controle': 'N', 'categorie': 'RAYON', 'start': '30', 'limit': '30'});
        await api.suggestionsControle(controlees: true);
        expect(srv.recuesSur('/liste').last.query['controle'], 'O');
        expect(srv.recuesSur('/liste').last.query['categorie'], '');
      }));

  test('détail en lecture : GET {id}, aucune ouverture ni verrou', () => avecVraiHttp(() async {
        srv.routes['GET /suggestion-reserve/S-CTL-1'] = (_) => ReponseLocale({'success': true, 'entete': enteteFictif(), 'lignes': [ligneFictive('1')]});
        final s = await api.detail('S-CTL-1');
        expect(s.modifiable, isFalse);
        expect(s.lignes.single.emplacementReserve, 'R-03');
        expect(srv.recues.where((r) => r.methode == 'PUT'), isEmpty);
      }));

  test('contrôler : observation envoyée (500 caractères au plus), réponse lue ; refus du serveur tel quel', () => avecVraiHttp(() async {
        srv.routes['PUT /S-CTL-1/controler'] = (r) => const ReponseLocale(
            {'success': true, 'str_USER_CONTROLE': 'Contrôleur Fictif', 'dt_CONTROLE': '28/11/2026 15:40', 'message': 'Controle enregistre.'});
        final r = await api.controler('S-CTL-1', observation: '  Une boîte en trop  ');
        expect(r.controleur, 'Contrôleur Fictif');
        expect(srv.recuesSur('/controler').single.json, {'observation': 'Une boîte en trop'});
        await api.controler('S-CTL-1', observation: 'x' * 600);
        expect((srv.recuesSur('/controler').last.json['observation'] as String).length, 500);
        srv.routes['PUT /S-CTL-9/controler'] = (_) =>
            const ReponseLocale({'success': false, 'message': 'Cette suggestion a deja ete controlee par Contrôleur Fictif le 28/11/2026 15:40.'});
        await expectLater(
            api.controler('S-CTL-9'), throwsA(isA<RefusMetier>().having((e) => e.message, 'message', contains('deja ete controlee par Contrôleur Fictif'))));
      }));

  test('403 « Voir les suggestions de réserve » : suggestions plus proposées, jamais de déconnexion', () => avecVraiHttp(() async {
        srv.routes['GET /suggestion-reserve/liste'] =
            (_) => const ReponseLocale({'success': false, 'interdit': true, 'msg': 'Droit manquant : Voir les suggestions de réserve'}, statut: 403);
        await expectLater(api.suggestionsControle(controlees: false), throwsA(isA<ErreurHttp>()));
        expect(DroitsModules.instance.reserveSuggestions, isFalse);
        expect(DroitsModules.instance.reserveControle, isFalse);
      }));

  test('articles : emplacement réserve lu quand le serveur l\'envoie (demande 74), absent sinon', () => avecVraiHttp(() async {
        srv.routes['GET /reserve/articles'] = (_) => ReponseLocale({
              'total': 2,
              'results': [articleFictif(), articleFictif(id: 'FB', codeReserve: null)]
            });
        final p = await api.articles('');
        expect(p.articles.map((a) => a.emplacementReserve), ['R-03', null]);
        expect(p.articles.map((a) => a.zone), ['A12', 'A12']);
      }));
}
