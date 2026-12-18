// 5.15.0 — « À l'ouverture d'un BL, qu'il soit groupé par défaut (emplacement) au lieu de le choisir à chaque fois »
// (demande du pharmacien). Données FICTIVES uniquement.
// Pointage BL (BlListScreen → BlDetailScreen) : chaque BL s'ouvre en « Tous (Groupés) » (lignes regroupées sous le nom
// de leur emplacement) ; un autre choix vaut pour ce BL ; au BL suivant on repart en groupé (rien n'est enregistré) ;
// le rapport ouvert depuis le BL suit l'affichage (filtre « Tous (Groupés) » → PDF groupé).
// Contrôle Réception (écran de comptage et rapport) : déjà « groupé » par défaut, vérifié ici.
// Échoue sur la 5.14.0 (BL ouvert en « Aucun (Liste plate) »).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/models/bon_livraison.dart';
import 'package:prestige_vente_app/api/models/bon_livraison_item.dart';
import 'package:prestige_vente_app/providers/bl_control_provider.dart';
import 'package:prestige_vente_app/providers/settings_provider.dart';
import 'package:prestige_vente_app/screens/bl_control/bl_detail_screen.dart';
import 'package:prestige_vente_app/screens/bl_control/bl_list_screen.dart';
import 'package:prestige_vente_app/screens/bl_control/bl_report_screen.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

BonLivraison _bl(String id, String ref) => BonLivraison(
      id: id,
      ref: ref,
      grossiste: 'GROSSISTE FICTIF SA',
      date: '17/12/2026',
      nbreLignes: 3,
      montantTotal: 10000,
      statutTraitement: 'A_FAIRE',
      strStatut: 'is_Closed',
    );

BonLivraisonItem _item(String id, String nom, String zone) => BonLivraisonItem(
      id: id,
      produitId: 'P$id',
      nomProduit: nom,
      cip: '80${id.hashCode.abs() % 100000}',
      qteCommandee: 2,
      qteRecue: 2,
      stockFinal: 4,
      stockInitialReel: 2,
      freeQty: 0,
      isChecked: false,
      checkedQuantity: 0,
      prixAchat: 1000,
      prixVente: 1500,
      zoneGeoName: zone,
    );

class _FakeApi extends ApiService {
  _FakeApi() : super(baseUrl: 'http://localhost');

  @override
  Future<List<BonLivraison>> getBonsLivraison({String query = '', String? dtStart, String? dtEnd}) async =>
      [_bl('bl1', 'BL-FICTIF-0001'), _bl('bl2', 'BL-FICTIF-0002')];

  @override
  Future<List<BonLivraisonItem>> getBonLivraisonItems(String blId) async => [
        _item('$blId-a', 'PRODUIT FICTIF ZETA', 'RAYON FICTIF B'),
        _item('$blId-b', 'PRODUIT FICTIF ALPHA', 'RAYON FICTIF A'),
        _item('$blId-c', 'PRODUIT FICTIF BETA', 'RAYON FICTIF B'),
      ];

