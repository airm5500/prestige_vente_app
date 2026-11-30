// ÉCRANS + E2E — 5.7.0 : vue de validation finale de l'encaissement (retour du pharmacien du 30/11 : « au clic sur
// PAIEMENT REÇU — VALIDER, la vente est validée directement, alors qu'avant on avait une vue de validation finale qui
// affichait le QR (ou pas, s'il n'est pas configuré) et on pouvait encore revenir »).
//  - ÉCHOUE SUR 5.6.1 : le bouton de la page envoyait la clôture tout de suite (aucune vue, aucun retour possible) ;
//  - mobile money avec QR : QR du mode en grand, montant, mode ; RETOUR → rien n'est envoyé, page intacte ; VALIDER
//    LA VENTE → une seule clôture ;
//  - mode sans QR configuré : la vue le dit ; espèces : reçu / monnaie (comme l'ancienne « Confirmation de
//    Paiement ») ; paiement en deux modes : chaque part ; part client assurance : même vue ;
//  - QR lu par son adresse (serveur du 26/11) dans la vue ; aperçu des QR des Paramètres ;
//  - agrégateur B3 (déjà payé) : pas de vue (test/paiements_mobile_test.dart, inchangé) ; trois tailles d'écran (Sunmi V2s, téléphone 360 dp, tablette).
// Données fictives.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/api/models/payment_method_qr.dart';
import 'package:prestige_vente_app/api/qr_images_modes.dart';
import 'package:prestige_vente_app/paiements/paiements_mobile.dart';
import 'package:prestige_vente_app/providers/sale_provider.dart';
import 'package:prestige_vente_app/providers/settings_provider.dart';
import 'package:prestige_vente_app/screens/auth/qr_code_preview_screen.dart';
import 'package:prestige_vente_app/ventes/core/paiement_multiple.dart';
import 'package:prestige_vente_app/ventes/core/vente_result.dart';
import 'package:prestige_vente_app/ventes/prevente/encaissement_page.dart';
import 'package:prestige_vente_app/ventes/prevente/vente_controller.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'outils/faux_serveur_prestige.dart';
import 'outils/qr_statique_fictif.dart';

final _valider = find.byKey(const ValueKey('encaissement-valider'));
final _vue = find.byKey(const ValueKey('validation-finale'));
final _vueRetour = find.byKey(const ValueKey('validation-finale-retour'));
final _vueValider = find.byKey(const ValueKey('validation-finale-valider'));

class _Clotures {
  final List<(String, int?, int?)> uniques = [];
  final List<List<ReglementLigne>> multiples = [];
  int get total => uniques.length + multiples.length;
}

EncaissementActions _actions(VenteController c, _Clotures cl) => EncaissementActions(
      paymentMethods: c.paymentMethods,
      loadQrMethods: c.loadQrMethods,
      qrFor: c.qrFor,
      encaisser: (m, r, rr) async {
        cl.uniques.add((m.id, r, rr));
        return const VenteOk((dejaCloturee: false));
      },
      encaisserReglements: (l, r, rr) async {
        cl.multiples.add(l);
        return const VenteOk((dejaCloturee: false));
      },
    );

Future<void> _choisir(WidgetTester t, String id) async {
  final tuile = find.byKey(ValueKey('mode-$id'));
  await t.ensureVisible(tuile);
  await t.pumpAndSettle();
  await t.tap(tuile);
  await t.pumpAndSettle();
}

Future<void> _appuyerValider(WidgetTester t) async {
  await t.ensureVisible(_valider);
  await t.pumpAndSettle();
  await t.tap(_valider);
  await t.pumpAndSettle();
}

