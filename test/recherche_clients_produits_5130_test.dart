// 5.13.0 — Ajout du pharmacien du 18/12 : « contient » dans la recherche de client à la vente à crédit (assurance,
// carnet : GET v1/client/all) et dans la recherche de produit (GET v1/vente/search et menus qui l'utilisent).
// Les serveurs actuels font déjà « contient » : vente/search ajoute '%' au texte reçu (joker accepté), client/all lit
// `mode=contient` (util.RechercheClient, retours du 13/10). Le réglage de l'appareil passe à « Contient » par défaut ;
// un choix enregistré est gardé ; les codes scannés ne passent jamais par ici. Intégration : serveur HTTP local.
// Données fictives.
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/services/search_mode.dart';
import 'package:prestige_vente_app/ventes/core/vente_gateway.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'outils/serveur_json_local.dart';

void main() {
  tearDown(() => SearchModePrefs.mode.value = SearchMode.commencePar);

  group('réglage par défaut', () {
    test('appareil sans choix : « Contient » au démarrage ; choix enregistré gardé', () async {
      SharedPreferences.setMockInitialValues({});
      expect(await SearchModePrefs.load(), SearchMode.contient);
      expect(serverQuery('doli 1000', modeFor('doli 1000')), '%doli%1000', reason: 'produits : partie du nom');
      expect(serverQuery('kou', modeFor('kou')), '%kou', reason: 'clients : partie du nom');
      expect(serverQuery('ko', modeFor('ko')), 'ko', reason: 'moins de 3 caractères : début, comme avant');

      SharedPreferences.setMockInitialValues({SearchModePrefs.key: 'commencePar'});
      expect(await SearchModePrefs.load(), SearchMode.commencePar);
      SharedPreferences.setMockInitialValues({SearchModePrefs.key: 'contient'});
      expect(await SearchModePrefs.load(), SearchMode.contient);
    });
  });

  group('clients (vente assurance / carnet)', () {
    test('paramètres de client/all : « commence par » inchangé ; « contient » : mode=contient, numéro sans joker', () {
      expect(parametresRechercheClient('KOU'), {'query': 'KOU'});
      expect(parametresRechercheClient('%kou%awa'), {'query': '%kou%awa', 'mode': 'contient'});
      expect(parametresRechercheClient('%0707'), {'query': '0707', 'mode': 'contient'});
      expect(parametresRechercheClient('%07%07%07'), {'query': '070707', 'mode': 'contient'});
      expect(parametresRechercheClient('%M-12'), {'query': '%M-12', 'mode': 'contient'}, reason: 'pas un numéro (lettre)');
      expect(ressembleNumero('07 07-07.07'), isTrue);
      expect(ressembleNumero('07'), isFalse);
    });

    late ServeurJsonLocal srv;
    setUp(() => avecVraiHttp(() async {
          srv = ServeurJsonLocal();
          await srv.demarrer();
          srv.routes['GET /client/all'] = (_) => const ReponseLocale({'success': true, 'data': [], 'total': 0});
        }));
    tearDown(() => avecVraiHttp(() => srv.arreter()));

    test('passerelle des ventes contre le serveur local : texte, numéro, « commence par »', () => avecVraiHttp(() async {
          final g = DioVenteGateway(ApiService(baseUrl: srv.base));
          await g.searchClients('%kou%awa', typeClientId: '1');
          await g.searchClients('%0707', typeClientId: '2');
          await g.searchClients('KOU', typeClientId: '1');
          final r = srv.recuesSur('/client/all');
          expect(r, hasLength(3));
          expect((r[0].query['query'], r[0].query['mode'], r[0].query['typeClientId']), ('%kou%awa', 'contient', '1'));
          expect((r[1].query['query'], r[1].query['mode'], r[1].query['typeClientId']), ('0707', 'contient', '2'));
          expect((r[2].query['query'], r[2].query['mode']), ('KOU', null));
        }));
  });
}
