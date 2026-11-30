// UNITAIRES + INTÉGRATION — 5.7.0 : QR des modes de règlement du serveur du 26/11 (journal support J26-7, commit
// serveur 56e0e1c, intégration 3bcae89 du 28/11). `GET v1/modereglement/all` ne porte plus les octets (`qrCode`) mais
// `qrCodeUrl` = « ../api/v1/modereglement/{id du mode}/qrcode?v=<taille> » ; l'image est lue à part, en VRAI HTTP,
// avec la session de la connexion. Retour du pharmacien du 30/11 : « plus aucun QR, ni à la vente ni dans l'aperçu ».
//  - ÉCHOUE SUR 5.6.1 : la 5.6.1 ne lisait que `qrCode` → aucun QR (nouvelle interface, ancienne, aperçu) ;
//  - l'ancien format (octets) reste lu ; 404 = pas de QR ; image lue une fois (cache par mode et version) ;
//    lectures en parallèle bornées ; jamais d'octet ni d'adresse au journal. Données fictives.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/api/models/payment_method_qr.dart';
import 'package:prestige_vente_app/api/qr_images_modes.dart';
import 'package:prestige_vente_app/providers/sale_provider.dart';
import 'package:prestige_vente_app/ventes/assurance/assurance_controller.dart';
import 'package:prestige_vente_app/ventes/core/vente_gateway.dart';
import 'package:prestige_vente_app/ventes/prevente/vente_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'outils/faux_serveur_prestige.dart';
import 'outils/qr_statique_fictif.dart';

/// Routes de l'image : PNG pour les modes qui en ont une, 404 (corps vide) sinon ; [lectures] par mode.
void installerImagesQr(FauxServeurPrestige srv, {Set<String> sansImage = const {}, Map<String, int>? lectures, Duration delai = Duration.zero}) {
  for (final e in modesOfficineFictive.keys) {
    srv.routes['GET /modereglement/MR-$e/qrcode'] = (r) {
      lectures?.update(e, (v) => v + 1, ifAbsent: () => 1);
      if (int.parse(e) < 7 || sansImage.contains(e)) return const ReponseLocale('', statut: 404, entetes: {'content-type': 'text/plain'});
      return ReponseLocale(pngQrFictif, delai: delai, entetes: const {'content-type': 'image/png'});
    };
  }
}

