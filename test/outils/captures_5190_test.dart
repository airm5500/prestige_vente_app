// Aperçus RÉELS (polices Roboto) de Prestige Mobile V3 5.19.0, données FICTIVES : Pointage BL — pastilles « Vendu » /
// « Entré », suggestion « Peut-être confondu avec… », motif sous la ligne, fenêtre « Expliquer l'écart », « Rapport »
// en haut clavier ouvert, paysage ; et PDF du rapport (section des paires, colonne « Motif », remarques). Outil hors CI :
//   CAPTURES=/dossier flutter test test/outils/captures_5190_test.dart --update-goldens
import 'dart:io';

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
import 'package:prestige_vente_app/screens/bl_control/bl_detail_screen.dart';
import 'package:prestige_vente_app/services/pdf_service.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'captures_store_v3_test.dart' show chargerPolicesReelles, capturerFidele;

final _base = Platform.environment['CAPTURES'] ?? '/tmp/apercus_5190';
final _actif = Platform.environment['CAPTURES'] != null;

BonLivraisonItem _l(String id, String nom, {int? compte, String zone = 'RAYON A1', int prix = 1500, String cip = '3400930000000'}) => BonLivraisonItem(
    id: id, produitId: 'P$id', nomProduit: nom, cip: cip, qteCommandee: 5, qteRecue: 5, stockFinal: 10, stockInitialReel: 5,
    freeQty: 0, isChecked: compte != null, checkedQuantity: compte ?? 0, prixAchat: 1000, prixVente: prix, zoneGeoName: zone);

final _bl = BonLivraison(
    id: 'bl-apercu', ref: 'BL-2026/0099', grossiste: 'GROSSISTE FICTIF SA', date: '22/12/2026', nbreLignes: 8, montantTotal: 0, statutTraitement: 'EN_COURS', strStatut: 'is_Closed');

List<BonLivraisonItem> _lignes() => [
      _l('dA', 'DOLIFICTIF 500MG CPR B/16', compte: 9, cip: '3400930000011'),
      _l('dO', 'BETA FICTIF SACHET B/20', compte: 8, cip: '3400930000028', prix: 2300),
      _l('dK', 'KAPPA FICTIF GEL 50G', compte: 10, cip: '3400930000035', prix: 3100),
      _l('dL', 'LAMBDA FICTIF SIROP 125ML', cip: '3400930000042', prix: 1900),
      _l('dB', 'DOLIFICTIF 1000MG CPR B/8', compte: 11, zone: 'RAYON A2', cip: '3400930000059'),
      _l('dG', 'GAMMA FICTIF CREME 30G', compte: 12, zone: 'RAYON F1', cip: '3400930000066', prix: 4200),
      _l('dD', 'DELTA FICTIF GEL 30G', compte: 8, zone: 'RAYON F1', cip: '3400930000073', prix: 4000),
      _l('dE', 'EPSILON FICTIF CPR B/30', compte: 10, zone: 'RAYON F1', cip: '3400930000080', prix: 900),
    ];

const _mvts = {
  'dA': MouvementsLigne(vendu: 5, entre: 3),
  'dB': MouvementsLigne(vendu: 2),
  'dG': MouvementsLigne(entre: 4),
};

class _Api extends ApiService {
  _Api() : super(baseUrl: 'http://srv-fictif.local');
  @override
  Future<List<BonLivraison>> getBonsLivraison({String query = '', String? dtStart, String? dtEnd}) async => [_bl];
  @override
  Future<List<BonLivraisonItem>> getBonLivraisonItems(String blId) async => _lignes();
  @override
  Future<bool> postBonItemCheckedQuantity({required String detailId, required int quantity}) async => true;
  @override
  Future<Map<String, MouvementsLigne>?> getMouvementsPointageBl(String blId, {required String comparaison, DateTime? lignesLuesLe, String? detailId}) async =>
      Map.of(_mvts);
}

