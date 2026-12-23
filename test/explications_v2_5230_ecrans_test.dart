// ÉCRANS — Prestige Mobile V3 5.23.0 : explications des écarts du pointage BL gardées sur le serveur (demande 89,
// contrat définitif du 23/12), serveur qui annonce `explicationsEcartsV2` :
//  - sous la ligne : motif, commentaire RENDU par le serveur, « Par <auteur> · <jj/mm hh:mm> » (auteur et heure du
//    serveur) ; sans V2 : affichage de la 5.22 (pas d'auteur ni d'heure) ;
//  - refus du serveur (400 COMMENTAIRE, 409 BL_OCCUPE…) : `msg` du serveur affiché tel quel ; rien affiché sous la ligne ;
//  - entrée en attente refusée au renvoi : « Non enregistrée sur le serveur : <msg> » ;
//  - « Expliquer l'écart » sur un BL entré en stock (toutes les lignes pointées) avec le droit ; sans le droit : non ;
//  - PDF : « Remarques du pointage » avec l'auteur et l'heure rendus par le serveur.
// 360 × 640, texte × 1 et × 1,3, sans débordement. Faux services en mémoire, données fictives.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/models/bon_livraison.dart';
import 'package:prestige_vente_app/api/models/bon_livraison_item.dart';
import 'package:prestige_vente_app/horsligne/journal/journal_terminal.dart';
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

import 'outils/explications_v2_fictives.dart';
import 'outils/pdf_pointage_fictif.dart';
import 'pdf_sauts_page_5151_test.dart' show textePages;

BonLivraisonItem _ligne(String id, String nom, {int? compte}) => BonLivraisonItem(
    id: id, produitId: 'P-$id', nomProduit: nom, cip: '34000$id', qteCommandee: 5, qteRecue: 5, stockFinal: 10, stockInitialReel: 5,
    freeQty: 0, isChecked: compte != null, checkedQuantity: compte ?? 0, prixAchat: 1000, prixVente: 1500, zoneGeoName: 'RAYON A1');

class _ApiBl extends ApiService {
  _ApiBl({this.statut = 'EN_COURS', this.toutPointe = false}) : super(baseUrl: 'http://srv-fictif.local');
  final String statut;
  final bool toutPointe;

  @override
  Future<List<BonLivraison>> getBonsLivraison({String query = '', String? dtStart, String? dtEnd}) async => [
        BonLivraison(
            id: 'bl1', ref: 'BL-FICTIF-1', grossiste: 'GROSSISTE FICTIF', date: '22/12/2026', nbreLignes: 3, montantTotal: 1000, statutTraitement: statut, strStatut: 'is_Closed'),
      ];

  @override
  Future<List<BonLivraisonItem>> getBonLivraisonItems(String blId) async => [
        _ligne('d1', 'DOLIFICTIF 500MG CPR', compte: 9),
        _ligne('d2', 'BETA FICTIF SACHET', compte: toutPointe ? 10 : null),
        _ligne('d3', 'KAPPA FICTIF GEL', compte: toutPointe ? 10 : null),
      ];

  @override
  Future<bool> postBonItemCheckedQuantity({required String detailId, required int quantity}) async => true;

  @override
  Future<Map<String, MouvementsLigne>?> getMouvementsPointageBl(String blId, {required String comparaison, DateTime? lignesLuesLe, String? detailId}) async => null;
}

void _taille(WidgetTester t, {double texte = 1}) {
  t.view.physicalSize = const Size(720, 1280);
  t.view.devicePixelRatio = 2;
  t.platformDispatcher.textScaleFactorTestValue = texte;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
}

late CoffreExplicationsMemoire _coffre;
late ServeurExplicationsV2 _srv;
late ClientExplicationsV2 _client;

Future<BlControlProvider> _ouvrir(WidgetTester t, {bool modifier = true, String statut = 'EN_COURS', bool toutPointe = false}) async {
  final p = BlControlProvider(_ApiBl(statut: statut, toutPointe: toutPointe));
  await p.fetchBonsLivraison();
  await p.selectBonLivraison(p.bonsLivraison.first);
  SharedPreferences.setMockInitialValues({'can_edit_bl_control': modifier});
  final s = SettingsProvider();
  await s.loadSettings();
  await t.pumpWidget(MultiProvider(
    providers: [ChangeNotifierProvider.value(value: s), ChangeNotifierProvider.value(value: p)],
    child: const MaterialApp(home: BlDetailScreen(presentation: ListPresentation.dashboard)),
  ));
  await t.pumpAndSettle();
  return p;
}