void main() {
  group('unitaires', () {
    test('fromJson : qrCodeUrl lu (serveur du 26/11), null/vide/"null" = pas d\'adresse ; ancien format inchangé', () {
      final m = PaymentMethodQr.fromJson({'id': 'MR-10', 'typeReglementId': '10', 'name': 'WAVE', 'qrCodeUrl': '../api/v1/modereglement/MR-10/qrcode?v=67'});
      expect(m.id, '10');
      expect(m.modeId, 'MR-10');
      expect(m.qrCode, isNull);
      expect(m.qrCodeUrl, '../api/v1/modereglement/MR-10/qrcode?v=67');
      expect(m.imageALire, isTrue);
      for (final v in [null, '', 'null', '  ']) {
        expect(PaymentMethodQr.fromJson({'id': 'MR-1', 'typeReglementId': '1', 'name': 'Espèces', 'qrCodeUrl': v}).imageALire, isFalse, reason: '$v');
      }
      final ancien = PaymentMethodQr.fromJson(modeReglementJson('10', 'WAVE', qr: octetsSignes(pngQrFictif)));
      expect(ancien.qrCode, pngQrFictif);
      expect(ancien.imageALire, isFalse);
      expect(m.avecImage(pngQrFictif).qrCode, pngQrFictif);
      expect(m.avecImage(pngQrFictif).qrCodeUrl, m.qrCodeUrl);
    });

    test('chemin de l\'image : « ../api/v1/… » ramené à la racine de l\'API ; forme inattendue → route par l\'id du mode', () {
      PaymentMethodQr q(String? url, {String mode = 'MR-10'}) => PaymentMethodQr(id: '10', name: 'WAVE', modeId: mode, qrCodeUrl: url);
      final a = QrImagesModes.cheminDe(q('../api/v1/modereglement/MR-10/qrcode?v=67'))!;
      expect(a.chemin, '/modereglement/MR-10/qrcode');
      expect(a.query, {'v': '67'});
      expect(QrImagesModes.cheminDe(q('/laborex/api/v1/modereglement/MR-10/qrcode'))!.chemin, '/modereglement/MR-10/qrcode');
      // Jamais une adresse d'un autre serveur : route de l'image du mode.
      final b = QrImagesModes.cheminDe(q('http://ailleurs.example/x.png?v=3'))!;
      expect(b.chemin, '/modereglement/MR-10/qrcode');
      expect(b.query['v'], '3');
      expect(QrImagesModes.cheminDe(q('autre/chose', mode: 'M 1'))!.chemin, '/modereglement/M%201/qrcode');
      expect(QrImagesModes.cheminDe(q(null)), isNull);
      expect(QrImagesModes.cheminDe(q('x', mode: '')), isNull);
    });

    test('estImage : signature PNG / JPEG ; page HTML ou octets quelconques refusés, quel que soit le type annoncé', () {
      expect(QrImagesModes.estImage(pngQrFictif, null), isTrue);
      expect(QrImagesModes.estImage([0xFF, 0xD8, 0xFF, 0x00], null), isTrue);
      expect(QrImagesModes.estImage('<html>404</html>'.codeUnits, 'image/png'), isFalse);
      expect(QrImagesModes.estImage('<html>'.codeUnits, 'text/html'), isFalse);
      expect(QrImagesModes.estImage(const [], 'image/png'), isFalse);
      expect(QrImagesModes.estImage('xxxxxxxx'.codeUnits, 'image/png'), isFalse, reason: 'réponse tronquée');
    });
  });

  group('intégration (vrai HTTP, session de la connexion)', () {
    late FauxServeurPrestige srv;
    late ApiService api;
    late Map<String, int> lectures;

    setUp(() => avecVraiHttp(() async {
          SharedPreferences.setMockInitialValues({});
          QrStatiquesSession.oublier();
          QrImagesModes.oublier();
          lectures = {};
          srv = FauxServeurPrestige();
          srv.routes['GET /modereglement/all'] = (_) => FauxServeurPrestige.ok(modereglementAllAdresses());
          installerImagesQr(srv, lectures: lectures);
          await srv.demarrer();
          await DioClient.cookieJar.deleteAll();
          api = ApiService(baseUrl: srv.base);
          expect(await api.login(DonneesFictives.login, DonneesFictives.motDePasse), isNotNull);
        }));
    tearDown(() => avecVraiHttp(() async {
          await srv.arreter();
          await DioClient.cookieJar.deleteAll();
          QrImagesModes.oublier();
        }));

    test('nouvelle interface (vente comptant et assurance) : QR retrouvé par son adresse, octet pour octet', () => avecVraiHttp(() async {
          final v = VenteController(gateway: DioVenteGateway(api)), a = AssuranceController(gateway: DioVenteGateway(api));
          await v.loadQrMethods();
          await a.loadQrMethods();
          for (final id in ['7', '8', '9', '10', '19']) {
            expect(v.qrFor(id)?.qrCode, pngQrFictif, reason: id);
            expect(a.qrFor(id)?.qrCode, pngQrFictif, reason: id);
          }
          expect(v.qrFor('1')?.qrCode, isNull, reason: 'espèces : aucun QR, aucune image demandée');
          expect(lectures.keys.toSet(), {'7', '8', '9', '10', '19'});
          expect(lectures.values.every((n) => n == 1), isTrue, reason: 'cache : chaque image lue UNE fois ($lectures)');
          final r = srv.recues.firstWhere((r) => r.chemin.endsWith('/modereglement/MR-10/qrcode'));
          expect(r.query['v'], '${pngQrFictif.length}');
          expect(r.jsessionid, isNotNull, reason: 'même session que la connexion');
        }));

    test('ancienne interface / aperçu des QR (SaleProvider) : mêmes images', () => avecVraiHttp(() async {
          final sp = SaleProvider(api);
          await sp.fetchPaymentMethodsWithQr();
          expect(qrStatiquePour('10', [sp.paymentMethodsWithQr])?.qrCode, pngQrFictif);
          expect(sp.paymentMethodsWithQr.where((m) => m.qrCode != null), hasLength(5));
          expect(QrStatiquesSession.liste.where((m) => m.qrCode != null), hasLength(5));
        }));

    test('404 (mode sans image) = pas de QR, les autres gardent le leur ; ancien serveur (octets) toujours lu', () => avecVraiHttp(() async {
          installerImagesQr(srv, sansImage: {'8'}, lectures: lectures);
          final v = VenteController(gateway: DioVenteGateway(api));
          await v.loadQrMethods();
          expect(v.qrFor('8')?.qrCode, isNull);
          expect(v.qrFor('9')?.qrCode, pngQrFictif);
          srv.routes['GET /modereglement/all'] = (_) => FauxServeurPrestige.ok(modereglementAllFictif());
          QrImagesModes.oublier();
          final ancien = VenteController(gateway: DioVenteGateway(api));
          await ancien.loadQrMethods();
          expect(ancien.qrFor('8')?.qrCode, pngQrFictif, reason: 'serveur d\'avant le 26/11 : octets dans la liste');
          expect(QrImagesModes.lectures, 0, reason: 'aucune image à lire');
        }));

    test('image en échec (500) : relue à la lecture suivante, jamais un faux « pas de QR » définitif', () => avecVraiHttp(() async {
          var panne = true;
          srv.routes['GET /modereglement/MR-10/qrcode'] =
              (_) => panne ? FauxServeurPrestige.erreurServeur() : ReponseLocale(pngQrFictif, entetes: const {'content-type': 'image/png'});
          final sp = SaleProvider(api);
          await sp.fetchPaymentMethodsWithQr();
          expect(qrStatiquePour('10', [sp.paymentMethodsWithQr])?.qrCode, isNull);
          expect(qrStatiquePour('10', [sp.paymentMethodsWithQr])?.imageALire, isTrue);
          panne = false;
          await sp.fetchPaymentMethodsWithQr();
          expect(qrStatiquePour('10', [sp.paymentMethodsWithQr])?.qrCode, pngQrFictif, reason: 'relue');
        }));

    test('lectures en parallèle, 3 au plus', () => avecVraiHttp(() async {
          var enCours = 0, max = 0;
          for (final e in ['7', '8', '9', '10', '19']) {
            srv.routes['GET /modereglement/MR-$e/qrcode'] = (_) async {
              enCours++;
              max = enCours > max ? enCours : max;
              await Future<void>.delayed(const Duration(milliseconds: 60));
              enCours--;
              return ReponseLocale(pngQrFictif, entetes: const {'content-type': 'image/png'});
            };
          }
          final v = VenteController(gateway: DioVenteGateway(api));
          await v.loadQrMethods();
          expect(max, greaterThan(1), reason: 'parallèle');
          expect(max, lessThanOrEqualTo(3), reason: 'borné');
          expect(v.qrFor('19')?.qrCode, pngQrFictif);
        }));

    test('GARDE-FOU : ni octet d\'image ni adresse du QR au journal', () => avecVraiHttp(() async {
          final journal = <String>[];
          final avant = debugPrint;
          debugPrint = (m, {wrapWidth}) => journal.add(m ?? '');
          try {
            srv.routes['GET /modereglement/MR-7/qrcode'] = (_) => FauxServeurPrestige.erreurServeur();
            await SaleProvider(api).fetchPaymentMethodsWithQr();
            await VenteController(gateway: DioVenteGateway(api)).loadQrMethods();
          } finally {
            debugPrint = avant;
          }
          final tout = journal.join('\n');
          expect(tout.contains('qrCodeUrl'), isFalse);
          expect(tout.contains('v=${pngQrFictif.length}'), isFalse);
          expect(tout.contains(pngQrFictif.take(8).join(', ')), isFalse);
          expect(tout.contains(String.fromCharCodes(Uint8List.fromList(pngQrFictif.sublist(1, 4)))), isFalse);
        }));
  });
}
