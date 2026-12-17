// 5.12.0 — Mise à jour Emplacement, mode « Par emplacement » : choix de l'emplacement cible, produits ajoutés par
// douchette (CIP, DataMatrix GS1), appareil photo ou clavier avec le focus gardé, doublon refusé, validation UN PAR UN
// (erreur au milieu sans blocage des suivants, lignes réussies retirées, lignes en erreur gardées), pas de double
// envoi ; affichage 360 dp texte × 1,3, Sunmi, tablette. Données fictives.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/models/product.dart';
import 'package:prestige_vente_app/api/models/product_search_result.dart';
import 'package:prestige_vente_app/api/models/rayon.dart';
import 'package:prestige_vente_app/providers/product_update_provider.dart';
import 'package:prestige_vente_app/screens/product_update/emplacement_lot.dart';
import 'package:prestige_vente_app/screens/product_update/emplacement_lot_view.dart';
import 'package:prestige_vente_app/screens/product_update/emplacement_update_screen.dart';
import 'package:prestige_vente_app/ventes/core/product_lookup.dart' show ProductPage;
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

ProductSearchResult _p(String id, String nom, String cip, [String place = '']) => ProductSearchResult(
    lgFAMILLEID: id, strNAME: nom, intCIP: cip, intPRICE: 1000, intNUMBERAVAILABLE: 5, strLIBELLEE: place, intPAF: 700);

final _produits = [
  _p('p1', 'FICTIF ALPHA 1000MG CP B/8', '3595583', 'RAYON A1'),
  _p('p2', 'FICTIF BETA 500MG EFF B/16', '3400936'),
  _p('p3', 'FICTIF GAMMA LYOC B/10', '3012345', 'FRIGO'),
  _p('p4', 'FICTIF ALPHA 500MG CP B/16', '3595584'),
];

class _Api extends ApiService {
  _Api() : super(baseUrl: 'http://localhost');

  final recherches = <String>[];
  final envois = <String>[]; // « produit→emplacement », dans l'ordre d'envoi
  final erreurs = <String, String>{}; // produit → message du serveur
  final lancees = <String>[]; // produits UN PAR UN : jamais deux envois simultanés
  int enCours = 0;
  int maxSimultanes = 0;
  Completer<void>? porte; // retient chaque envoi jusqu'à ouverture

  @override
  Future<List<Rayon>> getRayons() async => [
        Rayon(id: 'r1', libelle: 'RAYON A1'),
        Rayon(id: 'r2', libelle: 'RAYON B2 - ANTALGIQUES'),
        Rayon(id: 'r3', libelle: 'FRIGO'),
        Rayon(id: 'r4', libelle: 'RÉSERVE ÉTAGÈRE 2'),
        Rayon(id: 'ALL', libelle: 'Tous'),
      ];

  @override
  Future<ProductPage> searchProductsPageOrFail(String query, int start, int limit) async {
    recherches.add(query);
    final q = query.replaceAll('%', '').toLowerCase();
    final l = _produits.where((p) => p.intCIP == q || p.strNAME.toLowerCase().contains(q)).toList();
    return ProductPage(l.skip(start).take(limit).toList(), l.length);
  }

  @override
  Future<ProductDetails?> getProductDetailsForSearch(String codeCip) async => null;

  @override
  Future<String?> majEmplacementProduit(String produitId, String rayonId) async {
    lancees.add(produitId);
    enCours++;
    if (enCours > maxSimultanes) maxSimultanes = enCours;
    try {
      if (porte != null) await porte!.future;
      await Future<void>.delayed(const Duration(milliseconds: 50));
      envois.add('$produitId→$rayonId');
      return erreurs[produitId];
    } finally {
      enCours--;
    }
  }
}

class _Scanner {
  final List<String?> codes;
  _Scanner(this.codes);
  Future<String?> call(BuildContext context) async => codes.isEmpty ? null : codes.removeAt(0);
}

