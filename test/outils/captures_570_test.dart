// Captures RÉELLES (polices Roboto) de la 5.7.0, données FICTIVES : choix du mode → vue de validation finale avec le
// QR (et sans QR, espèces), aperçu des QR des Paramètres (images lues par leur adresse), réglages BL « Défini sur le
// serveur », Prestige Pointage 1.3.0 (téléphone de l'employé : serveur, connexion, écran Pointer, pointage
// enregistré) ; Sunmi V2s, téléphone 360 dp, tablette. QR = image générée à partir du texte « QR FICTIF », jamais un
// vrai QR. Outil hors CI, comme les autres test/outils/captures_* :
//   CAPTURES=/dossier flutter test test/outils/captures_570_test.dart --update-goldens
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:prestige_vente_app/api/models/payment_method_qr.dart';
import 'package:prestige_vente_app/droits/droits_vente.dart';
import 'package:prestige_vente_app/parametres/rubriques_pages.dart';
import 'package:prestige_vente_app/prestigepointage/employe/pointage_employe_screen.dart';
import 'package:prestige_vente_app/prestigepointage/employe/session_employe.dart';
import 'package:prestige_vente_app/providers/sale_provider.dart';
import 'package:prestige_vente_app/providers/settings_provider.dart';
import 'package:prestige_vente_app/reception/controle_bl_serveur.dart';
import 'package:prestige_vente_app/screens/auth/qr_code_preview_screen.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/ventes/core/vente_result.dart';
import 'package:prestige_vente_app/ventes/prevente/encaissement_page.dart';
import 'package:prestige_vente_app/ventes/prevente/vente_controller.dart';
import 'package:provider/provider.dart';
import 'package:qr/qr.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../prestigepointage/outils/pointage_e2e.dart';
import 'captures_store_v3_test.dart' show chargerPolicesReelles, capturerFidele;
import 'qr_statique_fictif.dart';

final _base = Platform.environment['CAPTURES'] ?? '/tmp/captures_570';
final _actif = Platform.environment['CAPTURES'] != null;

Future<void> _capture(WidgetTester t, String nom) => capturerFidele(t, find.byType(MaterialApp).first, Uri.file('$_base/$nom.png'));

Uint8List _qrFictif() {
  final q = QrImage(QrCode.fromData(data: 'QR FICTIF PRESTIGE', errorCorrectLevel: QrErrorCorrectLevel.M));
  const m = 8, marge = 4;
  final n = q.moduleCount;
  final im = img.Image(width: (n + 2 * marge) * m, height: (n + 2 * marge) * m);
  img.fill(im, color: img.ColorRgb8(255, 255, 255));
  for (var y = 0; y < n; y++) {
    for (var x = 0; x < n; x++) {
      if (q.isDark(y, x)) {
        img.fillRect(im, x1: (x + marge) * m, y1: (y + marge) * m, x2: (x + marge + 1) * m - 1, y2: (y + marge + 1) * m - 1, color: img.ColorRgb8(0, 0, 0));
      }
    }
  }
  return Uint8List.fromList(img.encodePng(im));
}

void _taille(WidgetTester t, Size dp, {double dpr = 2, EdgeInsets? systeme}) {
  t.view.physicalSize = dp * dpr;
  t.view.devicePixelRatio = dpr;
  if (systeme != null) {
    t.view.padding = FakeViewPadding(top: systeme.top * dpr, bottom: systeme.bottom * dpr);
    t.view.viewPadding = FakeViewPadding(top: systeme.top * dpr, bottom: systeme.bottom * dpr);
  }
  addTearDown(t.view.reset);
}

class _Coffre implements CoffreEmploye {
  ({String login, String motDePasse})? v;
  @override
  Future<({String login, String motDePasse})?> lire() async => v;
  @override
  Future<void> ecrire(String login, String motDePasse) async => v = (login: login, motDePasse: motDePasse);
  @override
  Future<void> effacer() async => v = null;
}

class _SaleFictive extends SaleProvider {
  _SaleFictive(this.liste) : super(ApiService(baseUrl: 'http://fictif/prestige/api/v1'));
  final List<PaymentMethodQr> liste;
  @override
  List<PaymentMethodQr> get paymentMethodsWithQr => liste;
  @override
  Future<void> fetchPaymentMethodsWithQr() async {}
}

