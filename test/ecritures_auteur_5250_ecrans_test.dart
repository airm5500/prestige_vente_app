// ÉCRANS — Prestige Mobile V3 5.25.0 (Sunmi V2s 360 × 640 dp, texte × 1 et × 1,3) : écran du pointage BL.
// 5.27.0 : le premier test tourne aussi en texte × 1,3 (bandeau compact, plus de débordement).
//  - quantité en cours de saisie quand l'écran est fermé par un changement de compte (pile vidée) : rien ne part, elle
//    reste « non enregistrée » de Paul ; même utilisateur : envoyée comme en 5.24 ;
//  - Marie ouvre le BL : quantité de Paul « Saisie par un autre utilisateur : non envoyée » (bandeau sans
//    « Réessayer », marque de la ligne) ; jamais de nom ;
//  - explication sans auteur (5.24 ou avant) : « Auteur inconnu : non envoyée », « Envoyer… » → « Envoyer sous votre
//    nom ? » : Annuler n'envoie rien, la confirmation l'envoie ; explication d'un autre utilisateur : texte seul.
// Faux services en mémoire, données fictives.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/models/bon_livraison.dart';
import 'package:prestige_vente_app/api/models/bon_livraison_item.dart';
import 'package:prestige_vente_app/api/utilisateur_session.dart';
import 'package:prestige_vente_app/providers/bl_control_provider.dart';
import 'package:prestige_vente_app/providers/settings_provider.dart';
import 'package:prestige_vente_app/reception/controle_bl_serveur.dart';
import 'package:prestige_vente_app/reception/explications_ecarts.dart';
import 'package:prestige_vente_app/reception/mouvements_pointage.dart';
import 'package:prestige_vente_app/reception/presence_bl.dart';
import 'package:prestige_vente_app/screens/bl_control/bl_detail_screen.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'outils/explications_v2_fictives.dart';

const _paul = 'U-FICTIF-PAUL';
const _marie = 'U-FICTIF-MARIE';

BonLivraisonItem _ligne(String id, String nom, {int recue = 5}) => BonLivraisonItem(
      id: id,
      produitId: 'P-$id',
      nomProduit: nom,
      cip: '34000$id',
      qteCommandee: 5,
      qteRecue: recue,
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

  final posts = <(String, int, String?)>[];
  bool panne = false;

  @override
  Future<List<BonLivraison>> getBonsLivraison({String query = '', String? dtStart, String? dtEnd}) async => [
        BonLivraison(
            id: 'bl1', ref: 'BL-FICTIF-1', grossiste: 'GROSSISTE FICTIF', date: '24/12/2026', nbreLignes: 2, montantTotal: 1000, statutTraitement: 'EN_COURS', strStatut: 'is_Closed'),
      ];

  @override
  Future<List<BonLivraisonItem>> getBonLivraisonItems(String blId) async => [_ligne('d1', 'ALPHA FICTIF 500MG'), _ligne('d2', 'BETA FICTIF SIROP')];

  @override
  Future<bool> postBonItemCheckedQuantity({required String detailId, required int quantity}) async {
    // Utilisateur sous lequel la requête partirait (en-tête X-Prestige-Utilisateur).
    posts.add((detailId, quantity, UtilisateurSession.id));
    return !panne;
  }

  @override
  Future<Map<String, MouvementsLigne>?> getMouvementsPointageBl(String blId, {required String comparaison, DateTime? lignesLuesLe, String? detailId}) async =>
      null;
}

void _taille(WidgetTester t, {double texte = 1}) {
  t.view.physicalSize = const Size(720, 1280);
  t.view.devicePixelRatio = 2;
  t.platformDispatcher.textScaleFactorTestValue = texte;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
}

final _nav = GlobalKey<NavigatorState>();