Finder _cle(String k) => find.byKey(ValueKey(k));
final _champ = _cle('lot_champ_saisie');
final _champRayon = _cle('lot_champ_rayon');

bool _focus(String label) => FocusManager.instance.primaryFocus?.debugLabel == label;

Future<void> _monter(WidgetTester t, _Api api,
    {ListPresentation style = ListPresentation.dashboard,
    Size taille = const Size(360, 740),
    double texte = 1.0,
    ModeEmplacement? mode = ModeEmplacement.parEmplacement,
    _Scanner? scanner}) async {
  t.view.physicalSize = taille * 2;
  t.view.devicePixelRatio = 2.0;
  addTearDown(t.view.reset);
  await t.pumpWidget(ChangeNotifierProvider(
    create: (_) => ProductUpdateProvider(api),
    child: MaterialApp(
      builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(texte)), child: child!),
      home: EmplacementUpdateScreen(presentation: style, mode: mode, scanner: scanner?.call),
    ),
  ));
  await t.pumpAndSettle();
}

Future<void> _choisir(WidgetTester t, String id) async {
  await t.tap(_cle('lot_rayon_$id'));
  await t.pumpAndSettle();
}

/// Douchette : le code est tapé dans le champ, suivi de la touche Entrée.
Future<void> _scanner(WidgetTester t, String code) async {
  await t.enterText(_champ, code);
  await t.testTextInput.receiveAction(TextInputAction.search);
  await t.pumpAndSettle();
}

Future<void> _taper(WidgetTester t, String texte) async {
  await t.enterText(_champ, texte);
  await t.pump(const Duration(milliseconds: 600));
  await t.pumpAndSettle();
}

