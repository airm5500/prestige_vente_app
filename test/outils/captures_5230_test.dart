// Aperçus RÉELS (polices Roboto) de Prestige Mobile V3 5.23.0, données FICTIVES, serveur qui annonce
// `explicationsEcartsV2` (demande 89, contrat définitif du 23/12 ; faux serveur fidèle : explications_v2_fictives.dart) :
// motif avec l'auteur et l'heure rendus par le serveur (texte × 1 et × 1,3), refus 400 COMMENTAIRE et 409 BL_OCCUPE
// (message du serveur), envoi en attente, entrée refusée au renvoi ; PDF « Remarques du pointage » (auteur et heure du
// serveur). Outil hors CI :
//   CAPTURES=/dossier flutter test test/outils/captures_5230_test.dart --update-goldens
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
import 'explications_v2_fictives.dart';
import 'pdf_pointage_fictif.dart';
import 'presence_bl_fictive.dart';

final _base = Platform.environment['CAPTURES'] ?? '/tmp/apercus_5230';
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
            id: 'bl1', ref: 'BL-2026/0101', grossiste: 'GROSSISTE FICTIF SA', date: '23/12/2026', nbreLignes: 3, montantTotal: 0, statutTraitement: 'TERMINE', strStatut: 'is_Closed'),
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

late ServeurExplicationsV2 _srv;
late ClientExplicationsV2 _client;

Future<BlControlProvider> _ouvrirBl(WidgetTester t) async {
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
  return p;
}

Future<void> _toucher(WidgetTester t, Finder f) async {
  if (f.evaluate().isEmpty) await t.dragUntilVisible(f, find.byType(ListView).first, const Offset(0, -120));
  await Scrollable.ensureVisible(t.element(f), alignment: 0.5);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

Future<void> _expliquer(WidgetTester t, {String commentaire = 'carton ouvert a la livraison'}) async {
  await _toucher(t, find.byKey(const ValueKey('expliquer-d1')));
  await _toucher(t, find.byKey(const Key('motif_CASSE_PERIME')));
  await t.enterText(find.byKey(const Key('explication_commentaire')), commentaire);
  FocusManager.instance.primaryFocus?.unfocus();
  await t.pumpAndSettle();
  await _toucher(t, find.byKey(const Key('explication_enregistrer')));
}

class _ClientRefus extends ClientExplicationsV2 {
  _ClientRefus(super.srv, this.statut, this.corps);
  final int statut;
  final Map<String, dynamic> corps;
  @override
  Future<ReponseExplications> ecrire(String blId, ExplicationEcart e, {required String clientRef, String? appareil}) async =>
      (issue: DioExplicationsEcartsApi.issueDe(statut, corps), explications: const <ExplicationEcart>[], message: corps['msg'] as String?);
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('fr_FR');
    if (_actif) await chargerPolicesReelles();
    Directory(_base).createSync(recursive: true);
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ControleBlServeur.instance.fixer(centralise: false, explications: true);
    _srv = ServeurExplicationsV2()..le = '2026-12-23T09:41:12';
    _client = ClientExplicationsV2(_srv);
    ExplicationsEcarts.reinitialiser(coffre: CoffreExplicationsMemoire(), horloge: () => DateTime(2026, 12, 23, 9, 41), appareil: () async => empreinteFictiveA);
    ExplicationsEcarts.instance.api = () => _client;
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

  for (final texte in [1.0, 1.3]) {
    testWidgets('auteur et heure du serveur (texte × $texte)', (t) async {
      _taille(t, texte: texte);
      await _ouvrirBl(t);
      await _expliquer(t, commentaire: 'carton  ouvert a la livraison 😀');
      await _capture(t, 'v2_1_auteur_heure_texte_$texte');
    });
  }

  testWidgets('refus 400 COMMENTAIRE (message du serveur)', (t) async {
    _taille(t);
    ExplicationsEcarts.instance.api = () => _ClientRefus(_srv, 400, {'success': false, 'code': 'COMMENTAIRE', 'msg': 'Commentaire trop long : 200 caractères au plus.'});
    await _ouvrirBl(t);
    await _expliquer(t);
    await _capture(t, 'v2_2_refus_commentaire');
  });

  testWidgets('refus 409 BL_OCCUPE (message du serveur)', (t) async {
    _taille(t);
    _srv.occupes.add('bl1');
    await _ouvrirBl(t);
    await _expliquer(t);
    await _capture(t, 'v2_3_refus_bl_occupe');
  });

  testWidgets('envoi en attente puis refusée au renvoi', (t) async {
    _taille(t);
    _client.reseauCoupe = true;
    final p = await _ouvrirBl(t);
    await _expliquer(t);
    await _capture(t, 'v2_4_en_attente');
    _client.reseauCoupe = false;
    _srv.sansDroit = true;
    await p.chargerExplications();
    ScaffoldMessenger.of(t.element(find.byType(BlDetailScreen))).clearSnackBars();
    await t.pumpAndSettle();
    await _capture(t, 'v2_5_refusee_au_renvoi');
  });

  test('PDF du rapport (Remarques du pointage : auteur et heure du serveur)', () async {
    final items = _lignes();
    final e = ExplicationEcart.lire({
      'detailId': 'd1',
      'motif': 'CONFUSION',
      'detailConfonduId': 'd2',
      'commentaire': 'boites rangees cote a cote',
      'auteur': 'AGENT FICTIF UN',
      'le': '2026-12-23T09:41:12',
    }, serveur: true)!;
    final o = await PdfService().construireRapportBl(
        bl: blFictif, items: items, checkedQuantities: const {'d1': 9, 'd2': 11, 'd3': 10}, filterTitle: 'Tous - Tout', comparisonMode: 'theorique',
        officine: 'PHARMACIE FICTIVE', utilisateur: 'Agent Essai', edition: DateTime(2026, 12, 23, 9, 45), compress: false,
        explications: {'d1': e}, lignesBl: items);
    File('$_base/v2_6_rapport.pdf').writeAsBytesSync(o);
  });
}
