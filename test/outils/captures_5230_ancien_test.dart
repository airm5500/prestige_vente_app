// Aperçus RÉELS (polices Roboto), données FICTIVES, avec un SERVEUR SANS `explicationsEcartsV2` (ancien, ou recette
// sans la demande 89) : Pointage BL — lignes en écart, fenêtre « Expliquer l'écart », motif sous la ligne (texte × 1 et
// × 1,3), modification ; et PDF du rapport (colonne « Motif », « Remarques du pointage » avec l'auteur et l'heure du
// terminal). N'emploie que l'API de la 5.22.0 : exécuté sur 5.22.0+76 et sur 5.23.0+77, puis comparé pixel par pixel
// (les deux séries doivent être identiques ; PDF rastérisé avec pdftoppm). Outil hors CI :
//   CAPTURES=/dossier flutter test test/outils/captures_5230_ancien_test.dart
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
import 'package:prestige_vente_app/reception/presence_bl.dart';
import 'package:prestige_vente_app/screens/bl_control/bl_detail_screen.dart';
import 'package:prestige_vente_app/services/pdf_service.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'captures_store_v3_test.dart' show chargerPolicesReelles, capturerFidele;
import 'pdf_pointage_fictif.dart';
import 'presence_bl_fictive.dart';

final _base = Platform.environment['CAPTURES'] ?? '/tmp/apercus_5230_ancien';
final _actif = Platform.environment['CAPTURES'] != null;

BonLivraisonItem _l(String id, String nom, {int? compte, String cip = '3400930000000'}) => BonLivraisonItem(
    id: id, produitId: 'P$id', nomProduit: nom, cip: cip, qteCommandee: 5, qteRecue: 5, stockFinal: 10, stockInitialReel: 5,
    freeQty: 0, isChecked: compte != null, checkedQuantity: compte ?? 0, prixAchat: 1000, prixVente: 1500, zoneGeoName: 'RAYON A1');

List<BonLivraisonItem> _lignes() => [
      _l('d1', 'DOLIFICTIF 500MG CPR B/16', compte: 9, cip: '3400930000011'),
      _l('d2', 'DOLIFICTIF 1000MG CPR B/8', compte: 11, cip: '3400930000028'),
      _l('d3', 'KAPPA FICTIF GEL 50G', compte: 10, cip: '3400930000035'),
    ];

class _Api extends ApiService {
  _Api() : super(baseUrl: 'http://srv-fictif.local');
  @override
  Future<List<BonLivraison>> getBonsLivraison({String query = '', String? dtStart, String? dtEnd}) async => [
        BonLivraison(
            id: 'bl1', ref: 'BL-2026/0101', grossiste: 'GROSSISTE FICTIF SA', date: '23/12/2026', nbreLignes: 3, montantTotal: 0, statutTraitement: 'EN_COURS', strStatut: 'is_Closed'),
      ];
  @override
  Future<List<BonLivraisonItem>> getBonLivraisonItems(String blId) async => _lignes();
  @override
  Future<bool> postBonItemCheckedQuantity({required String detailId, required int quantity}) async => true;
  @override
  Future<Map<String, MouvementsLigne>?> getMouvementsPointageBl(String blId, {required String comparaison, DateTime? lignesLuesLe, String? detailId}) async =>
      null;
}

