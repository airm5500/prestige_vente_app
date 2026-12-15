// 5.11.0 — Saisie vente / prévente : « certains produits ne figurent pas dans la liste » alors que la fiche article,
// l'analyse article et l'écran de vente du web les trouvent (même route GET v1/vente/search, mêmes paramètres).
// Cause (côté application) : le texte tapé PENDANT une recherche en cours était abandonné. « DOL » partait après la
// pause de frappe ; « DOLIPRANE 1000 » tapé ensuite n'était jamais envoyé ; la liste de « DOL » (50 premiers produits
// par ordre alphabétique sur 120) s'ouvrait sans le produit voulu. Désormais la DERNIÈRE saisie est toujours
// cherchée, la réponse périmée n'est pas affichée. Données fictives uniquement.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/models/product.dart';
import 'package:prestige_vente_app/ventes/common/vente_product_search.dart';
import 'package:prestige_vente_app/ventes/core/product_lookup.dart';
import 'package:prestige_vente_app/ventes/core/vente_result.dart';
import 'package:shared_preferences/shared_preferences.dart';

ProductSearchResult _p(String id, String nom, String cip) =>
    ProductSearchResult(lgFAMILLEID: id, strNAME: nom, intCIP: cip, intPRICE: 1000, intNUMBERAVAILABLE: 20, strLIBELLEE: '', intPAF: 800);

void main() {
  // 120 produits fictifs « DOLA… » triés avant le produit voulu, comme l'ordre alphabétique du serveur.
  final catalogue = [
    for (var i = 0; i < 120; i++) _p('F$i', 'DOLA FICTIF ${i.toString().padLeft(3, '0')}', '91000${i.toString().padLeft(2, '0')}'),
    _p('CIBLE', 'DOLIPRANE 1000 FICTIF', '9199999'),
  ];

  late List<String> envoyees;
  late Map<String, Completer<void>> retenues;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    envoyees = [];
    retenues = {};
  });

  // Faux serveur « commence par » (comme buildSearchProduitPredicats) ; une requête peut être retenue (serveur lent).
  Future<VenteResult<ProductPage>> serveur(String q, int start, int limit) async {
    envoyees.add(q);
    final r = retenues[q];
    if (r != null) await r.future;
    final tous = catalogue.where((p) => p.strNAME.startsWith(q) || p.intCIP.startsWith(q)).toList();
    return VenteOk(ProductPage(tous.skip(start).take(limit).toList(), tous.length));
  }

  Future<void> monter(WidgetTester t) async {
    t.view.physicalSize = const Size(720, 1400);
    t.view.devicePixelRatio = 2.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(children: [
          VenteProductSearch(
            search: (q) async => const VenteOk([]),
            pageSearch: serveur,
            addProduct: (p, q) async => true,
            debounce: const Duration(milliseconds: 500),
          ),
        ]),
      ),
    ));
    await t.pumpAndSettle();
  }

  testWidgets('texte précisé pendant une recherche lente : le produit voulu est trouvé (échouait en 5.10.0)', (t) async {
    await monter(t);
    retenues['DOL'] = Completer<void>();
    await t.enterText(find.byKey(const ValueKey('vente-recherche')), 'DOL');
    await t.pump(const Duration(milliseconds: 600)); // pause de frappe : « DOL » part, le serveur tarde
    expect(envoyees, ['DOL']);
    await t.enterText(find.byKey(const ValueKey('vente-recherche')), 'DOLIPRANE 1000');
    await t.pump(const Duration(milliseconds: 600)); // la frappe continue pendant la recherche
    retenues['DOL']!.complete();
    await t.pumpAndSettle();
    expect(envoyees.last, 'DOLIPRANE 1000', reason: 'la dernière saisie doit être cherchée');
    // Un seul produit : fenêtre de quantité de CE produit, pas la liste périmée de « DOL ».
    expect(find.textContaining('DOLIPRANE 1000 FICTIF'), findsWidgets);
    expect(find.textContaining('DOLA FICTIF'), findsNothing);
    expect(find.textContaining('Résultats'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('code complet tapé pendant la recherche de ses 3 premiers chiffres : produit exact (échouait en 5.10.0)', (t) async {
    await monter(t);
    retenues['910'] = Completer<void>();
    await t.enterText(find.byKey(const ValueKey('vente-recherche')), '910');
    await t.pump(const Duration(milliseconds: 600)); // « 910 » part (texte), le serveur tarde
    await t.enterText(find.byKey(const ValueKey('vente-recherche')), '9199999');
    await t.pump(const Duration(milliseconds: 600));
    retenues['910']!.complete();
    await t.pumpAndSettle();
    expect(envoyees.last, '9199999');
    expect(find.textContaining('DOLIPRANE 1000 FICTIF'), findsWidgets);
    expect(find.textContaining('Résultats'), findsNothing);
  });

  testWidgets('saisie inchangée pendant la recherche : une seule requête, liste par pages comme avant', (t) async {
    await monter(t);
    await t.enterText(find.byKey(const ValueKey('vente-recherche')), 'DOLA');
    await t.pump(const Duration(milliseconds: 600));
    await t.pumpAndSettle();
    expect(envoyees, ['DOLA']);
    expect(find.textContaining('Résultats (50 sur 120)'), findsOneWidget);
  });

  testWidgets('champ vidé pendant la recherche : la réponse périmée n\'ouvre rien, aucune relance', (t) async {
    await monter(t);
    retenues['DOL'] = Completer<void>();
    await t.enterText(find.byKey(const ValueKey('vente-recherche')), 'DOL');
    await t.pump(const Duration(milliseconds: 600));
    await t.enterText(find.byKey(const ValueKey('vente-recherche')), '');
    await t.pump(const Duration(milliseconds: 600));
    retenues['DOL']!.complete();
    await t.pumpAndSettle();
    expect(envoyees, ['DOL']);
    expect(find.textContaining('Résultats'), findsNothing);
  });

  testWidgets('champ de recherche : ni correction automatique, ni apostrophe ou tiret typographique', (t) async {
    await monter(t);
    final champ = t.widget<TextField>(find.byKey(const ValueKey('vente-recherche')));
    expect(champ.autocorrect, isFalse);
    expect(champ.smartQuotesType, SmartQuotesType.disabled);
    expect(champ.smartDashesType, SmartDashesType.disabled);
  });
}
