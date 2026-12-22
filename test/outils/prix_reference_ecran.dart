// 5.20.0 — ouverture de la vente assurance (écran réel) jusqu'au panier, avec le serveur fictif des prix de
// référence (test/outils/prix_reference_fictif.dart). Données fictives seulement.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/models/officine.dart';
import 'package:prestige_vente_app/api/models/user.dart';
import 'package:prestige_vente_app/providers/auth_provider.dart';
import 'package:prestige_vente_app/providers/settings_provider.dart';
import 'package:prestige_vente_app/ventes/assurance/vente_assurance_screen.dart';
import 'package:prestige_vente_app/ventes/core/vente_gateway.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:provider/provider.dart';

import 'prix_reference_fictif.dart';

class AuthFictive extends AuthProvider {
  AuthFictive() : super(ApiService(baseUrl: 'http://srv-fictif.local'));
  @override
  bool get isAdmin => false;
  @override
  User? get user => User(userId: 'U-FICT', login: 'caisse.demo', firstName: 'Caisse', lastName: 'Démo', officineName: 'PHARMACIE DE DEMONSTRATION');
  @override
  Officine? get officine => Officine(fullName: 'DR DEMO', nomComplet: 'PHARMACIE DE DEMONSTRATION');
}

/// Taille logique (dp), échelle de texte, rapport de pixels 2.
void ecranFictif(WidgetTester t, Size dp, {double texte = 1}) {
  t.view.physicalSize = dp * 2;
  t.view.devicePixelRatio = 2;
  t.platformDispatcher.textScaleFactorTestValue = texte;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
}

/// Ouvre la vente assurance, choisit le client fictif (assurances [GatewayPrixReferenceFictive.tpsClient]), saisit
/// les bons et ajoute [qte] « PRODUIT FICTIF 1000 ».
Future<void> ouvrirPanierAssurance(WidgetTester t, VenteGateway gw, List<TpFictif> tps,
    {ListPresentation style = ListPresentation.dashboard, String qte = '1'}) async {
  if (gw is GatewayPrixReferenceFictive) gw.tpsClient = tps;
  final settings = SettingsProvider();
  await settings.loadSettings();
  await t.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>(create: (_) => AuthFictive()),
      ChangeNotifierProvider<SettingsProvider>.value(value: settings),
    ],
    child: MaterialApp(
      home: Builder(
        builder: (ctx) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => Navigator.of(ctx).push(MaterialPageRoute(builder: (_) => VenteAssuranceScreen(gateway: gw, presentation: style))),
              child: const Text('Ouvrir'),
            ),
          ),
        ),
      ),
    ),
  ));
  await t.tap(find.text('Ouvrir'));
  await t.pumpAndSettle();
  await t.enterText(find.byKey(const ValueKey('assurance-client-recherche')), 'client');
  await t.pump(const Duration(milliseconds: 700));
  await t.pumpAndSettle();
  await t.tap(find.text('CLIENT FICTIF').first);
  await t.pumpAndSettle();
  for (final (i, tp) in tps.indexed) {
    await t.enterText(find.byKey(ValueKey('assurance-bon-${tp.compteTp}')), 'BON-FICT-${i + 1}');
  }
  await t.pump();
  await t.tap(find.byKey(const ValueKey('assurance-continuer')));
  await t.pumpAndSettle();
  await t.enterText(find.byKey(const ValueKey('vente-recherche')), 'PRODUIT FICTIF 1000');
  await t.pump(const Duration(milliseconds: 700));
  await t.pumpAndSettle();
  await t.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextFormField)), qte);
  await t.tap(find.text('Ajouter'));
  await t.pumpAndSettle();
}

/// Ouvre la fenêtre « Modifier » de la première ligne du panier.
Future<void> modifierPremiereLigne(WidgetTester t) async {
  await t.tap(find.byTooltip('Modifier').first);
  await t.pumpAndSettle();
}

/// Ouvre le panneau « Prise en charge » de la première ligne (par la fenêtre « Modifier »).
Future<void> ouvrirPriseEnCharge(WidgetTester t) async {
  await modifierPremiereLigne(t);
  await t.tap(find.byKey(const ValueKey('ligne-supplement')));
  await t.pumpAndSettle();
}
