// 5.12.0 — DÉFAUT CORRIGÉ du menu Mise à jour Emplacement (mode « Produit → emplacement ») : après un produit mis à
// jour, le champ « Nouvel Emplacement » du produit SUIVANT ne prenait plus le focus et refusait la saisie (DropdownMenu
// en lecture seule : le FocusNode partagé gardait `canRequestFocus = false` posé pendant l'envoi).
// Ce test échoue sur la 5.11.0 (champ readOnly, aucun focus) et passe sur la 5.12.0. Données fictives.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/models/product.dart';
import 'package:prestige_vente_app/api/models/product_search_result.dart';
import 'package:prestige_vente_app/api/models/rayon.dart';
import 'package:prestige_vente_app/providers/product_update_provider.dart';
import 'package:prestige_vente_app/screens/product_update/emplacement_update_screen.dart';
import 'package:prestige_vente_app/ventes/core/product_lookup.dart' show ProductPage;
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

ProductSearchResult _p(String id, String nom, String cip, [String place = '']) => ProductSearchResult(
    lgFAMILLEID: id, strNAME: nom, intCIP: cip, intPRICE: 1000, intNUMBERAVAILABLE: 5, strLIBELLEE: place, intPAF: 700);

final _produits = [
  _p('pA', 'PRODUIT FICTIF ALPHA 500MG', '1111111', 'RAYON A1'),
  _p('pB', 'PRODUIT FICTIF BETA SIROP', '2222222'),
];

class _Api extends ApiService {
  _Api() : super(baseUrl: 'http://localhost');
  final envois = <Map<String, dynamic>>[];

  @override
  Future<List<Rayon>> getRayons() async =>
      [Rayon(id: 'r1', libelle: 'RAYON A1'), Rayon(id: 'r2', libelle: 'RAYON B2'), Rayon(id: 'r3', libelle: 'FRIGO')];

  @override
  Future<ProductPage> searchProductsPageOrFail(String query, int start, int limit) async {
    final q = query.replaceAll('%', '').toLowerCase();
    final l = _produits.where((p) => p.strNAME.toLowerCase().contains(q) || p.intCIP == q).toList();
    return ProductPage(l.skip(start).take(limit).toList(), l.length);
  }

  @override
  Future<ProductDetails?> getProductDetailsForSearch(String codeCip) async =>
      ProductDetails.fromJson({'lg_FAMILLE_ID': 'x', 'int_CIP': codeCip, 'str_NAME': 'FICTIF'});

  /// Réponse du serveur différée (comme sur le réseau) : l'écran se redessine pendant l'envoi.
  Completer<bool>? reponse;

  @override
  Future<bool> updateLiteInfo(Map<String, dynamic> data) async {
    envois.add(data);
    reponse = Completer<bool>();
    return reponse!.future;
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Finder champEmplacement() => find.descendant(of: find.byType(DropdownMenu<Rayon>), matching: find.byType(TextField));

  Future<void> monter(WidgetTester t, _Api api, ListPresentation style) async {
    t.view.physicalSize = const Size(720, 1480);
    t.view.devicePixelRatio = 2.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(ChangeNotifierProvider(
      create: (_) => ProductUpdateProvider(api),
      child: MaterialApp(home: EmplacementUpdateScreen(presentation: style)),
    ));
    await t.pumpAndSettle();
  }

  Future<void> ouvrir(WidgetTester t, String recherche) async {
    await t.enterText(find.byType(TextField).first, recherche);
    await t.pump(const Duration(milliseconds: 600));
    await t.pumpAndSettle();
  }

  /// Le serveur répond après au moins une image dessinée pendant l'envoi (champ désactivé, indicateur).
  Future<void> repondre(WidgetTester t, _Api api, bool ok) async {
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(api.reponse, isNotNull);
    api.reponse!.complete(ok);
    await t.pumpAndSettle();
  }

  /// Le champ « Nouvel Emplacement » accepte la saisie : pas en lecture seule, focus possible et obtenu.
  void champSaisissable(WidgetTester t) {
    final f = t.widget<TextField>(champEmplacement());
    expect(f.readOnly, isFalse, reason: 'le champ emplacement du produit suivant doit accepter la saisie');
    expect(f.focusNode!.canRequestFocus, isTrue);
    expect(f.focusNode!.hasFocus, isTrue, reason: 'focus donné au champ emplacement à l\'ouverture du produit');
  }

  for (final style in ListPresentation.values) {
    testWidgets('défaut ${style.name} : après un produit mis à jour, on peut taper l\'emplacement du suivant', (t) async {
      final api = _Api();
      await monter(t, api, style);

      // 1er produit : emplacement tapé, validé.
      await ouvrir(t, 'alpha');
      expect(find.text('PRODUIT FICTIF ALPHA 500MG'), findsOneWidget);
      champSaisissable(t);
      await t.enterText(champEmplacement(), 'rayon b2');
      await t.pumpAndSettle();
      await t.tap(find.text('Valider'));
      await t.pumpAndSettle();
      await t.tap(find.text('Remplacer')); // RAYON A1 → RAYON B2 : confirmation
      await repondre(t, api, true);
      expect(api.envois, [
        {'id': 'pA', 'rayonId': 'r2'}
      ]);
      await t.pump(const Duration(seconds: 3));
      await t.pumpAndSettle();

      // 2e produit (scanné / cherché ensuite) : le champ doit accepter la saisie.
      await ouvrir(t, 'beta');
      expect(find.text('PRODUIT FICTIF BETA SIROP'), findsOneWidget);
      champSaisissable(t);
      await t.enterText(champEmplacement(), 'frigo');
      await t.pumpAndSettle();
      expect(t.widget<TextField>(champEmplacement()).controller!.text, 'frigo');
      await t.tap(find.text('Valider'));
      await repondre(t, api, true);
      expect(api.envois.last, {'id': 'pB', 'rayonId': 'r3'});
      expect(t.takeException(), isNull);
      await t.pump(const Duration(seconds: 3));
    });
  }

  testWidgets('défaut : après un échec d\'envoi, le champ reste saisissable pour corriger', (t) async {
    final api = _Api();
    await monter(t, api, ListPresentation.dashboard);
    await ouvrir(t, 'beta');
    await t.enterText(champEmplacement(), 'frigo');
    await t.pumpAndSettle();
    await t.tap(find.text('Valider'));
    await repondre(t, api, false);
    expect(api.envois, hasLength(1));
    expect(find.text('Échec de la mise à jour de l\'emplacement.'), findsOneWidget);
    final f = t.widget<TextField>(champEmplacement());
    expect(f.readOnly, isFalse);
    expect(f.focusNode!.canRequestFocus, isTrue);
    await t.tap(champEmplacement());
    await t.pumpAndSettle();
    await t.enterText(champEmplacement(), 'rayon a1');
    await t.pumpAndSettle();
    expect(t.widget<TextField>(champEmplacement()).controller!.text, 'rayon a1');
    await t.pump(const Duration(seconds: 3));
  });
}
