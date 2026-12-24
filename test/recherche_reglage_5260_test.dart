// Prestige Mobile V3 5.26.0 — le mode de recherche texte (« contient » / « commence par ») se choisit seulement dans
// les Réglages (interrupteur « Recherche : contient ») ; la puce « Début / Contient » qui cachait le texte tapé dans
// les champs de recherche est retirée.
//  - réglage par défaut (appareil vierge : activé, comme la puce au premier lancement depuis la 5.13.0) ;
//  - reprise de la préférence existante (clé recherche_mode_v1, partagée par la puce et les Réglages) : personne ne
//    change de comportement à la mise à jour ; aucune autre clé écrite ;
//  - chaque écran de recherche suit le réglage (vente / vente à crédit / assurance : champ produit ; clients de la vente
//    à crédit et de l'assurance ; recherche de l'accueil ; Recherche Article / Évaluation) avec la logique d'avant ;
//    les listes filtrées sur l'appareil (Pointage BL, Réception BL, Contrôle Livraison) n'ont jamais eu de puce et
//    restent « contient » ;
//  - la puce n'est plus affichée ; champ sans débordement à 360 × 640, texte × 1,3.
// Données FICTIVES uniquement.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/accueil/recherche_globale_screen.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/models/client_assurance.dart';
import 'package:prestige_vente_app/api/models/product.dart';
import 'package:prestige_vente_app/api/models/tiers_payant_assurance.dart';
import 'package:prestige_vente_app/parametres/rubriques_pages.dart';
import 'package:prestige_vente_app/services/product_finder.dart';
import 'package:prestige_vente_app/services/recherche_contient.dart';
import 'package:prestige_vente_app/services/search_mode.dart';
import 'package:prestige_vente_app/ventes/assurance/assurance_controller.dart';
import 'package:prestige_vente_app/ventes/carnet/carnet_controller.dart';
import 'package:prestige_vente_app/ventes/common/vente_product_search.dart';
import 'package:prestige_vente_app/ventes/core/product_lookup.dart';
import 'package:prestige_vente_app/ventes/core/vente_gateway.dart';
import 'package:prestige_vente_app/ventes/core/vente_result.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:shared_preferences/shared_preferences.dart';

ProductSearchResult _p(String id, String name, String cip) =>
    ProductSearchResult(lgFAMILLEID: id, strNAME: name, intCIP: cip, intPRICE: 1000, intNUMBERAVAILABLE: 5, strLIBELLEE: '', intPAF: 800);

final _catalogue = [
  _p('a1', 'PRODUIT ALPHA 100 CP B/10', '1111111'),
  _p('b1', 'PRODUIT BETA 200 CP B/20', '2222222'),
  _p('e1', 'ESSAI ALPHA 100', '3333333'),
];

/// Faux serveur : LIKE 'texte%' avec les jokers % et _ (comme le vrai serveur).
List<ProductSearchResult> _like(String query) {
  final re = RegExp('^${RegExp.escape(query.toUpperCase()).replaceAll('%', '.*').replaceAll('_', '.')}');
  return _catalogue.where((p) => re.hasMatch(p.strNAME) || re.hasMatch(p.intCIP)).toList();
}

class _Api extends ApiService {
  _Api() : super(baseUrl: 'http://localhost');
  final sent = <String>[];

  @override
  Future<ProductPage> searchProductsPageOrFail(String query, int start, int limit) async {
    sent.add(query);
    final all = _like(query);
    return ProductPage(all.skip(start).take(limit).toList(), all.length);
  }
}

class _Gw implements VenteGateway {
  final sent = <String>[];

  @override
  Future<VenteResult<ProductPage>> searchProductsPage(String query, int start, int limit) async {
    sent.add('produit:$query');
    final all = _like(query);
    return VenteOk(ProductPage(all.skip(start).take(limit).toList(), all.length));
  }

  @override
  Future<VenteResult<List<ClientAssurance>>> searchClients(String query, {required String typeClientId}) async {
    sent.add('client:$query');
    return const VenteOk([]);
  }