Future<void> _ouvrir(WidgetTester t, BlControlProvider p) async {
  if (p.selectedBonLivraison == null) {
    await p.fetchBonsLivraison();
    await p.selectBonLivraison(p.bonsLivraison.first);
  }
  SharedPreferences.setMockInitialValues({'can_edit_bl_control': true});
  final s = SettingsProvider();
  await s.loadSettings();
  await t.pumpWidget(MultiProvider(
    providers: [ChangeNotifierProvider.value(value: s), ChangeNotifierProvider.value(value: p)],
    child: MaterialApp(
      navigatorKey: _nav,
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
}

/// Nouvelle ouverture de l'écran du BL (après un changement de compte).
Future<void> _rouvrir(WidgetTester t) async {
  _nav.currentState!.push(MaterialPageRoute(builder: (_) => const BlDetailScreen(presentation: ListPresentation.dashboard)));
  await t.pumpAndSettle();
}

/// Changement de compte : l'application vide la pile (retour à la connexion / à l'accueil).
Future<void> _pileVidee(WidgetTester t) async {
  _nav.currentState!.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const Scaffold(body: Text('Connexion fictive'))), (_) => false);
  await t.pumpAndSettle();
}

Finder get _champs => find.ancestor(of: find.text('Qté'), matching: find.byType(TextField));

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ControleBlServeur.instance.fixer(centralise: false);
    PresencePointageBl.reinitialiser();
    UtilisateurSession.id = _paul;
  });
  tearDown(() {
    PresencePointageBl.reinitialiser();
    ControleBlServeur.instance.oublier();
    ExplicationsEcarts.reinitialiser();
    UtilisateurSession.id = null;
  });

  // 5.27.0 : aussi en texte × 1,3 (le bandeau des quantités est compact : plus de débordement à 360 × 640).
  for (final texte in [1.0, 1.3]) {
    testWidgets('quantité en cours, écran fermé après la connexion de Marie : rien ne part ; affichée « autre utilisateur » (texte × $texte)',
        (t) async {
      _taille(t, texte: texte);
      final api = _ApiBl();
      final p = BlControlProvider(api);
      await _ouvrir(t, p);
      await t.tap(_champs.at(0));
      await t.pump();
      await t.enterText(_champs.at(0), '5');
      await t.pump();
      // Marie se connecte (badge) : session et identifiant changent, puis la pile est vidée.
      UtilisateurSession.id = _marie;
      await _pileVidee(t);
      expect(api.posts, isEmpty, reason: 'en 5.24, la quantité partait sous la session de Marie');
      expect(p.unsyncedQuantities, {'d1': 5});
      expect(p.isUnsyncedAutre('d1'), isTrue);

      // Marie ouvre le même BL : bandeau sans « Réessayer », marque de la ligne, aucun nom.
      await _rouvrir(t);
      expect(find.text('1 quantité saisie par un autre utilisateur : non envoyée.'), findsOneWidget);
      expect(find.byKey(const ValueKey('quantites-autre-utilisateur')), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Réessayer'), findsNothing);
      expect(find.byTooltip('Saisie par un autre utilisateur : non envoyée'), findsOneWidget);
      expect(find.textContaining('PAUL'), findsNothing);
      expect(t.takeException(), isNull, reason: 'pas de débordement');
      await _pileVidee(t);
      expect(api.posts, isEmpty);

      // Paul revient : « Réessayer » l'envoie sous sa session.
      UtilisateurSession.id = _paul;
      await _rouvrir(t);
      expect(find.text('1 quantité non enregistrée sur le serveur.'), findsOneWidget);
      // 5.27.0 : message passager précédent retiré (en texte × 1,3 il recouvre le bas de l'écran, donc « Réessayer »).
      t.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)).clearSnackBars();
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: 'pas de débordement');
      await t.tap(find.widgetWithText(TextButton, 'Réessayer'));
      await t.pumpAndSettle();
      expect(api.posts, [('d1', 5, _paul)]);
      expect(p.unsyncedQuantities, isEmpty);
    });
  }

  testWidgets('même utilisateur : quantité en cours envoyée à la fermeture de l\'écran comme en 5.24', (t) async {
    _taille(t);
    final api = _ApiBl();
    final p = BlControlProvider(api);
    await _ouvrir(t, p);
    await t.tap(_champs.at(0));
    await t.pump();
    await t.enterText(_champs.at(0), '4');
    await t.pump();
    await _pileVidee(t);
    expect(api.posts, [('d1', 4, _paul)]);
    expect(p.unsyncedQuantities, isEmpty);
  });

  group('explications', () {
    late ServeurExplicationsV2 srv;
    late ClientExplicationsV2 client;
    late CoffreExplicationsMemoire coffre;

    setUp(() {
      ControleBlServeur.instance.fixer(centralise: false, explications: true);
      coffre = CoffreExplicationsMemoire();
      srv = ServeurExplicationsV2();
      client = ClientExplicationsV2(srv);
      ExplicationsEcarts.reinitialiser(coffre: coffre, appareil: () async => 'empreinte-fictive-1');
      ExplicationsEcarts.instance.api = () => client;
    });

    Future<void> garder(String detailId, {String? saisiPar}) {
      final e = ExplicationEcart(
          detailId: detailId,
          motif: MotifEcart.erreurLivraison,
          commentaire: 'COMMENTAIRE FICTIF',
          le: DateTime(2026, 12, 24, 9),
          aEnvoyer: true,
          clientRef: 'BLE-00000000-0000-4000-8000-00000000000${detailId == 'd1' ? 1 : 2}',
          saisiPar: saisiPar);
      return coffre.ecrire(
          cleExplication('http://localhost', '', 'bl1', detailId),
          jsonEncode({'serveur': 'http://localhost', 'officine': '', 'bl': 'bl1', 'ecrit': DateTime.now().toUtc().toIso8601String(), 'explication': e.versJson()}));
    }

    for (final texte in [1.0, 1.3]) {
      testWidgets('sans auteur : « Auteur inconnu : non envoyée », envoi seulement après « Envoyer sous votre nom ? » (texte × $texte)', (t) async {
        _taille(t, texte: texte);
        final api = _ApiBl();
        final p = BlControlProvider(api);
        await p.fetchBonsLivraison();
        await p.selectBonLivraison(p.bonsLivraison.first);
        await p.updateCheckedQuantity('d1', 3); // écart : la ligne montre son explication
        await p.updateCheckedQuantity('d2', 2);
        await garder('d1');
        await garder('d2', saisiPar: _marie);
        await _ouvrir(t, p);
        await t.pumpAndSettle();
        expect(client.appels.where((a) => a.startsWith('PUT')), isEmpty, reason: 'aucun envoi automatique');
        expect(find.text('Auteur inconnu : non envoyée'), findsOneWidget);
        await t.dragUntilVisible(find.byKey(const ValueKey('motif-blocage-d2')), find.byType(ListView), const Offset(0, -150));
        await t.pumpAndSettle();
        expect(find.text('Saisie par un autre utilisateur : non envoyée'), findsOneWidget);
        expect(find.byKey(const ValueKey('motif-envoyer-d2')), findsNothing, reason: 'jamais d\'envoi de l\'écriture d\'un autre');
        expect(t.takeException(), isNull);

        await t.dragUntilVisible(find.byKey(const ValueKey('motif-envoyer-d1')), find.byType(ListView), const Offset(0, 150));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('motif-envoyer-d1')));
        await t.pumpAndSettle();
        expect(find.text('Envoyer sous votre nom ?'), findsOneWidget);
        await t.tap(find.text('Annuler'));
        await t.pumpAndSettle();
        expect(client.appels.where((a) => a.startsWith('PUT')), isEmpty);
        expect(coffre.entrees, hasLength(2), reason: 'rien n\'est effacé');

        await t.tap(find.byKey(const ValueKey('motif-envoyer-d1')));
        await t.pumpAndSettle();
        await t.tap(find.text('Envoyer sous mon nom'));
        await t.pumpAndSettle();
        expect(client.appels.where((a) => a.startsWith('PUT')).toList(), ['PUT bl1/d1 BLE-00000000-0000-4000-8000-000000000001'], reason: 'seulement l\'entrée confirmée');
        expect(find.text('Auteur inconnu : non envoyée'), findsNothing);
        await t.dragUntilVisible(find.byKey(const ValueKey('motif-blocage-d2')), find.byType(ListView), const Offset(0, -150));
        expect(find.text('Saisie par un autre utilisateur : non envoyée'), findsOneWidget);
        expect(coffre.entrees, hasLength(1));
        expect(t.takeException(), isNull);
      });
    }
  });
}
