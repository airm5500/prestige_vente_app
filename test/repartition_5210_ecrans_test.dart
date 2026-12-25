// 5.21.0 — répartition entre assurances (prix de référence) : ÉCRANS de la vente assurance.
//  - non-régression : serveur sans `parts` (officine non mise à jour), `parts` vide, POST …/parts absent ou en échec :
//    panier, panneau et confirmation exactement ceux de la 5.20.0 ;
//  - après un enregistrement : sous la ligne du panier (A / B / C) et dans le panneau, par assurance, montant demandé,
//    part prise en charge, « plafonné » ; montants du serveur seulement ;
//  - confirmation « passe en premier » : « avant → après » par assurance (POST …/parts, lecture seule), rien
//    d'envoyé avant « Confirmer », délai de 0,7 s inchangé, aperçu lent sans blocage, prix changé → pas d'aperçu ;
//  - ergonomie : 360 × 640, 320 × 568, texte × 1,3, clavier ouvert, nom d'assurance long.
// Données fictives seulement.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:prestige_vente_app/horsligne/horsligne.dart';
import 'package:prestige_vente_app/utils/constants.dart';
import 'package:prestige_vente_app/ventes/assurance/prise_en_charge_panel.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'outils/prix_reference_ecran.dart';
import 'outils/prix_reference_fictif.dart';

Finder get _panneau => find.byKey(const ValueKey('pec-panneau'));
Finder get _enregistrer => find.byKey(const ValueKey('pec-enregistrer'));
Finder get _confirmer => find.byKey(const ValueKey('pec-confirmer'));
Finder get _fermer => find.byKey(const ValueKey('pec-fermer'));
Finder get _message => find.byKey(const ValueKey('pec-message'));
Finder get _repPanier => find.byKey(const ValueKey('ligne-repartition'));
Finder get _repPanneau => find.byKey(const ValueKey('pec-repartition'));
Finder get _avantApres => find.byKey(const ValueKey('pec-avant-apres'));
Finder _taux(String tp) => find.byKey(ValueKey('pec-taux-$tp'));
Finder _valeur(String tp) => find.byKey(ValueKey('pec-valeur-$tp'));

bool _actif(WidgetTester t, Finder f) => t.widget<ButtonStyleButton>(f).onPressed != null;

String _texte(WidgetTester t, Finder f) => t.widget<Text>(f).textSpan?.toPlainText() ?? t.widget<Text>(f).data ?? '';

String _f(int n) => Constants.formatNumber(n);

(String, String) _ligne(WidgetTester t, String tp) =>
    (_texte(t, find.byKey(ValueKey('ligne-repartition-nom-$tp'))), _texte(t, find.byKey(ValueKey('ligne-repartition-montants-$tp'))));

/// B à 80 % quand A a 80 % : le serveur limite B au reste (avertissement, panneau ouvert), puis « Fermer ».
Future<void> _bA80(WidgetTester t, {bool fermer = true}) async {
  await ouvrirPriseEnCharge(t);
  await t.enterText(_taux('TP-B'), '80');
  await t.pump();
  await t.tap(_enregistrer);
  await t.pumpAndSettle();
  if (fermer) {
    await t.tap(_fermer);
    await t.pumpAndSettle();
  }
}

