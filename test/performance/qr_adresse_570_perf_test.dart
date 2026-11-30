// PERFORMANCE — 5.7.0 : images des QR des modes (serveur du 26/11). La liste n'apporte plus d'images (1,3 Ko au lieu
// de 5,7 Mo côté serveur) ; les 5 images sont lues en parallèle (3 au plus) puis gardées : une 2e lecture de la liste
// (écran de vente après la connexion) ne relit AUCUNE image. Seuil : 5 images de 200 ms chacune lues en moins de
// 900 ms (en série : 1 s). Données fictives.
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/api/models/payment_method_qr.dart';
import 'package:prestige_vente_app/api/qr_images_modes.dart';
import 'package:prestige_vente_app/providers/sale_provider.dart';
import 'package:prestige_vente_app/ventes/core/vente_gateway.dart';
import 'package:prestige_vente_app/ventes/prevente/vente_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../outils/faux_serveur_prestige.dart';
import '../outils/performance.dart';
import '../outils/qr_statique_fictif.dart';

void main() {
  late FauxServeurPrestige srv;
  late ApiService api;
  var lectures = 0;
  setUp(() => avecVraiHttp(() async {
        SharedPreferences.setMockInitialValues({});
        QrStatiquesSession.oublier();
        QrImagesModes.oublier();
        lectures = 0;
        srv = FauxServeurPrestige();
        srv.routes['GET /modereglement/all'] = (_) => FauxServeurPrestige.ok(modereglementAllAdresses());
        for (final e in modesOfficineFictive.keys) {
          srv.routes['GET /modereglement/MR-$e/qrcode'] = (_) {
            lectures++;
            return ReponseLocale(pngQrFictif, delai: const Duration(milliseconds: 200), entetes: const {'content-type': 'image/png'});
          };
        }
        await srv.demarrer();
        await DioClient.cookieJar.deleteAll();
        api = ApiService(baseUrl: srv.base);
        expect(await api.login(DonneesFictives.login, DonneesFictives.motDePasse), isNotNull);
      }));
  tearDown(() => avecVraiHttp(() async {
        await srv.arreter();
        await DioClient.cookieJar.deleteAll();
      }));

  test('connexion puis écran de vente : 5 images lues une fois, en parallèle', () => avecVraiHttp(() async {
        final sw = Stopwatch()..start();
        await SaleProvider(api).fetchPaymentMethodsWithQr();
        sw.stop();
        mesurer('Images des QR des modes (5 × 200 ms, 3 en parallèle)', sw.elapsedMilliseconds, seuil: 900, unite: 'ms');
        expect(lectures, 5);
        await VenteController(gateway: DioVenteGateway(api)).loadQrMethods();
        expect(lectures, 5, reason: 'écran de vente : images déjà en mémoire');
      }));
}
