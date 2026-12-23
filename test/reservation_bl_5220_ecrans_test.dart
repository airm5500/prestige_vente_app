// ÉCRANS — Prestige Mobile V3 5.22.0 : demandes 87 et 88 sur les écrans (Sunmi V2s 360 × 640 dp, texte × 1 et × 1,3).
//  - 88, serveur qui annonce `reservationBl` : refus avec le message du serveur (« Réessayer », « Retour », aucune
//    case), explication en plus pour une session précédente de CE terminal ; BL libre : saisie, réservation prolongée
//    toutes les 20 s, rendue en quittant (Retour) ; écriture refusée (409 BL_OCCUPE) : quantité « non enregistrée »
//    avec le message du serveur, fenêtre d'avertissement, lecture seule ; aucun bouton « Reprendre » ;
//  - 88, serveur sans l'annonce : écran et appels de la 5.21 (signal + lecture de présence, écriture par l'appel
//    d'avant, aucune réservation, aucune libération) ;
//  - 87 : E1 affiche l'extrait du dernier message (envoyé ou reçu), E3 « part à 2 personnes » / « aucun autre membre
//    actif » ; serveur sans les champs : « 3 membres », aucun texte (comme la 5.21) ; mode compatible gardé.
// Faux serveurs en mémoire, données fictives.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/models/bon_livraison.dart';
import 'package:prestige_vente_app/api/models/bon_livraison_item.dart';
import 'package:prestige_vente_app/messagerie/messagerie_ecrans.dart';
import 'package:prestige_vente_app/messagerie/messagerie_service.dart';
import 'package:prestige_vente_app/providers/bl_control_provider.dart';
import 'package:prestige_vente_app/providers/settings_provider.dart';
import 'package:prestige_vente_app/reception/controle_bl_serveur.dart';
import 'package:prestige_vente_app/reception/mouvements_pointage.dart';
import 'package:prestige_vente_app/reception/presence_bl.dart';
import 'package:prestige_vente_app/screens/bl_control/bl_detail_screen.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'outils/faux_serveur_messagerie.dart';
import 'outils/messagerie_memoire.dart';
import 'outils/presence_bl_fictive.dart';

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

late TablePresenceFictive _table;
late FauxPresenceApi _moi;
late FauxPresenceApi _autre;

class _ApiBl extends ApiService {
  _ApiBl() : super(baseUrl: 'http://localhost');

  /// Écritures par l'appel d'avant (serveur sans l'annonce).
  final posts = <(String, int)>[];

  /// Écritures avec l'appareil (serveur avec l'annonce).
  final postsReserve = <(String, int, String)>[];

  /// Écriture refusée (409 BL_OCCUPE) quel que soit l'état de la table.
  bool refuser = false;

  @override
  Future<List<BonLivraison>> getBonsLivraison({String query = '', String? dtStart, String? dtEnd}) async => [
        BonLivraison(
            id: 'bl1', ref: 'BL-FICTIF-1', grossiste: 'GROSSISTE FICTIF', date: '22/12/2026', nbreLignes: 2, montantTotal: 1000, statutTraitement: 'EN_COURS', strStatut: 'is_Closed'),
      ];

  @override
  Future<List<BonLivraisonItem>> getBonLivraisonItems(String blId) async => [_ligne('d1', 'ALPHA FICTIF 500MG'), _ligne('d2', 'BETA FICTIF SIROP')];

  @override
  Future<bool> postBonItemCheckedQuantity({required String detailId, required int quantity}) async {
    posts.add((detailId, quantity));
    return true;
  }

  @override
  Future<ReponseReservation?> postBonItemCheckedQuantityReserve({required String detailId, required int quantity, required String appareil}) async {
    postsReserve.add((detailId, quantity, appareil));
    final refus = refuser
        ? {
            'success': false,
            'code': 'BL_OCCUPE',
            'utilisateurId': 'U-FICTIF-2',
            'utilisateur': 'AGENT FICTIF DEUX',
            'appareil': empreinteFictiveB,
            'nomAppareil': 'Comptoir fictif 2',
            'depuis': '2026-12-21T09:02:00',
            'msg': 'Ce BL est déjà ouvert par AGENT FICTIF DEUX sur l\'appareil Comptoir fictif 2 depuis 09:02.',
          }
        : _table.ecritureRefusee('bl1', utilisateurId: 'U-FICTIF-1', appareil: appareil);
    if (refus == null) return null;
    final r = ReponseReservation.occupeDe(409, refus)!;
    RefusControleBl.noter(r.message);
    return r;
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

Future<_ApiBl> _ouvrir(WidgetTester t, {_ApiBl? api}) async {
  final a = api ?? _ApiBl();
  final p = BlControlProvider(a);
  await p.fetchBonsLivraison();
  await p.selectBonLivraison(p.bonsLivraison.first);
  SharedPreferences.setMockInitialValues({'can_edit_bl_control': true});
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

/// Un autre terminal (B, autre utilisateur) tient la réservation du BL.
void _autreReserve({String appareil = 'B'}) =>
    _table.reserver('bl1', utilisateurId: 'U-FICTIF-2', utilisateur: 'AGENT FICTIF DEUX', appareil: appareil == 'B' ? empreinteFictiveB : appareil);

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));

