// ÉCRANS — 5.18.0 : avant l'édition du PDF du pointage BL (« Imprimer la liste affichée »), les quantités vendue et
// entrée (demande 81) sont relues pour TOUTES les lignes, avec la même référence que l'écran (paramètre « Comparaison »
// du terminal ou celui imposé par le serveur) ; un échec ne bloque jamais l'édition (PDF sans les colonnes, mention
// « Quantités vendues/entrées indisponibles ») ; serveur sans la capacité : aucune demande, PDF de la 5.17.0.
// Sunmi V2s (360 × 640 dp). Données fictives.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/models/bon_livraison.dart';
import 'package:prestige_vente_app/api/models/bon_livraison_item.dart';
import 'package:prestige_vente_app/providers/bl_control_provider.dart';
import 'package:prestige_vente_app/providers/settings_provider.dart';
import 'package:prestige_vente_app/reception/controle_bl_serveur.dart';
import 'package:prestige_vente_app/reception/explications_ecarts.dart';
import 'package:prestige_vente_app/reception/mouvements_pointage.dart';
import 'package:prestige_vente_app/screens/bl_control/bl_report_screen.dart';
import 'package:prestige_vente_app/services/pdf_service.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

BonLivraisonItem _ligne(String id, String nom) => BonLivraisonItem(
      id: id,
      produitId: 'P-$id',
      nomProduit: nom,
      cip: '34000$id',
      qteCommandee: 5,
      qteRecue: 5,
      stockFinal: 10,
      stockInitialReel: 5,
      freeQty: 0,
      isChecked: false,
      checkedQuantity: 0,
      prixAchat: 1000,
      prixVente: 1500,
      zoneGeoName: 'RAYON A1',
    );

class _ApiBl extends ApiService {
  _ApiBl() : super(baseUrl: 'http://localhost');

  /// Réponse de la route (null : lecture impossible).
  Map<String, MouvementsLigne>? mouvements = {'d1': const MouvementsLigne(vendu: 5, entre: 3), 'd2': const MouvementsLigne()};

  /// Réponse 404 de la route (capacité retirée).
  bool absente = false;

  /// Erreur inattendue.
  bool erreur = false;

  final appels = <({String comparaison, String? detail})>[];

  @override
  Future<List<BonLivraison>> getBonsLivraison({String query = '', String? dtStart, String? dtEnd}) async => [
        BonLivraison(
            id: 'bl1', ref: 'BL-FICTIF-1', grossiste: 'GROSSISTE FICTIF', date: '22/12/2026', nbreLignes: 2, montantTotal: 1000, statutTraitement: 'EN_COURS', strStatut: 'is_Closed'),
      ];

  @override
  Future<List<BonLivraisonItem>> getBonLivraisonItems(String blId) async => [_ligne('d1', 'ALPHA FICTIF 500MG'), _ligne('d2', 'BETA FICTIF SIROP')];

  @override
  Future<Map<String, MouvementsLigne>?> getMouvementsPointageBl(String blId, {required String comparaison, DateTime? lignesLuesLe, String? detailId}) async {
    appels.add((comparaison: comparaison, detail: detailId));
    if (erreur) throw StateError('fictif');
    if (absente) {
      ControleBlServeur.instance.mouvementsAbsents();
      return null;
    }
    final m = mouvements;
    return m == null ? null : Map.of(m);
  }
}

/// Service PDF espion : garde les quantités reçues et les octets produits (aucune impression réelle).
class _PdfEspion extends PdfService {
  _PdfEspion() : super(impression: (o, n) async => _octets = o);
  static Uint8List? _octets;
  MouvementsRapport? recu;
  int editions = 0;

  @override
  Future<void> generateAndPrintBlReport({
    required BonLivraison bl,
    required List<BonLivraisonItem> items,
    required Map<String, int> checkedQuantities,
    String filterTitle = "Tous",
    required String comparisonMode,
    String officine = '',
    String utilisateur = '',
    MouvementsRapport mouvements = MouvementsRapport.aucun,
    Map<String, ExplicationEcart> explications = const {}, // 5.19.0
    List<BonLivraisonItem>? lignesBl, // 5.19.0
  }) async {
    editions++;
    recu = mouvements;
    await super.generateAndPrintBlReport(
        bl: bl, items: items, checkedQuantities: checkedQuantities, filterTitle: filterTitle, comparisonMode: comparisonMode, mouvements: mouvements,
        explications: explications, lignesBl: lignesBl);
  }
}

Future<(_ApiBl, BlControlProvider, _PdfEspion)> _ouvrir(WidgetTester t, {_ApiBl? api}) async {
  t.view.physicalSize = const Size(720, 1280);
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  final a = api ?? _ApiBl();
  final p = BlControlProvider(a);
  await p.fetchBonsLivraison();
  await p.selectBonLivraison(p.bonsLivraison.first);
  final s = SettingsProvider();
  await s.loadSettings();
  final pdf = _PdfEspion();
  await t.pumpWidget(MultiProvider(
    providers: [ChangeNotifierProvider.value(value: s), ChangeNotifierProvider.value(value: p)],
    child: MaterialApp(home: BlReportScreen(presentation: ListPresentation.dashboard, pdfService: pdf)),
  ));
  await t.pumpAndSettle();
  return (a, p, pdf);
}

