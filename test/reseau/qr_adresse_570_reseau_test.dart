// RÉSEAU — 5.7.0 : images des QR des modes (serveur du 26/11, `qrCodeUrl`) en VRAI HTTP : serveur lent, réponse
// tronquée, coupure pendant la lecture. Jamais d'exception ; une image perdue est relue à la lecture suivante ; les
// autres modes gardent leur QR. Données fictives.
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/api/models/payment_method_qr.dart';
import 'package:prestige_vente_app/api/qr_images_modes.dart';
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
        QrImagesModes.oublier();
        QrImagesModes.delaiMax = const Duration(seconds: 2);
        srv = FauxServeurPrestige();
        srv.routes['GET /modereglement/all'] = (_) => FauxServeurPrestige.ok(modereglementAllAdresses());
        for (final e in modesOfficineFictive.keys) {
          srv.routes['GET /modereglement/MR-$e/qrcode'] = (_) => ReponseLocale(pngQrFictif, entetes: const {'content-type': 'image/png'});
        }
        await srv.demarrer();
        await DioClient.cookieJar.deleteAll();
        api = ApiService(baseUrl: srv.base);
        expect(await api.login(DonneesFictives.login, DonneesFictives.motDePasse), isNotNull);
      }));
  tearDown(() => avecVraiHttp(() async {
        QrImagesModes.delaiMax = const Duration(seconds: 20);
        await srv.arreter();
        await DioClient.cookieJar.deleteAll();
      }));

  test('serveur lent (1,5 s par image) : images reçues, aucune erreur', () => avecVraiHttp(() async {
        srv.routes['GET /modereglement/MR-10/qrcode'] =
            (_) => ReponseLocale(pngQrFictif, delai: const Duration(milliseconds: 1500), entetes: const {'content-type': 'image/png'});
        final v = VenteController(gateway: DioVenteGateway(api));
        await v.loadQrMethods();
        expect(v.qrFor('10')?.qrCode, pngQrFictif);
      }));

  test('image coupée au milieu (connexion fermée) : au plus [delaiMax], pas de QR cette fois (jamais une image cassée), les autres modes gardent le leur, relue ensuite',
      () => avecVraiHttp(() async {
            srv.routes['GET /modereglement/MR-9/qrcode'] = (_) => ReponseLocale('x' * 400, coupeeApres: 20, entetes: const {'content-type': 'image/png'});
            final v = VenteController(gateway: DioVenteGateway(api));
            await v.loadQrMethods();
            expect(v.qrFor('9')?.qrCode, isNull);
            expect(v.qrFor('10')?.qrCode, pngQrFictif);
            srv.routes['GET /modereglement/MR-9/qrcode'] = (_) => ReponseLocale(pngQrFictif, entetes: const {'content-type': 'image/png'});
            await v.loadQrMethods();
            expect(v.qrFor('9')?.qrCode, pngQrFictif, reason: 'image annoncée non lue : liste relue');
          }));

  test('page HTML à la place de l\'image (proxy) : pas de QR, aucune exception', () => avecVraiHttp(() async {
        srv.routes['GET /modereglement/MR-7/qrcode'] = (_) => const ReponseLocale('<html><body>Proxy</body></html>', entetes: {'content-type': 'text/html'});
        final v = VenteController(gateway: DioVenteGateway(api));
        await v.loadQrMethods();
        expect(v.qrFor('7')?.qrCode, isNull);
        expect(v.qrFor('8')?.qrCode, pngQrFictif);
      }));
}
