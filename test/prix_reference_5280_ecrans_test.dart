// 5.28.0 — prix de référence à la caisse, réponse du serveur du 25/12/2026 : ÉCRANS de la vente assurance (écran
// réel, serveur fictif en mémoire ; le même parcours en vrai HTTP est dans prix_reference_5280_integration_test).
//  1. autre assurance déjà en premier : « ASSUREUR A passe déjà en premier sur cette ligne. », ni question ni
//     « Confirmer », aucun POST …/parts ; 400 sur …/parts : motif tel quel, sans montants, question retirée ;
//  2. prix modifié non enregistré : question sans montants + « Les montants seront affichés une fois le prix
//     enregistré. », aucun POST …/parts ;
//  3. après le passage : « Répartition enregistrée » (avant de POST …/parts) dans le panneau et sous la ligne ;
//  4. `plafonne` : « · avant son plafond » (panier et panneau), jamais « plafonné » ;
//  5. 200 sans net, net relu en échec : message, ENCAISSER désactivé, « Réessayer » le réactive.
// Données fictives seulement.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:prestige_vente_app/horsligne/horsligne.dart';
import 'package:prestige_vente_app/utils/constants.dart';
import 'package:prestige_vente_app/ventes/assurance/prise_en_charge_panel.dart';
import 'package:prestige_vente_app/ventes/assurance/prix_reference.dart';
import 'package:prestige_vente_app/ventes/core/vente_gateway.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'outils/prix_reference_ecran.dart';
import 'outils/prix_reference_fictif.dart';

Finder get _panneau => find.byKey(const ValueKey('pec-panneau'));
Finder get _enregistrer => find.byKey(const ValueKey('pec-enregistrer'));
Finder get _confirmer => find.byKey(const ValueKey('pec-confirmer'));
Finder get _fermer => find.byKey(const ValueKey('pec-fermer'));
Finder get _message => find.byKey(const ValueKey('pec-message'));
Finder get _avantApres => find.byKey(const ValueKey('pec-avant-apres'));
Finder get _repPanneau => find.byKey(const ValueKey('pec-repartition'));
Finder get _repPanier => find.byKey(const ValueKey('ligne-repartition'));
Finder get _encaisser => find.byKey(const ValueKey('assurance-valider'));
Finder _taux(String tp) => find.byKey(ValueKey('pec-taux-$tp'));
Finder _valeur(String tp) => find.byKey(ValueKey('pec-valeur-$tp'));

String _texte(WidgetTester t, Finder f) => t.widget<Text>(f).textSpan?.toPlainText() ?? t.widget<Text>(f).data ?? '';
String _texteMessage(WidgetTester t) => [for (final e in find.descendant(of: _message, matching: find.byType(Text)).evaluate()) _texte(t, find.byWidget(e.widget))].join('\n');
bool _actif(WidgetTester t, Finder f) => t.widget<ButtonStyleButton>(f).onPressed != null;

const _question = 'MUTUELLE B paiera 100 % de sa base sur cette ligne, avant les autres assurances (cette vente seulement).';

/// Serveur fictif dont POST …/parts répond 400 (correction 1 proposée), lu par l'interface de la 5.28.
class GwRefusParts extends GatewayPrixReferenceFictive implements ApercuPremierGateway {
  final String motif;
  GwRefusParts(this.motif);

  @override
  Future<ApercuPremier?> apercuPremier(
      {required String venteId, required String detailId, required String tiersPayantId, required int valeur, required List<VenteTp> tierspayants}) async {
    appels.add('POST parts $detailId $tiersPayantId $valeur');
    return ApercuPremier.refus(motif);
  }
}

