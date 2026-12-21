// ÉCRANS — Prestige Mobile V3 5.17.0 : Pointage BL ouvert sur un seul terminal à la fois (écran de détail du BL).
//  - un autre terminal tient le BL : « Ce BL est déjà ouvert par X sur l'appareil Y depuis HH:MM. », « Réessayer » et
//    « Retour », aucune case de quantité, scan sans saisie ; Réessayer après son départ : pointage ouvert ;
//  - BL libre : saisie comme avant, signal toutes les 20 s avec la ligne en cours, rien en arrière-plan ;
//  - course (un autre terminal plus ancien apparaît au retour au premier plan) : fenêtre d'avertissement, lecture
//    seule, quantités déjà enregistrées gardées, aucune requête d'écriture de plus ;
//  - hors ligne, serveur sans les routes : pointage non bloqué, avis discret ; consultation seule ou vérification non
//    branchée : aucune requête de présence.
// Sunmi V2s (360 × 640 dp), texte × 1 et × 1,3. Faux serveur en mémoire, données fictives.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/models/bon_livraison.dart';
import 'package:prestige_vente_app/api/models/bon_livraison_item.dart';
import 'package:prestige_vente_app/providers/bl_control_provider.dart';
import 'package:prestige_vente_app/providers/settings_provider.dart';
import 'package:prestige_vente_app/reception/controle_bl_serveur.dart';
import 'package:prestige_vente_app/reception/mouvements_pointage.dart';
import 'package:prestige_vente_app/reception/presence_bl.dart';
import 'package:prestige_vente_app/screens/bl_control/bl_detail_screen.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'outils/presence_bl_fictive.dart';

BonLivraisonItem _ligne(String id, String nom, {bool pointee = false}) => BonLivraisonItem(
      id: id,
      produitId: 'P-$id',
      nomProduit: nom,
      cip: '34000$id',
      qteCommandee: 5,
      qteRecue: 5,
      stockFinal: 10,
      stockInitialReel: 5,
      freeQty: 0,
      isChecked: pointee,
      checkedQuantity: pointee ? 5 : 0,
      prixAchat: 1000,
      prixVente: 1500,
      zoneGeoName: 'RAYON A1',
    );

class _ApiBl extends ApiService {
  _ApiBl({this.toutPointe = false}) : super(baseUrl: 'http://localhost');
  final bool toutPointe;
  final posts = <(String, int)>[];

  @override
  Future<List<BonLivraison>> getBonsLivraison({String query = '', String? dtStart, String? dtEnd}) async => [
        BonLivraison(
            id: 'bl1', ref: 'BL-FICTIF-1', grossiste: 'GROSSISTE FICTIF', date: '21/12/2026', nbreLignes: 2, montantTotal: 1000, statutTraitement: 'EN_COURS', strStatut: 'is_Closed'),
      ];

  @override
  Future<List<BonLivraisonItem>> getBonLivraisonItems(String blId) async =>
      [_ligne('d1', 'ALPHA FICTIF 500MG', pointee: toutPointe), _ligne('d2', 'BETA FICTIF SIROP', pointee: toutPointe)];

  @override
  Future<bool> postBonItemCheckedQuantity({required String detailId, required int quantity}) async {
    posts.add((detailId, quantity));
    return true;
  }

  @override
  Future<Map<String, MouvementsLigne>?> getMouvementsPointageBl(String blId, {required String comparaison, DateTime? lignesLuesLe, String? detailId}) async =>
      null;
}

void _taille(WidgetTester t, {double texte = 1}) {
  t.view.physicalSize = const Size(720, 1280); // 360 × 640
  t.view.devicePixelRatio = 2;
  t.platformDispatcher.textScaleFactorTestValue = texte;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
}

late TablePresenceFictive _table;
late FauxPresenceApi _moi;
late FauxPresenceApi _autre;

/// Un autre terminal (B, autre utilisateur) signale sa présence sur le BL.
Future<void> _autreTerminal() => _autre.signaler('bl1', appareil: empreinteFictiveB);

