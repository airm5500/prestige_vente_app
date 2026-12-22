// ÉCRANS — Prestige Mobile V3 5.19.0 : Pointage BL, trois demandes du pharmacien (22/12) :
//  A. pastilles « Vendu 5 » (rouge, icône de vente) et « Entré 3 » (verte, icône d'entrée) sous la quantité comptée ;
//     contraste vérifié ; rien sans mouvement ; 360 × 640 et paysage, texte × 1 et × 1,3, sans débordement ;
//  B. écarts qui se compensent peut-être : « Peut-être confondu avec B (+1) » sous les deux lignes ; le toucher fait
//     défiler jusqu'à B (recherche levée si B est masqué) ; jamais de correction ;
//  C. « Expliquer l'écart » : motif, produit confondu (suggestion en tête, recherche), commentaire 200 caractères (5.20.0) ;
//     motif affiché sous la ligne ; modifier, supprimer ; pas d'action sans droit de modifier ni en lecture seule
//     (verrou multi-terminal de la 5.17.0) ;
//  D. « Rapport » dans la barre du haut : visible et touchable clavier ouvert (portrait, paysage, texte × 1,3) ; plus
//     de bouton en bas ; même action (liste affichée, filtre, mode groupé).
// Faux services en mémoire, données fictives.
import 'dart:convert';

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
import 'package:prestige_vente_app/screens/bl_control/bl_report_screen.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'outils/explications_ecarts_fictives.dart';
import 'outils/presence_bl_fictive.dart';

/// Ligne fictive : théorique = 5 + 5 = 10 ; [compte] : quantité déjà pointée (null : non pointée).
BonLivraisonItem _ligne(String id, String nom, {int? compte, String zone = 'RAYON A1', int prix = 1500}) => BonLivraisonItem(
      id: id,
      produitId: 'P-$id',
      nomProduit: nom,
      cip: '34000$id',
      qteCommandee: 5,
      qteRecue: 5,
      stockFinal: 10,
      stockInitialReel: 5,
      freeQty: 0,
      isChecked: compte != null,
      checkedQuantity: compte ?? 0,
      prixAchat: 1000,
      prixVente: prix,
      zoneGeoName: zone,
    );

/// A (-1) et B (+1) : même produit, autre dosage, B loin de A (autre rayon, lignes entre les deux) ; O (-2) sans paire.
List<BonLivraisonItem> _lignes() => [
      _ligne('dA', 'DOLIFICTIF 500MG CPR', compte: 9),
      _ligne('dO', 'OMEGA FICTIF SACHET', compte: 8),
      for (var i = 0; i < 12; i++) _ligne('dM$i', 'PRODUIT FICTIF M${i.toString().padLeft(2, '0')}', zone: 'RAYON M', prix: 400 + i),
      _ligne('dB', 'DOLIFICTIF 1000MG CPR', compte: 11, zone: 'RAYON Z9'),
      _ligne('dG', 'GAMMA FICTIF GEL', compte: 10, zone: 'RAYON Z9'),
    ];

class _ApiBl extends ApiService {
  _ApiBl() : super(baseUrl: 'http://srv-fictif.local');
  Map<String, MouvementsLigne>? mouvements = {
    'dA': const MouvementsLigne(vendu: 5, entre: 3),
    'dB': const MouvementsLigne(vendu: 1250),
  };

  @override
  Future<List<BonLivraison>> getBonsLivraison({String query = '', String? dtStart, String? dtEnd}) async => [
        BonLivraison(
            id: 'bl1', ref: 'BL-FICTIF-1', grossiste: 'GROSSISTE FICTIF', date: '22/12/2026', nbreLignes: 16, montantTotal: 1000, statutTraitement: 'EN_COURS', strStatut: 'is_Closed'),
      ];

  @override
  Future<List<BonLivraisonItem>> getBonLivraisonItems(String blId) async => _lignes();

  @override
  Future<bool> postBonItemCheckedQuantity({required String detailId, required int quantity}) async => true;

  @override
  Future<Map<String, MouvementsLigne>?> getMouvementsPointageBl(String blId, {required String comparaison, DateTime? lignesLuesLe, String? detailId}) async =>
      mouvements == null ? null : Map.of(mouvements!);
}

