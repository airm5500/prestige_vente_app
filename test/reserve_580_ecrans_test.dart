// ÉCRANS — 5.8.0 (Réserve) : contrôle d'une suggestion traitée PAR POINTAGE (notice du serveur du 03/12, § 4 et § 5) :
// carte par produit (sorti, théorique de la BONNE destination en petit, « Réel compté », écart coloré), « Suivant »,
// CIP scanné → carte, barre « Pointés x / n · écarts k », « Valider (n à saisir) » inactif, confirmation DANS le
// bouton (rouge 5 s, jamais de fenêtre), observation repliée, un seul envoi, rapport (contrôleur, bilan, observation,
// « Le stock n'a pas été ajusté. »), théorique relu à la validation après une vente, second appareil « déjà
// contrôlée », rapport d'un contrôle d'avant le 03/12, serveur sans la route (ancien contrôle). Sunmi V2s 360 dp et
// tablette. Données fictives.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/droits/droits_modules.dart';
import 'package:prestige_vente_app/reserve/reserve_controle_screen.dart';
import 'package:prestige_vente_app/reserve/reserve_models.dart';
import 'package:prestige_vente_app/reserve/reserve_pointage_screen.dart';

import 'outils/reserve_560_fictive.dart';
import 'outils/reserve_580_fictive.dart';

void _taille(WidgetTester t, Size dp) {
  t.view.physicalSize = dp * 2;
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
}

Widget _app(Widget w) => MaterialApp(home: w);

EnteteSuggestion _entete(ApiPointageFictive api, String id) {
  final s = api.sim.suggestions[id]!;
  return EnteteSuggestion.fromJson(enteteFictif(id: id, ref: s.ref, cat: s.categorie, controlee: s.date != null));
}

Finder _reel(String id) => find.byKey(ValueKey('pointage-reel-$id'));
bool _focus(WidgetTester t, String id) => t.widget<TextField>(_reel(id)).focusNode!.hasFocus;
ElevatedButton _bouton(WidgetTester t) => t.widget<ElevatedButton>(find.byKey(const ValueKey('pointage-valider')));
String _texte(WidgetTester t, Key k) => t.widget<Text>(find.byKey(k)).data!;
Color? _couleur(WidgetTester t, Key k) => t.widget<Text>(find.byKey(k)).style?.color;

Future<void> _saisir(WidgetTester t, String id, String v) async {
  await t.ensureVisible(find.byKey(ValueKey('pointage-reel-$id'), skipOffstage: false));
  await t.pumpAndSettle();
  await t.enterText(_reel(id), v);
  await t.pump();
}

Future<void> _ouvrir(WidgetTester t, ApiPointageFictive api, String id) async {
  await t.pumpWidget(_app(ReserveControleDetailScreen(api: api, entete: _entete(api, id))));
  await t.pumpAndSettle();
}

