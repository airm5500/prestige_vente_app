// ÉCRANS — Prestige Mobile V3 5.27.0 (faux services en mémoire, données fictives) :
//  2. Marie valide une quantité sur une ligne qui a une saisie non envoyée de Paul (ou d'auteur inconnu) : confirmation
//     « Remplacer une saisie non envoyée ? » (jamais de nom ni de quantité de l'autre) ; « Annuler » : rien ne change ;
//     « Remplacer » : envoyée comme avant ; sa propre saisie : aucune confirmation. Pointage BL, contrôle réception,
//     contrôle des livraisons ;
//  4. écran du BL avec le bandeau des quantités (siennes et d'un autre) : aucun débordement à 360 × 640, 360 × 800 et
//     411 × 891 dp, texte × 1 et × 1,3 ; « Réessayer » reste visible ;
//  1. fenêtre de sortie : les quantités restent gardées sur le téléphone (texte).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/models/bon_livraison.dart';
import 'package:prestige_vente_app/api/models/bon_livraison_item.dart';
import 'package:prestige_vente_app/api/models/commande.dart';
import 'package:prestige_vente_app/api/models/commande_item.dart';
import 'package:prestige_vente_app/api/models/reception_model.dart';
import 'package:prestige_vente_app/api/utilisateur_session.dart';
import 'package:prestige_vente_app/providers/bl_control_provider.dart';
import 'package:prestige_vente_app/providers/delivery_control_provider.dart';
import 'package:prestige_vente_app/providers/quantites_gardees.dart';
import 'package:prestige_vente_app/providers/reception_provider.dart';
import 'package:prestige_vente_app/providers/settings_provider.dart';
import 'package:prestige_vente_app/reception/controle_bl_serveur.dart';
import 'package:prestige_vente_app/reception/mouvements_pointage.dart';
import 'package:prestige_vente_app/reception/presence_bl.dart';
import 'package:prestige_vente_app/screens/bl_control/bl_detail_screen.dart';
import 'package:prestige_vente_app/screens/delivery_control/delivery_detail_screen.dart';
import 'package:prestige_vente_app/screens/reception_control/reception_detail_screen.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _paul = 'U-FICTIF-PAUL';
const _marie = 'U-FICTIF-MARIE';

BonLivraisonItem _ligne(String id, String nom) => BonLivraisonItem(
    id: id, produitId: 'P-$id', nomProduit: nom, cip: '34000$id', qteCommandee: 5, qteRecue: 5, stockFinal: 10, stockInitialReel: 5,
    freeQty: 0, isChecked: false, checkedQuantity: 0, prixAchat: 1000, prixVente: 1500, zoneGeoName: 'RAYON A1');

ReceptionItem _rec(String id) => ReceptionItem(
    id: id, produitId: 'p$id', nomProduit: 'GAMMA FICTIF $id', cip: '34000$id', ean: '', qteCommandee: 5, qteRecue: 5,
    quantiteControle: 0, prixAchat: 1000, prixVente: 1500, emplacement: 'RAYON A1');

class _Api extends ApiService {
  _Api() : super(baseUrl: 'http://localhost');
  final posts = <(String, int, String?)>[];
  bool panne = false;