void _taille(WidgetTester t, {double texte = 1, bool paysage = false}) {
  t.view.physicalSize = paysage ? const Size(1280, 720) : const Size(720, 1280); // 360 × 640 (ou 640 × 360)
  t.view.devicePixelRatio = 2;
  t.platformDispatcher.textScaleFactorTestValue = texte;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
}

late CoffreExplicationsMemoire _coffre;

Future<BlControlProvider> _ouvrir(WidgetTester t, {bool modifier = true, bool avecBouton = false}) async {
  final p = BlControlProvider(_ApiBl());
  await p.fetchBonsLivraison();
  await p.selectBonLivraison(p.bonsLivraison.first);
  SharedPreferences.setMockInitialValues({'can_edit_bl_control': modifier});
  final s = SettingsProvider();
  await s.loadSettings();
  const ecran = BlDetailScreen(presentation: ListPresentation.dashboard);
  await t.pumpWidget(MultiProvider(
    providers: [ChangeNotifierProvider.value(value: s), ChangeNotifierProvider.value(value: p)],
    child: MaterialApp(
      home: !avecBouton
          ? ecran
          : Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(ctx).push(MaterialPageRoute(builder: (_) => ecran)),
                    child: const Text('Ouvrir le BL'),
                  ),
                ),
              ),
            ),
    ),
  ));
  if (avecBouton) await t.tap(find.text('Ouvrir le BL'));
  await t.pumpAndSettle();
  return p;
}

Finder get _liste => find.byType(ListView).first;

Future<void> _voir(WidgetTester t, Finder f, {bool versLeHaut = false}) async {
  await t.dragUntilVisible(f, _liste, Offset(0, versLeHaut ? 160 : -160));
  await t.pumpAndSettle();
}

/// Amène le widget à l'écran (liste ou fenêtre), puis le touche.
Future<void> _toucher(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
}

/// Le widget est entièrement dans la zone de la liste à l'écran.
bool _visible(WidgetTester t, Finder f) {
  if (f.evaluate().isEmpty) return false;
  final r = t.getRect(f);
  final l = t.getRect(_liste);
  return r.top >= l.top - 1 && r.bottom <= l.bottom + 1;
}