void _taille(WidgetTester t, Size dp, {double texte = 1}) {
  const dpr = 2.0;
  t.view.physicalSize = dp * dpr;
  t.view.devicePixelRatio = dpr;
  t.view.padding = const FakeViewPadding(top: 48);
  t.view.viewPadding = const FakeViewPadding(top: 48);
  t.platformDispatcher.textScaleFactorTestValue = texte;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<void> _capture(WidgetTester t, String nom) => capturerFidele(t, find.byType(MaterialApp).first, Uri.file('$_base/$nom.png'));

Future<BlControlProvider> _ouvrir(WidgetTester t, {ListPresentation style = ListPresentation.dashboard}) async {
  final p = BlControlProvider(_Api());
  await p.fetchBonsLivraison();
  await p.selectBonLivraison(p.bonsLivraison.first);
  SharedPreferences.setMockInitialValues({'can_edit_bl_control': true});
  final s = SettingsProvider();
  await s.loadSettings();
  await t.pumpWidget(MultiProvider(
    providers: [ChangeNotifierProvider.value(value: s), ChangeNotifierProvider.value(value: p)],
    child: MaterialApp(debugShowCheckedModeBanner: false, home: BlDetailScreen(presentation: style)),
  ));
  await t.pumpAndSettle();
  return p;
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('fr_FR');
    if (_actif) await chargerPolicesReelles();
    Directory(_base).createSync(recursive: true);
  });
  setUp(() {
    ControleBlServeur.instance.fixer(centralise: false, mouvements: true);
    ExplicationsEcarts.reinitialiser(coffre: CoffreExplicationsMemoire());
  });

  testWidgets('écran du pointage : pastilles, suggestion, motif, fenêtre, Rapport en haut', (t) async {
    _taille(t, const Size(360, 640));
    final p = await _ouvrir(t);
    await p.enregistrerExplication(ExplicationEcart(
        detailId: 'dO', motif: MotifEcart.cassePerime, commentaire: 'Sachet déchiré au déballage', auteur: 'Agent Essai', le: DateTime(2026, 12, 22, 10, 42)));
    await t.pumpAndSettle();
    await t.drag(find.byType(ListView).first, const Offset(0, -120));
    await t.pumpAndSettle();
    await _capture(t, '1_pastilles_suggestion_motif_360x640');
    await t.ensureVisible(find.byKey(const ValueKey('suggestion-dA')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('suggestion-dA')));
    await t.pumpAndSettle();
    await t.pump(const Duration(milliseconds: 300));
    await _capture(t, '2_apres_toucher_suggestion_ligne_B_en_evidence');
    await t.pump(const Duration(seconds: 3));
    await t.ensureVisible(find.byKey(const ValueKey('expliquer-dB')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('expliquer-dB')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('explication_commentaire')), 'Boîtes rangées côte à côte');
    await t.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pumpAndSettle();
    await _capture(t, '3_fenetre_expliquer_ecart');
    await t.tap(find.byKey(const Key('explication_enregistrer')));
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    await _capture(t, '4_motif_confusion_sous_la_ligne');
  });

  testWidgets('clavier ouvert : Rapport en haut (texte × 1,3)', (t) async {
    _taille(t, const Size(360, 640), texte: 1.3);
    await _ouvrir(t);
    await t.tap(find.ancestor(of: find.text('Qté'), matching: find.byType(TextField)).first);
    t.view.viewInsets = const FakeViewPadding(bottom: 560);
    addTearDown(t.view.resetViewInsets);
    await t.pumpAndSettle();
    await _capture(t, '5_clavier_ouvert_rapport_en_haut_texte_1_3');
  });

  testWidgets('paysage 640 × 360', (t) async {
    _taille(t, const Size(640, 360));
    await _ouvrir(t);
    await _capture(t, '6_paysage_640x360');
  });

  test('PDF du rapport : paires, colonne Motif, remarques', () async {
    final items = _lignes();
    final pointees = {for (final i in items) if (i.isChecked) i.id: i.checkedQuantity};
    final explications = {
      'dA': ExplicationEcart(detailId: 'dA', motif: MotifEcart.confusion, detailConfonduId: 'dB', commentaire: 'Boîtes rangées côte à côte', auteur: 'Agent Essai', le: DateTime(2026, 12, 22, 10, 47)),
      'dO': ExplicationEcart(detailId: 'dO', motif: MotifEcart.cassePerime, commentaire: 'Sachet déchiré au déballage', auteur: 'Agent Essai', le: DateTime(2026, 12, 22, 10, 42)),
    };
    for (final (nom, filtre) in [('pdf_liste', 'Tous - Tout'), ('pdf_groupe', 'Tous (Groupés) - Tout')]) {
      final o = await PdfService().construireRapportBl(
          bl: _bl, items: items, checkedQuantities: pointees, filterTitle: filtre, comparisonMode: 'theorique',
          officine: 'PHARMACIE FICTIVE DU PLATEAU', utilisateur: 'Agent Essai', edition: DateTime(2026, 12, 22, 11, 5),
          mouvements: MouvementsRapport.lus(Map.of(_mvts)), explications: explications, lignesBl: items);
      File('$_base/$nom.pdf').writeAsBytesSync(o);
    }
    // Sans explication : section des paires seule (portrait).
    final o = await PdfService().construireRapportBl(
        bl: _bl, items: [for (final i in items) if (i.zoneGeoName == 'RAYON A1') i], checkedQuantities: pointees, filterTitle: 'Emplacement RAYON A1 - Tout', comparisonMode: 'theorique',
        officine: 'PHARMACIE FICTIVE DU PLATEAU', utilisateur: 'Agent Essai', edition: DateTime(2026, 12, 22, 11, 5), lignesBl: items);
    File('$_base/pdf_paires_seules_emplacement.pdf').writeAsBytesSync(o);
  });
}
