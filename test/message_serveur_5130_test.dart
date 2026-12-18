// 5.13.0 — Demande 1 : Mise à jour Emplacement (deux modes) et Mise à jour EAN affichent le message du serveur
// (POST v1/fichearticle/produit/update-lite-info ; demande serveur 84 : 403 {success:false, msg}, 404 « Ce produit
// n'existe plus. », 400 « Emplacement inconnu. »), sinon le texte d'avant. 401 : traitement de session, texte d'avant.
// Intégration contre un serveur HTTP local. Données fictives.
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/message_serveur.dart';
import 'package:prestige_vente_app/api/models/product.dart';
import 'package:prestige_vente_app/providers/product_update_provider.dart';

import 'outils/serveur_json_local.dart';

const _route = 'POST /fichearticle/produit/update-lite-info';

ProductSearchResult _p(String id) =>
    ProductSearchResult(lgFAMILLEID: id, strNAME: 'FICTIF $id', intCIP: '1234567', intPRICE: 0, intNUMBERAVAILABLE: 0, strLIBELLEE: '', intPAF: 0);

void main() {
  group('messageServeur (unitaires)', () {
    test('msg, message, errors, error ; texte brut court ; sinon null', () {
      expect(messageServeur({'success': false, 'msg': 'Emplacement inconnu.'}), 'Emplacement inconnu.');
      expect(messageServeur({'message': 'Ce produit n\'existe plus.'}), 'Ce produit n\'existe plus.');
      expect(messageServeur('{"success":false,"msg":"Refus fictif"}'), 'Refus fictif');
      expect(messageServeur({'errors': ['Champ A invalide', {'msg': 'Champ B invalide'}]}), 'Champ A invalide Champ B invalide');
      expect(messageServeur({'errors': {'rayonId': 'Emplacement inconnu.'}}), 'Emplacement inconnu.');
      expect(messageServeur({'error': 'Conflit fictif'}), 'Conflit fictif');
      expect(messageServeur({'error': {'message': 'Détail fictif'}}), 'Détail fictif');
      expect(messageServeur('Accès refusé (texte)'), 'Accès refusé (texte)');
      expect(messageServeur({'success': false}), isNull);
      expect(messageServeur({'error': true, 'msg': ''}), isNull);
      expect(messageServeur('<html><body>Erreur 500</body></html>'), isNull);
      expect(messageServeur('x' * 300), isNull, reason: 'texte long : pas un message');
      expect(messageServeur(null), isNull);
      expect(messageServeur({'msg': 'a\n<b>b</b>\tc'}), 'a b c');
      expect(messageServeur({'msg': 'y' * 400})!.length, longueurMaxMessageServeur);
    });
  });

  group('contre un serveur HTTP local', () {
    late ServeurJsonLocal srv;
    setUp(() => avecVraiHttp(() async {
          srv = ServeurJsonLocal();
          await srv.demarrer();
        }));
    tearDown(() => avecVraiHttp(() => srv.arreter()));

    test('mode « Par emplacement » : 403 / 404 / 400 / 409 / 500 avec message → message ; sans message → texte d\'avant',
        () => avecVraiHttp(() async {
              final api = ApiService(baseUrl: srv.base);
              srv.routes[_route] = (_) => const ReponseLocale(
                  {'success': false, 'msg': 'Vous n\'avez pas le droit de modifier l\'emplacement des produits.'},
                  statut: 403);
              expect(await api.majEmplacementProduit('pX', 'r3'), 'Vous n\'avez pas le droit de modifier l\'emplacement des produits.');
              srv.routes[_route] = (_) => const ReponseLocale({'success': false, 'msg': 'Ce produit n\'existe plus.'}, statut: 404);
              expect(await api.majEmplacementProduit('pX', 'r3'), 'Ce produit n\'existe plus.');
              srv.routes[_route] = (_) => const ReponseLocale({'success': false, 'msg': 'Emplacement inconnu.'}, statut: 400);
              expect(await api.majEmplacementProduit('pX', 'r3'), 'Emplacement inconnu.');
              srv.routes[_route] = (_) => const ReponseLocale('Conflit fictif sur la fiche.', statut: 409);
              expect(await api.majEmplacementProduit('pX', 'r3'), 'Conflit fictif sur la fiche.');
              srv.routes[_route] = (_) => const ReponseLocale({'errors': ['Erreur fictive du serveur']}, statut: 500);
              expect(await api.majEmplacementProduit('pX', 'r3'), 'Erreur fictive du serveur');
              // Sans message : texte d'avant.
              srv.routes[_route] = (_) => const ReponseLocale({'success': false}, statut: 404);
              expect(await api.majEmplacementProduit('pX', 'r3'), 'Refusé par le serveur (HTTP 404).');
              srv.routes[_route] = (_) => const ReponseLocale('<html><body>Internal Server Error</body></html>',
                  statut: 500, entetes: {'content-type': 'text/html'});
              expect(await api.majEmplacementProduit('pX', 'r3'), 'Refusé par le serveur (HTTP 500).');
            }));

    test('401 : le corps n\'est pas affiché (traitement de session existant)', () => avecVraiHttp(() async {
          final api = ApiService(baseUrl: srv.base);
          srv.routes[_route] = (_) => const ReponseLocale('Veuillez vous connecter', statut: 401);
          expect(await api.majEmplacementProduit('pX', 'r3'), 'Refusé par le serveur (HTTP 401).');
          expect(await api.updateLiteInfo({'id': 'pX', 'rayonId': 'r3'}), isFalse);
          expect(api.messageServeurLiteInfo, isNull);
        }));

    test('mode « Produit → emplacement » et Mise à jour EAN : message du serveur dans errorMessage, sinon texte d\'avant',
        () => avecVraiHttp(() async {
              final api = ApiService(baseUrl: srv.base);
              final provider = ProductUpdateProvider(api);
              await provider.selectProduct(_p('pX'));
              srv.routes[_route] = (_) => const ReponseLocale({'success': false, 'msg': 'Emplacement inconnu.'}, statut: 400);
              expect(await provider.updateEmplacement('r-inconnu'), isFalse);
              expect(provider.errorMessage, 'Emplacement inconnu.');
              srv.routes[_route] = (_) => const ReponseLocale({'success': false}, statut: 500);
              expect(await provider.updateEmplacement('r3'), isFalse);
              expect(provider.errorMessage, 'Échec de la mise à jour de l\'emplacement.');
              srv.routes[_route] = (_) => const ReponseLocale({'success': false, 'msg': 'Droit EAN manquant (fictif).'}, statut: 403);
              expect(await provider.updateEAN('3400000000000'), isFalse);
              expect(provider.errorMessage, 'Droit EAN manquant (fictif).');
              // Succès : le message précédent n'est pas repris.
              srv.routes[_route] = (_) => const ReponseLocale({'success': true, 'conflits': [], 'msg': ''}, statut: 202);
              expect(await api.updateLiteInfo({'id': 'pX', 'rayonId': 'r3'}), isTrue);
              expect(api.messageServeurLiteInfo, isNull);
              expect(srv.recuesSur('/fichearticle/produit/update-lite-info').last.json, {'id': 'pX', 'rayonId': 'r3'});
            }));
  });
}
