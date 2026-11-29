// INTÉGRATION — 5.6.0 : QR statique des modes, en VRAI HTTP contre le faux serveur Prestige (session de la connexion),
// réponse de GET v1/modereglement/all telle que la produit le serveur (ModeReglementServiceImpl.fetchAll, org.json :
// `byte[]` en octets SIGNÉS ; `mobileMoney`, `clientRequis`, client par défaut). Données fictives.
//  - nouvelle interface (DioVenteGateway + VenteController / AssuranceController) et ancienne (ApiService,
//    SaleProvider) : QR retrouvé pour le type de règlement de /common/reglement ;
//  - NON-RÉGRESSION : un mode au QR illisible ne fait plus perdre ceux des autres modes (avant : toute la liste) ;
//  - copie de la session (lecture de la connexion) reprise par l'écran de vente si sa propre lecture échoue.
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/api/models/payment_method_qr.dart';
import 'package:prestige_vente_app/providers/sale_provider.dart';
import 'package:prestige_vente_app/ventes/assurance/assurance_controller.dart';
import 'package:prestige_vente_app/ventes/core/vente_gateway.dart';
import 'package:prestige_vente_app/ventes/prevente/vente_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'outils/faux_serveur_prestige.dart';
import 'outils/qr_statique_fictif.dart';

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
      }));
  tearDown(() => avecVraiHttp(() async {
        await srv.arreter();
        await DioClient.cookieJar.deleteAll();
      }));

  test('nouvelle interface : octets signés du serveur → image intacte, par type de règlement', () => avecVraiHttp(() async {
        final v = VenteController(gateway: DioVenteGateway(api)), a = AssuranceController(gateway: DioVenteGateway(api));
        await v.loadQrMethods();
        await a.loadQrMethods();
        for (final id in ['7', '8', '9', '10', '19']) {
          expect(v.qrFor(id)?.qrCode, pngQrFictif, reason: id);
          expect(a.qrFor(id)?.qrCode, pngQrFictif, reason: id);
        }
        expect(v.qrFor('1'), isNotNull);
        expect(v.qrFor('1')!.qrCode, isNull, reason: 'espèces : aucun QR');
        expect(srv.recues.where((r) => r.chemin.endsWith('/modereglement/all')).first.query['limit'], '20');
      }));

  test('ancienne interface (SaleProvider) : même QR, copie de la session retenue', () => avecVraiHttp(() async {
        final sp = SaleProvider(api);
        await sp.fetchPaymentMethodsWithQr();
        expect(qrStatiquePour('10', [sp.paymentMethodsWithQr])?.qrCode, pngQrFictif);
        expect(QrStatiquesSession.liste, hasLength(8));
      }));

  test('NON-RÉGRESSION : un QR illisible ne fait plus perdre les QR des autres modes', () => avecVraiHttp(() async {
        final j = modereglementAllFictif();
        (j['data'] as List).insert(0, modeReglementJson('7', 'ORANGE MONEY', modeId: 'MR-ANCIEN', qr: ['x', 1]));
        srv.routes['GET /modereglement/all'] = (_) => FauxServeurPrestige.ok(j);
        final v = VenteController(gateway: DioVenteGateway(api));
        await v.loadQrMethods();
        expect(v.qrFor('10')?.qrCode, pngQrFictif);
        expect(v.qrFor('7')?.qrCode, pngQrFictif, reason: 'le mode du même type qui a un QR');
        final sp = SaleProvider(api);
        await sp.fetchPaymentMethodsWithQr();
        expect(sp.paymentMethodsWithQr, hasLength(9));
      }));

  test('lecture de l\'écran en échec (500, page HTML) → QR de la session lue à la connexion', () => avecVraiHttp(() async {
        await SaleProvider(api).fetchPaymentMethodsWithQr(); // connexion
        srv.routes['GET /modereglement/all'] = (_) => FauxServeurPrestige.erreurServeur();
        final v = VenteController(gateway: DioVenteGateway(api));
        await v.loadQrMethods();
        expect(v.qrFor('10')?.qrCode, pngQrFictif);
      }));
}
