// ÉCRANS — 5.6.0 : QR statique du mode mobile money choisi à l'encaissement (retour du pharmacien du 29/11 : « on ne
// voit plus le QR code après avoir sélectionné un mobile money »). Sur un téléphone 360 dp avec les 8 modes d'une
// officine (4 rangées de tuiles), le QR était construit SOUS la barre « VALIDER » : il est désormais amené à l'écran,
// entièrement visible, dès le choix du mode — Pré-vente / Vente comptant, part client Assurance, paiement en deux modes,
// trois présentations. Agrégateur (B3) désactivé, activé sans opérateur ou avec opérateur : le QR statique configuré
// reste affiché (le bouton « Payer par QR / lien » s'y ajoute seulement si l'agrégateur est disponible). Données fictives.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/models/payment_method_qr.dart';
import 'package:prestige_vente_app/paiements/paiements_mobile.dart';
import 'package:prestige_vente_app/providers/settings_provider.dart';
import 'package:prestige_vente_app/ventes/assurance/assurance_controller.dart';
import 'package:prestige_vente_app/ventes/core/vente_result.dart';
import 'package:prestige_vente_app/ventes/prevente/encaissement_page.dart';
import 'package:prestige_vente_app/ventes/prevente/vente_controller.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'outils/qr_statique_fictif.dart';

final _qr = find.byKey(const ValueKey('encaissement-qr'));

EncaissementActions _actionsVente(VenteController c) => EncaissementActions(
      paymentMethods: c.paymentMethods,
      loadQrMethods: c.loadQrMethods,
      qrFor: c.qrFor,
      encaisser: (m, r, rr) async => const VenteOk((dejaCloturee: false)),
      encaisserReglements: (l, r, rr) async => const VenteOk((dejaCloturee: false)),
    );

EncaissementActions _actionsAssurance(AssuranceController c) => EncaissementActions(
      paymentMethods: c.paymentMethods,
      loadQrMethods: c.loadQrMethods,
      qrFor: c.qrFor,
      encaisser: (m, r, rr) async => const VenteOk((dejaCloturee: false)),
      encaisserReglements: (l, r, rr) async => const VenteOk((dejaCloturee: false)),
    );

Future<void> _choisir(WidgetTester t, String id) async {
  final tuile = find.byKey(ValueKey('mode-$id'));
  await t.ensureVisible(tuile);
  await t.pumpAndSettle();
  await t.tap(tuile);
  await t.pumpAndSettle();
}

class _GatewayLente extends GatewayQrFictive {
  final Future<VenteResult<List<PaymentMethodQr>>> reponse;
  _GatewayLente(this.reponse);
  @override
  Future<VenteResult<List<PaymentMethodQr>>> paymentMethodsWithQr() {
    lecturesQr++;
    return reponse;
  }
}

Future<SettingsProvider> _settings() async {
  final s = SettingsProvider();
  await s.loadSettings();
  return s;
}

