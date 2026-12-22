// ÉCRANS — 5.10.0, demande 81 : à côté de la saisie du stock pointé, quantité vendue « -5 » en rouge et quantité
// entrée « +3 » en vert, seulement si elles ne sont pas nulles, mises à jour à l'ouverture et pour la ligne traitée.
//  - Pointage BL : paramètre « Comparaison » du terminal (théorique / machine) et paramètre imposé par le serveur
//    transmis à la route ; capacité absente ou route absente : rien affiché, rien demandé de plus ; écart et
//    confirmation « Quantité inhabituelle » calculés comme avant (stock de référence inchangé).
//  - Contrôle réserve : depuis la lecture du théorique (`dt_LECTURE`), produit traité relu au « Suivant » ; serveur
//    sans la route : écran de la 5.8.0.
// Sunmi V2s (360 × 640 dp), texte × 1 et × 1,3. Données fictives.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/models/bon_livraison.dart';
import 'package:prestige_vente_app/api/models/bon_livraison_item.dart';
import 'package:prestige_vente_app/droits/droits_modules.dart';
import 'package:prestige_vente_app/providers/bl_control_provider.dart';
import 'package:prestige_vente_app/providers/settings_provider.dart';
import 'package:prestige_vente_app/reception/controle_bl_serveur.dart';
import 'package:prestige_vente_app/reception/mouvements_pointage.dart';
import 'package:prestige_vente_app/reserve/reserve_controle_screen.dart';
import 'package:prestige_vente_app/reserve/reserve_models.dart';
import 'package:prestige_vente_app/reserve/reserve_pointage.dart';
import 'package:prestige_vente_app/screens/bl_control/bl_detail_screen.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'outils/reserve_560_fictive.dart';
import 'outils/reserve_580_fictive.dart';

BonLivraisonItem _ligne(String id, String nom, {int init = 5, int recu = 5, int machine = 10}) => BonLivraisonItem(
      id: id,
      produitId: 'P-$id',
      nomProduit: nom,
      cip: '34000$id',
      qteCommandee: recu,
      qteRecue: recu,
      stockFinal: machine,
      stockInitialReel: init,
      freeQty: 0,
      isChecked: false,
      checkedQuantity: 0,
      prixAchat: 1000,
      prixVente: 1500,
      zoneGeoName: 'RAYON A1',
    );

class _ApiBl extends ApiService {
  _ApiBl() : super(baseUrl: 'http://localhost');

  /// Réponse de la route (null : serveur qui ne répond pas).
  Map<String, MouvementsLigne>? mouvements = {
    'd1': const MouvementsLigne(vendu: 5, entre: 3),
    'd2': const MouvementsLigne(),
    'd3': const MouvementsLigne(vendu: 2),
  };
  final appels = <({String comparaison, DateTime? lues, String? detail})>[];
  final posts = <(String, int)>[];

  @override
  Future<List<BonLivraison>> getBonsLivraison({String query = '', String? dtStart, String? dtEnd}) async => [
        BonLivraison(
            id: 'bl1', ref: 'BL-FICTIF-1', grossiste: 'GROSSISTE FICTIF', date: '15/12/2026', nbreLignes: 3, montantTotal: 1000, statutTraitement: 'EN_COURS', strStatut: 'is_Closed'),
      ];

  @override
  Future<List<BonLivraisonItem>> getBonLivraisonItems(String blId) async =>
      [_ligne('d1', 'ALPHA FICTIF 500MG'), _ligne('d2', 'BETA FICTIF SIROP'), _ligne('d3', 'GAMMA FICTIF GEL', init: 0, recu: 4, machine: 2)];

  @override
  Future<bool> postBonItemCheckedQuantity({required String detailId, required int quantity}) async {
    posts.add((detailId, quantity));
    return true;
  }