void main() {
  setUp(() => DroitsModules.instance.fixer(reserveDedie: true, reserveSuggestions: true));
  tearDown(DroitsModules.instance.oublier);

  for (final taille in const [Size(360, 640), Size(1280, 800)]) {
    testWidgets('réserve → rayon : pointage, écarts colorés, Suivant, confirmation dans le bouton, un seul envoi, rapport ($taille)', (t) async {
      _taille(t, taille);
      final api = ApiPointageFictive();
      await t.pumpWidget(_app(ReserveControleScreen(api: api)));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('controle-carte-S-PT-1')));
      await t.pumpAndSettle();
      expect(api.lectures, ['S-PT-1'], reason: 'pointage relu à l\'ouverture');
      expect(find.text('Comptez en rayon'), findsOneWidget);
      expect(find.textContaining('Réserve → Rayon'), findsWidgets);
      expect(_texte(t, const ValueKey('pointage-sorti-D1')), 'Sorti : 4');
      expect(_texte(t, const ValueKey('pointage-theorique-D1')), 'Théorique rayon : 9');
      expect(t.widget<Text>(find.byKey(const ValueKey('pointage-theorique-D1'))).style!.fontSize, lessThan(13));
      expect(find.byKey(const ValueKey('pointage-carte-D4')), findsNothing, reason: 'ligne supprimée absente');
      expect(_focus(t, 'D1'), isTrue, reason: 'première carte ouverte, champ sélectionné');
      expect(_bouton(t).onPressed, isNull);
      expect(find.text('Valider (3 à saisir)'), findsOneWidget);
      expect(_texte(t, const ValueKey('pointage-compteur')), 'Pointés 0 / 3 · écarts 0');

      await _saisir(t, 'D1', '9');
      expect(_texte(t, const ValueKey('pointage-ecart-D1')), 'Écart 0 ✓');
      expect(_couleur(t, const ValueKey('pointage-ecart-D1')), couleurEcart(0));
      await t.testTextInput.receiveAction(TextInputAction.next);
      await t.pumpAndSettle();
      expect(_focus(t, 'D2'), isTrue, reason: '« Suivant » : produit suivant');
      await _saisir(t, 'D2', '3');
      expect(_texte(t, const ValueKey('pointage-ecart-D2')), 'Écart −2');
      expect(_couleur(t, const ValueKey('pointage-ecart-D2')), const Color(0xFFB91C1C));
      await _saisir(t, 'D3', '1');
      expect(_texte(t, const ValueKey('pointage-ecart-D3')), 'Écart +1');
      expect(_couleur(t, const ValueKey('pointage-ecart-D3')), const Color(0xFF1D4ED8));
      expect(_texte(t, const ValueKey('pointage-compteur')), 'Pointés 3 / 3 · écarts 2');
      expect(find.text('Valider le contrôle'), findsOneWidget);

      // Confirmation dans le bouton : rouge 5 s, puis retour ; aucune fenêtre.
      await t.tap(find.byKey(const ValueKey('pointage-valider')));
      await t.pump();
      expect(find.text('Confirmer : valider le contrôle ?'), findsOneWidget);
      expect(_bouton(t).style!.backgroundColor!.resolve({}), const Color(0xFFB91C1C));
      expect(find.byType(AlertDialog), findsNothing);
      expect(api.envois, isEmpty);
      await t.pump(const Duration(seconds: 5));
      expect(find.text('Valider le contrôle'), findsOneWidget);
      expect(api.envois, isEmpty);

      final attente = Completer<void>();
      api.attenteEnvoi = attente.future;
      await t.tap(find.byKey(const ValueKey('pointage-valider')));
      await t.pump();
      await t.tap(find.byKey(const ValueKey('pointage-valider')));
      await t.pump();
      await t.tap(find.byKey(const ValueKey('pointage-valider')), warnIfMissed: false);
      await t.pump();
      attente.complete();
      await t.pumpAndSettle();
      expect(api.envois, hasLength(1), reason: 'un seul envoi');
      expect(api.envois.single.corps['lignes'], [
        {'lg_SUGGESTION_RESERVE_DETAIL_ID': 'D1', 'int_STOCK_REEL': 9},
        {'lg_SUGGESTION_RESERVE_DETAIL_ID': 'D2', 'int_STOCK_REEL': 3},
        {'lg_SUGGESTION_RESERVE_DETAIL_ID': 'D3', 'int_STOCK_REEL': 1},
      ]);
      expect(find.text('Contrôle enregistré : 3 produit(s), 1 conforme(s), 2 en écart (écart total −1, stock non ajusté).'), findsNothing,
          reason: 'message du serveur tel quel (tiret ASCII)');
      expect(find.text('Contrôle enregistré : 3 produit(s), 1 conforme(s), 2 en écart (écart total -1, stock non ajusté).'), findsOneWidget);
      // Rapport relu.
      expect(api.lectures, ['S-PT-1', 'S-PT-1']);
      expect(_texte(t, const ValueKey('rapport-controleur')), 'Contrôlée par Contrôleur Fictif le 03/12/2026 17:42');
      expect(_texte(t, const ValueKey('rapport-bilan')), '3 produits : 1 conforme, 2 en écart, total −1');
      expect(find.text('Le stock n\'a pas été ajusté.'), findsOneWidget);
      expect(_texte(t, const ValueKey('rapport-ecart-D2')), '−2');
      expect(find.text('Conforme'), findsOneWidget);
      expect(find.text('Écart'), findsNWidgets(2));
      expect(api.sim.rayon, {'FA': 9, 'FB': 5, 'FC': 0}, reason: 'aucun mouvement de stock');
      expect(api.sim.reserve, {'FA': 20, 'FB': 7, 'FC': 3});
      expect(api.sim.mouvements, 0);
      expect(t.takeException(), isNull);
      await t.tap(find.byTooltip('Fermer'));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('controle-carte-S-PT-1')), findsNothing, reason: 'liste relue');
    });
  }

  testWidgets('rayon → réserve : théorique de la réserve ; réel à 0 ; réel égal au théorique', (t) async {
    _taille(t, const Size(360, 640));
    final api = ApiPointageFictive();
    await _ouvrir(t, api, 'S-PT-2');
    expect(find.text('Comptez en réserve'), findsOneWidget);
    expect(_texte(t, const ValueKey('pointage-theorique-E1')), 'Théorique réserve : 20');
    expect(_texte(t, const ValueKey('pointage-sorti-E1')), 'Sorti : 6');
    await _saisir(t, 'E1', '0');
    expect(_texte(t, const ValueKey('pointage-ecart-E1')), 'Écart −20');
    await _saisir(t, 'E1', '20');
    expect(_texte(t, const ValueKey('pointage-ecart-E1')), 'Écart 0 ✓');
    await _saisir(t, 'E1', '2,5');
    expect(find.text('Nombre entier attendu'), findsOneWidget);
    expect(_bouton(t).onPressed, isNull, reason: 'saisie invalide : pas pointé');
  });

  testWidgets('observation repliée, envoyée ; vente entre l\'ouverture et la validation : rapport au théorique relu', (t) async {
    _taille(t, const Size(360, 640));
    final api = ApiPointageFictive();
    await _ouvrir(t, api, 'S-PT-1');
    expect(find.byKey(const ValueKey('pointage-observation')), findsNothing);
    for (final (id, v) in const [('D1', '9'), ('D2', '5'), ('D3', '0')]) {
      await _saisir(t, id, v);
    }
    await t.ensureVisible(find.byKey(const ValueKey('pointage-ajouter-observation')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('pointage-ajouter-observation')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('pointage-observation')), 'Deux boîtes vendues pendant le comptage');
    // Vente de 2 boîtes au comptoir pendant le pointage : le serveur relit le rayon à la validation (9 → 7).
    api.avantValidation = () => api.sim.vendre('FA', 2);
    await t.tap(find.byKey(const ValueKey('pointage-valider')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('pointage-valider')));
    await t.pumpAndSettle();
    expect(api.envois.single.corps['observation'], 'Deux boîtes vendues pendant le comptage');
    expect(find.text('Observation : Deux boîtes vendues pendant le comptage'), findsOneWidget);
    expect(_texte(t, const ValueKey('rapport-ecart-D1')), '+2', reason: 'théorique figé à 7 (relu à la validation), réel 9');
    expect(_texte(t, const ValueKey('rapport-bilan')), '3 produits : 2 conformes, 1 en écart, total +2');
  });

  testWidgets('deux appareils : le second reçoit « déjà contrôlée » tel quel, puis voit le rapport du premier', (t) async {
    _taille(t, const Size(360, 640));
    final api = ApiPointageFictive();
    await _ouvrir(t, api, 'S-PT-2');
    await _saisir(t, 'E1', '18');
    api.avantValidation = () {
      api.sim.controleurCourant = 'Autre Poste Fictif';
      api.sim.controler('S-PT-2', {
        'lignes': [
          {'lg_SUGGESTION_RESERVE_DETAIL_ID': 'E1', 'int_STOCK_REEL': 20}
        ]
      });
    };
    await t.tap(find.byKey(const ValueKey('pointage-valider')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('pointage-valider')));
    await t.pumpAndSettle();
    expect(find.text('Cette suggestion a deja ete controlee par Autre Poste Fictif le 03/12/2026 17:42.'), findsOneWidget);
    expect(_texte(t, const ValueKey('rapport-controleur')), 'Contrôlée par Autre Poste Fictif le 03/12/2026 17:42');
    expect(t.widget<Text>(find.byKey(const ValueKey('rapport-reel-E1'))).data, '20', reason: 'le premier contrôleur n\'est jamais remplacé');
  });

  testWidgets('refus du serveur affiché tel quel ; saisies gardées', (t) async {
    _taille(t, const Size(360, 640));
    final api = ApiPointageFictive();
    await _ouvrir(t, api, 'S-PT-2');
    await _saisir(t, 'E1', '18');
    api.avantValidation = () => api.sim.suggestions['S-PT-2']!.statut = 'ANNULEE';
    await t.tap(find.byKey(const ValueKey('pointage-valider')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('pointage-valider')));
    await t.pumpAndSettle();
    expect(find.text('Seule une suggestion traitee peut etre controlee.'), findsOneWidget);
  });

  testWidgets('scan : CIP tapé ou scanné → carte du produit ; douchette dans « Réel compté » ; produit hors suggestion', (t) async {
    _taille(t, const Size(360, 640));
    final api = ApiPointageFictive();
    await t.pumpWidget(_app(ReserveControleDetailScreen(api: api, entete: _entete(api, 'S-PT-1'), scanner: (_) async => '3000002')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('pointage-code')), '3400930000038');
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pumpAndSettle();
    expect(_focus(t, 'D3'), isTrue);
    await t.tap(find.byKey(const ValueKey('pointage-scanner')));
    await t.pumpAndSettle();
    expect(_focus(t, 'D2'), isTrue, reason: 'CIP 7 lu à l\'appareil photo');
    // Douchette : « 9 » déjà saisi sur D1, puis l'EAN de D2 arrive dans le même champ avec Entrée.
    await _saisir(t, 'D1', '9');
    await t.enterText(_reel('D1'), '93400930000021');
    await t.testTextInput.receiveAction(TextInputAction.next);
    await t.pumpAndSettle();
    expect(t.widget<TextField>(_reel('D1')).controller!.text, '9');
    expect(_focus(t, 'D2'), isTrue);
    await t.enterText(find.byKey(const ValueKey('pointage-code')), '3400939999999');
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pumpAndSettle();
    expect(find.text('Ce produit n\'est pas dans cette suggestion (3400939999999).'), findsOneWidget);
  });

  testWidgets('contrôle d\'avant le 03/12 : contrôleur, date et observation seulement', (t) async {
    _taille(t, const Size(360, 640));
    final api = ApiPointageFictive();
    await _ouvrir(t, api, 'S-PT-3');
    expect(_texte(t, const ValueKey('rapport-controleur')), 'Contrôlée par Ancien Contrôleur le 28/11/2026 15:40');
    expect(find.text('Observation : Rien à signaler'), findsOneWidget);
    expect(find.byKey(const ValueKey('rapport-sans-pointage')), findsOneWidget);
    expect(find.byKey(const ValueKey('rapport-bilan')), findsNothing);
    expect(find.byKey(const ValueKey('rapport-ligne-G1')), findsNothing);
    expect(find.byKey(const ValueKey('pointage-valider')), findsNothing);
  });

  testWidgets('serveur sans GET {id}/pointage (404) : ancien contrôle par observation, inchangé', (t) async {
    _taille(t, const Size(360, 640));
    final api = ApiPointageFictive()..routePointage = false;
    await t.pumpWidget(_app(ReserveControleDetailScreen(api: api, entete: EnteteSuggestion.fromJson(enteteFictif()))));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('controle-confirmer')), findsOneWidget);
    expect(find.byKey(const ValueKey('pointage-valider')), findsNothing);
    await t.tap(find.byKey(const ValueKey('controle-confirmer')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('controle-valider')));
    await t.pumpAndSettle();
    expect(api.controles.single.id, 'S-CTL-1');
    expect(api.envois, isEmpty);
  });

  testWidgets('aucun produit déplacé : rien à pointer, ancien contrôle', (t) async {
    _taille(t, const Size(360, 640));
    final api = ApiPointageFictive();
    api.entetes['S-PT-4'] = enteteFictif(id: 'S-PT-4');
    await _ouvrir(t, api, 'S-PT-4');
    expect(find.byKey(const ValueKey('pointage-valider')), findsNothing);
    expect(find.byKey(const ValueKey('controle-confirmer')), findsOneWidget);
  });
}