Widget _hote(SettingsProvider s, Widget page) => ChangeNotifierProvider<SettingsProvider>.value(value: s, child: MaterialApp(home: page));

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({...prefsModesFictifs});
    QrStatiquesSession.oublier();
    PaiementsMobileReglages.actif.value = false;
  });

  for (final style in ListPresentation.values) {
    testWidgets('NON-RÉGRESSION Sunmi V2s 360 × 720 dp (barres Android), 8 modes : QR du mobile money entièrement visible dès le choix — ${style.label}', (t) async {
      tailleEcran(t, const Size(360, 720), systeme: const EdgeInsets.only(top: 24, bottom: 48));
      final c = VenteController(gateway: GatewayQrFictive());
      await ouvrirEncaissement(t, () => pageEncaissementFictive(actions: _actionsVente(c), style: style));
      // Tuile ORANGE MONEY visible d'emblée (2e rangée) : touchée sans faire défiler, comme au comptoir.
      await _choisir(t, '7');
      expect(_qr, findsOneWidget);
      expect(entierementVisible(t, _qr), isTrue, reason: 'le QR ne doit plus être sous la barre « VALIDER »');
      await _choisir(t, '10');
      expect(find.text('Faites scanner ce QR au client'), findsOneWidget);
      expect(entierementVisible(t, find.text('Faites scanner ce QR au client')), isTrue);
      // Un autre mobile money : son QR, visible lui aussi.
      await _choisir(t, '19');
      expect(entierementVisible(t, _qr), isTrue);
      expect(find.textContaining('DJAMO · '), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('Sunmi V2s (barres Android) : QR visible ; espèces : aucune vue déplacée, aucun QR', (t) async {
    tailleEcran(t, const Size(360, 720), systeme: const EdgeInsets.only(top: 24, bottom: 48));
    final c = VenteController(gateway: GatewayQrFictive());
    await ouvrirEncaissement(t, () => pageEncaissementFictive(actions: _actionsVente(c)));
    expect(find.byKey(const ValueKey('encaissement-recu')), findsOneWidget, reason: 'Espèces choisi d\'office');
    expect(_qr, findsNothing);
    await _choisir(t, '7');
    expect(entierementVisible(t, _qr), isTrue);
    await _choisir(t, '1');
    expect(_qr, findsNothing);
    await _choisir(t, '2');
    expect(_qr, findsNothing, reason: 'chèque : pas de QR configuré');
    expect(find.text('Encaissez le montant par CHEQUE, puis validez.'), findsOneWidget);
  });

  testWidgets('NON-RÉGRESSION : lecture des QR en échec pendant la vente → QR de la session (lu à la connexion)', (t) async {
    tailleEcran(t, const Size(360, 640));
    QrStatiquesSession.retenir([PaymentMethodQr(id: '10', name: 'WAVE', qrCode: pngQrFictif, modeId: 'MR-10')]);
    final gw = GatewayQrFictive()..qr = () => const VenteFailed('Serveur injoignable (charger les QR de paiement)');
    final c = VenteController(gateway: gw);
    await ouvrirEncaissement(t, () => pageEncaissementFictive(actions: _actionsVente(c)));
    await _choisir(t, '10');
    expect(entierementVisible(t, _qr), isTrue);
    expect(gw.lecturesQr, 1);
  });

  testWidgets('lecture des QR qui ne finit pas : modes affichés après 6 s au plus, QR de la session, puis du serveur', (t) async {
    tailleEcran(t, const Size(360, 720));
    QrStatiquesSession.retenir([PaymentMethodQr(id: '10', name: 'WAVE', qrCode: pngQrFictif, modeId: 'MR-10')]);
    final attente = Completer<VenteResult<List<PaymentMethodQr>>>();
    final gw = _GatewayLente(attente.future);
    final c = VenteController(gateway: gw);
    final settings = await _settings();
    await t.pumpWidget(_hote(settings, pageEncaissementFictive(actions: _actionsVente(c))));
    await t.pump();
    expect(find.byKey(const ValueKey('mode-10')), findsNothing, reason: 'QR attendus au plus 6 s');
    await t.pump(attenteQr);
    await t.pumpAndSettle();
    await _choisir(t, '10');
    expect(entierementVisible(t, _qr), isTrue, reason: 'QR de la session');
    attente.complete(VenteOk([PaymentMethodQr(id: '7', name: 'ORANGE MONEY', qrCode: pngQrFictif, modeId: 'MR-7')]));
    await t.pumpAndSettle();
    await _choisir(t, '7');
    expect(_qr, findsOneWidget, reason: 'QR arrivé du serveur après l\'affichage des modes');
  });

  testWidgets('Assurance (part client) : QR statique visible, même règle', (t) async {
    tailleEcran(t, const Size(360, 640));
    final c = AssuranceController(gateway: GatewayQrFictive());
    await ouvrirEncaissement(t, () => pageEncaissementFictive(actions: _actionsAssurance(c), assurance: true));
    expect(find.text('Part client à payer'), findsWidgets);
    await _choisir(t, '8');
    expect(entierementVisible(t, _qr), isTrue);
  });

  testWidgets('paiement en deux modes : part Wave avec son QR, amenée à l\'écran', (t) async {
    tailleEcran(t, const Size(360, 640));
    final c = VenteController(gateway: GatewayQrFictive());
    await ouvrirEncaissement(t, () => pageEncaissementFictive(actions: _actionsVente(c)));
    final ajouter = find.byKey(const ValueKey('paiement-ajouter-mode'));
    await t.ensureVisible(ajouter);
    await t.tap(ajouter);
    await t.pumpAndSettle();
    final choix = find.byKey(const ValueKey('ajout-mode-10'));
    await t.ensureVisible(choix);
    await t.pumpAndSettle();
    await t.tap(choix);
    await t.pumpAndSettle();
    final qrPart = find.byKey(const ValueKey('reglement-qr-10'));
    expect(qrPart, findsOneWidget);
    expect(entierementVisible(t, qrPart), isTrue);
  });

  group('agrégateur mobile money (B3) : le QR statique reste affiché', () {
    for (final (nom, actif, ops) in [
      ('réglage désactivé', false, ['wave']),
      ('activé, aucun opérateur sur le serveur', true, <String>[]),
      ('activé, Wave disponible', true, ['wave']),
    ]) {
      testWidgets(nom, (t) async {
        tailleEcran(t, const Size(360, 720));
        PaiementsMobileReglages.actif.value = actif;
        final pm = PaiementsMobile(api: AgregateurFictif(ops));
        final c = VenteController(gateway: GatewayQrFictive());
        await ouvrirEncaissement(t, () => pageEncaissementFictive(actions: _actionsVente(c), paiementsMobile: pm));
        await _choisir(t, '10');
        expect(_qr, findsOneWidget, reason: 'QR statique configuré');
        expect(find.byKey(const ValueKey('pm-qr-unique')), actif && ops.isNotEmpty ? findsOneWidget : findsNothing);
        PaiementsMobileReglages.actif.value = false;
      });
    }
  });
}