  group('88 — Pointage BL', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      ControleBlServeur.instance.fixer(centralise: false, reservation: true);
      _table = TablePresenceFictive();
      _table.nomsAppareils[empreinteFictiveB] = 'Comptoir fictif 2';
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
      testWidgets('BL réservé ailleurs : message du serveur, Réessayer / Retour, aucune case, pas de « Reprendre » (texte × $texte)', (t) async {
        _taille(t, texte: texte);
        _autreReserve();
        _table.avancer(const Duration(seconds: 30));
        await _ouvrir(t);
        expect(find.byKey(const Key('presence_refus')), findsOneWidget);
        expect(find.text('Ce BL est déjà ouvert par AGENT FICTIF DEUX sur l\'appareil Comptoir fictif 2 depuis 09:00.'), findsOneWidget);
        expect(find.byKey(const Key('presence_meme_terminal')), findsNothing);
        expect(find.text('Réessayer'), findsOneWidget);
        expect(find.text('Retour'), findsOneWidget);
        expect(find.textContaining('Reprendre'), findsNothing);
        expect(_champs, findsNothing);
        expect(_moi.signaux, isEmpty, reason: 'mode réservation : pas de POST …/presence');
        expect(_moi.lectures, 0);
        expect(t.takeException(), isNull, reason: 'pas de débordement');
        // B libère : Réessayer ouvre le pointage.
        _autre.liberer('bl1', appareil: empreinteFictiveB);
        await t.ensureVisible(find.text('Réessayer'));
        await t.tap(find.text('Réessayer'));
        await t.pumpAndSettle();
        expect(find.byKey(const Key('presence_refus')), findsNothing);
        expect(_actif(t, 0), isTrue);
      });

      testWidgets('session précédente d\'un autre utilisateur sur CE terminal : explication en plus (texte × $texte)', (t) async {
        _taille(t, texte: texte);
        _autreReserve(appareil: empreinteFictiveA);
        await _ouvrir(t);
        expect(find.byKey(const Key('presence_refus')), findsOneWidget);
        expect(find.byKey(const Key('presence_meme_terminal')), findsOneWidget);
        expect(find.text(texteSessionPrecedentePresence), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('BL libre : saisie avec l\'appareil, réservation prolongée toutes les 20 s, rendue au Retour', (t) async {
      _taille(t);
      final api = await _ouvrir(t);
      expect(find.byKey(const Key('presence_refus')), findsNothing);
      expect(find.text(avisPresenceImpossible), findsNothing);
      expect(_moi.reservations, hasLength(1));
      await t.tap(_champs.at(0));
      await t.pump();
      await t.pump(const Duration(seconds: 20));
      expect(_moi.reservations, hasLength(2));
      expect(_moi.reservations.last.detailId, 'd1');
      await t.enterText(_champs.at(0), '5');
      await t.testTextInput.receiveAction(TextInputAction.next);
      await t.pumpAndSettle();
      expect(api.postsReserve, [('d1', 5, empreinteFictiveA)]);
      expect(api.posts, isEmpty);
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('Ouvrir le BL'), findsOneWidget);
      expect(_moi.liberations.single, (bl: 'bl1', appareil: empreinteFictiveA));
      expect(_table.detenteur('bl1'), isNull);
      final n = _moi.reservations.length;
      await t.pump(const Duration(minutes: 1));
      expect(_moi.reservations, hasLength(n), reason: 'plus rien après le départ');
    });

    testWidgets('écriture refusée (409 BL_OCCUPE) : non enregistrée avec le message du serveur, avertissement, lecture seule', (t) async {
      _taille(t);
      final api = await _ouvrir(t);
      api.refuser = true;
      await t.enterText(_champs.at(0), '5');
      await t.testTextInput.receiveAction(TextInputAction.next);
      await t.pumpAndSettle();
      expect(find.text('BL ouvert sur un autre terminal'), findsOneWidget);
      expect(find.textContaining('Ce BL est déjà ouvert par AGENT FICTIF DEUX sur l\'appareil Comptoir fictif 2 depuis 09:02.'), findsWidgets);
      await t.tap(find.text('Compris'));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('presence_lecture_seule')), findsOneWidget);
      for (var i = 0; i < _champs.evaluate().length; i++) {
        expect(_actif(t, i), isFalse);
      }
      expect(Provider.of<BlControlProvider>(t.element(find.byType(BlDetailScreen)), listen: false).unsyncedCount, 1);
      expect(t.takeException(), isNull);
    });
  });

  group('88 — serveur sans l\'annonce : comme la 5.21', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      ControleBlServeur.instance.fixer(centralise: false);
      _table = TablePresenceFictive();
      _moi = FauxPresenceApi(_table);
      PresencePointageBl.api = () => _moi;
      PresencePointageBl.appareil = () async => empreinteFictiveA;
      PresencePointageBl.horsLigne = () => false;
    });
    tearDown(() {
      PresencePointageBl.reinitialiser();
      ControleBlServeur.instance.oublier();
    });

    testWidgets('signal + lecture de présence, écriture par l\'appel d\'avant, aucune réservation ni libération', (t) async {
      _taille(t);
      final api = await _ouvrir(t);
      expect(_moi.signaux, hasLength(1));
      expect(_moi.lectures, 1);
      await t.enterText(_champs.at(0), '5');
      await t.testTextInput.receiveAction(TextInputAction.next);
      await t.pumpAndSettle();
      expect(api.posts, [('d1', 5)]);
      expect(api.postsReserve, isEmpty);
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(_moi.reservations, isEmpty);
      expect(_moi.liberations, isEmpty);
    });
  });

  group('87 — messagerie', () {
    Future<BancMessagerie> banc(WidgetTester t, {required bool demande87}) async {
      final b = BancMessagerie();
      b.m.demande87 = demande87;
      b.m.groupe('G1', 'Caisse', [FauxServeurMessagerie.moi, BancMessagerie.koffi, BancMessagerie.ines]);
      b.m.groupe('G2', 'Seule', [FauxServeurMessagerie.moi]);
      b.m.deposer(BancMessagerie.koffi, 'u:${FauxServeurMessagerie.moi}', 'Il reste du sirop fictif ?', quand: DateTime(2026, 12, 23, 9, 0));
      b.m.deposer(FauxServeurMessagerie.moi, 'u:${BancMessagerie.koffi}', 'Oui, deux cartons au fond de la réserve, à droite après les étagères du parapharmacie.',
          quand: DateTime(2026, 12, 23, 9, 1));
      final avant = MessagerieService.instance;
      MessagerieService.instance = b.service;
      MessagerieService.intervalle = const Duration(hours: 1);
      addTearDown(() {
        b.service.reinitialiserPourTests();
        MessagerieService.instance = avant;
        MessagerieService.intervalle = const Duration(seconds: 15);
      });
      await t.runAsync(b.demarrer);
      _taille(t);
      await t.pumpWidget(const MaterialApp(home: ConversationsScreen()));
      await t.pumpAndSettle();
      return b;
    }

    testWidgets('serveur avec la demande 87 : extrait du dernier message (envoyé), « part à 2 personnes », « aucun destinataire »', (t) async {
      await banc(t, demande87: true);
      const long = 'Oui, deux cartons au fond de la réserve, à droite après les étagères du parapharmacie.';
      expect(long.runes.length, greaterThan(80));
      expect(find.text('${String.fromCharCodes(long.runes.take(80))}…'), findsOneWidget,
          reason: 'dernier message, envoyé par moi : 80 points de code puis « … » (serveur), une ligne à l\'écran');
      await t.tap(find.byKey(const ValueKey('msg-nouveau')));
      await t.pumpAndSettle();
      expect(find.text('part à 2 personnes'), findsOneWidget);
      expect(find.text('3 membres'), findsNothing);
      expect(find.text('aucun destinataire'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('serveur sans les champs : aucun texte, « 3 membres » (comme la 5.21) ; mode compatible gardé', (t) async {
      final b = await banc(t, demande87: false);
      expect(find.textContaining('deux cartons'), findsNothing);
      await t.tap(find.byKey(const ValueKey('msg-nouveau')));
      await t.pumpAndSettle();
      expect(find.text('3 membres'), findsOneWidget);
      expect(find.text('1 membre'), findsOneWidget);
      expect(b.m.appels.where((a) => a.contains('a-signaler')), isEmpty, reason: 'profil sans version : mode compatible');
    });
  });
}