Future<_ApiBl> _ouvrir(WidgetTester t, {_ApiBl? api, bool modifier = true}) async {
  final a = api ?? _ApiBl();
  final p = BlControlProvider(a);
  await p.fetchBonsLivraison();
  await p.selectBonLivraison(p.bonsLivraison.first);
  SharedPreferences.setMockInitialValues({'can_edit_bl_control': modifier});
  final s = SettingsProvider();
  await s.loadSettings();
  await t.pumpWidget(MultiProvider(
    providers: [ChangeNotifierProvider.value(value: s), ChangeNotifierProvider.value(value: p)],
    child: MaterialApp(
      home: Builder(
        builder: (ctx) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => Navigator.of(ctx).push(MaterialPageRoute(builder: (_) => const BlDetailScreen(presentation: ListPresentation.dashboard))),
              child: const Text('Ouvrir le BL'),
            ),
          ),
        ),
      ),
    ),
  ));
  await t.tap(find.text('Ouvrir le BL'));
  await t.pumpAndSettle();
  return a;
}

Finder get _champs => find.ancestor(of: find.text('Qté'), matching: find.byType(TextField));

bool _actif(WidgetTester t, int i) => t.widget<TextField>(_champs.at(i)).enabled ?? true;

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ControleBlServeur.instance.fixer(centralise: false);
    _table = TablePresenceFictive();
    _moi = FauxPresenceApi(_table);
    _autre = FauxPresenceApi(_table, utilisateurId: 'U-FICTIF-2', utilisateur: 'AGENT FICTIF DEUX');
    PresencePointageBl.api = () => _moi;
    PresencePointageBl.appareil = () async => empreinteFictiveA;
    PresencePointageBl.horsLigne = () => false;
  });
  tearDown(() {
    PresencePointageBl.reinitialiser();
    ControleBlServeur.instance.oublier();
  });

  for (final texte in [1.0, 1.3]) {
    testWidgets('un autre terminal tient le BL : refus, aucune saisie, Réessayer puis Retour (texte × $texte)', (t) async {
      _taille(t, texte: texte);
      await _autreTerminal();
      _moi.noms[empreinteFictiveB] = 'Caisse fictive 2';
      _table.avancer(const Duration(seconds: 15));
      await _ouvrir(t);
      expect(find.byKey(const Key('presence_refus')), findsOneWidget);
      expect(find.text('Ce BL est déjà ouvert par AGENT FICTIF DEUX sur l\'appareil Caisse fictive 2 depuis 09:00.'), findsOneWidget);
      expect(find.text('Réessayer'), findsOneWidget);
      expect(find.text('Retour'), findsOneWidget);
      expect(_champs, findsNothing, reason: 'aucune case de quantité');
      expect(t.takeException(), isNull, reason: 'pas de débordement');
      // Scan d'un produit : pas de fenêtre de saisie.
      await t.enterText(find.byType(TextField).first, 'ALPHA');
      await t.testTextInput.receiveAction(TextInputAction.search);
      await t.pump();
      expect(find.text('Saisie impossible : ce BL est ouvert sur un autre terminal.'), findsOneWidget);
      t.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)).removeCurrentSnackBar();
      await t.enterText(find.byType(TextField).first, '');
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
      // Aucun signal périodique quand le BL est refusé.
      final n = _moi.signaux.length;
      await t.pump(const Duration(seconds: 60));
      expect(_moi.signaux, hasLength(n));
      // B encore là : toujours refusé ; B parti (plus de signal depuis 120 s) : pointage ouvert.
      await t.ensureVisible(find.text('Réessayer'));
      await t.tap(find.text('Réessayer'));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('presence_refus')), findsOneWidget);
      _table.avancer(const Duration(seconds: 130));
      await t.ensureVisible(find.text('Réessayer'));
      await t.tap(find.text('Réessayer'));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('presence_refus')), findsNothing);
      expect(_champs, findsWidgets);
      expect(_actif(t, 0), isTrue);
      // Retour (depuis un nouveau refus) : retour à l'écran précédent.
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('Ouvrir le BL'), findsOneWidget);
    });
  }

  testWidgets('Retour depuis le refus : écran précédent, plus aucun signal', (t) async {
    _taille(t);
    await _autreTerminal();
    _table.avancer(const Duration(seconds: 5));
    await _ouvrir(t);
    await t.ensureVisible(find.text('Retour'));
    await t.tap(find.text('Retour'));
    await t.pumpAndSettle();
    expect(find.text('Ouvrir le BL'), findsOneWidget);
    final n = _moi.signaux.length;
    await t.pump(const Duration(minutes: 1));
    expect(_moi.signaux, hasLength(n));
  });

  testWidgets('BL libre : saisie comme avant, signal toutes les 20 s avec la ligne en cours, rien en arrière-plan', (t) async {
    _taille(t);
    final api = await _ouvrir(t);
    expect(find.byKey(const Key('presence_refus')), findsNothing);
    expect(find.byKey(const Key('presence_impossible')), findsNothing);
    expect(_actif(t, 0), isTrue);
    expect(_moi.signaux.single.appareil, empreinteFictiveA);
    await t.tap(_champs.at(0));
    await t.pump();
    await t.pump(const Duration(seconds: 20));
    expect(_moi.signaux, hasLength(2));
    expect(_moi.signaux.last.detailId, 'd1', reason: 'ligne en cours envoyée avec le signal');
    await t.enterText(_champs.at(0), '5');
    await t.testTextInput.receiveAction(TextInputAction.next);
    await t.pumpAndSettle();
    expect(api.posts, [('d1', 5)]);
    // Arrière-plan : signal suspendu ; retour : revérification immédiate.
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    final n = _moi.signaux.length;
    await t.pump(const Duration(minutes: 2));
    expect(_moi.signaux, hasLength(n));
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump();
    expect(_moi.signaux, hasLength(n + 1));
    expect(_actif(t, 1), isTrue);
  });

  testWidgets('course : un autre terminal plus ancien au retour → avertissement, lecture seule, saisies gardées', (t) async {
    _taille(t);
    final api = await _ouvrir(t);
    await t.enterText(_champs.at(0), '5');
    await t.testTextInput.receiveAction(TextInputAction.next);
    await t.pumpAndSettle();
    expect(api.posts, [('d1', 5)]);
    // Ce terminal reste 3 min en arrière-plan (son signal expire) ; B ouvre le BL pendant ce temps.
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await t.pump(const Duration(minutes: 3));
    _table.avancer(const Duration(minutes: 3));
    await _autreTerminal();
    _table.avancer(const Duration(seconds: 10));
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(find.text('BL ouvert sur un autre terminal'), findsOneWidget);
    expect(find.textContaining('Les quantités déjà enregistrées sont conservées.'), findsOneWidget);
    await t.tap(find.text('Compris'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('presence_lecture_seule')), findsOneWidget);
    expect(find.textContaining('Lecture seule. Ce BL est déjà ouvert par AGENT FICTIF DEUX'), findsOneWidget);
    expect(_actif(t, 0), isFalse);
    expect(_actif(t, 1), isFalse);
    expect(t.widget<TextField>(_champs.at(0)).controller!.text, '5', reason: 'quantité enregistrée gardée');
    expect(api.posts, [('d1', 5)], reason: 'rien envoyé de plus');
    expect(t.takeException(), isNull);
  });

  testWidgets('serveur sans les routes : pointage non bloqué, avis discret ; hors ligne : aucune requête', (t) async {
    _taille(t);
    _moi.force = IssuePresence.routeAbsente;
    await _ouvrir(t);
    expect(find.text(avisPresenceImpossible), findsOneWidget);
    expect(_actif(t, 0), isTrue);
    expect(find.byKey(const Key('presence_refus')), findsNothing);
  });

  testWidgets('hors ligne : avis discret, aucune requête, saisie possible', (t) async {
    _taille(t, texte: 1.3);
    PresencePointageBl.horsLigne = () => true;
    await _ouvrir(t);
    expect(find.text(avisPresenceImpossible), findsOneWidget);
    expect(_moi.signaux, isEmpty);
    expect(_actif(t, 0), isTrue);
    expect(t.takeException(), isNull);
  });

  testWidgets('consultation seule (tout pointé, modification non permise) : aucune vérification', (t) async {
    _taille(t);
    await _autreTerminal();
    await _ouvrir(t, api: _ApiBl(toutPointe: true), modifier: false);
    expect(_moi.signaux, isEmpty);
    expect(find.byKey(const Key('presence_refus')), findsNothing);
    expect(find.text(avisPresenceImpossible), findsNothing);
    expect(find.text('Rapport'), findsOneWidget);
  });

  testWidgets('vérification non branchée (autres saveurs, anciens tests) : écran d\'avant, aucune requête', (t) async {
    _taille(t);
    PresencePointageBl.api = null;
    await _autreTerminal();
    await _ouvrir(t);
    expect(_moi.signaux, isEmpty);
    expect(_actif(t, 0), isTrue);
    expect(find.text(avisPresenceImpossible), findsNothing);
  });
}