const _tailles = <String, Size>{'Sunmi V2s': Size(360, 640), 'téléphone 360 dp': Size(360, 780), 'tablette': Size(1280, 800)};

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({...prefsModesFictifs});
    QrStatiquesSession.oublier();
    QrImagesModes.oublier();
    PaiementsMobileReglages.actif.value = false;
  });

  for (final e in _tailles.entries) {
    testWidgets('mobile money avec QR — ${e.key} : vue finale (QR en grand, montant, mode) ; RETOUR n\'envoie rien ; VALIDER LA VENTE = 1 clôture', (t) async {
      tailleEcran(t, e.value);
      final cl = _Clotures();
      final c = VenteController(gateway: GatewayQrFictive());
      await ouvrirEncaissement(t, () => pageEncaissementFictive(actions: _actions(c, cl)));
      await _choisir(t, '10');
      expect(find.text('PAIEMENT REÇU — VALIDER'), findsOneWidget);
      await _appuyerValider(t);
      expect(_vue, findsOneWidget, reason: 'vue de validation finale avant tout envoi');
      expect(cl.total, 0, reason: 'rien envoyé avant « Valider la vente »');
      final qr = find.byKey(const ValueKey('validation-finale-qr-10'));
      expect(qr, findsOneWidget);
      expect(t.getSize(qr).width, greaterThanOrEqualTo(140), reason: 'QR en grand');
      expect(find.descendant(of: _vue, matching: find.text('WAVE')), findsOneWidget);
      expect(find.byKey(const ValueKey('validation-finale-total')), findsOneWidget);
      expect(find.textContaining(RegExp(r'4.125 F')), findsWidgets);
      expect(t.getSize(_vueRetour).height, greaterThanOrEqualTo(48));
      expect(t.getSize(_vueValider).height, greaterThanOrEqualTo(48));
      // Retour : page d'encaissement intacte, mode toujours choisi, rien d'envoyé.
      await t.tap(_vueRetour);
      await t.pumpAndSettle();
      expect(_vue, findsNothing);
      expect(cl.total, 0);
      expect(find.text('PAIEMENT REÇU — VALIDER'), findsOneWidget);
      expect(find.byKey(const ValueKey('encaissement-qr')), findsOneWidget);
      // Puis validation : une seule clôture, avec le mode choisi.
      await _appuyerValider(t);
      await t.tap(_vueValider);
      await t.pumpAndSettle();
      expect(cl.uniques, [('10', null, null)]);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('mode SANS QR configuré : la vue le dit (« Aucun QR configuré »), retour possible', (t) async {
    tailleEcran(t, const Size(360, 780));
    final cl = _Clotures();
    final c = VenteController(gateway: GatewayQrFictive());
    await ouvrirEncaissement(t, () => pageEncaissementFictive(actions: _actions(c, cl)));
    await _choisir(t, '2');
    await _appuyerValider(t);
    expect(_vue, findsOneWidget);
    expect(find.byKey(const ValueKey('validation-finale-sans-qr-2')), findsOneWidget);
    expect(find.byKey(const ValueKey('validation-finale-qr-2')), findsNothing);
    await t.tap(_vueRetour);
    await t.pumpAndSettle();
    expect(cl.total, 0);
  });

  testWidgets('espèces (comme l\'ancienne « Confirmation de Paiement ») : reçu et monnaie dans la vue, puis validation', (t) async {
    tailleEcran(t, const Size(360, 780));
    final cl = _Clotures();
    final c = VenteController(gateway: GatewayQrFictive());
    await ouvrirEncaissement(t, () => pageEncaissementFictive(actions: _actions(c, cl)));
    await t.enterText(find.byKey(const ValueKey('encaissement-recu')), '5000');
    await t.pumpAndSettle();
    await _appuyerValider(t);
    expect(_vue, findsOneWidget);
    expect(find.textContaining(RegExp(r'Reçu 5.000 F · Monnaie à rendre 875 F')), findsOneWidget);
    expect(cl.total, 0);
    await t.tap(_vueValider);
    await t.pumpAndSettle();
    expect(cl.uniques, [('1', 5000, 875)]);
  });

  testWidgets('double appui sur le bouton : UNE vue, UNE clôture', (t) async {
    tailleEcran(t, const Size(360, 780));
    final cl = _Clotures();
    final c = VenteController(gateway: GatewayQrFictive());
    await ouvrirEncaissement(t, () => pageEncaissementFictive(actions: _actions(c, cl)));
    await _choisir(t, '7');
    await t.ensureVisible(_valider);
    await t.pumpAndSettle();
    await t.tap(_valider);
    await t.tap(_valider, warnIfMissed: false);
    await t.pumpAndSettle();
    expect(_vue, findsOneWidget);
    await t.tap(_vueValider);
    await t.tap(_vueValider, warnIfMissed: false);
    await t.pumpAndSettle();
    expect(cl.total, 1);
  });

  testWidgets('paiement en deux modes : chaque part et le QR du mobile money dans la vue', (t) async {
    tailleEcran(t, const Size(360, 780));
    final cl = _Clotures();
    final c = VenteController(gateway: GatewayQrFictive());
    await ouvrirEncaissement(t, () => pageEncaissementFictive(actions: _actions(c, cl)));
    Future<void> voir(Finder f) async {
      await t.ensureVisible(f);
      await t.pumpAndSettle();
    }

    final ajouter = find.byKey(const ValueKey('paiement-ajouter-mode'));
    await voir(ajouter);
    await t.tap(ajouter);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('ajout-mode-10')));
    await t.pumpAndSettle();
    await voir(find.byKey(const ValueKey('reglement-montant-1')));
    await t.enterText(find.byKey(const ValueKey('reglement-montant-1')), '2000');
    await t.pumpAndSettle();
    await voir(find.byKey(const ValueKey('reglement-recu-montant-1')));
    await t.enterText(find.byKey(const ValueKey('reglement-recu-montant-1')), '2000');
    await t.pumpAndSettle();
    await voir(find.byKey(const ValueKey('reglement-recu-10')));
    await t.tap(find.byKey(const ValueKey('reglement-recu-10')));
    await t.pumpAndSettle();
    await _appuyerValider(t);
    expect(_vue, findsOneWidget);
    expect(find.byKey(const ValueKey('validation-finale-montant-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('validation-finale-montant-10')), findsOneWidget);
    expect(find.byKey(const ValueKey('validation-finale-qr-10')), findsOneWidget);
    expect(cl.total, 0);
    await t.tap(_vueValider);
    await t.pumpAndSettle();
    expect(cl.multiples, hasLength(1));
  });

  testWidgets('part client assurance : même vue finale (totalLabel « Part client à payer »)', (t) async {
    tailleEcran(t, const Size(360, 780));
    final cl = _Clotures();
    final c = VenteController(gateway: GatewayQrFictive());
    await ouvrirEncaissement(t, () => pageEncaissementFictive(actions: _actions(c, cl), assurance: true));
    await _choisir(t, '9');
    await _appuyerValider(t);
    expect(find.textContaining('Part client à payer'), findsWidgets);
    expect(find.byKey(const ValueKey('validation-finale-qr-9')), findsOneWidget);
    await t.tap(_vueValider);
    await t.pumpAndSettle();
    expect(cl.uniques.single.$1, '9');
  });

  group('serveur du 26/11 (adresse du QR), vrai HTTP', () {
    late FauxServeurPrestige srv;
    late ApiService api;
    setUp(() async {
      await avecVraiHttp(() async {
        srv = FauxServeurPrestige();
        srv.routes['GET /modereglement/all'] = (_) => FauxServeurPrestige.ok(modereglementAllAdresses());
        for (final e in modesOfficineFictive.keys) {
          srv.routes['GET /modereglement/MR-$e/qrcode'] = (_) =>
              int.parse(e) >= 7 ? ReponseLocale(pngQrFictif, entetes: const {'content-type': 'image/png'}) : const ReponseLocale('', statut: 404);
        }
        await srv.demarrer();
        await DioClient.cookieJar.deleteAll();
        api = ApiService(baseUrl: srv.base);
        expect(await api.login(DonneesFictives.login, DonneesFictives.motDePasse), isNotNull);
      });
    });
    tearDown(() => avecVraiHttp(() async {
          await srv.arreter();
          await DioClient.cookieJar.deleteAll();
        }));

    testWidgets('Paramètres › Aperçu des QR codes : chaque mode mobile money a son QR (ÉCHOUE SUR 5.6.1 : « Pas de QR Code »)', (t) async {
      tailleEcran(t, const Size(360, 780));
      final sp = SaleProvider(api);
      final settings = SettingsProvider();
      await settings.loadSettings();
      await t.runAsync(() => sp.fetchPaymentMethodsWithQr());
      await t.pumpWidget(MultiProvider(
        providers: [ChangeNotifierProvider<SaleProvider>.value(value: sp), ChangeNotifierProvider<SettingsProvider>.value(value: settings)],
        child: const MaterialApp(home: QrCodePreviewScreen()),
      ));
      await t.pump();
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await t.pump();
      for (final id in ['7', '9', '10']) {
        await t.scrollUntilVisible(find.byKey(ValueKey('qr-apercu-$id')), 200);
        expect(find.byKey(ValueKey('qr-apercu-image-$id')), findsOneWidget, reason: id);
      }
      expect(find.text('Pas de QR Code'), findsNothing);
    });
  });
}
