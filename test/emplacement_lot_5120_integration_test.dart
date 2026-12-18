// 5.12.0 — Intégration : mise à jour d'emplacement UN produit à la fois (mode « Par emplacement ») contre un serveur
// HTTP local. Même route et même corps que l'existant : POST v1/fichearticle/produit/update-lite-info, { id, rayonId }
// (FicheArticleRessource.updateProduit → 202 Accepted, corps {success, conflits, msg} du contrôle des codes géo).
// Motif d'échec rendu par ligne ; « Tous » (ALL) jamais envoyé. Données fictives.
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/models/product.dart';
import 'package:prestige_vente_app/api/models/rayon.dart';
import 'package:prestige_vente_app/providers/product_update_provider.dart';
import 'package:prestige_vente_app/screens/product_update/emplacement_lot.dart';

import 'outils/serveur_json_local.dart';

const _route = 'POST /fichearticle/produit/update-lite-info';

ProductSearchResult _p(String id) =>
    ProductSearchResult(lgFAMILLEID: id, strNAME: 'FICTIF $id', intCIP: '1234567', intPRICE: 0, intNUMBERAVAILABLE: 0, strLIBELLEE: '', intPAF: 0);

void main() {
  late ServeurJsonLocal srv;
  setUp(() => avecVraiHttp(() async {
        srv = ServeurJsonLocal();
        await srv.demarrer();
      }));
  tearDown(() => avecVraiHttp(() => srv.arreter()));

  test('202 : enregistré ; corps envoyé = { id, rayonId } (rien d\'autre)', () => avecVraiHttp(() async {
        srv.routes[_route] = (_) => const ReponseLocale({'success': true, 'conflits': [], 'msg': ''}, statut: 202);
        final api = ApiService(baseUrl: srv.base);
        expect(await api.majEmplacementProduit('pX', 'r3'), isNull);
        final r = srv.recuesSur('/fichearticle/produit/update-lite-info').single;
        expect(r.methode, 'POST');
        expect(r.json, {'id': 'pX', 'rayonId': 'r3'});
      }));

  test('échecs : 5xx, refus métier (200 success false), serveur coupé → message par ligne', () => avecVraiHttp(() async {
        final api = ApiService(baseUrl: srv.base);
        srv.routes[_route] = (_) => const ReponseLocale({'success': false}, statut: 500); // 5.13.0 : corps sans message
        expect(await api.majEmplacementProduit('pX', 'r3'), 'Refusé par le serveur (HTTP 500).');
        srv.routes[_route] = (_) => const ReponseLocale({'success': false, 'msg': 'Vous êtes déconnecté'});
        expect(await api.majEmplacementProduit('pX', 'r3'), 'Vous êtes déconnecté');
        await srv.arreter();
        expect(await api.majEmplacementProduit('pX', 'r3'), 'Serveur injoignable. Vérifiez la connexion.');
      }));

  test('lot contre le serveur : un par un, erreur au milieu sans blocage ; « Tous » jamais envoyé', () => avecVraiHttp(() async {
        srv.routes[_route] = (r) => r.json['id'] == 'p2'
            ? const ReponseLocale({'success': false}, statut: 500) // 5.13.0 : sans message (un message serait affiché)
            : const ReponseLocale({'success': true, 'conflits': [], 'msg': ''}, statut: 202);
        final provider = ProductUpdateProvider(ApiService(baseUrl: srv.base));
        expect(await provider.majEmplacementLot(_p('p9'), Rayon(id: 'ALL', libelle: 'Tous')), contains('Emplacement invalide'));
        expect(srv.recues, isEmpty);

        final lot = LotEmplacement()..choisirCible(Rayon(id: 'r3', libelle: 'FRIGO'));
        for (final id in ['p1', 'p2', 'p3']) {
          lot.ajouter(_p(id));
        }
        final resume = (await lot.valider(provider.majEmplacementLot))!;
        expect([for (final r in srv.recues) r.json['id']], ['p3', 'p2', 'p1']);
        expect(srv.recues.every((r) => r.json['rayonId'] == 'r3'), isTrue);
        expect((resume.reussis, resume.erreurs), (2, 1));
        expect(lot.lignes.single.cle, 'p2');
        expect(lot.lignes.single.message, 'Refusé par le serveur (HTTP 500).');
      }));
}