  @override
  Future<VenteResult<List<TiersPayantAssurance>>> searchTiersPayants(String query, {required bool carnet}) async {
    sent.add('tp${carnet ? '-carnet' : ''}:$query');
    return const VenteOk([]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void _ecran(WidgetTester t, {double largeur = 360, double hauteur = 700, double texte = 1}) {
  t.view.physicalSize = Size(largeur * 2, hauteur * 2);
  t.view.devicePixelRatio = 2;
  t.platformDispatcher.textScaleFactorTestValue = texte;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<_Gw> _vente(WidgetTester t, {required bool onDark}) async {
  final gw = _Gw();
  await t.pumpWidget(MaterialApp(
    home: Scaffold(
      backgroundColor: Pal.navy,
      body: Column(children: [
        VenteProductSearch(
          search: (q) async => const VenteOk([]),
          pageSearch: gw.searchProductsPage,
          addProduct: (p, q) async => true,
          debounce: const Duration(milliseconds: 10),
          onDark: onDark,
        ),
      ]),
    ),
  ));
  await t.pumpAndSettle();
  return gw;
}

Future<void> _taper(WidgetTester t, String texte, {Duration attente = const Duration(milliseconds: 50)}) async {
  await t.enterText(find.byType(TextField).first, texte);
  await t.pump(attente);
  await t.pumpAndSettle();
}

Future<void> _ouvrirReglages(WidgetTester t) async {
  await t.pumpWidget(MaterialApp(home: ApparencePage(initial: ListPresentation.dashboard, openOrganiser: (_) async {})));
  await t.pumpAndSettle();
  await t.scrollUntilVisible(find.byKey(const Key('recherche_contient')), 120, scrollable: find.byType(Scrollable).first);
  await t.pumpAndSettle();
}

Switch _interrupteur(WidgetTester t) =>
    t.widget<Switch>(find.descendant(of: find.byKey(const Key('recherche_contient')), matching: find.byType(Switch)));

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SearchModePrefs.mode.value = SearchMode.commencePar;
  });
  tearDown(() => SearchModePrefs.mode.value = SearchMode.commencePar);

  group('réglage « Recherche : contient »', () {
    testWidgets('appareil vierge : activé par défaut (comme la puce au premier lancement), texte et aide', (t) async {
      _ecran(t);
      expect(await SearchModePrefs.load(), SearchMode.contient);
      expect(SearchModePrefs.parDefaut, SearchMode.contient);
      await _ouvrirReglages(t);
      expect(find.text('Recherche : contient'), findsOneWidget);
      expect(find.text('Activé : trouve les produits, clients et tiers payants dont le nom contient le texte saisi. Désactivé : commence par.'),
          findsOneWidget);
      expect(_interrupteur(t).value, isTrue);
      // Un seul réglage : plus de choix segmenté « Commence par / Contient ».
      expect(find.byKey(const Key('recherche_mode')), findsNothing);
      expect(find.text('Commence par'), findsNothing);
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty, reason: 'rien écrit sans choix');
    });

    for (final (ancienne, actif) in [('commencePar', false), ('contient', true)]) {
      testWidgets('reprise de la préférence existante « $ancienne » (puce ou Réglages ≤ 5.25) : interrupteur ${actif ? 'activé' : 'désactivé'}',
          (t) async {
        _ecran(t);
        SharedPreferences.setMockInitialValues({'recherche_mode_v1': ancienne});
        SearchModePrefs.mode.value = actif ? SearchMode.commencePar : SearchMode.contient; // valeur d'avant le chargement
        expect(await SearchModePrefs.load(), actif ? SearchMode.contient : SearchMode.commencePar);
        await _ouvrirReglages(t);
        expect(_interrupteur(t).value, actif);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('recherche_mode_v1'), ancienne, reason: 'valeur gardée telle quelle');
        expect(prefs.getKeys(), {'recherche_mode_v1'}, reason: 'aucune nouvelle clé');
        // Bascule : même clé, mêmes valeurs qu'avant.
        await t.tap(find.text('Recherche : contient'));
        await t.pumpAndSettle();
        expect(_interrupteur(t).value, !actif);
        expect(prefs.getString('recherche_mode_v1'), actif ? 'commencePar' : 'contient');
        expect(prefs.getKeys(), {'recherche_mode_v1'});
      });
    }
  });

  group('chaque écran de recherche suit le réglage (logique inchangée)', () {
    for (final contient in [false, true]) {
      final nom = contient ? 'activé' : 'désactivé';

      for (final dark in [false, true]) {
        testWidgets('champ produit des ventes${dark ? ' (en-tête bleu)' : ''} (comptant, crédit, assurance) — réglage $nom', (t) async {
          _ecran(t);
          await SearchModePrefs.activerContient(contient);
          final gw = await _vente(t, onDark: dark);
          await _taper(t, 'zeta 900');
          await t.enterText(find.byType(TextField), '1111111');
          await t.testTextInput.receiveAction(TextInputAction.search);
          await t.pumpAndSettle();
          expect(gw.sent, [contient ? 'produit:%zeta%900' : 'produit:zeta 900', 'produit:1111111'],
              reason: 'texte selon le réglage, code toujours exact');
          expect(t.takeException(), isNull);
        });
      }

      testWidgets('recherche de l\'accueil — réglage $nom', (t) async {
        _ecran(t);
        await SearchModePrefs.activerContient(contient);
        final api = _Api();
        await t.pumpWidget(MaterialApp(home: RechercheGlobaleScreen(menus: const [], onOpenMenu: (_) {}, api: () => api)));
        await t.pumpAndSettle();
        await _taper(t, 'alpha 100', attente: const Duration(milliseconds: 600));
        expect(api.sent, [contient ? '%alpha%100' : 'alpha 100']);
        expect(find.text('PRODUIT ALPHA 100 CP B/10'), contient ? findsOneWidget : findsNothing);
        expect(find.text('ESSAI ALPHA 100'), contient ? findsOneWidget : findsNothing);
      });

      test('Recherche Article / Évaluation (PagedProductSearch) — réglage $nom', () async {
        await SearchModePrefs.activerContient(contient);
        final api = _Api();
        final s = PagedProductSearch(() => api);
        await s.run('alpha 100');
        await s.run('al'); // < 3 caractères : toujours « commence par »
        expect(api.sent, [contient ? '%alpha%100' : 'alpha 100', 'al']);
      });

      test('clients de la vente à crédit (carnet) et de l\'assurance — réglage $nom', () async {
        await SearchModePrefs.activerContient(contient);
        final gw = _Gw();
        final carnet = CarnetController(gateway: gw, userId: 'U-FICTIF');
        final assurance = AssuranceController(gateway: gw, userId: 'U-FICTIF');
        await carnet.searchClients('client essai');
        await assurance.searchClients('client test');
        await assurance.searchTiersPayants('tiers fictif');
        expect(gw.sent, contient
            ? ['client:%client%essai', 'client:%client%test', 'tp:%tiers%fictif']
            : ['client:client essai', 'client:client test', 'tp:tiers fictif']);
        // Paramètres de client/all identiques à la 5.25 pour une même valeur.
        expect(parametresRechercheClient(serverQuery('client essai', modeFor('client essai'))),
            contient ? {'query': '%client%essai', 'mode': 'contient'} : {'query': 'client essai'});
        carnet.dispose();
        assurance.dispose();
      });

      test('listes filtrées sur l\'appareil (BL, réception, livraison) : toujours « contient », indépendantes du réglage — $nom', () async {
        await SearchModePrefs.activerContient(contient);
        final lignes = ['BL-0001 GROSSISTE FICTIF', 'BL-0002 AUTRE FOURNISSEUR', 'CMD-0003 GROSSISTE TEST'];
        expect(filtrerContient(lignes, 'fictif', (l) => [l]), ['BL-0001 GROSSISTE FICTIF']);
        expect(filtrerContient(lignes, 'grossiste 000', (l) => [l]), ['BL-0001 GROSSISTE FICTIF', 'CMD-0003 GROSSISTE TEST']);
      });
    }
  });

  group('puce « Début / Contient » retirée', () {
    for (final dark in [false, true]) {
      testWidgets('champ de la vente${dark ? ' (en-tête bleu)' : ''} : pas de puce, seulement « Effacer »', (t) async {
        _ecran(t);
        for (final m in SearchMode.values) {
          SearchModePrefs.mode.value = m;
          await _vente(t, onDark: dark);
          expect(find.byKey(const ValueKey('recherche-mode')), findsNothing);
          expect(find.text('Contient'), findsNothing);
          expect(find.text('Début'), findsNothing);
          expect(find.byTooltip('Effacer'), findsOneWidget);
        }
      });
    }

    testWidgets('recherche de l\'accueil : pas de puce', (t) async {
      _ecran(t);
      for (final m in SearchMode.values) {
        SearchModePrefs.mode.value = m;
        await t.pumpWidget(MaterialApp(home: RechercheGlobaleScreen(menus: const [], onOpenMenu: (_) {}, api: _Api.new)));
        await t.pumpAndSettle();
        expect(find.byKey(const ValueKey('recherche-mode')), findsNothing);
        expect(find.text('Contient'), findsNothing);
        expect(find.text('Début'), findsNothing);
      }
    });

    test('code : composant de la puce supprimé, aucun écran ne l\'affiche', () {
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
        final s = f.readAsStringSync();
        expect(s, isNot(contains('SearchModeChip')), reason: f.path);
        expect(s, isNot(contains("ValueKey('recherche-mode')")), reason: f.path);
      }
    });
  });

  group('360 × 640, texte × 1,3 : aucun débordement, le texte garde la largeur', () {
    const long = 'produit essai fictif tres long 1000 mg';

    for (final dark in [false, true]) {
      testWidgets('champ de la vente${dark ? ' (en-tête bleu)' : ''}', (t) async {
        _ecran(t, hauteur: 640, texte: 1.3);
        SearchModePrefs.mode.value = SearchMode.contient;
        await _vente(t, onDark: dark);
        await _taper(t, long);
        expect(t.takeException(), isNull);
        // Le texte occupe tout le champ sauf l'icône de recherche (48), « Effacer » (48) et les marges (2 × 12) :
        // avant la 5.26.0, la puce en prenait encore environ 60 dp.
        final ecart = t.getSize(find.byType(TextField)).width - t.getSize(find.byType(EditableText)).width;
        expect(ecart, lessThanOrEqualTo(48 + 48 + 24 + 1));
      });
    }

    testWidgets('recherche de l\'accueil', (t) async {
      _ecran(t, hauteur: 640, texte: 1.3);
      SearchModePrefs.mode.value = SearchMode.contient;
      await t.pumpWidget(MaterialApp(home: RechercheGlobaleScreen(menus: const [], onOpenMenu: (_) {}, api: _Api.new)));
      await t.pumpAndSettle();
      await _taper(t, long, attente: const Duration(milliseconds: 600));
      expect(t.takeException(), isNull);
      // Icône de recherche (48), « Effacer » (48), scan (48), marges internes : plus de puce (au moins 48 de plus).
      final ecart = t.getSize(find.byType(TextField)).width - t.getSize(find.byType(EditableText)).width;
      expect(ecart, lessThanOrEqualTo(3 * 48 + 12));
    });

    testWidgets('Réglages : interrupteur et aide', (t) async {
      _ecran(t, hauteur: 640, texte: 1.3);
      await _ouvrirReglages(t);
      expect(t.takeException(), isNull);
      expect(find.text('Recherche : contient'), findsOneWidget);
      expect(t.getRect(find.byKey(const Key('recherche_contient'))).right, lessThanOrEqualTo(360));
    });
  });
}