  @override
  Future<bool> postBonItemCheckedQuantity({required String detailId, required int quantity}) async => true;
}

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Widget app(BlControlProvider bl, Widget home) => MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => SettingsProvider()),
          ChangeNotifierProvider.value(value: bl),
        ],
        child: MaterialApp(home: home),
      );

  Future<void> tapVisible(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  /// Retour arrière du système (même chemin que le bouton retour, quelle que soit la présentation).
  Future<void> retour(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  /// En-têtes d'emplacement du mode groupé (texte exact en majuscules ; les lignes portent « Empl: … »).
  bool groupe() => find.text('RAYON FICTIF A').evaluate().isNotEmpty && find.text('RAYON FICTIF B').evaluate().isNotEmpty;

  /// Ordre des produits à l'écran (de haut en bas).
  List<String> ordre(WidgetTester tester) {
    final noms = ['PRODUIT FICTIF ALPHA', 'PRODUIT FICTIF BETA', 'PRODUIT FICTIF ZETA'];
    final y = {for (final n in noms) n: tester.getTopLeft(find.text(n)).dy};
    return noms..sort((a, b) => y[a]!.compareTo(y[b]!));
  }

  for (final style in ListPresentation.values) {
    testWidgets('Pointage BL — ${style.label} : ouvert en « Tous (Groupés) », de nouveau groupé au BL suivant', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);
      final provider = BlControlProvider(_FakeApi());
      await tester.pumpWidget(app(provider, BlListScreen(initialFilter: 'A_TRAITER', presentation: style)));
      await tester.pumpAndSettle();

      // 1er BL : groupé à l'ouverture (emplacement puis nom).
      await tapVisible(tester, find.textContaining('BL-FICTIF-0001').first);
      expect(find.byType(BlDetailScreen), findsOneWidget);
      expect(find.text('Tous (Groupés)'), findsOneWidget, reason: 'sélecteur sur « Tous (Groupés) »');
      expect(groupe(), isTrue, reason: 'lignes regroupées par emplacement');
      expect(ordre(tester), ['PRODUIT FICTIF ALPHA', 'PRODUIT FICTIF BETA', 'PRODUIT FICTIF ZETA']);

      // Le rapport ouvert d'ici suit : filtre « Tous (Groupés) » (→ PDF groupé par emplacement).
      await tester.tap(find.ancestor(of: find.text('Rapport'), matching: find.byWidgetPredicate((w) => w is ElevatedButton)));
      await tester.pumpAndSettle();
      expect(tester.widget<BlReportScreen>(find.byType(BlReportScreen)).filterName, 'Tous (Groupés)');
      await retour(tester);

      // Changement pendant ce BL : liste plate, gardée tant que le BL est ouvert.
      await tester.tap(find.text('Tous (Groupés)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aucun (Liste plate)').last);
      await tester.pumpAndSettle();
      expect(groupe(), isFalse);
      await tester.tap(find.ancestor(of: find.text('Rapport'), matching: find.byWidgetPredicate((w) => w is ElevatedButton)));
      await tester.pumpAndSettle();
      expect(tester.widget<BlReportScreen>(find.byType(BlReportScreen)).filterName, 'Tous');
      await retour(tester);
      expect(groupe(), isFalse, reason: 'le choix vaut pour ce BL');

      // Retour à la liste puis BL suivant : de nouveau groupé (aucune mémorisation).
      await retour(tester);
      expect(find.byType(BlDetailScreen), findsNothing);
      await tapVisible(tester, find.textContaining('BL-FICTIF-0002').first);
      expect(find.byType(BlDetailScreen), findsOneWidget);
      expect(find.text('Tous (Groupés)'), findsOneWidget);
      expect(groupe(), isTrue, reason: 'BL suivant : groupé par défaut');

      // Et le même BL rouvert : groupé aussi.
      await retour(tester);
      await tapVisible(tester, find.textContaining('BL-FICTIF-0001').first);
      expect(groupe(), isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  test('code : défaut « groupé » dans l\'état de l\'écran (pas de préférence enregistrée) ; Contrôle Réception déjà groupé', () {
    final bl = File('lib/screens/bl_control/bl_detail_screen.dart').readAsStringSync();
    expect(bl, contains('String? _selectedEmplacement = _groupAllKey; // Par défaut : Groupé'));
    expect(bl, isNot(contains('SharedPreferences')));
    expect(File('lib/providers/bl_control_provider.dart').readAsStringSync(), isNot(contains('_groupAllKey')));
    expect(File('lib/screens/reception_control/reception_detail_screen.dart').readAsStringSync(),
        contains('String _selectedEmplacement = "__GROUP_ALL__"; // Par défaut : Groupé'));
    expect(File('lib/screens/reception_control/reception_report_screen.dart').readAsStringSync(),
        contains('String _selectedEmplacementFilter = "__GROUP_ALL__"; // Par défaut : Groupé'));
  });
}