String _texteChamp(WidgetTester t) => t.widget<TextField>(_champ).controller!.text;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('règles (sans écran)', () {
    final rayons = [
      Rayon(id: 'r1', libelle: 'RAYON A1'),
      Rayon(id: 'r4', libelle: 'RÉSERVE ÉTAGÈRE 2'),
      Rayon(id: 'ALL', libelle: 'Tous'),
      Rayon(id: '', libelle: 'SANS ID'),
      Rayon(id: 'r5', libelle: 'ARRIÈRE RAYON'),
    ];

    test('emplacements : « Tous » (ALL) et sans identifiant jamais proposés ; recherche sans accents', () {
      expect(filtrerRayons(rayons, '').map((r) => r.id), ['r1', 'r4', 'r5']);
      expect(filtrerRayons(rayons, 'reserve').map((r) => r.id), ['r4']);
      expect(filtrerRayons(rayons, 'rayon').map((r) => r.id), ['r1', 'r5'], reason: '« commence par » d\'abord');
      expect(filtrerRayons(rayons, 'tous'), isEmpty);
      expect(rayonAssignable(Rayon(id: 'ALL', libelle: 'Tous')), isFalse);
      expect(resolveRayon([Rayon(id: 'ALL', libelle: 'Tous')], 'Tous', null), isNull, reason: 'mode produit : « Tous » refusé');
    });

    test('saisie : séparateur GS d\'un DataMatrix gardé visible, contrôles retirés, longueur bornée', () {
      expect(nettoyerSaisieLot(' 0103400935955838\u001d10LOT1\n'), '0103400935955838␝10LOT1');
      expect(nettoyerSaisieLot('x' * 300).length, lotSaisieMax);
    });

    test('lot : doublon refusé, produit sans identifiant refusé, retrait', () {
      final lot = LotEmplacement();
      expect(lot.ajouter(_produits[0]), AjoutLot.ajoute);
      expect(lot.ajouter(_p('p1', 'AUTRE LIBELLÉ', '9999999')), AjoutLot.doublon);
      expect(lot.ajouter(_p(' ', 'SANS ID', '1234567')), AjoutLot.sansIdentifiant);
      expect(lot.ajouter(_produits[1]), AjoutLot.ajoute);
      expect(lot.lignes.map((l) => l.cle), ['p2', 'p1'], reason: 'le dernier ajouté en tête');
      expect(lot.retirer('p2'), isTrue);
      expect(lot.nombre, 1);
    });

    test('validation : un par un, erreur au milieu sans blocage, réussis retirés, pas de double envoi', () async {
      final lot = LotEmplacement()..choisirCible(Rayon(id: 'r3', libelle: 'FRIGO'));
      for (final p in _produits.take(3)) {
        lot.ajouter(p);
      }
      final ordre = <String>[];
      var simultanes = 0;
      var max = 0;
      final porte = Completer<void>();
      Future<String?> maj(ProductSearchResult p, Rayon r) async {
        simultanes++;
        if (simultanes > max) max = simultanes;
        await porte.future;
        ordre.add(p.lgFAMILLEID);
        simultanes--;
        if (p.lgFAMILLEID == 'p2') return 'Refusé par le serveur (HTTP 500).';
        if (p.lgFAMILLEID == 'p1') throw Exception('coupure');
        return null;
      }

      final premier = lot.valider(maj);
      expect(lot.envoi, isTrue);
      expect(await lot.valider(maj), isNull, reason: 'second envoi ignoré');
      expect(lot.ajouter(_produits[3]), AjoutLot.envoiEnCours);
      expect(lot.retirer('p3'), isFalse);
      porte.complete();
      final r = (await premier)!;
      expect(ordre, ['p3', 'p2', 'p1']);
      expect(max, 1, reason: 'un seul envoi à la fois');
      expect(r.reussis, 1);
      expect(r.erreurs, 2);
      expect(lot.lignes.map((l) => l.cle), ['p2', 'p1'], reason: 'lignes en erreur gardées pour réessayer');
      expect(lot.lignes.every((l) => l.etat == EtatLigneLot.erreur), isTrue);
      expect(lot.lignes.first.message, 'Refusé par le serveur (HTTP 500).');
      expect(lot.lignes.last.message, contains('Vérifiez la connexion'));
      expect(texteResume(r), '1 produit mis à jour dans FRIGO.\n2 produits en erreur : ils restent dans la liste pour réessayer.');
      expect(lot.envoi, isFalse);
    });
  });

  group('écran', () {
    testWidgets('choix du mode : l\'existant par défaut, « Par emplacement » retenu sur l\'appareil', (t) async {
      final api = _Api();
      await _monter(t, api, mode: null);
      expect(find.text('Produit → emplacement'), findsOneWidget);
      expect(find.text('Par emplacement'), findsOneWidget);
      expect(find.text('Scannez le code du produit ou recherchez-le par nom ou CIP.'), findsOneWidget);
      await t.tap(_cle('mode_parEmplacement'));
      await t.pumpAndSettle();
      expect(_champRayon, findsOneWidget);
      expect((await SharedPreferences.getInstance()).getString(emplacementModePref), 'parEmplacement');
      // Retour à l'existant.
      await t.tap(_cle('mode_parProduit'));
      await t.pumpAndSettle();
      expect(find.text('Scannez le code du produit ou recherchez-le par nom ou CIP.'), findsOneWidget);
    });

    testWidgets('emplacement cible : liste du serveur sans « Tous », recherche au clavier, Entrée sur un seul résultat', (t) async {
      final api = _Api();
      await _monter(t, api);
      expect(_focus('lot_rayon'), isTrue, reason: 'on tape tout de suite l\'emplacement');
      expect(_cle('lot_rayon_r1'), findsOneWidget);
      expect(_cle('lot_rayon_ALL'), findsNothing);
      expect(find.text('Tous'), findsNothing);
      expect(_champ, findsNothing);
      expect(find.text('Valider'), findsNothing);

      await t.enterText(_champRayon, 'etag');
      await t.pumpAndSettle();
      expect(_cle('lot_rayon_r4'), findsOneWidget);
      expect(_cle('lot_rayon_r1'), findsNothing);
      await t.testTextInput.receiveAction(TextInputAction.search);
      await t.pumpAndSettle();
      expect(t.widget<Text>(_cle('lot_cible')).data, 'RÉSERVE ÉTAGÈRE 2');
      expect(_focus('lot_saisie'), isTrue, reason: 'prêt à scanner le premier produit');

      // « Changer » : retour à la liste, emplacement choisi au doigt.
      await t.tap(find.byTooltip('Changer d\'emplacement'));
      await t.pumpAndSettle();
      expect(_focus('lot_rayon'), isTrue);
      await _choisir(t, 'r3');
      expect(t.widget<Text>(_cle('lot_cible')).data, 'FRIGO');
      expect(t.takeException(), isNull);
    });

    testWidgets('ajout par douchette (CIP, DataMatrix), appareil photo et clavier : focus gardé, doublon signalé', (t) async {
      final api = _Api();
      final scanner = _Scanner(['3012345']);
      await _monter(t, api, scanner: scanner);
      await _choisir(t, 'r2');

      // Douchette : CIP + Entrée → ajouté, champ vidé, focus gardé.
      await _scanner(t, '3595583');
      expect(_cle('lot_ligne_p1'), findsOneWidget);
      expect(find.text('Ajouté : FICTIF ALPHA 1000MG CP B/8'), findsOneWidget);
      expect(find.text('Actuel : RAYON A1'), findsOneWidget, reason: 'emplacement actuel affiché');
      expect(_texteChamp(t), isEmpty);
      expect(_focus('lot_saisie'), isTrue);

      // Doublon : non ajouté, signalé, focus gardé.
      await _scanner(t, '3595583');
      expect(_cle('lot_ligne_p1'), findsOneWidget);
      expect(find.textContaining('Déjà dans la liste : FICTIF ALPHA 1000MG CP B/8'), findsOneWidget);
      expect(find.text('1 produit dans la liste'), findsOneWidget);
      expect(_focus('lot_saisie'), isTrue);

      // DataMatrix GS1 (GTIN 03400934009365 ⇒ CIP7 3400936, lot, péremption) : lecture commune des codes.
      await _scanner(t, '0103400934009365\u001d17271231\u001d10LOTFICTIF');
      expect(_cle('lot_ligne_p2'), findsOneWidget);
      expect(find.text('Emplacement actuel inconnu'), findsOneWidget);
      expect(_focus('lot_saisie'), isTrue);

      // Clavier : lettres et chiffres, plusieurs résultats → liste, toucher pour ajouter ; le champ garde le focus.
      await _taper(t, 'alpha 5');
      expect(_cle('lot_resultat_p4'), findsOneWidget);
      await t.tap(_cle('lot_resultat_p4'));
      await t.pumpAndSettle();
      expect(_cle('lot_ligne_p4'), findsOneWidget);
      expect(_texteChamp(t), isEmpty);
      expect(_focus('lot_saisie'), isTrue);

      // Clavier puis Entrée sur un seul résultat : ajouté directement.
      await t.enterText(_champ, 'beta');
      await t.testTextInput.receiveAction(TextInputAction.search);
      await t.pumpAndSettle();
      expect(find.textContaining('Déjà dans la liste : FICTIF BETA'), findsOneWidget);

      // Appareil photo.
      await t.tap(find.byTooltip('Scanner avec l\'appareil photo'));
      await t.pumpAndSettle();
      expect(_cle('lot_ligne_p3'), findsOneWidget);
      expect(find.text('4 produits dans la liste'), findsOneWidget);
      expect(_focus('lot_saisie'), isTrue);

      // Code inconnu : message, rien d'ajouté, champ prêt pour le suivant.
      await _scanner(t, '9999999');
      expect(find.textContaining('9999999 introuvable'), findsOneWidget);
      expect(_texteChamp(t), isEmpty);
      expect(_focus('lot_saisie'), isTrue);

      // Retirer une ligne.
      await t.tap(find.descendant(of: _cle('lot_ligne_p4'), matching: find.byTooltip('Retirer')));
      await t.pumpAndSettle();
      expect(_cle('lot_ligne_p4'), findsNothing);
      expect(find.text('3 produits dans la liste'), findsOneWidget);
      expect(api.envois, isEmpty, reason: 'rien n\'est envoyé avant « Valider »');
      expect(t.takeException(), isNull);
    });

    testWidgets('scans rapides : aucun code perdu (file)', (t) async {
      final api = _Api();
      await _monter(t, api);
      await _choisir(t, 'r3');
      await t.enterText(_champ, '3595583');
      await t.testTextInput.receiveAction(TextInputAction.search);
      await t.enterText(_champ, '3400936');
      await t.testTextInput.receiveAction(TextInputAction.search);
      await t.enterText(_champ, '3012345');
      await t.testTextInput.receiveAction(TextInputAction.search);
      await t.pumpAndSettle();
      expect(find.text('3 produits dans la liste'), findsOneWidget);
      for (final id in ['p1', 'p2', 'p3']) {
        expect(find.byKey(ValueKey('lot_ligne_$id'), skipOffstage: false), findsOneWidget, reason: id);
      }
      expect(_focus('lot_saisie'), isTrue);
    });

    testWidgets('validation : confirmation, un par un, erreur au milieu, résumé, lignes en erreur gardées', (t) async {
      final api = _Api()..erreurs['p2'] = 'Refusé par le serveur (HTTP 500).';
      await _monter(t, api);
      await _choisir(t, 'r3');
      for (final c in ['3595583', '3400936', '3595584']) {
        await _scanner(t, c);
      }
      expect(find.text('Valider (3)'), findsOneWidget);

      await t.tap(_cle('lot_valider'));
      await t.pumpAndSettle();
      expect(find.text('Mettre 3 produits dans FRIGO ?'), findsOneWidget);
      await t.tap(find.text('Annuler'));
      await t.pumpAndSettle();
      expect(api.lancees, isEmpty);

      api.porte = Completer<void>();
      await t.tap(_cle('lot_valider'));
      await t.pumpAndSettle();
      await t.tap(find.text('Mettre à jour'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400)); // fenêtre de confirmation refermée
      // Envoi en cours : progression, bouton désactivé (pas de double envoi), retrait impossible.
      expect(_cle('lot_progression'), findsOneWidget);
      expect(find.text('0 / 3'), findsOneWidget);
      expect(t.widget<ElevatedButton>(find.ancestor(of: find.text('Envoi en cours…'), matching: find.byWidgetPredicate((w) => w is ElevatedButton))).onPressed, isNull);
      await t.tap(_cle('lot_valider'), warnIfMissed: false);
      await t.pump();
      expect(find.text('Mettre 3 produits dans FRIGO ?'), findsNothing);
      expect(api.lancees, ['p4'], reason: 'le premier de la liste, seul');
      api.porte!.complete();
      await t.pumpAndSettle();

      expect(api.envois, ['p4→r3', 'p2→r3', 'p1→r3'], reason: 'tous envoyés malgré l\'erreur du 2e');
      expect(api.maxSimultanes, 1);
      expect(find.text('Terminé avec des erreurs'), findsOneWidget);
      expect(find.text('2 produits mis à jour dans FRIGO.\n1 produit en erreur : il reste dans la liste pour réessayer.'), findsOneWidget);
      await t.tap(find.text('OK'));
      await t.pumpAndSettle();
      expect(_cle('lot_ligne_p4'), findsNothing);
      expect(_cle('lot_ligne_p1'), findsNothing);
      expect(_cle('lot_ligne_p2'), findsOneWidget);
      expect(find.text('Refusé par le serveur (HTTP 500).'), findsOneWidget);
      expect(_focus('lot_saisie'), isTrue);

      // Réessayer : la ligne en erreur repart seule.
      api.erreurs.clear();
      await t.tap(_cle('lot_valider'));
      await t.pumpAndSettle();
      expect(find.text('Mettre 1 produit dans FRIGO ?'), findsOneWidget);
      await t.tap(find.text('Mettre à jour'));
      await t.pumpAndSettle();
      expect(api.envois.last, 'p2→r3');
      expect(find.text('Mise à jour terminée'), findsOneWidget);
      await t.tap(find.text('OK'));
      await t.pumpAndSettle();
      expect(find.textContaining('Scannez les produits à ranger dans FRIGO'), findsOneWidget);
      expect(find.text('Valider'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('pas de double envoi : double toucher sur « Valider » = une seule confirmation, un seul envoi', (t) async {
      final api = _Api();
      await _monter(t, api);
      await _choisir(t, 'r1');
      await _scanner(t, '3400936');
      await t.tap(_cle('lot_valider'));
      await t.tap(_cle('lot_valider'), warnIfMissed: false);
      await t.pumpAndSettle();
      expect(find.text('Mettre 1 produit dans RAYON A1 ?'), findsOneWidget);
      await t.tap(find.text('Mettre à jour'));
      await t.pumpAndSettle();
      expect(api.envois, ['p2→r1']);
      await t.tap(find.text('OK'));
      await t.pumpAndSettle();
      expect(api.envois, hasLength(1));
    });

    testWidgets('quitter avec une liste non validée : confirmation', (t) async {
      final api = _Api();
      await _monter(t, api);
      await _choisir(t, 'r1');
      await _scanner(t, '3400936');
      final nav = t.state<NavigatorState>(find.byType(Navigator).first);
      unawaited(nav.maybePop());
      await t.pumpAndSettle();
      expect(find.text('Quitter sans valider ?'), findsOneWidget);
      await t.tap(find.text('Rester'));
      await t.pumpAndSettle();
      expect(_cle('lot_ligne_p2'), findsOneWidget);
    });
  });

  group('affichage (aucun débordement)', () {
    final tailles = {
      '360 dp, texte × 1,3': (const Size(360, 740), 1.3),
      'Sunmi (360 × 640)': (const Size(360, 640), 1.0),
      'Sunmi, texte × 1,3': (const Size(360, 640), 1.3),
      'tablette (800 × 1280)': (const Size(800, 1280), 1.0),
    };
    for (final e in tailles.entries) {
      for (final style in ListPresentation.values) {
        testWidgets('${e.key}, ${style.name} : liste des emplacements, produits, envoi, résumé', (t) async {
          final api = _Api()..erreurs['p1'] = 'Refusé par le serveur (HTTP 500).';
          await _monter(t, api, style: style, taille: e.value.$1, texte: e.value.$2);
          expect(t.takeException(), isNull);
          await _choisir(t, 'r2');
          expect(t.takeException(), isNull);
          for (final c in ['3595583', '3400936', '3012345']) {
            await _scanner(t, c);
          }
          await _scanner(t, '3595583'); // doublon : bandeau
          expect(t.takeException(), isNull);
          await _taper(t, 'fictif');
          expect(t.takeException(), isNull);
          await t.tap(find.byTooltip('Effacer'));
          await t.pumpAndSettle();
          api.porte = Completer<void>();
          await t.tap(_cle('lot_valider'));
          await t.pumpAndSettle();
          await t.tap(find.text('Mettre à jour'));
          await t.pump();
          await t.pump(const Duration(milliseconds: 400));
          expect(_cle('lot_progression'), findsOneWidget);
          expect(t.takeException(), isNull);
          api.porte!.complete();
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          await t.tap(find.text('OK'));
          await t.pumpAndSettle();
          expect(find.text('Refusé par le serveur (HTTP 500).', skipOffstage: false), findsOneWidget);
          expect(t.takeException(), isNull);
        });
      }
    }
  });
}