void _taille(WidgetTester t, {double texte = 1}) {
  t.view.physicalSize = const Size(360, 640) * 2;
  t.view.devicePixelRatio = 2;
  t.view.padding = const FakeViewPadding(top: 48);
  t.view.viewPadding = const FakeViewPadding(top: 48);
  t.platformDispatcher.textScaleFactorTestValue = texte;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<void> _capture(WidgetTester t, String nom) => capturerFidele(t, find.byType(MaterialApp).first, Uri.file('$_base/$nom.png'));

Future<void> _ouvrirBl(WidgetTester t) async {
  final p = BlControlProvider(_Api());
  await p.fetchBonsLivraison();
  await p.selectBonLivraison(p.bonsLivraison.first);
  SharedPreferences.setMockInitialValues({'can_edit_bl_control': true});
  final s = SettingsProvider();
  await s.loadSettings();
  await t.pumpWidget(MultiProvider(
    providers: [ChangeNotifierProvider.value(value: s), ChangeNotifierProvider.value(value: p)],
    child: const MaterialApp(debugShowCheckedModeBanner: false, home: BlDetailScreen(presentation: ListPresentation.dashboard)),
  ));
  await t.pumpAndSettle();
}

Future<void> _toucher(WidgetTester t, Finder f) async {
  if (f.evaluate().isEmpty) await t.dragUntilVisible(f, find.byType(ListView).first, const Offset(0, -120));
  await Scrollable.ensureVisible(t.element(f), alignment: 0.5);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

Future<void> _saisir(WidgetTester t) async {
  await _toucher(t, find.byKey(const ValueKey('expliquer-d1')));
  await _toucher(t, find.byKey(const Key('motif_CONFUSION')));
  await _toucher(t, find.byKey(const Key('explication_choix_produit')));
  await _toucher(t, find.byKey(const Key('choix_d2')));
  await t.enterText(find.byKey(const Key('explication_commentaire')), 'boites rangees cote a cote');
  FocusManager.instance.primaryFocus?.unfocus();
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('fr_FR');
    if (_actif) await chargerPolicesReelles();
    Directory(_base).createSync(recursive: true);
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ControleBlServeur.instance.fixer(centralise: false);
    ExplicationsEcarts.reinitialiser(coffre: CoffreExplicationsMemoire(), horloge: () => DateTime(2026, 12, 23, 9, 41), appareil: () async => empreinteFictiveA);
    final moi = FauxPresenceApi(TablePresenceFictive());
    PresencePointageBl.api = () => moi;
    PresencePointageBl.appareil = () async => empreinteFictiveA;
    PresencePointageBl.horsLigne = () => false;
  });
  tearDown(() {
    PresencePointageBl.reinitialiser();
    ControleBlServeur.instance.oublier();
    ExplicationsEcarts.reinitialiser();
  });

  testWidgets('lignes en écart, fenêtre, motif, modification', (t) async {
    _taille(t);
    await _ouvrirBl(t);
    await _capture(t, 'expl_1_ecarts');
    await _saisir(t);
    await _capture(t, 'expl_2_fenetre');
    await _toucher(t, find.byKey(const Key('explication_enregistrer')));
    await _capture(t, 'expl_3_motif');
    await _toucher(t, find.byKey(const ValueKey('expliquer-d1')));
    await _capture(t, 'expl_4_modifier');
  });

  testWidgets('motif sous la ligne (texte × 1,3)', (t) async {
    _taille(t, texte: 1.3);
    await _ouvrirBl(t);
    await _saisir(t);
    await _toucher(t, find.byKey(const Key('explication_enregistrer')));
    await _capture(t, 'expl_5_motif_texte_1.3');
  });

  test('PDF du rapport (Motif, Remarques du pointage)', () async {
    final items = _lignes();
    final o = await PdfService().construireRapportBl(
        bl: blFictif, items: items, checkedQuantities: const {'d1': 9, 'd2': 11, 'd3': 10}, filterTitle: 'Tous - Tout', comparisonMode: 'theorique',
        officine: 'PHARMACIE FICTIVE', utilisateur: 'Agent Essai', edition: DateTime(2026, 12, 23, 9, 45), compress: false,
        explications: {
          'd1': ExplicationEcart(
              detailId: 'd1', motif: MotifEcart.confusion, detailConfonduId: 'd2', commentaire: 'boites rangees cote a cote', auteur: 'Agent Essai', le: DateTime(2026, 12, 23, 9, 41)),
        },
        lignesBl: items);
    File('$_base/expl_6_rapport.pdf').writeAsBytesSync(o);
  });
}