/// Erreurs Flutter (débordements compris) pendant [corps].
Future<List<String>> _erreurs(Future<void> Function() corps) async {
  final erreurs = <String>[];
  final avant = FlutterError.onError;
  FlutterError.onError = (d) => erreurs.add(d.exceptionAsString());
  try {
    await corps();
  } finally {
    FlutterError.onError = avant;
  }
  return erreurs;
}

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));
  setUp(() => SharedPreferences.setMockInitialValues({'enabled_payment_method_ids': ['1']}));
  tearDown(() => HorsLigne.instance.monitor.goOnline());

  group('non-régression : serveur sans `parts`', () {
    for (final style in ListPresentation.values) {
      testWidgets('enregistrement sans `parts` : panier de la 5.20.0, aucune répartition — ${style.label}', (t) async {
        ecranFictif(t, const Size(360, 720));
        final gw = GatewayPrixReferenceFictive();
        await ouvrirPanierAssurance(t, gw, const [tpA, tpB], style: style);
        await ouvrirPriseEnCharge(t);
        await t.enterText(_taux('TP-B'), '80');
        await t.pump();
        await t.tap(_enregistrer);
        await t.pumpAndSettle();
        expect(_panneau, findsNothing, reason: 'succès sans message : panneau fermé (5.20.0)');
        expect(_repPanier, findsNothing);
        expect(find.byKey(const ValueKey('ligne-prise-en-charge')), findsOneWidget);
        expect(gw.appels.where((a) => a.startsWith('POST parts')), isEmpty);
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('`parts` vide : rien de plus', (t) async {
      ecranFictif(t, const Size(360, 720));
      final gw = GatewayPrixReferenceFictive()
        ..avecParts = true
        ..partsVides = true;
      await ouvrirPanierAssurance(t, gw, const [tpA, tpB]);
      await ouvrirPriseEnCharge(t);
      await t.enterText(_taux('TP-B'), '80');
      await t.pump();
      await t.tap(_enregistrer);
      await t.pumpAndSettle();
      expect(_panneau, findsNothing);
      expect(_repPanier, findsNothing);
    });

    testWidgets('POST …/parts absent (404) : confirmation exactement celle de la 5.20.0', (t) async {
      ecranFictif(t, const Size(360, 720));
      final gw = GatewayPrixReferenceFictive();
      await ouvrirPanierAssurance(t, gw, const [tpA, tpB]);
      await ouvrirPriseEnCharge(t);
      await t.enterText(_taux('TP-B'), '100');
      await t.pump();
      await t.tap(_enregistrer);
      await t.pumpAndSettle();
      expect(_texte(t, find.descendant(of: _message, matching: find.byType(Text)).first),
          'MUTUELLE B paiera 100 % de sa base sur cette ligne, avant les autres assurances (cette vente seulement).');
      expect(find.descendant(of: _message, matching: find.byType(Text)), findsOneWidget, reason: 'aucune ligne de plus');
      expect(_avantApres, findsNothing);
      expect(gw.ecritures, 0);
      await t.pump(delaiConfirmationPremier);
      await t.tap(_confirmer);
      await t.pumpAndSettle();
      expect(gw.appels.where((a) => a.startsWith('PUT ')), ['PUT premier L1 TP-B']);
    });

    testWidgets('POST …/parts en échec (403, réseau) : aucun message d\'erreur, confirmation possible', (t) async {
      ecranFictif(t, const Size(360, 720));
      final gw = GatewayPrixReferenceFictive()
        ..avecParts = true
        ..partsPremierEnEchec = true;
      await ouvrirPanierAssurance(t, gw, const [tpA, tpB]);
      await ouvrirPriseEnCharge(t);
      await t.enterText(_taux('TP-B'), '100');
      await t.pump();
      await t.tap(_enregistrer);
      await t.pumpAndSettle();
      expect(_avantApres, findsNothing);
      expect(find.descendant(of: _message, matching: find.byType(Text)), findsOneWidget);
      await t.pump(delaiConfirmationPremier);
      expect(_actif(t, _confirmer), isTrue);
      expect(gw.ecritures, 0);
    });
  });

  group('répartition après un enregistrement', () {
    for (final style in ListPresentation.values) {
      testWidgets('sous la ligne du panier : par assurance, demandé et pris en charge — ${style.label}', (t) async {
        ecranFictif(t, const Size(360, 720));
        final gw = GatewayPrixReferenceFictive()..avecParts = true;
        await ouvrirPanierAssurance(t, gw, const [tpA, tpB], style: style);
        await _bA80(t);
        expect(_repPanier, findsOneWidget);
        expect(_ligne(t, 'TP-A'), ('ASSUREUR A', '800 demandé, 800 pris en charge'));
        expect(_ligne(t, 'TP-B'), ('MUTUELLE B', '800 demandé, 200 pris en charge'));
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('dans le panneau : « Répartition enregistrée » avec l\'avertissement, montants du serveur', (t) async {
      ecranFictif(t, const Size(360, 900)); // panier plus haut avec la répartition (police de test)
      final gw = GatewayPrixReferenceFictive()..avecParts = true;
      await ouvrirPanierAssurance(t, gw, const [tpA, tpB]);
      await _bA80(t, fermer: false);
      expect(_panneau, findsOneWidget);
      expect(find.textContaining('mais il ne reste que 200 à payer sur cette ligne'), findsOneWidget, reason: 'avertissement de la 5.20.0 gardé');
      expect(_repPanneau, findsOneWidget);
      expect(find.descendant(of: find.byKey(const ValueKey('pec-repartition-TP-B')), matching: find.text('MUTUELLE B')), findsOneWidget);
      expect(find.descendant(of: find.byKey(const ValueKey('pec-repartition-TP-B')), matching: find.textContaining('800 demandé, 200 pris en charge')),
          findsOneWidget);
      // Rouvert plus tard : toujours là tant que rien n'a bougé.
      await t.tap(_fermer);
      await t.pumpAndSettle();
      await ouvrirPriseEnCharge(t);
      expect(_repPanneau, findsOneWidget);
    });

    // 5.28.0 : `plafonne` est un indicateur de VENTE → « · avant son plafond » (avant : « · plafonné »).
    testWidgets('« avant son plafond » pour l\'assurance concernée seulement', (t) async {
      ecranFictif(t, const Size(360, 720));
      final gw = GatewayPrixReferenceFictive()
        ..avecParts = true
        ..plafonnes.add('TP-B');
      await ouvrirPanierAssurance(t, gw, const [tpA, tpB]);
      await _bA80(t);
      expect(_ligne(t, 'TP-B'), ('MUTUELLE B', '800 demandé, 200 pris en charge · avant son plafond'));
      expect(_ligne(t, 'TP-A').$2, isNot(contains('plafond')));
    });

    testWidgets('quantité changée ensuite : la répartition disparaît (jamais recalculée)', (t) async {
      ecranFictif(t, const Size(360, 900)); // panier plus haut avec la répartition (police de test)
      final gw = GatewayPrixReferenceFictive()..avecParts = true;
      await ouvrirPanierAssurance(t, gw, const [tpA, tpB]);
      await _bA80(t);
      expect(_repPanier, findsOneWidget);
      await modifierPremiereLigne(t);
      final qte = find.descendant(of: find.byKey(const ValueKey('ligne-dialogue')), matching: find.byType(TextFormField)).first;
      await t.enterText(qte, '2');
      await t.tap(find.text('Valider'));
      await t.pumpAndSettle();
      expect(_repPanier, findsNothing);
    });
  });

  group('confirmation « passe en premier » : avant → après', () {
    testWidgets('par assurance, rien d\'envoyé avant « Confirmer », 0,7 s gardé', (t) async {
      ecranFictif(t, const Size(360, 720));
      final gw = GatewayPrixReferenceFictive()..avecParts = true;
      await ouvrirPanierAssurance(t, gw, const [tpA, tpB]);
      await ouvrirPriseEnCharge(t);
      await t.enterText(_taux('TP-B'), '100');
      await t.pump();
      await t.tap(_enregistrer);
      await t.pump();
      // Double appui rapide : sans effet.
      await t.tap(_confirmer, warnIfMissed: false);
      await t.pump(const Duration(milliseconds: 100));
      expect(gw.ecritures, 0);
      expect(_actif(t, _confirmer), isFalse);
      await t.pumpAndSettle();
      expect(_avantApres, findsOneWidget);
      expect(find.descendant(of: _avantApres, matching: find.text('Part')), findsOneWidget);
      String cellule(String cle) => t.widget<Text>(find.byKey(ValueKey(cle))).data!;
      expect([for (final tp in ['TP-A', 'TP-B']) (cellule('pec-avant-apres-nom-$tp'), cellule('pec-avant-$tp'), cellule('pec-apres-$tp'))],
          [('ASSUREUR A', '800', '0'), ('MUTUELLE B', '200', _f(1000))]);
      expect(find.descendant(of: _avantApres, matching: find.text('avant')), findsOneWidget);
      expect(find.descendant(of: _avantApres, matching: find.text('après')), findsOneWidget);
      expect(gw.appels.where((a) => a.startsWith('POST parts')), ['POST parts L1 TP-B 1000']);
      expect(gw.ecritures, 0, reason: 'l\'aperçu n\'écrit rien');
      expect(find.text('Confirmer : MUTUELLE B passe en premier'), findsOneWidget);
      await t.pump(delaiConfirmationPremier);
      await t.tap(_confirmer);
      await t.pumpAndSettle();
      expect(gw.appels.where((a) => a.startsWith('PUT ')), ['PUT premier L1 TP-B']);
      // 5.28.0 (point 3) : …/premier ne rend pas `parts` → une relecture POST …/parts ; son `avant` est affiché
      // (avant 5.28 : rien sous la ligne).
      expect(gw.appels.where((a) => a.startsWith('POST parts')), ['POST parts L1 TP-B 1000', 'POST parts L1 TP-B 1000']);
      expect(_ligne(t, 'TP-B').$2, '${_f(1000)} demandé, ${_f(1000)} pris en charge');
    });

    testWidgets('Annuler : aperçu retiré, rien d\'envoyé', (t) async {
      ecranFictif(t, const Size(360, 720));
      final gw = GatewayPrixReferenceFictive()..avecParts = true;
      await ouvrirPanierAssurance(t, gw, const [tpA, tpB]);
      await ouvrirPriseEnCharge(t);
      await t.enterText(_taux('TP-B'), '100');
      await t.pump();
      await t.tap(_enregistrer);
      await t.pumpAndSettle();
      expect(_avantApres, findsOneWidget);
      await t.tap(find.byKey(const ValueKey('pec-annuler')));
      await t.pumpAndSettle();
      expect(_avantApres, findsNothing);
      expect(gw.ecritures, 0);
    });

    testWidgets('aperçu lent : « Confirmer » prêt après 0,7 s sans l\'attendre ; réponse tardive sans effet', (t) async {
      ecranFictif(t, const Size(360, 720));
      final gw = GatewayPrixReferenceFictive()
        ..avecParts = true
        ..delaiPartsPremier = const Duration(seconds: 5);
      await ouvrirPanierAssurance(t, gw, const [tpA, tpB]);
      await ouvrirPriseEnCharge(t);
      await t.enterText(_taux('TP-B'), '100');
      await t.pump();
      await t.tap(_enregistrer);
      await t.pump(delaiConfirmationPremier + const Duration(milliseconds: 50));
      expect(_actif(t, _confirmer), isTrue, reason: 'pas de blocage');
      expect(_avantApres, findsNothing);
      await t.tap(_confirmer);
      await t.pump(const Duration(seconds: 6));
      await t.pumpAndSettle();
      expect(gw.appels.where((a) => a.startsWith('PUT ')), ['PUT premier L1 TP-B']);
      expect(_avantApres, findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('prix changé aussi : aucun aperçu (le serveur l\'établit avec le prix enregistré), confirmation de la 5.20.0', (t) async {
      ecranFictif(t, const Size(360, 720));
      final gw = GatewayPrixReferenceFictive()..avecParts = true;
      await ouvrirPanierAssurance(t, gw, const [tpA, tpB]);
      await ouvrirPriseEnCharge(t);
      await t.enterText(_valeur('TP-B'), '900');
      await t.enterText(_taux('TP-B'), '100');
      await t.pump();
      await t.tap(_enregistrer);
      await t.pumpAndSettle();
      expect(gw.appels.where((a) => a.startsWith('POST parts')), isEmpty);
      expect(_avantApres, findsNothing);
      await t.pump(delaiConfirmationPremier);
      await t.tap(_confirmer);
      await t.pumpAndSettle();
      expect(gw.appels.where((a) => a.startsWith('PUT ')), ['PUT saisie L1 TP-B 900 20', 'PUT premier L1 TP-B']);
    });

    // 5.28.0 (réponse du serveur du 25/12/2026, point 1) : plus de question ni de « Confirmer » ; refus local avec le nom
    // de l'organisme (avant : question sans aperçu, puis refus du serveur après « Confirmer »).
    testWidgets('autre assurance déjà en premier : aucun aperçu, ni question ni « Confirmer », refus local', (t) async {
      ecranFictif(t, const Size(360, 720));
      final gw = GatewayPrixReferenceFictive()..avecParts = true;
      gw.premier['L1'] = 'TP-A';
      await ouvrirPanierAssurance(t, gw, const [tpA, tpB]);
      await ouvrirPriseEnCharge(t);
      expect(find.byKey(const ValueKey('pec-premier-TP-A')), findsOneWidget);
      await t.enterText(_taux('TP-B'), '100');
      await t.pump();
      await t.tap(_enregistrer);
      await t.pumpAndSettle();
      expect(gw.appels.where((a) => a.startsWith('POST parts')), isEmpty);
      expect(_avantApres, findsNothing);
      expect(_confirmer, findsNothing);
      expect(find.text('ASSUREUR A passe déjà en premier sur cette ligne.'), findsOneWidget);
      expect(gw.ecritures, 0);
    });

    testWidgets('hors ligne : aucun appel, confirmation de la 5.20.0', (t) async {
      ecranFictif(t, const Size(360, 720));
      final gw = GatewayPrixReferenceFictive()..avecParts = true;
      await ouvrirPanierAssurance(t, gw, const [tpA, tpB]);
      await ouvrirPriseEnCharge(t);
      await t.enterText(_taux('TP-B'), '100');
      await t.pump();
      HorsLigne.instance.monitor.goOffline();
      await t.tap(_enregistrer, warnIfMissed: false);
      await t.pumpAndSettle();
      expect(gw.appels.where((a) => a.startsWith('POST parts')), isEmpty);
      expect(_avantApres, findsNothing);
      expect(gw.ecritures, 0);
    });
  });

  group('ergonomie', () {
    for (final (taille, texte) in [(const Size(360, 640), 1.0), (const Size(320, 568), 1.0), (const Size(360, 640), 1.3), (const Size(320, 568), 1.3)]) {
      final nom = '${taille.width.toInt()}×${taille.height.toInt()} texte ×$texte';
      testWidgets('panier : répartition lisible, nom long, sans débordement — $nom', (t) async {
        ecranFictif(t, const Size(360, 720));
        final gw = GatewayPrixReferenceFictive()
          ..avecParts = true
          ..plafonnes.add('TP-L');
        await ouvrirPanierAssurance(t, gw, const [tpA, tpLong]);
        await ouvrirPriseEnCharge(t);
        await t.enterText(_taux('TP-L'), '80');
        await t.pump();
        await t.tap(_enregistrer);
        await t.pumpAndSettle();
        await t.tap(_fermer);
        await t.pumpAndSettle();
        final erreurs = await _erreurs(() async {
          t.view.physicalSize = taille * 2;
          t.platformDispatcher.textScaleFactorTestValue = texte;
          await t.pumpAndSettle();
          await t.ensureVisible(_repPanier);
          await t.pumpAndSettle();
        });
        expect(erreurs, isEmpty, reason: erreurs.join('\n'));
        final r = t.getRect(_repPanier);
        expect(r.left >= 0 && r.right <= taille.width + 0.5, isTrue, reason: '$r');
        expect(_ligne(t, 'TP-L').$2, endsWith('· avant son plafond')); // 5.28.0 : indicateur de vente
        final nom = find.byKey(const ValueKey('ligne-repartition-nom-TP-L')), montants = find.byKey(const ValueKey('ligne-repartition-montants-TP-L'));
        final ligneTexte = 11.5 * 1.25 * texte;
        expect(t.getSize(nom).height, lessThanOrEqualTo(ligneTexte * 1.15 + 1), reason: 'nom long : une ligne');
        expect(t.getSize(montants).height, lessThanOrEqualTo(2 * ligneTexte * 1.15 + 1), reason: 'montants : deux lignes au plus');
      });

      testWidgets('panneau et confirmation, clavier ouvert : message, avant → après et « Confirmer » visibles — $nom', (t) async {
        ecranFictif(t, const Size(360, 720));
        final gw = GatewayPrixReferenceFictive()..avecParts = true;
        await ouvrirPanierAssurance(t, gw, const [tpA, tpLong]);
        await ouvrirPriseEnCharge(t);
        t.view.physicalSize = taille * 2;
        t.platformDispatcher.textScaleFactorTestValue = texte;
        await t.pumpAndSettle();
        final clavier = taille.height * 0.45;
        final limite = taille.height - clavier;
        final mesures = <(String, Rect)>[];
        final erreurs = <String>[];
        final avant = FlutterError.onError;
        FlutterError.onError = (d) {
          // L'écran de vente DERRIÈRE le panneau déborde déjà (avant 5.20.0) avec un tel clavier sur 320 × 568 : seul
          // le panneau est jugé ici (même règle que les tests de la 5.20.0).
          final x = d.toDiagnosticsNode().toStringDeep();
          if (!(x.contains('overflowed') && !x.contains('pec-panneau') && x.contains('ContentWidth'))) erreurs.add(d.exceptionAsString());
        };
        try {
          t.view.viewInsets = FakeViewPadding(bottom: clavier * 2);
          await t.pumpAndSettle();
          await t.ensureVisible(_taux('TP-L'));
          await t.pumpAndSettle();
          await t.tap(_taux('TP-L'));
          await t.enterText(_taux('TP-L'), '100');
          await t.pump();
          await t.tap(_enregistrer);
          await t.pumpAndSettle();
          await t.pump(delaiConfirmationPremier);
          // « Avant → après » + message : zone visible au-dessus du clavier et de « Confirmer » ; au-delà de 45 % de la
          // hauteur visible, elle défile (rien n'est jamais caché sous le clavier).
          final zone = find.byKey(const ValueKey('pec-message-defilement'));
          mesures.add(('zone message', t.getRect(zone)));
          mesures.add(('confirmer', t.getRect(_confirmer)));
          expect((t.getRect(_avantApres).top - t.getRect(zone).top).abs() < 24, isTrue, reason: 'tableau « avant / après » en premier, visible');
          expect(t.getRect(find.byKey(const ValueKey('pec-apres-TP-A'))).bottom <= t.getRect(zone).bottom, isTrue, reason: 'première assurance visible sans défiler');
          final derniere = find.byKey(const ValueKey('pec-apres-TP-L'));
          await t.dragUntilVisible(derniere, zone, const Offset(0, -40));
          await t.pumpAndSettle();
          final rz = t.getRect(zone), rl = t.getRect(derniere);
          expect(rl.top >= rz.top - 0.5 && rl.bottom <= rz.bottom + 0.5, isTrue, reason: 'dernière assurance atteinte en faisant défiler ($rl dans $rz)');
          expect(rz.bottom <= t.getRect(_confirmer).top, isTrue, reason: 'message au-dessus de « Confirmer »');
        } finally {
          FlutterError.onError = avant;
        }
        expect(erreurs, isEmpty, reason: erreurs.join('\n'));
        for (final (n, r) in mesures) {
          expect(r.top >= 0 && r.bottom <= limite + 0.5, isTrue, reason: '$n visible au-dessus du clavier ($r, limite $limite)');
        }
        expect(t.getSize(_confirmer).height, greaterThanOrEqualTo(44));
        expect(_actif(t, _confirmer), isTrue);
        expect(gw.ecritures, 0);
      });
    }
  });
}