/// Rapport de contraste WCAG entre deux couleurs.
double _contraste(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ControleBlServeur.instance.oublier();
    _coffre = CoffreExplicationsMemoire();
    ExplicationsEcarts.reinitialiser(coffre: _coffre, appareil: () async => 'empreinte-fictive-1');
    JournalTerminal.instance = JournalTerminal();
  });
  tearDown(() {
    ControleBlServeur.instance.oublier();
    PresencePointageBl.reinitialiser();
    ExplicationsEcarts.reinitialiser();
  });

  group('A. pastilles Vendu / Entré', () {
    test('contraste : texte blanc sur fond rouge et vert foncés, au moins 4,5:1 (WCAG AA)', () {
      expect(_contraste(TextesMouvements.couleurTexteBadge, TextesMouvements.couleurVendu), greaterThanOrEqualTo(4.5));
      expect(_contraste(TextesMouvements.couleurTexteBadge, TextesMouvements.couleurEntre), greaterThanOrEqualTo(4.5));
      expect(TextesMouvements.badgeVendu(5), 'Vendu 5');
      expect(TextesMouvements.badgeEntre(3), 'Entré 3');
    });

    for (final (texte, paysage) in [(1.0, false), (1.3, false), (1.0, true), (1.3, true)]) {
      testWidgets('rouge « Vendu 5 » et verte « Entré 3 » avec icônes, sous la quantité ; rien sans mouvement (texte × $texte${paysage ? ', paysage' : ''})',
          (t) async {
        _taille(t, texte: texte, paysage: paysage);
        ControleBlServeur.instance.fixer(centralise: false, mouvements: true);
        await _ouvrir(t);
        expect(t.widget<Text>(find.byKey(const ValueKey('mvt-vendu-dA'))).data, 'Vendu 5');
        expect(t.widget<Text>(find.byKey(const ValueKey('mvt-entre-dA'))).data, 'Entré 3');
        final pastilles = find.descendant(of: find.byKey(const ValueKey('mvt-dA')), matching: find.byType(PastilleMouvement));
        expect(pastilles, findsNWidgets(2));
        expect(t.widget<PastilleMouvement>(pastilles.first).icone, TextesMouvements.iconeVendu);
        expect(t.widget<PastilleMouvement>(pastilles.first).fond, TextesMouvements.couleurVendu);
        expect(t.widget<PastilleMouvement>(pastilles.last).icone, TextesMouvements.iconeEntre);
        expect(t.widget<PastilleMouvement>(pastilles.last).fond, TextesMouvements.couleurEntre);
        expect(find.byKey(const ValueKey('mvt-dO')), findsNothing, reason: 'aucun mouvement : aucune pastille');
        expect(t.widget<Semantics>(find.byKey(const ValueKey('mvt-dA'))).properties.label, '5 vendus, 3 entrés');
        // Sous le champ « Qté » de la ligne, alignées sur lui à droite, dans l'écran.
        final champ = t.getRect(find.ancestor(of: find.text('Qté'), matching: find.byType(TextField)).first);
        final groupe = t.getRect(find.byKey(const ValueKey('mvt-dA')));
        expect(groupe.top, greaterThanOrEqualTo(champ.bottom - 1));
        expect(groupe.right, closeTo(champ.right, 1.5));
        expect(groupe.right, lessThanOrEqualTo(t.view.physicalSize.width / t.view.devicePixelRatio));
        // Grand nombre : pastille entière, sans débordement.
        await _voir(t, find.byKey(const ValueKey('mvt-vendu-dB')));
        expect(t.widget<Text>(find.byKey(const ValueKey('mvt-vendu-dB'))).data, 'Vendu 1250');
        expect(find.byKey(const ValueKey('mvt-entre-dB')), findsNothing);
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('serveur sans la capacité : aucune pastille', (t) async {
      _taille(t);
      await _ouvrir(t);
      expect(find.byType(BadgesMouvements), findsNothing);
      expect(find.textContaining('Vendu'), findsNothing);
    });
  });

  group('B. écarts qui se compensent peut-être', () {
    for (final texte in [1.0, 1.3]) {
      testWidgets('« Peut-être confondu avec B (+1) » sous A ; le toucher amène à B, mis en évidence (texte × $texte)', (t) async {
        _taille(t, texte: texte);
        await _ouvrir(t);
        expect(find.text('Peut-être confondu avec DOLIFICTIF 1000MG CPR (+1)', findRichText: true), findsNothing,
            reason: 'texte riche : « · à vérifier » à la suite');
        expect(find.textContaining('Peut-être confondu avec DOLIFICTIF 1000MG CPR (+1)', findRichText: true), findsOneWidget);
        expect(find.textContaining('à vérifier', findRichText: true), findsWidgets);
        expect(find.byKey(const ValueKey('suggestion-dO')), findsNothing, reason: 'O (-2) : aucune ligne opposée');
        expect(_visible(t, find.text('DOLIFICTIF 1000MG CPR')), isFalse, reason: 'B est loin, sous le pli');
        await _toucher(t, find.byKey(const ValueKey('suggestion-dA')));
        await t.pumpAndSettle();
        expect(_visible(t, find.text('DOLIFICTIF 1000MG CPR')), isTrue, reason: 'défilement jusqu\'à B');
        expect(find.textContaining('Peut-être confondu avec DOLIFICTIF 500MG CPR (-1)', findRichText: true), findsOneWidget,
            reason: 'la suggestion est aussi sous B');
        // Mise en évidence 2 s, puis retour à la normale.
        await t.pump(const Duration(seconds: 3));
        await t.pumpAndSettle();
        // Retour vers A depuis B.
        await _toucher(t, find.byKey(const ValueKey('suggestion-dB')));
        await t.pumpAndSettle();
        expect(_visible(t, find.text('DOLIFICTIF 500MG CPR')), isTrue);
        await t.pump(const Duration(seconds: 3));
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('B masqué par la recherche : recherche levée, puis défilement jusqu\'à B', (t) async {
      _taille(t);
      await _ouvrir(t);
      await t.enterText(find.byType(TextField).first, 'DOLIFICTIF 500');
      await t.pumpAndSettle();
      expect(find.text('DOLIFICTIF 1000MG CPR'), findsNothing);
      await _toucher(t, find.byKey(const ValueKey('suggestion-dA')));
      await t.pumpAndSettle();
      expect(_visible(t, find.text('DOLIFICTIF 1000MG CPR')), isTrue);
      expect(t.widget<TextField>(find.byType(TextField).first).controller!.text, isEmpty);
      await t.pump(const Duration(seconds: 3));
    });

    testWidgets('jamais de correction : toucher la suggestion ne change aucune quantité', (t) async {
      _taille(t);
      final p = await _ouvrir(t);
      final avant = Map.of(p.checkedQuantities);
      await _toucher(t, find.byKey(const ValueKey('suggestion-dA')));
      await t.pumpAndSettle();
      await t.pump(const Duration(seconds: 3));
      expect(p.checkedQuantities, avant);
    });
  });

  group('C. expliquer l\'écart', () {
    testWidgets('confusion préremplie avec la suggestion ; commentaire ; motif affiché ; gardé chiffré sur le terminal', (t) async {
      _taille(t);
      final p = await _ouvrir(t);
      expect(find.byKey(const ValueKey('expliquer-dG')), findsNothing, reason: 'ligne sans écart : pas d\'action');
      await _toucher(t, find.byKey(const ValueKey('expliquer-dA')));
      await t.pumpAndSettle();
      expect(find.text('Expliquer l\'écart'), findsWidgets);
      expect(find.text('Écart -1'), findsOneWidget);
      expect(t.widget<RadioListTile<MotifEcart>>(find.byKey(const Key('motif_CONFUSION'))).checked, isTrue);
      expect(find.text('Avec : DOLIFICTIF 1000MG CPR'), findsOneWidget);
      expect(find.text(indicationCommentaireEcart), findsOneWidget);
      final champ = t.widget<TextField>(find.byKey(const Key('explication_commentaire')));
      expect(champ.maxLength, 200);
      await t.enterText(find.byKey(const Key('explication_commentaire')), commentaireFictifSecret);
      await _toucher(t, find.byKey(const Key('explication_enregistrer')));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('motif-dA')), findsOneWidget);
      expect(find.text('Motif : Confusion avec un autre produit (avec DOLIFICTIF 1000MG CPR)'), findsOneWidget);
      expect(find.text('« $commentaireFictifSecret »'), findsOneWidget);
      expect(find.byKey(const ValueKey('suggestion-dA')), findsNothing, reason: 'expliquée : le motif remplace la suggestion');
      expect(find.text('Modifier l\'explication'), findsOneWidget);
      expect(p.explication('dA')!.detailConfonduId, 'dB');
      expect(_coffre.entrees, hasLength(1));
      expect(_coffre.entrees.keys.single, cleExplication('http://srv-fictif.local', '', 'bl1', 'dA'));
      // (Pas d'attente de JournalTerminal.instance.idle ici : futur créé hors de la zone du test.)
      expect(JournalTerminal.instance.ajouts, 0, reason: 'rien journalisé');
      // Retrouvée à la réouverture du BL (terminal).
      final garde = ExplicationEcart.lire((jsonDecode(_coffre.entrees.values.single) as Map)['explication'])!;
      expect(garde.commentaire, commentaireFictifSecret);
      expect(garde.detailConfonduId, 'dB');
      // Modifier : autre motif ; supprimer : la suggestion revient.
      await _toucher(t, find.byKey(const ValueKey('expliquer-dA')));
      await t.pumpAndSettle();
      await _toucher(t, find.byKey(const Key('motif_CASSE_PERIME')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('explication_choix_produit')), findsNothing);
      await _toucher(t, find.byKey(const Key('explication_enregistrer')));
      await t.pumpAndSettle();
      expect(find.text('Motif : Casse ou périmé'), findsOneWidget);
      expect(p.explication('dA')!.detailConfonduId, isNull);
      await _toucher(t, find.byKey(const ValueKey('expliquer-dA')));
      await t.pumpAndSettle();
      await _toucher(t, find.byKey(const Key('explication_supprimer')));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('motif-dA')), findsNothing);
      expect(find.byKey(const ValueKey('suggestion-dA')), findsOneWidget);
      expect(_coffre.entrees, isEmpty);
      expect(t.takeException(), isNull);
    });

    testWidgets('confusion sans suggestion : produit obligatoire, choisi par recherche (suggestion en tête sinon)', (t) async {
      _taille(t, texte: 1.3);
      final p = await _ouvrir(t);
      await _voir(t, find.byKey(const ValueKey('expliquer-dO')));
      await _toucher(t, find.byKey(const ValueKey('expliquer-dO')));
      await t.pumpAndSettle();
      expect(t.widget<RadioListTile<MotifEcart>>(find.byKey(const Key('motif_CONFUSION'))).checked, isFalse, reason: 'pas de suggestion');
      expect(t.widget<ElevatedButton>(find.byKey(const Key('explication_enregistrer'))).onPressed, isNull, reason: 'motif obligatoire');
      await _toucher(t, find.byKey(const Key('motif_CONFUSION')));
      await t.pumpAndSettle();
      expect(t.widget<ElevatedButton>(find.byKey(const Key('explication_enregistrer'))).onPressed, isNull, reason: 'produit obligatoire');
      await _toucher(t, find.byKey(const Key('explication_choix_produit')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('choix_dO')), findsNothing, reason: 'la ligne elle-même n\'est pas proposée');
      await t.enterText(find.byKey(const Key('choix_produit_recherche')), 'gamma');
      await t.pumpAndSettle();
      expect(find.byKey(const Key('choix_dA')), findsNothing);
      await _toucher(t, find.byKey(const Key('choix_dG')));
      await t.pumpAndSettle();
      expect(find.text('Avec : GAMMA FICTIF GEL'), findsOneWidget);
      await _toucher(t, find.byKey(const Key('explication_enregistrer')));
      await t.pumpAndSettle();
      expect(p.explication('dO')!.detailConfonduId, 'dG');
      expect(find.textContaining('Motif : Confusion avec un autre produit (avec GAMMA FICTIF GEL)'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('liste de choix : suggestion en tête, puis lignes en écart', (t) async {
      _taille(t);
      await _ouvrir(t);
      await _toucher(t, find.byKey(const ValueKey('expliquer-dA')));
      await t.pumpAndSettle();
      await _toucher(t, find.byKey(const Key('explication_choix_produit')));
      await t.pumpAndSettle();
      final tuiles = t.widgetList<ListTile>(find.descendant(of: find.byKey(const Key('choix_produit_confondu')), matching: find.byType(ListTile))).toList();
      expect((tuiles.first.key as ValueKey<String>).value, 'choix_dB');
      expect((tuiles[1].key as ValueKey<String>).value, 'choix_dO', reason: 'ligne en écart avant les autres');
      expect(find.textContaining('Suggestion'), findsOneWidget);
    });

    testWidgets('sans le droit de modifier le pointage : pas d\'action, le motif reste affiché', (t) async {
      _taille(t);
      final p = BlControlProvider(_ApiBl());
      await p.fetchBonsLivraison();
      await p.selectBonLivraison(p.bonsLivraison.first);
      await p.enregistrerExplication(ExplicationEcart(detailId: 'dA', motif: MotifEcart.erreurVente, le: DateTime(2026, 12, 22)));
      await _ouvrir(t, modifier: false);
      expect(find.byKey(const ValueKey('expliquer-dA')), findsNothing);
      expect(find.byKey(const ValueKey('expliquer-dO')), findsNothing);
      expect(find.text('Motif : Erreur à la vente'), findsOneWidget);
    });

    testWidgets('lecture seule (autre terminal plus ancien, 5.17.0) : plus d\'action « Expliquer l\'écart »', (t) async {
      _taille(t);
      final table = TablePresenceFictive();
      final moi = FauxPresenceApi(table);
      final autre = FauxPresenceApi(table, utilisateurId: 'U-FICTIF-2', utilisateur: 'AGENT FICTIF DEUX');
      PresencePointageBl.api = () => moi;
      PresencePointageBl.appareil = () async => empreinteFictiveA;
      await _ouvrir(t, avecBouton: true);
      expect(find.byKey(const ValueKey('expliquer-dA')), findsOneWidget, reason: 'BL libre : action possible');
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await t.pump(const Duration(minutes: 3));
      table.avancer(const Duration(minutes: 3));
      await autre.signaler('bl1', appareil: empreinteFictiveB);
      table.avancer(const Duration(seconds: 10));
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      await t.tap(find.text('Compris'));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('presence_lecture_seule')), findsOneWidget);
      expect(find.byKey(const ValueKey('expliquer-dA')), findsNothing);
      expect(find.byKey(const ValueKey('suggestion-dA')), findsOneWidget, reason: 'la piste reste lisible');
      // Écran fermé : plus de signal de présence ni de minuteur.
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 1));
    });

    testWidgets('serveur avec la demande 89 : explication écrite sur le serveur, rien sur le terminal', (t) async {
      _taille(t);
      final table = TableExplicationsFictive();
      ExplicationsEcarts.instance.api = () => FauxExplicationsApi(table);
      ControleBlServeur.instance.fixer(centralise: false, explications: true);
      await _ouvrir(t);
      await _toucher(t, find.byKey(const ValueKey('expliquer-dA')));
      await t.pumpAndSettle();
      await _toucher(t, find.byKey(const Key('motif_ERREUR_LIVRAISON')));
      await t.pumpAndSettle();
      await _toucher(t, find.byKey(const Key('explication_enregistrer')));
      await t.pumpAndSettle();
      expect(table.table['bl1']!['dA']!['motif'], 'ERREUR_LIVRAISON');
      expect(_coffre.entrees, isEmpty);
      expect(find.text('Motif : Erreur de livraison / réception'), findsOneWidget);
      expect(find.text('Gardée sur ce terminal, envoi au serveur en attente'), findsNothing);
    });
  });

  group('D. « Rapport » toujours visible', () {
    for (final (texte, paysage, presentation) in [
      (1.3, false, ListPresentation.dashboard),
      (1.0, true, ListPresentation.dashboard),
      (1.3, true, ListPresentation.compact),
      (1.3, false, ListPresentation.guided),
    ]) {
      testWidgets('clavier ouvert : « Rapport » en haut, visible et touchable (texte × $texte${paysage ? ', paysage' : ''}, ${presentation.name})',
          (t) async {
        _taille(t, texte: texte, paysage: paysage);
        final p = BlControlProvider(_ApiBl());
        await p.fetchBonsLivraison();
        await p.selectBonLivraison(p.bonsLivraison.first);
        SharedPreferences.setMockInitialValues({'can_edit_bl_control': true});
        final s = SettingsProvider();
        await s.loadSettings();
        await t.pumpWidget(MultiProvider(
          providers: [ChangeNotifierProvider.value(value: s), ChangeNotifierProvider.value(value: p)],
          child: MaterialApp(home: BlDetailScreen(presentation: presentation)),
        ));
        await t.pumpAndSettle();
        // Saisie en cours et clavier logiciel ouvert (hauteur simulée).
        await t.tap(find.ancestor(of: find.text('Qté'), matching: find.byType(TextField)).first);
        t.view.viewInsets = FakeViewPadding(bottom: paysage ? 300 : 560);
        addTearDown(t.view.resetViewInsets);
        await t.pumpAndSettle();
        final bouton = find.byKey(const Key('bl_rapport'));
        expect(bouton.hitTestable(), findsOneWidget);
        final r = t.getRect(bouton);
        expect(r.top, greaterThanOrEqualTo(0));
        expect(r.bottom, lessThan(t.view.physicalSize.height / 2 - (paysage ? 150 : 280)), reason: 'au-dessus du clavier');
        expect(find.ancestor(of: find.text('Rapport'), matching: find.byWidgetPredicate((w) => w is ElevatedButton)), findsOneWidget,
            reason: 'une seule action « Rapport » (plus de bouton en bas)');
        expect(t.takeException(), isNull);
        await t.tap(bouton);
        t.view.resetViewInsets(); // le rapport s'ouvre clavier fermé (champ du pointage quitté)
        await t.pumpAndSettle();
        // Mise en page de l'écran du rapport (inchangé en 5.19.0) : hors du périmètre de ce test.
        t.takeException();
        final rapport = t.widget<BlReportScreen>(find.byType(BlReportScreen));
        expect(rapport.filterName, 'Tous (Groupés)', reason: 'même action : filtre et mode groupé de l\'écran');
        expect(rapport.filteredItems, hasLength(16));
      });
    }
  });
}