Future<void> _b100(WidgetTester t, {String? prix}) async {
  await ouvrirPriseEnCharge(t);
  if (prix != null) await t.enterText(_valeur('TP-B'), prix);
  await t.enterText(_taux('TP-B'), '100');
  await t.pump();
  await t.tap(_enregistrer);
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));
  setUp(() => SharedPreferences.setMockInitialValues({'enabled_payment_method_ids': ['1']}));
  tearDown(() => HorsLigne.instance.monitor.goOnline());

  group('1. autre assurance déjà en premier', () {
    testWidgets('message avec le nom de l\'organisme, ni question ni « Confirmer », aucun POST …/parts, rien envoyé', (t) async {
      ecranFictif(t, const Size(360, 720));
      final gw = GatewayPrixReferenceFictive()..avecParts = true;
      gw.premier['L1'] = 'TP-A';
      await ouvrirPanierAssurance(t, gw, const [tpA, tpB]);
      await _b100(t);
      expect(_texteMessage(t), 'ASSUREUR A passe déjà en premier sur cette ligne.');
      expect(_confirmer, findsNothing);
      expect(_avantApres, findsNothing);
      expect(gw.appels.where((a) => a.startsWith('POST parts')), isEmpty);
      expect(gw.ecritures, 0);
      expect(_panneau, findsOneWidget);
      expect(t.widget<TextField>(_taux('TP-B')).controller!.text, '100', reason: 'saisie gardée');
      expect(t.takeException(), isNull);
    });

    testWidgets('400 sur POST …/parts : motif du serveur tel quel, sans montants, question retirée', (t) async {
      ecranFictif(t, const Size(360, 720));
      final gw = GwRefusParts('Une autre assurance passe déjà en premier sur cette ligne (fictif).')..avecParts = true;
      await ouvrirPanierAssurance(t, gw, const [tpA, tpB]);
      await _b100(t);
      expect(_texteMessage(t), 'Une autre assurance passe déjà en premier sur cette ligne (fictif).');
      expect(_avantApres, findsNothing);
      expect(_confirmer, findsNothing);
      expect(_enregistrer, findsOneWidget);
      expect(gw.ecritures, 0);
    });
  });

  group('2. prix changé non enregistré', () {
    testWidgets('question sans montants, phrase ajoutée, aucun POST …/parts ; « Confirmer » envoie prix puis premier', (t) async {
      ecranFictif(t, const Size(360, 720));
      final gw = GatewayPrixReferenceFictive()..avecParts = true;
      await ouvrirPanierAssurance(t, gw, const [tpA, tpB]);
      await _b100(t, prix: '900');
      expect(_texteMessage(t), '$_question Les montants seront affichés une fois le prix enregistré.');
      expect(_avantApres, findsNothing);
      expect(gw.appels.where((a) => a.startsWith('POST parts')), isEmpty);
      expect(gw.ecritures, 0);
      await t.pump(delaiConfirmationPremier);
      await t.tap(_confirmer);
      await t.pumpAndSettle();
      expect(gw.appels.where((a) => a.startsWith('PUT ')), ['PUT saisie L1 TP-B 900 20', 'PUT premier L1 TP-B']);
    });

    testWidgets('prix inchangé : question d\'avant, avec l\'aperçu « avant → après » (5.21)', (t) async {
      ecranFictif(t, const Size(360, 720));
      final gw = GatewayPrixReferenceFictive()..avecParts = true;
      await ouvrirPanierAssurance(t, gw, const [tpA, tpB]);
      await _b100(t);
      expect(_texteMessage(t), contains(_question));
      expect(_texteMessage(t), isNot(contains('Les montants seront affichés')));
      expect(_avantApres, findsOneWidget);
    });
  });

  group('3. après le passage', () {
    testWidgets('« Répartition enregistrée » (avant de POST …/parts) dans le panneau et sous la ligne', (t) async {
      ecranFictif(t, const Size(360, 900)); // ligne plus haute (répartition) : « Modifier » reste au-dessus du pied
      final gw = GatewayPrixReferenceFictive()..avecParts = true;
      await ouvrirPanierAssurance(t, gw, const [tpA, tpB]);
      await _b100(t);
      await t.pump(delaiConfirmationPremier);
      await t.tap(_confirmer);
      await t.pumpAndSettle();
      expect(gw.appels.where((a) => a.startsWith('PUT ') || a.startsWith('POST parts')),
          ['POST parts L1 TP-B 1000', 'PUT premier L1 TP-B', 'POST parts L1 TP-B 1000'], reason: 'aperçu, passage, une relecture');
      expect(_panneau, findsNothing);
      expect(_repPanier, findsOneWidget);
      expect(_texte(t, find.byKey(const ValueKey('ligne-repartition-montants-TP-B'))), '${Constants.formatNumber(1000)} demandé, ${Constants.formatNumber(1000)} pris en charge');
      await ouvrirPriseEnCharge(t);
      expect(_repPanneau, findsOneWidget);
      expect(find.descendant(of: _repPanneau, matching: find.text('Répartition enregistrée')), findsOneWidget);
    });

    testWidgets('relecture en échec : rien d\'affiché, panneau fermé (passage réussi)', (t) async {
      ecranFictif(t, const Size(360, 720));
      final gw = GatewayPrixReferenceFictive();
      await ouvrirPanierAssurance(t, gw, const [tpA, tpB]);
      await _b100(t);
      await t.pump(delaiConfirmationPremier);
      await t.tap(_confirmer);
      await t.pumpAndSettle();
      expect(_panneau, findsNothing);
      expect(_repPanier, findsNothing);
    });
  });

  group('4. `plafonne` : indicateur de vente', () {
    testWidgets('« · avant son plafond » sous la ligne et dans le panneau, jamais « plafonné »', (t) async {
      ecranFictif(t, const Size(360, 720));
      final gw = GatewayPrixReferenceFictive()
        ..avecParts = true
        ..plafonnes.add('TP-B');
      await ouvrirPanierAssurance(t, gw, const [tpA, tpB]);
      await ouvrirPriseEnCharge(t);
      await t.enterText(_taux('TP-B'), '80');
      await t.pump();
      await t.tap(_enregistrer);
      await t.pumpAndSettle();
      expect(find.descendant(of: _repPanneau, matching: find.textContaining('· avant son plafond', findRichText: true)), findsOneWidget);
      await t.tap(_fermer);
      await t.pumpAndSettle();
      expect(_texte(t, find.byKey(const ValueKey('ligne-repartition-montants-TP-B'))), '800 demandé, 200 pris en charge · avant son plafond');
      expect(_texte(t, find.byKey(const ValueKey('ligne-repartition-montants-TP-A'))), isNot(contains('plafond')));
      expect(find.textContaining('plafonné', findRichText: true), findsNothing);
    });
  });

  group('5. réponse sans net, net relu en échec', () {
    testWidgets('message, ENCAISSER désactivé, bandeau « Réessayer » ; net rendu → ENCAISSER actif', (t) async {
      ecranFictif(t, const Size(360, 720));
      final gw = GatewayPrixReferenceFictive();
      await ouvrirPanierAssurance(t, gw, const [tpA, tpB]);
      expect(_actif(t, _encaisser), isTrue);
      gw
        ..sansNetProchain = true
        ..netEnEchec = true;
      await ouvrirPriseEnCharge(t);
      await t.enterText(_taux('TP-B'), '80');
      await t.pump();
      await t.tap(_enregistrer);
      await t.pumpAndSettle();
      expect(_texteMessage(t),
          'Prise en charge enregistrée, mais le net à payer n\'a pas été recalculé. Encaissement impossible tant qu\'il n\'est pas à jour : touchez « Réessayer ».');
      await t.tap(_fermer);
      await t.pumpAndSettle();
      expect(_actif(t, _encaisser), isFalse);
      expect(find.textContaining('Net à payer non calculé'), findsOneWidget);
      await t.tap(find.text('Réessayer'));
      await t.pumpAndSettle();
      expect(_actif(t, _encaisser), isFalse, reason: 'toujours en échec');
      gw.netEnEchec = false;
      await t.tap(find.text('Réessayer'));
      await t.pumpAndSettle();
      expect(_actif(t, _encaisser), isTrue);
      expect(find.textContaining('Net à payer non calculé'), findsNothing);
    });

    testWidgets('net absent mais relu : aucun message, panneau fermé, ENCAISSER actif', (t) async {
      ecranFictif(t, const Size(360, 720));
      final gw = GatewayPrixReferenceFictive();
      await ouvrirPanierAssurance(t, gw, const [tpA, tpB]);
      gw.sansNetProchain = true;
      await ouvrirPriseEnCharge(t);
      await t.enterText(_taux('TP-B'), '80');
      await t.pump();
      await t.tap(_enregistrer);
      await t.pumpAndSettle();
      expect(_panneau, findsNothing);
      expect(_actif(t, _encaisser), isTrue);
    });
  });
}