Future<void> _toucher(WidgetTester t, Finder f) async {
  // Au milieu de la zone visible (texte × 1,3 : l'en-tête recouvre le haut de la liste).
  await Scrollable.ensureVisible(t.element(f), alignment: 0.5);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

Future<void> _expliquer(WidgetTester t, {String commentaire = ''}) async {
  final bouton = find.byKey(const ValueKey('expliquer-d1'));
  if (bouton.evaluate().isEmpty) await t.dragUntilVisible(bouton, find.byType(ListView).first, const Offset(0, -120));
  await _toucher(t, bouton);
  await _toucher(t, find.byKey(const Key('motif_AUTRE')));
  if (commentaire.isNotEmpty) await t.enterText(find.byKey(const Key('explication_commentaire')), commentaire);
  await _toucher(t, find.byKey(const Key('explication_enregistrer')));
}

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ControleBlServeur.instance.oublier();
    _coffre = CoffreExplicationsMemoire();
    _srv = ServeurExplicationsV2();
    _client = ClientExplicationsV2(_srv);
    ExplicationsEcarts.reinitialiser(coffre: _coffre, appareil: () async => 'empreinte-fictive-1');
    ExplicationsEcarts.instance.api = () => _client;
    JournalTerminal.instance = JournalTerminal();
  });
  tearDown(() {
    ControleBlServeur.instance.oublier();
    PresencePointageBl.reinitialiser();
    ExplicationsEcarts.reinitialiser();
  });

  for (final texte in [1.0, 1.3]) {
    testWidgets('V2 : commentaire rendu, auteur et heure du serveur sous la ligne (texte × $texte)', (t) async {
      _taille(t, texte: texte);
      ControleBlServeur.instance.fixer(centralise: false, explications: true);
      await _ouvrir(t);
      await _expliquer(t, commentaire: 'carton  ouvert 😀');
      expect(_srv.table['d1']!['commentaire'], 'carton ouvert');
      expect(find.text('Motif : Autre'), findsOneWidget);
      expect(find.text('« carton ouvert »'), findsOneWidget, reason: 'texte RENDU par le serveur');
      expect(find.byKey(const ValueKey('motif-auteur-d1')), findsOneWidget);
      expect(find.text('Par AGENT FICTIF UN · 22/12 21:05'), findsOneWidget);
      expect(find.text('Explication enregistrée.'), findsOneWidget);
      expect(_coffre.entrees, isEmpty);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('sans V2 : affichage de la 5.22 (ni auteur ni heure), explication sur le terminal, aucun appel', (t) async {
    _taille(t);
    await _ouvrir(t);
    await _expliquer(t, commentaire: 'carton ouvert');
    expect(find.text('Motif : Autre'), findsOneWidget);
    expect(find.byKey(const ValueKey('motif-auteur-d1')), findsNothing);
    expect(find.textContaining('Par '), findsNothing);
    expect(_client.appels, isEmpty);
    expect(_coffre.entrees, hasLength(1));
  });

  testWidgets('V2 : 400 COMMENTAIRE (trop long après nettoyage côté serveur) : msg du serveur affiché, rien sous la ligne', (t) async {
    _taille(t);
    ControleBlServeur.instance.fixer(centralise: false, explications: true);
    // Saisie limitée à 200 (compteur) : le refus vient ici d'une règle du serveur (route forcée).
    final avant = _client;
    ExplicationsEcarts.instance.api = () => _ClientRefus(avant, 400, {'success': false, 'code': 'COMMENTAIRE', 'msg': 'Commentaire trop long : 200 caractères au plus.'});
    await _ouvrir(t);
    await _expliquer(t, commentaire: 'x' * 200);
    expect(find.text('Commentaire trop long : 200 caractères au plus.'), findsOneWidget);
    expect(find.byKey(const ValueKey('motif-d1')), findsNothing);
    expect(_coffre.entrees, isEmpty);
  });

  testWidgets('V2 : compteur de saisie à 200, aucun caractère de plus accepté', (t) async {
    _taille(t);
    ControleBlServeur.instance.fixer(centralise: false, explications: true);
    await _ouvrir(t);
    await _toucher(t, find.byKey(const ValueKey('expliquer-d1')));
    await t.enterText(find.byKey(const Key('explication_commentaire')), 'w' * 230);
    await t.pump();
    expect(t.widget<TextField>(find.byKey(const Key('explication_commentaire'))).controller!.text.length, 200);
    expect(find.text('200/200'), findsOneWidget);
  });

  testWidgets('V2 : 409 BL_OCCUPE : msg du serveur tel quel', (t) async {
    _taille(t);
    ControleBlServeur.instance.fixer(centralise: false, explications: true);
    _srv.occupes.add('bl1');
    await _ouvrir(t);
    await _expliquer(t);
    expect(find.text('BL ouvert par AGENT FICTIF DEUX sur TERMINAL FICTIF 2 depuis 10:00.'), findsOneWidget);
    expect(find.byKey(const ValueKey('motif-d1')), findsNothing);
  });

  testWidgets('V2 : entrée en attente refusée au renvoi : « Non enregistrée sur le serveur : <msg> » ; exclue du PDF', (t) async {
    _taille(t);
    ControleBlServeur.instance.fixer(centralise: false, explications: true);
    _client.reseauCoupe = true;
    final p = await _ouvrir(t);
    await _expliquer(t);
    expect(find.text('Gardée sur ce terminal, envoi au serveur en attente'), findsOneWidget);
    _client.reseauCoupe = false;
    _srv.sansDroit = true;
    await p.chargerExplications();
    await t.pumpAndSettle();
    expect(find.text('Non enregistrée sur le serveur : Vous n\'avez pas le droit de modifier le pointage des BL.'), findsOneWidget);
    expect(p.explications, isEmpty);
    expect(_coffre.entrees, hasLength(1));
  });

  testWidgets('BL entré en stock (toutes les lignes pointées) : « Expliquer l\'écart » avec le droit, pas sans', (t) async {
    _taille(t);
    ControleBlServeur.instance.fixer(centralise: false, explications: true);
    await _ouvrir(t, statut: 'TERMINE', toutPointe: true);
    expect(find.byKey(const ValueKey('expliquer-d1')), findsOneWidget);
    await _expliquer(t);
    expect(_srv.table.keys, ['d1']);
    await t.pumpWidget(const SizedBox());
    await _ouvrir(t, statut: 'TERMINE', toutPointe: true, modifier: false);
    expect(find.byKey(const ValueKey('expliquer-d1')), findsNothing);
    expect(find.text('Par AGENT FICTIF UN · 22/12 21:05'), findsOneWidget, reason: 'lecture permise sans le droit');
  });

  test('PDF V2 : « Remarques du pointage » avec l\'auteur et l\'heure rendus par le serveur', () async {
    final items = [_ligne('d1', 'DOLIFICTIF 500MG CPR'), _ligne('d2', 'BETA FICTIF SACHET')];
    final e = ExplicationEcart.lire(
        {'detailId': 'd1', 'motif': 'CASSE_PERIME', 'detailConfonduId': null, 'commentaire': 'boite ecrasee', 'auteur': 'AGENT FICTIF UN', 'le': '2026-12-22T21:05:09'},
        serveur: true)!;
    final o = await PdfService().construireRapportBl(
        bl: blFictif, items: items, checkedQuantities: const {'d1': 9, 'd2': 10}, filterTitle: 'Tous - Tout', comparisonMode: 'theorique',
        officine: 'PHARMACIE FICTIVE', utilisateur: 'Agent Essai', edition: DateTime(2026, 12, 23, 9), compress: false,
        explications: {'d1': e}, lignesBl: items);
    final txt = textePages(o).join(' ');
    final r = txt.indexOf('Remarques du pointage (1)');
    expect(r, greaterThan(0));
    final section = txt.substring(r).replaceAll(RegExp(r'\s+'), ' ');
    for (final m in ['Par', 'Heure', 'Casse ou périmé', 'boite ecrasee', 'AGENT FICTIF UN', '22/12 21:05']) {
      expect(section, contains(m), reason: m);
    }
  });
}

/// Client dont chaque écriture reçoit la réponse [statut] / [corps] (lecture : le faux serveur).
class _ClientRefus extends ClientExplicationsV2 {
  _ClientRefus(ClientExplicationsV2 c, this.statut, this.corps) : super(c.srv);
  final int statut;
  final Map<String, dynamic> corps;
  @override
  Future<ReponseExplications> ecrire(String blId, ExplicationEcart e, {required String clientRef, String? appareil}) async =>
      (issue: DioExplicationsEcartsApi.issueDe(statut, corps), explications: const <ExplicationEcart>[], message: corps['msg'] as String?);
}