Future<void> _imprimer(WidgetTester t) async {
  await t.runAsync(() async {
    await t.tap(find.textContaining('Imprimer la liste affichée'));
    for (var i = 0; i < 50 && _PdfEspion._octets == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
  });
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ControleBlServeur.instance.oublier();
    _PdfEspion._octets = null;
  });
  tearDown(ControleBlServeur.instance.oublier);

  testWidgets('capacité annoncée : relecture de toutes les lignes avant l\'édition, quantités à jour remises au PDF', (t) async {
    ControleBlServeur.instance.fixer(centralise: false, mouvements: true);
    final (api, _, pdf) = await _ouvrir(t);
    api.mouvements = {'d1': const MouvementsLigne(vendu: 7), 'd2': const MouvementsLigne(entre: 2)};
    await _imprimer(t);
    expect(api.appels, [(comparaison: 'theorique', detail: null)]);
    expect(pdf.editions, 1);
    expect(pdf.recu!.indisponibles, isFalse);
    expect(pdf.recu!.lignes, {'d1': const MouvementsLigne(vendu: 7), 'd2': const MouvementsLigne(entre: 2)});
    expect(_PdfEspion._octets, isNotNull);
    expect(t.takeException(), isNull);
  });

  testWidgets('même référence que l\'écran : paramètre machine du terminal, puis paramètre imposé par le serveur', (t) async {
    SharedPreferences.setMockInitialValues({'bl_stock_comparison_mode': 'machine'});
    ControleBlServeur.instance.fixer(centralise: false, mouvements: true);
    final (api, _, _) = await _ouvrir(t);
    await _imprimer(t);
    expect(api.appels.single.comparaison, 'machine');
  });

  testWidgets('paramètre imposé par le serveur (contrôle centralisé THEORIQUE) : il s\'applique au PDF aussi', (t) async {
    SharedPreferences.setMockInitialValues({'bl_stock_comparison_mode': 'machine'});
    ControleBlServeur.instance.fixer(centralise: true, comparaison: 'THEORIQUE', mouvements: true);
    final (api, _, _) = await _ouvrir(t);
    await _imprimer(t);
    expect(api.appels.single.comparaison, 'theorique');
  });

  testWidgets('lecture impossible : l\'édition n\'est pas bloquée, PDF avec la mention « indisponibles »', (t) async {
    ControleBlServeur.instance.fixer(centralise: false, mouvements: true);
    final (api, _, pdf) = await _ouvrir(t);
    api.mouvements = null;
    await _imprimer(t);
    expect(pdf.editions, 1);
    expect(identical(pdf.recu, MouvementsRapport.lectureImpossible), isTrue);
    expect(_PdfEspion._octets, isNotNull);
    expect(find.textContaining('Erreur lors de la génération du PDF'), findsNothing);
  });

  testWidgets('erreur inattendue pendant la relecture : édition quand même, mention « indisponibles »', (t) async {
    ControleBlServeur.instance.fixer(centralise: false, mouvements: true);
    final (api, _, pdf) = await _ouvrir(t);
    api.erreur = true;
    await _imprimer(t);
    expect(pdf.editions, 1);
    expect(identical(pdf.recu, MouvementsRapport.lectureImpossible), isTrue);
    expect(find.textContaining('Erreur lors de la génération du PDF'), findsNothing);
  });

  testWidgets('route devenue absente (404) : PDF de la 5.17.0, sans mention', (t) async {
    ControleBlServeur.instance.fixer(centralise: false, mouvements: true);
    final (api, _, pdf) = await _ouvrir(t);
    api.absente = true;
    await _imprimer(t);
    expect(identical(pdf.recu, MouvementsRapport.aucun), isTrue);
  });

  testWidgets('serveur sans la capacité : aucune demande, PDF de la 5.17.0', (t) async {
    final (api, _, pdf) = await _ouvrir(t);
    await _imprimer(t);
    expect(api.appels, isEmpty);
    expect(pdf.editions, 1);
    expect(identical(pdf.recu, MouvementsRapport.aucun), isTrue);
  });

  test('provider : aucun BL ouvert ou aucune ligne : rien demandé', () async {
    ControleBlServeur.instance.fixer(centralise: false, mouvements: true);
    final api = _ApiBl();
    final p = BlControlProvider(api);
    expect(identical(await p.mouvementsPourRapport(comparaison: 'theorique'), MouvementsRapport.aucun), isTrue);
    expect(api.appels, isEmpty);
  });

  test('provider : chargerMouvements indique si la lecture a réussi', () async {
    ControleBlServeur.instance.fixer(centralise: false, mouvements: true);
    final api = _ApiBl();
    final p = BlControlProvider(api);
    await p.fetchBonsLivraison();
    await p.selectBonLivraison(p.bonsLivraison.first);
    expect(await p.chargerMouvements(comparaison: 'theorique'), isTrue);
    expect(p.mouvement('d1'), const MouvementsLigne(vendu: 5, entre: 3));
    api.mouvements = null;
    expect(await p.chargerMouvements(comparaison: 'theorique'), isFalse);
    expect(p.mouvement('d1'), const MouvementsLigne(vendu: 5, entre: 3), reason: 'indicateurs inchangés après un échec');
  });
}
