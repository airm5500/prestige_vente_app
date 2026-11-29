// RÉSEAU — 5.6.0 : QR statique des modes en VRAI HTTP (faux serveur Prestige sur un port local), données FICTIVES :
// serveur lent (réponse attendue, image intacte), réponse tronquée, page HTML, coupure → l'écran de vente garde le QR
// de la session lue à la connexion (jamais d'exception, jamais une liste vide retenue) ; au retour du serveur, la
// lecture suivante reprend le QR du serveur.
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/api/models/payment_method_qr.dart';
import 'package:prestige_vente_app/providers/sale_provider.dart';
import 'package:prestige_vente_app/ventes/core/vente_gateway.dart';
import 'package:prestige_vente_app/ventes/prevente/vente_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../outils/faux_serveur_prestige.dart';
import '../outils/qr_statique_fictif.dart';

void main() {
  late FauxServeurPrestige srv;
  late ApiService api;

  setUp(() => avecVraiHttp(() async {
        SharedPreferences.setMockInitialValues({});
        QrStatiquesSession.oublier();
        srv = FauxServeurPrestige();
        srv.routes['GET /modereglement/all'] = (_) => FauxServeurPrestige.ok(modereglementAllFictif());
        await srv.demarrer();
        await DioClient.cookieJar.deleteAll();
        api = ApiService(baseUrl: srv.base);
        expect(await api.login(DonneesFictives.login, DonneesFictives.motDePasse), isNotNull);
        await SaleProvider(api).fetchPaymentMethodsWithQr(); // lecture de la connexion
      }));
  tearDown(() => avecVraiHttp(() async {
        await srv.arreter();
        await DioClient.cookieJar.deleteAll();
      }));

  Future<VenteController> lire() async {
    final v = VenteController(gateway: DioVenteGateway(api));
    await v.loadQrMethods();
    return v;
  }

  test('serveur lent : réponse attendue, image intacte', () => avecVraiHttp(() async {
        srv.routes['GET /modereglement/all'] = (_) => FauxServeurPrestige.ok(modereglementAllFictif(), delai: const Duration(milliseconds: 1500));
        expect((await lire()).qrFor('10')?.qrCode, pngQrFictif);
      }));

  test('réponse incomplète (JSON coupé), page HTML, 503 : QR de la session, aucune exception', () => avecVraiHttp(() async {
        for (final r in [
          const ReponseLocale('{"total":8,"data":[{"id":"MR-7","typeReglementId":"7","qrCode":[-119,80', entetes: {'content-type': 'application/json; charset=utf-8'}),
          const ReponseLocale('<html><body>Erreur</body></html>', entetes: {'content-type': 'text/html'}),
          FauxServeurPrestige.erreurServeur(503),
        ]) {
          srv.routes['GET /modereglement/all'] = (_) => r;
          final v = await lire();
          expect(v.qrFor('7')?.qrCode, pngQrFictif, reason: '${r.statut} ${QrStatiquesSession.liste.length} ${v.qrFor('7')?.modeId}');
        }
        expect(QrStatiquesSession.liste, hasLength(8), reason: 'jamais remplacée par une lecture en échec');
      }));

  test('coupure puis retour : QR de la session pendant la coupure, du serveur ensuite', () => avecVraiHttp(() async {
        await srv.couper();
        expect((await lire()).qrFor('19')?.qrCode, pngQrFictif);
        await srv.retablir();
        final autre = modereglementAllFictif();
        (autre['data'] as List).removeWhere((m) => (m as Map)['typeReglementId'] == '19');
        srv.routes['GET /modereglement/all'] = (_) => FauxServeurPrestige.ok(autre);
        final v = await lire();
        expect(v.qrFor('10')?.qrCode, pngQrFictif);
        expect(QrStatiquesSession.liste, hasLength(7), reason: 'lecture réussie retenue');
      }));
}
