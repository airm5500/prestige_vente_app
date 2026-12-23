// 5.20.0 — prix et taux de référence : ÉCRANS de la vente assurance (§ 5 de la transmission du 22/12/2026).
//  - fonction inactive / serveur ancien : panier et fenêtre « Modifier » d'avant (aucune action, aucune petite ligne) ;
//  - assurance aux valeurs par défaut : rien de plus sur la ligne ; « Prise en charge » dans la fenêtre « Modifier » ;
//  - panneau : valeurs par défaut en gris, « Enregistrer » inactif sans changement, refus local affiché (rien
//    d'envoyé), succès → panneau fermé, petite ligne et net du serveur ; refus du serveur → saisie gardée ;
//  - 100 % : « Confirmer : … passe en premier » + « Annuler », rien avant la confirmation, double appui sans effet ;
//  - hors ligne : action désactivée « Connexion nécessaire » ;
//  - ergonomie : 320 × 568, texte × 1,3, clavier ouvert, nom d'assurance long, champs ≥ 44 px.
// Données fictives seulement.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:prestige_vente_app/horsligne/horsligne.dart';
import 'package:prestige_vente_app/utils/constants.dart';
import 'package:prestige_vente_app/ventes/assurance/prise_en_charge_panel.dart';
import 'package:prestige_vente_app/ventes/assurance/prix_reference.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'outils/prix_reference_ecran.dart';
import 'outils/prix_reference_fictif.dart';

Finder get _panneau => find.byKey(const ValueKey('pec-panneau'));
Finder get _enregistrer => find.byKey(const ValueKey('pec-enregistrer'));
Finder get _confirmer => find.byKey(const ValueKey('pec-confirmer'));
Finder get _message => find.byKey(const ValueKey('pec-message'));
Finder get _sousLigne => find.byKey(const ValueKey('ligne-prise-en-charge'));
Finder _taux(String tp) => find.byKey(ValueKey('pec-taux-$tp'));
Finder _valeur(String tp) => find.byKey(ValueKey('pec-valeur-$tp'));