void main() {
  setUpAll(() async {
    if (_actif) await chargerPolicesReelles();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({...prefsModesFictifs});
    QrStatiquesSession.oublier();
  });

  final tailles = [
    (const Size(360, 720), 'sunmi_v2s', const EdgeInsets.only(top: 24, bottom: 48)),
    (const Size(360, 640), 'telephone_360', const EdgeInsets.only(top: 24, bottom: 48)),
    (const Size(1280, 800), 'tablette', EdgeInsets.zero),
  ];

  for (final (dp, nom, sys) in tailles) {
    testWidgets('choix du mode → vue de validation finale (QR, sans QR, espèces) — $nom', (t) async {
      _taille(t, dp, systeme: sys);
      final qr = (await t.runAsync(() async => _qrFictif()))!;
      final gw = GatewayQrFictive()
        ..qr = () => VenteOk([
              for (final e in modesOfficineFictive.entries)
                if (int.parse(e.key) >= 7) PaymentMethodQr(id: e.key, name: e.value, qrCode: qr, modeId: 'MR-${e.key}'),
            ]);
      final c = VenteController(gateway: gw);
      await ouvrirEncaissement(
          t,
          () => pageEncaissementFictive(
              actions: EncaissementActions(
                  paymentMethods: c.paymentMethods,
                  loadQrMethods: c.loadQrMethods,
                  qrFor: c.qrFor,
                  encaisser: (m, r, rr) async => const VenteOk((dejaCloturee: false)))));
      await t.tap(find.byKey(const ValueKey('mode-10')));
      await t.pumpAndSettle();
      await _capture(t, '1_mode_wave_choisi_$nom');
      final v = find.byKey(const ValueKey('encaissement-valider'));
      await t.tap(v);
      await t.pumpAndSettle();
      await _capture(t, '2_validation_finale_qr_wave_$nom');
      await t.tap(find.byKey(const ValueKey('validation-finale-retour')));
      await t.pumpAndSettle();
      await t.ensureVisible(find.byKey(const ValueKey('mode-2')));
      await t.tap(find.byKey(const ValueKey('mode-2')));
      await t.pumpAndSettle();
      await t.tap(v);
      await t.pumpAndSettle();
      await _capture(t, '3_validation_finale_sans_qr_$nom');
      await t.tap(find.byKey(const ValueKey('validation-finale-retour')));
      await t.pumpAndSettle();
      await t.ensureVisible(find.byKey(const ValueKey('mode-1')));
      await t.tap(find.byKey(const ValueKey('mode-1')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const ValueKey('encaissement-recu')), '5000');
      await t.pumpAndSettle();
      await t.tap(v);
      await t.pumpAndSettle();
      await _capture(t, '4_validation_finale_especes_$nom');
    }, skip: !_actif);

    testWidgets('Paramètres › Aperçu des QR codes — $nom', (t) async {
      _taille(t, dp, systeme: sys);
      final qr = (await t.runAsync(() async => _qrFictif()))!;
      final sp = _SaleFictive([
        for (final e in modesOfficineFictive.entries)
          PaymentMethodQr(id: e.key, name: e.value, modeId: 'MR-${e.key}', qrCode: int.parse(e.key) >= 7 ? qr : null),
      ]);
      final s = SettingsProvider();
      await s.loadSettings();
      await t.pumpWidget(MultiProvider(
        providers: [ChangeNotifierProvider<SaleProvider>.value(value: sp), ChangeNotifierProvider<SettingsProvider>.value(value: s)],
        child: const MaterialApp(home: QrCodePreviewScreen()),
      ));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(find.byKey(const ValueKey('qr-apercu-7')), 200);
      await t.pumpAndSettle();
      await _capture(t, '5_apercu_qr_$nom');
    }, skip: !_actif);

    testWidgets('Paramètres › Stock & contrôles : « Défini sur le serveur » — $nom', (t) async {
      _taille(t, dp, systeme: sys);
      ControleBlServeur.instance.fixer(centralise: true, comparaison: 'MACHINE');
      DroitsVente.instance.fixer({ControleBlServeur.droitPointageBl});
      addTearDown(() {
        ControleBlServeur.instance.oublier();
        DroitsVente.instance.oublier();
      });
      final s = SettingsProvider();
      await s.loadSettings();
      await t.pumpWidget(ChangeNotifierProvider<SettingsProvider>.value(value: s, child: const MaterialApp(home: StockPage())));
      await t.pumpAndSettle();
      await _capture(t, '6_reglages_bl_serveur_$nom');
    }, skip: !_actif);

    testWidgets('Prestige Pointage 1.3.0 : téléphone de l\'employé — $nom', (t) async {
      _taille(t, dp, systeme: sys);
      PointageEmployeOutils.coffre = _Coffre();
      addTearDown(() => PointageEmployeOutils.coffre = null);
      final e = PointageE2E();
      await e.preparer(borne: false);
      e.serveur.activerPointageSession({DonneesFictives.login: 'Awa KOUASSI (fictif)'});
      final base = e.serveur.routesParDefaut['GET /rh/moi/pointages']!;
      e.serveur.routes['GET /rh/moi/pointages'] = (r) async {
        final x = await base(r);
        return ReponseLocale(x.corps, statut: x.statut, entetes: {...x.entetes, 'date': 'Mon, 30 Nov 2026 07:58:30 GMT'});
      };
      await e.lancer(t);
      await e.attendreQue(t, find.byKey(const Key('pe_serveur')));
      await t.enterText(find.byKey(const Key('pe_serveur_adresse')), FauxServeurPrestige.hoteMemoire);
      await t.enterText(find.byKey(const Key('pe_serveur_port')), FauxServeurPrestige.portMemoire);
      FocusManager.instance.primaryFocus?.unfocus();
      await e.attendre(t, const Duration(milliseconds: 600));
      await _capture(t, '7_pointage_serveur_$nom');
      await t.tap(find.byKey(const Key('pe_serveur_suivant')));
      await e.attendreQue(t, find.byKey(const Key('pe_connexion_ecran')));
      await t.enterText(find.byKey(const Key('pe_login')), DonneesFictives.login);
      await t.enterText(find.byKey(const Key('pe_mdp')), DonneesFictives.motDePasse);
      FocusManager.instance.primaryFocus?.unfocus();
      await e.attendre(t, const Duration(milliseconds: 600));
      await _capture(t, '8_pointage_connexion_$nom');
      await t.tap(find.byKey(const Key('pe_connexion')));
      await e.attendreQue(t, find.byKey(const Key('pe_pointage')));
      await e.attendre(t, const Duration(seconds: 1));
      await _capture(t, '9_pointage_ecran_pointer_$nom');
      await t.tap(find.byKey(const Key('pe_pointer')));
      await e.attendre(t, const Duration(seconds: 1));
      await _capture(t, '10_pointage_enregistre_$nom');
      await e.fermer(t);
    }, skip: !_actif);
  }
}