  @override
  Future<List<BonLivraison>> getBonsLivraison({String query = '', String? dtStart, String? dtEnd}) async => [
        BonLivraison(
            id: 'bl1', ref: 'BL-FICTIF-1', grossiste: 'GROSSISTE FICTIF', date: '24/12/2026', nbreLignes: 3, montantTotal: 1000, statutTraitement: 'EN_COURS', strStatut: ''),
      ];
  @override
  Future<List<BonLivraisonItem>> getBonLivraisonItems(String blId) async =>
      [_ligne('d1', 'ALPHA FICTIF 500MG'), _ligne('d2', 'BETA FICTIF SIROP'), _ligne('d3', 'DELTA FICTIF GEL')];
  @override
  Future<List<ReceptionBon>> getReceptionBons({String query = '', String? dtStart, String? dtEnd}) async => [
        ReceptionBon(
            id: 'rb1', ref: 'BR-FICTIF', grossiste: 'GROSSISTE FICTIF', dateLivraison: '24/12/2026', dateCreation: '24/12/2026',
            statutTraitement: 'EN_COURS', nbreLignes: 2, montantHt: 0, details: [_rec('r1'), _rec('r2')]),
      ];
  @override
  Future<List<CommandeItem>> getCommandeItems(String orderId) async => [
        CommandeItem(id: 'l1', produitId: 'p1', nomProduit: 'OMEGA FICTIF', cip: '3400001', qteCommandee: 5, prixAchat: 1000, isChecked: false, checkedQuantity: 0),
        CommandeItem(id: 'l2', produitId: 'p2', nomProduit: 'SIGMA FICTIF', cip: '3400002', qteCommandee: 5, prixAchat: 1000, isChecked: false, checkedQuantity: 0),
      ];
  Future<bool> _post(String id, int q) async {
    posts.add((id, q, UtilisateurSession.id));
    return !panne;
  }

  @override
  Future<bool> postBonItemCheckedQuantity({required String detailId, required int quantity}) => _post(detailId, quantity);
  @override
  Future<bool> postCheckedQuantity({required String detailId, required int quantity}) => _post(detailId, quantity);
  @override
  Future<Map<String, MouvementsLigne>?> getMouvementsPointageBl(String blId, {required String comparaison, DateTime? lignesLuesLe, String? detailId}) async =>
      null;
}