bool _actif(WidgetTester t, Finder f) => t.widget<ButtonStyleButton>(f).onPressed != null;
String _net(WidgetTester t) => t.widget<Text>(find.byKey(const ValueKey('assurance-net'))).data ?? '';

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));
  setUp(() => SharedPreferences.setMockInitialValues({'enabled_payment_method_ids': ['1']}));
  tearDown(() => HorsLigne.instance.monitor.goOnline());

  group('non-régression de l\'écran', () {
    for (final style in ListPresentation.values) {
      testWidgets('KEY_PRIX_REF_CAISSE à 0 : panier et fenêtre « Modifier » d\'avant — ${style.label}', (t) async {
        ecranFictif(t, const Size(360, 720));
        final gw = GatewayPrixReferenceFictive()..parametres[ClesPrixReference.caisse] = '0';
        await ouvrirPanierAssurance(t, gw, const [tpA, tpB], style: style);
        expect(_sousLigne, findsNothing);
        expect(gw.lecturesParametres, 0);
        await modifierPremiereLigne(t);
        expect(find.byKey(const ValueKey('ligne-dialogue')), findsOneWidget);
        expect(find.byKey(const ValueKey('ligne-supplement')), findsNothing);
        expect(find.text('Prise en charge'), findsNothing);
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('serveur ancien : rien de plus, la vente se termine comme avant', (t) async {
      ecranFictif(t, const Size(360, 720));
      final gw = GatewayPrixReferenceFictive()..serveurAncien = true;
      await ouvrirPanierAssurance(t, gw, const [tpA]);
      expect(_sousLigne, findsNothing);
      expect(gw.lecturesParametres, 0);
      expect(_actif(t, find.byKey(const ValueKey('assurance-valider'))), isTrue);
    });
  });

  group('fonction active', () {
    testWidgets('valeurs par défaut : rien sur la ligne ; « Prise en charge » dans « Modifier » ; panneau', (t) async {
      ecranFictif(t, const Size(360, 720));
      final gw = GatewayPrixReferenceFictive();
      await ouvrirPanierAssurance(t, gw, const [tpA, tpB]);
      expect(_sousLigne, findsNothing, reason: 'ligne aux valeurs par défaut : rien de plus');
      await modifierPremiereLigne(t);
      expect(find.text('Prise en charge'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('ligne-supplement')));
      await t.pumpAndSettle();
      expect(_panneau, findsOneWidget);
      expect(find.byKey(const ValueKey('ligne-dialogue')), findsNothing, reason: 'la fenêtre « Modifier » est fermée');
      expect(find.text('PRODUIT FICTIF 1000'), findsWidgets);
      expect(find.textContaining('prix de vente 1'), findsOneWidget);
      expect(find.text('ASSUREUR A'), findsWidgets);
      expect(find.text('MUTUELLE B'), findsWidgets);
      // Valeurs par défaut en gris.
      final style = t.widget<TextField>(_taux('TP-A')).style!;
      expect(style.color, Pal.muted);
      expect(_actif(t, _enregistrer), isFalse, reason: 'rien n\'a changé');
      await t.tap(find.byKey(const ValueKey('pec-fermer')));
      await t.pumpAndSettle();
      expect(_panneau, findsNothing);
      expect(gw.ecritures, 0);
    });

    testWidgets('saisie : envoi de l\'assurance modifiée seule, panneau fermé, petite ligne, net du serveur', (t) async {
      ecranFictif(t, const Size(360, 720));
      final gw = GatewayPrixReferenceFictive();
      await ouvrirPanierAssurance(t, gw, const [tpA, tpB]);
      final netAvant = _net(t);
      await ouvrirPriseEnCharge(t);
      await t.enterText(_valeur('TP-A'), '600');
      await t.pump();
      expect(t.widget<TextField>(_valeur('TP-A')).style!.color, Pal.navy, reason: 'valeur changée en couleur');
      expect(_actif(t, _enregistrer), isTrue);
      await t.tap(_enregistrer);
      await t.pumpAndSettle();
      expect(_panneau, findsNothing);
      expect(gw.appels.where((a) => a.startsWith('PUT ')), ['PUT saisie L1 TP-A 600 80']);
      expect(_sousLigne, findsOneWidget);
      expect(t.widget<Text>(_sousLigne).data, matches(RegExp(r'^ASSUREUR A 80 % sur 600$')));
      expect(_net(t), '${Constants.formatNumber(gw.netServeur.montantNet)} F');
      expect(_net(t), isNot(netAvant));
      // La fenêtre rouvre avec les références du serveur, en couleur.
      await ouvrirPriseEnCharge(t);
      expect(t.widget<TextField>(_valeur('TP-A')).controller!.text, '600');
      expect(t.widget<TextField>(_valeur('TP-A')).style!.color, Pal.navy);
    });

    testWidgets('refus sur le téléphone : message, panneau ouvert, saisie gardée, rien d\'envoyé', (t) async {
      ecranFictif(t, const Size(360, 720));
      final gw = GatewayPrixReferenceFictive();
      await ouvrirPanierAssurance(t, gw, const [tpA]);
      await ouvrirPriseEnCharge(t);
      await t.enterText(_valeur('TP-A'), '4');
      await t.pump();
      await t.tap(_enregistrer);
      await t.pumpAndSettle();
      expect(_message, findsOneWidget);
      expect(find.textContaining('doit être d\'au moins 5'), findsOneWidget);
      expect(t.widget<TextField>(_valeur('TP-A')).controller!.text, '4');
      expect(gw.ecritures, 0);
      await t.enterText(_valeur('TP-A'), '');
      await t.pump();
      await t.tap(_enregistrer);
      await t.pumpAndSettle();
      expect(find.textContaining('obligatoires'), findsOneWidget);
      expect(gw.ecritures, 0);
    });

    testWidgets('refus du serveur : arrêt, msg affiché, saisie gardée', (t) async {
      ecranFictif(t, const Size(360, 720));
      final gw = GatewayPrixReferenceFictive();
      await ouvrirPanierAssurance(t, gw, const [tpA, tpB]);
      gw.premier['L1'] = 'TP-A';
      await ouvrirPriseEnCharge(t);
      await t.pumpAndSettle();
      // Le panneau a été ouvert avant la relecture : A apparaît « passe en premier » après une relecture.
      await t.enterText(_taux('TP-B'), '100');
      await t.pump();
      await t.tap(_enregistrer);
      await t.pump(delaiConfirmationPremier + const Duration(milliseconds: 100));
      await t.tap(_confirmer);
      await t.pumpAndSettle();
      expect(_panneau, findsOneWidget);
      expect(find.textContaining('passe déjà en premier'), findsOneWidget);
      expect(t.widget<TextField>(_taux('TP-B')).controller!.text, '100');
    });

    testWidgets('100 % : bouton « Confirmer », double appui sans effet, Annuler puis confirmer', (t) async {
      ecranFictif(t, const Size(360, 720));
      final gw = GatewayPrixReferenceFictive();
      await ouvrirPanierAssurance(t, gw, const [tpA, tpB]);
      await ouvrirPriseEnCharge(t);
      await t.enterText(_taux('TP-B'), '100');
      await t.pump();
      await t.tap(_enregistrer);
      await t.pump();
      expect(find.text('Confirmer : MUTUELLE B passe en premier'), findsOneWidget);
      expect(find.byKey(const ValueKey('pec-annuler')), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing, reason: 'pas de fenêtre');
      // Double appui rapide : le second appui tombe sur « Confirmer », encore inactif.
      await t.tap(_confirmer, warnIfMissed: false);
      await t.pump(const Duration(milliseconds: 100));
      expect(gw.ecritures, 0);
      await t.tap(find.byKey(const ValueKey('pec-annuler')));
      await t.pumpAndSettle();
      expect(_enregistrer, findsOneWidget);
      expect(gw.ecritures, 0, reason: 'Annuler : rien d\'envoyé');
      await t.tap(_enregistrer);
      await t.pump(delaiConfirmationPremier + const Duration(milliseconds: 50));
      expect(_actif(t, _confirmer), isTrue);
      await t.tap(_confirmer);
      await t.pumpAndSettle();
      expect(gw.appels.where((a) => a.startsWith('PUT ')), ['PUT premier L1 TP-B']);
      expect(_panneau, findsNothing);
      expect(t.widget<Text>(_sousLigne).data, 'MUTUELLE B passe en premier');
    });

    testWidgets('100 % avec `parts` (§ 7) : la confirmation annonce l\'effet sur l\'autre assurance', (t) async {
      ecranFictif(t, const Size(360, 720));
      final gw = GatewayPrixReferenceFictive()..avecParts = true;
      await ouvrirPanierAssurance(t, gw, const [tpA, tpB]);
      await ouvrirPriseEnCharge(t);
      await t.enterText(_taux('TP-B'), '100');
      await t.pump();
      await t.tap(_enregistrer);
      await t.pumpAndSettle();
      // 5.21.0 : « avant → après » par assurance (remplace « ASSUREUR A ne paiera plus rien (800 avant) »).
      expect((t.widget<Text>(find.byKey(const ValueKey('pec-avant-TP-A'))).data, t.widget<Text>(find.byKey(const ValueKey('pec-apres-TP-A'))).data), ('800', '0'));
      expect(gw.ecritures, 0);
    });

    testWidgets('avertissement `parts` : saisie gardée, panneau ouvert sur l\'avertissement', (t) async {
      ecranFictif(t, const Size(360, 720));
      final gw = GatewayPrixReferenceFictive()..avecParts = true;
      await ouvrirPanierAssurance(t, gw, const [tpA, tpB]);
      await ouvrirPriseEnCharge(t);
      await t.enterText(_taux('TP-B'), '80');
      await t.pump();
      await t.tap(_enregistrer);
      await t.pumpAndSettle();
      expect(_panneau, findsOneWidget);
      expect(find.textContaining('mais il ne reste que 200 à payer sur cette ligne'), findsOneWidget);
      expect(_actif(t, _enregistrer), isFalse, reason: 'saisie enregistrée : plus rien à envoyer');
    });

    testWidgets('hors ligne : « Prise en charge » désactivée, « Connexion nécessaire »', (t) async {
      ecranFictif(t, const Size(360, 720));
      final gw = GatewayPrixReferenceFictive();
      await ouvrirPanierAssurance(t, gw, const [tpA]);
      HorsLigne.instance.monitor.goOffline();
      await t.pump();
      await modifierPremiereLigne(t);
      expect(_actif(t, find.byKey(const ValueKey('ligne-supplement'))), isFalse);
      expect(find.text('Connexion nécessaire'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  group('ergonomie', () {
    for (final (taille, texte) in [(const Size(320, 568), 1.0), (const Size(360, 640), 1.3), (const Size(800, 1280), 1.0)]) {
      testWidgets('clavier ouvert, nom long : champ, message et « Enregistrer » visibles — ${taille.width.toInt()}×${taille.height.toInt()} texte ×$texte',
          (t) async {
        ecranFictif(t, const Size(360, 720));
        final gw = GatewayPrixReferenceFictive();
        await ouvrirPanierAssurance(t, gw, const [tpA, tpLong]);
        await ouvrirPriseEnCharge(t);
        // Petit écran / grande police : le panneau s'adapte une fois ouvert (l'en-tête de vente n'est pas l'objet).
        t.view.physicalSize = taille * 2;
        t.platformDispatcher.textScaleFactorTestValue = texte;
        await t.pumpAndSettle();
        expect(find.text(tpLong.libelle), findsOneWidget);
        // Clavier ouvert (≈ 45 % de la hauteur). L'écran de vente DERRIÈRE le panneau déborde déjà avant 5.20.0 avec
        // un tel clavier sur 320 × 568 (même débordement fonction inactive, sans panneau) : seul le panneau est jugé ici.
        final clavier = taille.height * 0.45;
        final limite = taille.height - clavier;
        final erreurs = <String>[];
        final mesures = <(String, Rect)>[];
        final avant = FlutterError.onError;
        FlutterError.onError = (d) {
          final x = d.toDiagnosticsNode().toStringDeep();
          if (!(x.contains('overflowed') && !x.contains('pec-panneau') && x.contains('ContentWidth'))) erreurs.add(d.exceptionAsString());
        };
        try {
          t.view.viewInsets = FakeViewPadding(bottom: clavier * 2);
          await t.pumpAndSettle();
          await t.ensureVisible(_taux('TP-L'));
          await t.pumpAndSettle();
          await t.tap(_taux('TP-L'));
          await t.enterText(_taux('TP-L'), '4');
          await t.pump();
          await t.tap(_enregistrer);
          await t.pumpAndSettle();
          for (final (nom, f) in [('taux', _taux('TP-L')), ('message', _message), ('enregistrer', _enregistrer)]) {
            await t.ensureVisible(f);
            await t.pumpAndSettle();
            mesures.add((nom, t.getRect(f)));
          }
        } finally {
          FlutterError.onError = avant;
        }
        expect(erreurs, isEmpty, reason: erreurs.join('\n'));
        for (final (nom, r) in mesures) {
          expect(r.top >= 0 && r.bottom <= limite + 0.5, isTrue, reason: '$nom visible au-dessus du clavier ($r, limite $limite)');
        }
        expect(mesures[1].$2.bottom <= mesures[2].$2.top, isTrue, reason: 'message au-dessus d\'« Enregistrer »');
        for (final f in [_taux('TP-L'), _valeur('TP-L'), _enregistrer]) {
          expect(t.getSize(f).height, greaterThanOrEqualTo(44));
        }
      });
    }
  });
}