  @override
  Future<Map<String, MouvementsLigne>?> getMouvementsPointageBl(String blId, {required String comparaison, DateTime? lignesLuesLe, String? detailId}) async {
    appels.add((comparaison: comparaison, lues: lignesLuesLe, detail: detailId));
    final m = mouvements;
    if (m == null) return null;
    return detailId == null ? Map.of(m) : {if (m[detailId] case final l?) detailId: l};
  }
}

void _taille(WidgetTester t, {double texte = 1}) {
  t.view.physicalSize = const Size(720, 1280); // 360 × 640
  t.view.devicePixelRatio = 2;
  t.platformDispatcher.textScaleFactorTestValue = texte;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<(_ApiBl, BlControlProvider)> _ouvrirBl(WidgetTester t, {_ApiBl? api}) async {
  final a = api ?? _ApiBl();
  final p = BlControlProvider(a);
  await p.fetchBonsLivraison();
  await p.selectBonLivraison(p.bonsLivraison.first);
  final s = SettingsProvider();
  await s.loadSettings();
  await t.pumpWidget(MultiProvider(
    providers: [ChangeNotifierProvider.value(value: s), ChangeNotifierProvider.value(value: p)],
    child: const MaterialApp(home: BlDetailScreen(presentation: ListPresentation.dashboard)),
  ));
  await t.pumpAndSettle();
  return (a, p);
}

String _texte(WidgetTester t, String cle) => t.widget<Text>(find.byKey(ValueKey(cle))).data!;
Color? _couleur(WidgetTester t, String cle) => t.widget<Text>(find.byKey(ValueKey(cle))).style?.color;

/// 5.19.0 : fait défiler la liste du pointage jusqu'au widget de clé [cle].
Future<void> _voir(WidgetTester t, String cle, {bool versLeHaut = false}) async {
  await t.dragUntilVisible(find.byKey(ValueKey(cle)), find.byType(ListView).first, Offset(0, versLeHaut ? 120 : -120));
  await t.pumpAndSettle();
}

/// 5.19.0 : fond de la pastille qui porte le texte [cle].
Color? _fond(WidgetTester t, String cle) =>
    (t.widget<Container>(find.ancestor(of: find.byKey(ValueKey(cle)), matching: find.byType(Container)).first).decoration as BoxDecoration?)?.color;

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ControleBlServeur.instance.oublier();
  });
  tearDown(ControleBlServeur.instance.oublier);

  group('pointage BL', () {
    for (final texte in [1.0, 1.3]) {
      testWidgets('5.19.0 : pastilles « Vendu 5 » rouge et « Entré 3 » verte sous la quantité ; rien pour un mouvement nul (texte × $texte)', (t) async {
        _taille(t, texte: texte);
        ControleBlServeur.instance.fixer(centralise: false, mouvements: true);
        final (api, _) = await _ouvrirBl(t);
        expect(api.appels, hasLength(1));
        expect(api.appels.single.comparaison, 'theorique');
        expect(api.appels.single.detail, isNull, reason: 'toutes les lignes à l\'ouverture');
        expect(_texte(t, 'mvt-vendu-d1'), 'Vendu 5');
        // 5.19.0 : pastilles (texte blanc sur fond rouge / vert foncé) au lieu de « -5 » rouge / « +3 » vert.
        expect(_couleur(t, 'mvt-vendu-d1'), TextesMouvements.couleurTexteBadge);
        expect(_fond(t, 'mvt-vendu-d1'), TextesMouvements.couleurVendu);
        expect(_texte(t, 'mvt-entre-d1'), 'Entré 3');
        expect(_couleur(t, 'mvt-entre-d1'), TextesMouvements.couleurTexteBadge);
        expect(_fond(t, 'mvt-entre-d1'), TextesMouvements.couleurEntre);
        expect(find.byKey(const ValueKey('mvt-d2')), findsNothing, reason: 'aucun mouvement : rien');
        // 5.19.0 : pastille juste sous le champ « Qté », alignée sur lui à droite, sans débordement.
        final champ = t.getRect(find.ancestor(of: find.text('Qté'), matching: find.byType(TextField)).first);
        final ind = t.getRect(find.byKey(const ValueKey('mvt-vendu-d1')));
        expect(ind.top, greaterThanOrEqualTo(champ.bottom - 1));
        expect(ind.top, lessThanOrEqualTo(champ.bottom + 60), reason: 'juste sous la ligne (texte × 1,3 : ligne plus haute que le champ)');
        final groupe = t.getRect(find.byKey(const ValueKey('mvt-d1')));
        expect(groupe.right, inInclusiveRange(champ.right - 1, champ.right + 1), reason: 'pastilles alignées à droite sur le champ');
        expect(ind.right, lessThanOrEqualTo(champ.right));
        expect(t.takeException(), isNull);
        // 3e ligne sous le pli (liste construite à la demande ; pastilles : lignes plus hautes depuis 5.19.0).
        await _voir(t, 'mvt-vendu-d3');
        expect(_texte(t, 'mvt-vendu-d3'), 'Vendu 2');
        expect(find.byKey(const ValueKey('mvt-entre-d3')), findsNothing, reason: 'entrée nulle : seul le vendu');
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('ligne traitée : ses mouvements sont relus (dynamique), les autres lignes ne bougent pas', (t) async {
      _taille(t);
      ControleBlServeur.instance.fixer(centralise: false, mouvements: true);
      final (api, provider) = await _ouvrirBl(t);
      api.mouvements = {'d1': const MouvementsLigne(vendu: 6, entre: 3), 'd2': const MouvementsLigne(entre: 4), 'd3': const MouvementsLigne(vendu: 9)};
      final champs = find.ancestor(of: find.text('Qté'), matching: find.byType(TextField));
      await t.enterText(champs.at(1), '4'); // BETA (tri par nom : ALPHA, BETA, GAMMA)
      await t.testTextInput.receiveAction(TextInputAction.next);
      await t.pumpAndSettle();
      expect(api.posts, [('d2', 4)]);
      expect(api.appels.last.detail, 'd2');
      await _voir(t, 'mvt-entre-d2', versLeHaut: true);
      expect(_texte(t, 'mvt-entre-d2'), 'Entré 4', reason: 'ligne traitée : mouvement apparu');
      await _voir(t, 'mvt-vendu-d1', versLeHaut: true);
      expect(_texte(t, 'mvt-vendu-d1'), 'Vendu 5', reason: 'autre ligne : pas relue');
      await _voir(t, 'mvt-vendu-d3');
      expect(_texte(t, 'mvt-vendu-d3'), 'Vendu 2');
      // Relecture complète (réouverture) : toutes les lignes à jour ; mouvement redevenu nul : effacé.
      api.mouvements = {'d1': const MouvementsLigne(vendu: 6, entre: 3), 'd2': const MouvementsLigne()};
      await provider.chargerMouvements(comparaison: 'theorique');
      await t.pumpAndSettle();
      await _voir(t, 'mvt-vendu-d1', versLeHaut: true);
      expect(_texte(t, 'mvt-vendu-d1'), 'Vendu 6');
      expect(find.byKey(const ValueKey('mvt-d2')), findsNothing);
      expect(find.byKey(const ValueKey('mvt-d3')), findsNothing);
    });

    testWidgets('paramètre « Comparaison » machine du terminal : transmis avec l\'heure de la lecture des lignes', (t) async {
      _taille(t);
      SharedPreferences.setMockInitialValues({'bl_stock_comparison_mode': 'machine'});
      ControleBlServeur.instance.fixer(centralise: false, mouvements: true);
      final avant = DateTime.now();
      final (api, _) = await _ouvrirBl(t);
      expect(api.appels.single.comparaison, 'machine');
      expect(api.appels.single.lues, isNotNull);
      expect(api.appels.single.lues!.isBefore(avant), isFalse, reason: 'heure de la lecture des lignes (stock machine relu)');
      expect(_texte(t, 'mvt-vendu-d1'), 'Vendu 5');
    });

    testWidgets('paramètre imposé par le serveur (contrôle centralisé) : il s\'applique, celui du terminal est ignoré', (t) async {
      _taille(t);
      SharedPreferences.setMockInitialValues({'bl_stock_comparison_mode': 'theorique'});
      ControleBlServeur.instance.fixer(centralise: true, comparaison: 'MACHINE', mouvements: true);
      final (api, _) = await _ouvrirBl(t);
      expect(api.appels.single.comparaison, 'machine');
    });

    testWidgets('stock de référence inchangé : « Quantité inhabituelle » calculée sur le stock comparé, pas sur les mouvements', (t) async {
      _taille(t);
      ControleBlServeur.instance.fixer(centralise: false, mouvements: true);
      final (api, _) = await _ouvrirBl(t);
      // GAMMA : théorique 0 + 4 = 4 ; 30 s'écarte de plus de 20 → confirmation, comme en 5.9.0.
      await t.dragUntilVisible(find.text('GAMMA FICTIF GEL'), find.byType(ListView).first, const Offset(0, -120));
      await t.pumpAndSettle();
      final champs = find.ancestor(of: find.text('Qté'), matching: find.byType(TextField));
      await t.enterText(champs.last, '30');
      await t.testTextInput.receiveAction(TextInputAction.next);
      await t.pumpAndSettle();
      expect(find.text('Quantité inhabituelle'), findsOneWidget);
      await t.tap(find.text('Corriger'));
      await t.pumpAndSettle();
      expect(api.posts, isEmpty);
    });

    testWidgets('serveur sans la capacité : aucune demande, rien affiché (écran de la 5.9.0)', (t) async {
      _taille(t);
      final (api, _) = await _ouvrirBl(t);
      expect(api.appels, isEmpty);
      expect(find.byKey(const ValueKey('mvt-vendu-d1')), findsNothing);
      expect(find.textContaining('+3'), findsNothing);
      expect(find.textContaining('Entré 3'), findsNothing);
    });

    testWidgets('route absente ou serveur qui ne répond pas : rien affiché', (t) async {
      _taille(t);
      ControleBlServeur.instance.fixer(centralise: false, mouvements: true);
      final api = _ApiBl()..mouvements = null;
      await _ouvrirBl(t, api: api);
      expect(api.appels, hasLength(1));
      expect(find.byKey(const ValueKey('mvt-d1')), findsNothing);
      // Capacité retirée après coup (404 de la route) : les indicateurs déjà lus disparaissent.
      api.mouvements = {'d1': const MouvementsLigne(vendu: 5)};
      final p = Provider.of<BlControlProvider>(t.element(find.byType(BlDetailScreen)), listen: false);
      await p.chargerMouvements(comparaison: 'theorique');
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('mvt-vendu-d1')), findsOneWidget);
      ControleBlServeur.instance.mouvementsAbsents();
      await p.chargerMouvements(comparaison: 'theorique');
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('mvt-vendu-d1')), findsNothing);
    });
  });

  group('contrôle réserve', () {
    setUp(() => DroitsModules.instance.fixer(reserveDedie: true, reserveSuggestions: true));
    tearDown(DroitsModules.instance.oublier);

    for (final texte in [1.0, 1.3]) {
      testWidgets('-n rouge / +n vert à côté du « Réel compté » ; produit traité relu au « Suivant » (texte × $texte)', (t) async {
        _taille(t, texte: texte);
        final api = _ApiReserve(annonce: true);
        await _ouvrirReserve(t, api);
        expect(api.appels.first, (depuis: '2026-12-15T10:00:00Z', detail: null));
        expect(_texte(t, 'mvt-vendu-D1'), '-5');
        expect(_couleur(t, 'mvt-vendu-D1'), TextesMouvements.couleurVendu);
        expect(_texte(t, 'mvt-entre-D1'), '+3');
        expect(_couleur(t, 'mvt-entre-D1'), TextesMouvements.couleurEntre);
        expect(find.byKey(const ValueKey('mvt-D2')), findsNothing, reason: 'mouvement nul');
        final champ = t.getRect(find.byKey(const ValueKey('pointage-reel-D1')));
        expect(t.getRect(find.byKey(const ValueKey('mvt-vendu-D1'))).right, lessThanOrEqualTo(champ.left));
        // Produit traité : relu.
        api.reponse = {'D1': const MouvementsLigne(vendu: 7, entre: 3), 'D2': const MouvementsLigne(entre: 1)};
        await t.enterText(find.byKey(const ValueKey('pointage-reel-D1')), '9');
        await t.testTextInput.receiveAction(TextInputAction.next);
        await t.pumpAndSettle();
        expect(api.appels.last, (depuis: '2026-12-15T10:00:00Z', detail: 'D1'));
        expect(_texte(t, 'mvt-vendu-D1'), '-7');
        expect(find.byKey(const ValueKey('mvt-D2')), findsNothing, reason: 'D2 pas encore traité');
        // Écart inchangé : réel − théorique, sans les mouvements.
        expect(_texte(t, 'pointage-ecart-D1'), 'Écart 0 ✓');
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('serveur sans la route (entête sans `mouvements`) : aucune demande, rien affiché', (t) async {
      _taille(t);
      final api = _ApiReserve(annonce: false);
      await _ouvrirReserve(t, api);
      expect(api.appels, isEmpty);
      expect(find.byKey(const ValueKey('mvt-D1')), findsNothing);
      expect(find.byKey(const ValueKey('pointage-reel-D1')), findsOneWidget);
    });

    testWidgets('route en échec : rien affiché, le pointage reste utilisable', (t) async {
      _taille(t);
      final api = _ApiReserve(annonce: true)..reponse = null;
      await _ouvrirReserve(t, api);
      expect(api.appels, hasLength(1));
      expect(find.byKey(const ValueKey('mvt-D1')), findsNothing);
      await t.enterText(find.byKey(const ValueKey('pointage-reel-D1')), '9');
      await t.pump();
      expect(_texte(t, 'pointage-ecart-D1'), 'Écart 0 ✓');
    });
  });
}

class _ApiReserve extends ApiPointageFictive {
  _ApiReserve({required this.annonce});
  final bool annonce;
  Map<String, MouvementsLigne>? reponse = {'D1': const MouvementsLigne(vendu: 5, entre: 3), 'D2': const MouvementsLigne()};
  final appels = <({String depuis, String? detail})>[];

  @override
  Future<PointageSuggestion> pointage(String id) async {
    final j = jsonDecode(jsonEncode(sim.pointage(id))) as Map<String, dynamic>;
    if (annonce) {
      final e = j['entete'] as Map;
      e['mouvements'] = true;
      e['dt_LECTURE'] = '2026-12-15T10:00:00Z';
    }
    return PointageSuggestion.fromJson(j);
  }

  @override
  Future<Map<String, MouvementsLigne>?> mouvements(String id, {required String depuis, String? detailId}) async {
    appels.add((depuis: depuis, detail: detailId));
    final m = reponse;
    if (m == null) return null;
    return detailId == null ? Map.of(m) : {if (m[detailId] case final l?) detailId: l};
  }
}

Future<void> _ouvrirReserve(WidgetTester t, _ApiReserve api) async {
  final s = api.sim.suggestions['S-PT-1']!;
  final e = EnteteSuggestion.fromJson(enteteFictif(id: 'S-PT-1', ref: s.ref, cat: s.categorie));
  await t.pumpWidget(MaterialApp(home: ReserveControleDetailScreen(api: api, entete: e)));
  await t.pumpAndSettle();
}