void _taille(WidgetTester t, {double largeur = 360, double hauteur = 640, double texte = 1}) {
  t.view.physicalSize = Size(largeur * 2, hauteur * 2);
  t.view.devicePixelRatio = 2;
  t.platformDispatcher.textScaleFactorTestValue = texte;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<SettingsProvider> _reglages() async {
  SharedPreferences.setMockInitialValues({'can_edit_bl_control': true, 'can_edit_delivery_control': true});
  final s = SettingsProvider();
  await s.loadSettings();
  return s;
}

Future<void> _ecran(WidgetTester t, List<SingleChildWidget> providers, Widget ecran) async {
  await t.pumpWidget(MultiProvider(providers: providers, child: MaterialApp(home: ecran)));
  await t.pumpAndSettle();
}

/// Champ de quantité qui affiche [valeur].
Finder _champ(String valeur) => find.byWidgetPredicate((w) => w is TextField && w.controller?.text == valeur);

/// Saisie puis validation (perte du focus : autre champ).
Future<void> _saisir(WidgetTester t, Finder champ, String valeur, Finder autre) async {
  await t.tap(champ);
  await t.pump();
  await t.enterText(champ, valeur);
  await t.pump();
  await t.tap(autre);
  await t.pumpAndSettle();
}

void _confirmationAffichee({required String quantiteAutre}) {
  final d = find.byKey(const ValueKey('remplacer-saisie-autre'));
  expect(d, findsOneWidget);
  expect(find.descendant(of: d, matching: find.text('Remplacer une saisie non envoyée ?')), findsOneWidget);
  expect(
      find.descendant(
          of: d, matching: find.text('Un autre utilisateur a saisi une quantité sur cette ligne, elle n\'a pas été envoyée. Votre saisie la remplacera.')),
      findsOneWidget);
  expect(find.descendant(of: d, matching: find.widgetWithText(TextButton, 'Annuler')), findsOneWidget);
  expect(find.descendant(of: d, matching: find.widgetWithText(ElevatedButton, 'Remplacer')), findsOneWidget);
  // Jamais de nom ni de quantité de l'autre utilisateur.
  for (final w in find.descendant(of: d, matching: find.byType(Text)).evaluate()) {
    final s = (w.widget as Text).data ?? '';
    expect(s, isNot(contains('PAUL')));
    expect(s, isNot(contains('MARIE')));
    expect(s, isNot(contains(quantiteAutre)));
  }
}

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));
  setUp(() {
    ControleBlServeur.instance.fixer(centralise: false);
    PresencePointageBl.reinitialiser();
    UtilisateurSession.id = _paul;
  });
  tearDown(() {
    PresencePointageBl.reinitialiser();
    ControleBlServeur.instance.oublier();
    UtilisateurSession.id = null;
  });

  Future<(BlControlProvider, _Api)> blAvecSaisieDePaul({String? auteur = _paul}) async {
    final api = _Api();
    final p = BlControlProvider(api);
    await p.fetchBonsLivraison();
    await p.selectBonLivraison(p.bonsLivraison.first);
    api.panne = true;
    UtilisateurSession.id = auteur;
    expect(await p.updateCheckedQuantity('d1', 7), isFalse);
    api.panne = false;
    UtilisateurSession.id = _marie;
    api.posts.clear();
    return (p, api);
  }

  group('2. confirmation avant de remplacer une saisie non envoyée', () {
    testWidgets('pointage BL : « Annuler » ne change rien ; « Remplacer » envoie la saisie de Marie', (t) async {
      _taille(t, hauteur: 800);
      final (p, api) = await blAvecSaisieDePaul();
      await _ecran(t, [ChangeNotifierProvider<SettingsProvider>.value(value: await _reglages()), ChangeNotifierProvider<BlControlProvider>.value(value: p)],
          const BlDetailScreen(presentation: ListPresentation.dashboard));
      await _saisir(t, _champ('7'), '9', _champ('').first);
      _confirmationAffichee(quantiteAutre: '7');
      await t.tap(find.text('Annuler'));
      await t.pumpAndSettle();
      expect(api.posts, isEmpty, reason: 'en 5.26, la saisie de Marie remplaçait celle de Paul sans prévenir');
      expect(p.unsyncedQuantities, {'d1': 7});
      expect(p.isUnsyncedAutre('d1'), isTrue);
      expect(_champ('7'), findsOneWidget, reason: 'case remise à la valeur gardée');

      await _saisir(t, _champ('7'), '9', _champ('').first);
      expect(find.text('Remplacer une saisie non envoyée ?'), findsOneWidget);
      await t.tap(find.text('Remplacer'));
      await t.pumpAndSettle();
      expect(api.posts, [('d1', 9, _marie)]);
      expect(p.unsyncedQuantities, isEmpty);
      expect(t.takeException(), isNull);
    });

    testWidgets('pointage BL : auteur inconnu (saisie sans utilisateur connecté) : même confirmation', (t) async {
      _taille(t, hauteur: 800);
      final (p, api) = await blAvecSaisieDePaul(auteur: null);
      await _ecran(t, [ChangeNotifierProvider<SettingsProvider>.value(value: await _reglages()), ChangeNotifierProvider<BlControlProvider>.value(value: p)],
          const BlDetailScreen(presentation: ListPresentation.dashboard));
      await _saisir(t, _champ('7'), '9', _champ('').first);
      _confirmationAffichee(quantiteAutre: '7');
      await t.tap(find.text('Remplacer'));
      await t.pumpAndSettle();
      expect(api.posts, [('d1', 9, _marie)]);
    });

    testWidgets('pointage BL : sa propre saisie non envoyée, ou ligne sans saisie : aucune confirmation', (t) async {
      _taille(t, hauteur: 800);
      final (p, api) = await blAvecSaisieDePaul();
      UtilisateurSession.id = _paul;
      await _ecran(t, [ChangeNotifierProvider<SettingsProvider>.value(value: await _reglages()), ChangeNotifierProvider<BlControlProvider>.value(value: p)],
          const BlDetailScreen(presentation: ListPresentation.dashboard));
      await _saisir(t, _champ('7'), '8', _champ('').first);
      expect(find.text('Remplacer une saisie non envoyée ?'), findsNothing);
      expect(api.posts, [('d1', 8, _paul)]);
      expect(p.isUnsyncedAutre('d2'), isFalse, reason: 'ligne sans saisie non envoyée : jamais de confirmation');
    });

    testWidgets('pointage BL : écran fermé pendant la saisie de Marie : rien n\'est remplacé (pas de confirmation possible)', (t) async {
      _taille(t, hauteur: 800);
      final (p, api) = await blAvecSaisieDePaul();
      final nav = GlobalKey<NavigatorState>();
      final s = await _reglages();
      await t.pumpWidget(MultiProvider(
        providers: [ChangeNotifierProvider<SettingsProvider>.value(value: s), ChangeNotifierProvider<BlControlProvider>.value(value: p)],
        child: MaterialApp(navigatorKey: nav, home: const Scaffold(body: Text('Accueil fictif'))),
      ));
      nav.currentState!.push(MaterialPageRoute(builder: (_) => const BlDetailScreen(presentation: ListPresentation.dashboard)));
      await t.pumpAndSettle();
      await t.tap(_champ('7'));
      await t.pump();
      await t.enterText(_champ('7'), '9');
      await t.pump();
      nav.currentState!.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const Scaffold(body: Text('Connexion fictive'))), (_) => false);
      await t.pumpAndSettle();
      expect(api.posts, isEmpty);
      expect(p.unsyncedQuantities, {'d1': 7});
      expect(p.isUnsyncedAutre('d1'), isTrue);
    });

    testWidgets('contrôle réception : même confirmation (Annuler, puis Remplacer)', (t) async {
      _taille(t, hauteur: 800);
      final api = _Api()..panne = true;
      final p = ReceptionProvider(api);
      await p.fetchReceptionBons();
      p.selectBon(p.receptionBons.first);
      expect(await p.updateQuantity('r1', 4), isFalse);
      api
        ..panne = false
        ..posts.clear();
      UtilisateurSession.id = _marie;
      await _ecran(t, [ChangeNotifierProvider<ReceptionProvider>.value(value: p)], const ReceptionDetailScreen(presentation: ListPresentation.dashboard));
      await _saisir(t, find.byKey(const ValueKey('qte_r1')), '5', find.byKey(const ValueKey('qte_r2')));
      _confirmationAffichee(quantiteAutre: '4');
      await t.tap(find.text('Annuler'));
      await t.pumpAndSettle();
      expect(api.posts, isEmpty);
      expect(p.unsyncedQuantities, {'r1': 4});
      await _saisir(t, find.byKey(const ValueKey('qte_r1')), '5', find.byKey(const ValueKey('qte_r2')));
      await t.tap(find.text('Remplacer'));
      await t.pumpAndSettle();
      expect(api.posts, [('r1', 5, _marie)]);
    });

    testWidgets('contrôle des livraisons : même confirmation (Annuler, puis Remplacer)', (t) async {
      _taille(t, hauteur: 800);
      final api = _Api()..panne = true;
      final p = DeliveryControlProvider(api);
      await p.selectCommande(Commande(
          id: 'c1', ref: 'CMD-FICTIVE', grossiste: 'GROSSISTE FICTIF', date: '24/12/2026', nbreProduit: 2, prixAchatTotal: 0, statut: '', statutTraitement: 'EN_COURS'));
      expect(await p.updateCheckedQuantity('l1', 3), isFalse);
      api
        ..panne = false
        ..posts.clear();
      UtilisateurSession.id = _marie;
      await _ecran(t, [ChangeNotifierProvider<SettingsProvider>.value(value: await _reglages()), ChangeNotifierProvider<DeliveryControlProvider>.value(value: p)],
          const DeliveryDetailScreen(presentation: ListPresentation.dashboard));
      await _saisir(t, _champ('3'), '6', _champ('').first);
      _confirmationAffichee(quantiteAutre: '3');
      await t.tap(find.text('Annuler'));
      await t.pumpAndSettle();
      expect(api.posts, isEmpty);
      expect(p.unsyncedQuantities, {'l1': 3});
      await _saisir(t, _champ('3'), '6', _champ('').first);
      await t.tap(find.text('Remplacer'));
      await t.pumpAndSettle();
      expect(api.posts, [('l1', 6, _marie)]);
    });
  });

  group('4. bandeau des quantités sans débordement', () {
    for (final (l, h) in [(360.0, 640.0), (360.0, 800.0), (411.0, 891.0)]) {
      for (final texte in [1.0, 1.3]) {
        testWidgets('écran du BL ${l.toInt()} × ${h.toInt()}, texte × $texte : bandeau compact, aucun débordement, « Réessayer » visible', (t) async {
          _taille(t, largeur: l, hauteur: h, texte: texte);
          final api = _Api()..panne = true;
          final p = BlControlProvider(api);
          await p.fetchBonsLivraison();
          await p.selectBonLivraison(p.bonsLivraison.first);
          await p.updateCheckedQuantity('d1', 4);
          await p.updateCheckedQuantity('d3', 1);
          UtilisateurSession.id = _marie;
          await p.updateCheckedQuantity('d2', 6);
          await _ecran(t, [ChangeNotifierProvider<SettingsProvider>.value(value: await _reglages()), ChangeNotifierProvider<BlControlProvider>.value(value: p)],
              const BlDetailScreen(presentation: ListPresentation.dashboard));
          expect(t.takeException(), isNull, reason: 'en 5.24 à 5.26 : débordement à 360 × 640, texte × 1,3');
          expect(find.text('1 quantité non enregistrée sur le serveur. 2 autres saisies par un autre utilisateur : non envoyées.'), findsOneWidget);
          final bandeau = t.getRect(find.byKey(const ValueKey('quantites-non-enregistrees')));
          expect(bandeau.height, lessThanOrEqualTo(h * 0.13 + 20), reason: 'bandeau compact (texte défilant au-delà)');
          final reessayer = find.widgetWithText(TextButton, 'Réessayer');
          expect(reessayer.hitTestable(), findsOneWidget);
          expect(t.getRect(reessayer).bottom, lessThanOrEqualTo(h));
          // La liste garde de la place.
          expect(find.byType(ListView).hitTestable(), findsWidgets);
          api.panne = false;
          await t.tap(reessayer);
          await t.pumpAndSettle();
          expect(api.posts.last, ('d2', 6, _marie));
          expect(find.text('2 quantités saisies par un autre utilisateur : non envoyées.'), findsOneWidget);
          expect(t.takeException(), isNull);
        });
      }
    }
  });

  testWidgets('1. fenêtre de sortie : les quantités restent gardées sur le téléphone', (t) async {
    _taille(t, hauteur: 800);
    final api = _Api()..panne = true;
    final p = BlControlProvider(api);
    await p.fetchBonsLivraison();
    await p.selectBonLivraison(p.bonsLivraison.first);
    await p.updateCheckedQuantity('d1', 4);
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider<SettingsProvider>.value(value: await _reglages()), ChangeNotifierProvider<BlControlProvider>.value(value: p)],
      child: MaterialApp(navigatorKey: nav, home: const Scaffold(body: Text('Accueil fictif'))),
    ));
    nav.currentState!.push(MaterialPageRoute(builder: (_) => const BlDetailScreen(presentation: ListPresentation.dashboard)));
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Quantités non enregistrées'), findsOneWidget);
    expect(find.text('1 quantité n\'a pas été enregistrée sur le serveur (réseau ou serveur indisponible). '
        'Elle reste gardée sur ce téléphone : « Réessayer » à la réouverture pour l\'envoyer.'), findsOneWidget);
    expect(find.textContaining('perdue'), findsNothing);
    await t.tap(find.text('Quitter quand même'));
    await t.pumpAndSettle();
    await QuantitesGardees.instance.attendre();
    expect(p.unsyncedQuantities, {'d1': 4});
  });
}
