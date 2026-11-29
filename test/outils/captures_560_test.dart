// Captures RÉELLES (polices Roboto) de la 5.6.0, données FICTIVES : QR statique du mobile money revenu à l'écran
// (encaissement, Sunmi V2s avec barres Android, téléphone 360 × 640, tablette), emplacements rayon / réserve de la
// Réserve (panier dans les deux sens, traitement), contrôle des suggestions traitées (liste, détail, confirmation,
// suggestion contrôlée, carte du menu). QR = image générée à partir du texte « QR FICTIF », jamais un vrai QR.
// Outil hors CI, comme les autres test/outils/captures_* :
//   CAPTURES=/dossier flutter test test/outils/captures_560_test.dart --update-goldens
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:prestige_vente_app/api/models/payment_method_qr.dart';
import 'package:prestige_vente_app/droits/droits_modules.dart';
import 'package:prestige_vente_app/reserve/reserve_controle_screen.dart';
import 'package:prestige_vente_app/reserve/reserve_models.dart';
import 'package:prestige_vente_app/reserve/reserve_panier_screen.dart';
import 'package:prestige_vente_app/reserve/reserve_screen.dart';
import 'package:prestige_vente_app/reserve/reserve_traitement_screen.dart';
import 'package:prestige_vente_app/reserve/reserve_widgets.dart';
import 'package:prestige_vente_app/ventes/core/vente_result.dart';
import 'package:prestige_vente_app/ventes/prevente/encaissement_page.dart';
import 'package:prestige_vente_app/ventes/prevente/vente_controller.dart';
import 'package:qr/qr.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'captures_store_v3_test.dart' show chargerPolicesReelles, capturerFidele;
import 'qr_statique_fictif.dart';
import 'reserve_560_fictive.dart';

final _base = Platform.environment['CAPTURES'] ?? '/tmp/captures_560';
final _actif = Platform.environment['CAPTURES'] != null;

Future<void> _capture(WidgetTester t, String nom) => capturerFidele(t, find.byType(MaterialApp).first, Uri.file('$_base/$nom.png'));

/// QR FICTIF (texte « QR FICTIF PRESTIGE ») dessiné en PNG.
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

class _Api extends ApiControleFictive {
  @override
  Future<List<EnteteSuggestion>> enAttente({int limit = 200}) async => [EnteteSuggestion.fromJson(enteteFictif(statut: 'A_TRAITER', id: 'A1'))];
  @override
  Future<List<MotifReserve>> motifs(SensReserve sens) async => const [MotifReserve(id: 1, libelle: 'Réappro journalier (fictif)')];
  @override
  Future<PageArticles> articles(String recherche, {String type = '', int start = 0, int limit = 30}) async =>
      PageArticles([ArticleReserve.fromJson(articleFictif())], 1);
  @override
  Future<SuggestionOuverte> ouvrir(String id) async => SuggestionOuverte.fromJson({
        'entete': enteteFictif(statut: 'A_TRAITER'),
        'lignes': [ligneFictive('1', etat: 'PROPOSEE', deplacee: 0), ligneFictive('2', etat: 'PROPOSEE', deplacee: 0, rayon: 'B07', reserve: 'R-11')],
        'modifiable': true,
      });
  @override
  Future<void> liberer(String id) async {}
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

void main() {
  setUpAll(() async {
    if (_actif) await chargerPolicesReelles();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({...prefsModesFictifs});
    DroitsModules.instance.fixer(reserveDedie: true, reserveSuggestions: true);
    QrStatiquesSession.oublier();
  });

  final tailles = [
    (const Size(360, 720), 'sunmi_v2s', const EdgeInsets.only(top: 24, bottom: 48)),
    (const Size(360, 640), 'telephone_360', const EdgeInsets.only(top: 24, bottom: 48)),
    (const Size(1280, 800), 'tablette', EdgeInsets.zero),
  ];

  for (final (dp, nom, sys) in tailles) {
    testWidgets('encaissement : QR du mobile money revenu — $nom', (t) async {
      _taille(t, dp, systeme: sys);
      final qr = await t.runAsync(() async => _qrFictif());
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
      await t.tap(find.byKey(const ValueKey('mode-7')));
      await t.pumpAndSettle();
      await _capture(t, '1_encaissement_qr_orange_$nom');
    }, skip: !_actif);
  }

  for (final (dp, nom, sys) in [tailles[0], tailles[2]]) {
    for (final sens in SensReserve.values) {
      testWidgets('réserve : panier ${sens.fleche} avec emplacements — $nom', (t) async {
        _taille(t, dp, systeme: sys);
        await t.pumpWidget(MaterialApp(home: ReservePanierScreen(sens: sens, api: _Api())));
        await t.pumpAndSettle();
        final champ = find.byKey(const ValueKey('reserve-saisie'));
        await t.tap(champ);
        await t.enterText(champ, '3400000000001');
        await t.testTextInput.receiveAction(TextInputAction.search);
        await t.pumpAndSettle();
        await t.enterText(find.byKey(const ValueKey('reserve-quantite')), '2');
        await t.tap(find.text('Valider'));
        await t.pumpAndSettle();
        FocusManager.instance.primaryFocus?.unfocus();
        await t.pumpAndSettle();
        await t.scrollUntilVisible(find.byType(EmplacementsLigne), 150, scrollable: find.byType(Scrollable).first);
        await t.pumpAndSettle();
        await _capture(t, '2_reserve_panier_${sens == SensReserve.versRayon ? 'reserve_vers_rayon' : 'rayon_vers_reserve'}_$nom');
      }, skip: !_actif);
    }

    testWidgets('réserve : traitement avec emplacements — $nom', (t) async {
      _taille(t, dp, systeme: sys);
      await t.pumpWidget(MaterialApp(home: ReserveTraitementScreen(suggestionId: 'S-CTL-1', api: _Api())));
      await t.pumpAndSettle();
      await _capture(t, '3_reserve_traitement_$nom');
    }, skip: !_actif);

    testWidgets('contrôle : carte du menu, liste, détail, confirmation, contrôlée — $nom', (t) async {
      _taille(t, dp, systeme: sys);
      final api = _Api();
      await t.pumpWidget(MaterialApp(home: ReserveScreen(api: api)));
      await t.pumpAndSettle();
      final carte = find.byKey(const ValueKey('reserve-controle-manuel'));
      await t.scrollUntilVisible(carte, 200,
          scrollable: find.descendant(of: find.byKey(const PageStorageKey<String>('reserve-liste-manuel')), matching: find.byType(Scrollable)).first);
      await t.pumpAndSettle();
      await _capture(t, '4_reserve_menu_carte_controle_$nom');
      await t.pumpWidget(MaterialApp(home: ReserveControleScreen(api: api)));
      await t.pumpAndSettle();
      await _capture(t, '5_controle_liste_a_controler_$nom');
      await t.tap(find.byKey(const ValueKey('controle-carte-S-CTL-1')));
      await t.pumpAndSettle();
      await _capture(t, '6_controle_detail_$nom');
      await t.tap(find.byKey(const ValueKey('controle-confirmer')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const ValueKey('controle-observation')), 'Une boîte en trop en réserve');
      await t.pumpAndSettle();
      await _capture(t, '7_controle_confirmation_$nom');
      await t.tap(find.byKey(const ValueKey('controle-valider')));
      await t.pumpAndSettle();
      await _capture(t, '8_controle_enregistre_$nom');
      await t.tap(find.byTooltip('Fermer'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('controle-filtre-controlees')));
      await t.pumpAndSettle();
      await _capture(t, '9_controle_liste_controlees_$nom');
    }, skip: !_actif);
  }
}
