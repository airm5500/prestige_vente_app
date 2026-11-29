// ÉCRANS — 5.6.0 (Réserve) : emplacements du rayon ET de la réserve dans les deux sens (panier, produits proposés,
// traitement, compte rendu), dans l'ordre du mouvement ; contrôle des suggestions traitées comme sur le web (liste
// « À contrôler » / « Contrôlées », sens, détail en lecture, « Confirmer le contrôle » avec observation facultative,
// un seul envoi, refus du serveur affiché, contrôle jamais remplacé) ; carte « Contrôler les suggestions traitées »
// selon les droits. Sunmi V2s 360 dp et tablette. Données fictives.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/droits/droits_modules.dart';
import 'package:prestige_vente_app/reserve/reserve_controle_screen.dart';
import 'package:prestige_vente_app/reserve/reserve_models.dart';
import 'package:prestige_vente_app/reserve/reserve_panier_screen.dart';
import 'package:prestige_vente_app/reserve/reserve_screen.dart';
import 'package:prestige_vente_app/reserve/reserve_traitement_screen.dart';
import 'package:prestige_vente_app/serveur/client_prestige.dart';

import 'outils/reserve_560_fictive.dart';

/// API fictive complète : contrôle + panier (articles avec emplacements) + traitement.
class _Api extends ApiControleFictive {
  String? codeReserve = 'R-03';
  List<EnteteSuggestion> attente = const [];

  @override
  Future<List<EnteteSuggestion>> enAttente({int limit = 200}) async => attente;
  @override
  Future<List<MotifReserve>> motifs(SensReserve sens) async => const [MotifReserve(id: 1, libelle: 'Motif fictif')];
  @override
  Future<PageArticles> articles(String recherche, {String type = '', int start = 0, int limit = 30}) async {
    final a = ArticleReserve.fromJson(articleFictif(codeReserve: codeReserve));
    return PageArticles([a], 1);
  }

  @override
  Future<SuggestionOuverte> ouvrir(String id) async => SuggestionOuverte.fromJson({
        'entete': enteteFictif(statut: 'A_TRAITER'),
        'lignes': [ligneFictive('1', etat: 'PROPOSEE', deplacee: 0), ligneFictive('2', etat: 'PROPOSEE', deplacee: 0, emplacements: false)],
        'modifiable': true,
      });
  @override
  Future<void> liberer(String id) async {}
}

void _taille(WidgetTester t, Size dp) {
  t.view.physicalSize = dp * 2;
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
}

Widget _app(Widget w) => MaterialApp(home: w);

Finder get _rayon => find.byKey(const ValueKey('reserve-empl-rayon'));
Finder get _reserve => find.byKey(const ValueKey('reserve-empl-reserve'));

void main() {
  setUp(() => DroitsModules.instance.fixer(reserveDedie: true, reserveSuggestions: true));
  tearDown(DroitsModules.instance.oublier);

  for (final taille in const [Size(360, 720), Size(1024, 768)]) {
    for (final sens in SensReserve.values) {
      testWidgets('panier ${sens.fleche} : emplacements rayon et réserve, dans l\'ordre du mouvement ($taille)', (t) async {
        _taille(t, taille);
        final api = _Api();
        await t.pumpWidget(_app(ReservePanierScreen(sens: sens, api: api)));
        await t.pumpAndSettle();
        final champ = find.byKey(const ValueKey('reserve-saisie'));
        await t.tap(champ);
        await t.enterText(champ, '3400000000001');
        await t.testTextInput.receiveAction(TextInputAction.search);
        await t.pumpAndSettle();
        await t.enterText(find.byKey(const ValueKey('reserve-quantite')), '1');
        await t.tap(find.text('Valider'));
        await t.pumpAndSettle();
        expect(find.text('Rayon : A12'), findsOneWidget);
        expect(find.text('Réserve : R-03'), findsOneWidget);
        // Réserve → Rayon : la réserve d'abord (d'où partent les boîtes) ; Rayon → Réserve : le rayon d'abord.
        final avant = t.getTopLeft(sens == SensReserve.versRayon ? _reserve : _rayon), apres = t.getTopLeft(sens == SensReserve.versRayon ? _rayon : _reserve);
        expect(avant.dx < apres.dx || avant.dy < apres.dy, isTrue);
        expect(t.takeException(), isNull);
      });
    }
  }

  testWidgets('panier : serveur sans le champ (demande 74 non livrée) → emplacement rayon seul, comme avant', (t) async {
    _taille(t, const Size(360, 720));
    final api = _Api()..codeReserve = null;
    await t.pumpWidget(_app(ReservePanierScreen(sens: SensReserve.versRayon, api: api)));
    await t.pumpAndSettle();
    final champ = find.byKey(const ValueKey('reserve-saisie'));
    await t.tap(champ);
    await t.enterText(champ, '3400000000001');
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('reserve-quantite')), '1');
    await t.tap(find.text('Valider'));
    await t.pumpAndSettle();
    expect(find.text('Rayon : A12'), findsOneWidget);
    expect(_reserve, findsNothing);
  });

  testWidgets('traitement : emplacements des lignes qui les portent, rien sur les autres', (t) async {
    _taille(t, const Size(360, 720));
    await t.pumpWidget(_app(ReserveTraitementScreen(suggestionId: 'S-CTL-1', api: _Api())));
    await t.pumpAndSettle();
    expect(find.text('Réserve : R-03'), findsOneWidget);
    expect(find.text('Rayon : A12'), findsOneWidget);
    expect(find.text('PRODUIT FICTIF 2'), findsOneWidget);
  });

  group('contrôle des suggestions traitées', () {
    testWidgets('carte du menu Réserve selon les droits (voir ET traiter)', (t) async {
      _taille(t, const Size(360, 720));
      await t.pumpWidget(_app(ReserveScreen(api: _Api())));
      await t.pumpAndSettle();
      final carte = find.byKey(const ValueKey('reserve-controle-manuel'));
      await t.scrollUntilVisible(carte, 200, scrollable: find.descendant(of: find.byKey(const PageStorageKey<String>('reserve-liste-manuel')), matching: find.byType(Scrollable)).first);
      expect(find.text('Contrôler les suggestions traitées'), findsOneWidget);
      final bouton = find.descendant(of: carte, matching: find.byType(ElevatedButton));
      await t.ensureVisible(bouton);
      await t.pumpAndSettle();
      await t.tap(bouton);
      await t.pumpAndSettle();
      expect(find.text(TextesControle.titre), findsOneWidget);
      DroitsModules.instance.fixer(reserveDedie: true, reserveSuggestions: false);
      await t.pumpWidget(_app(ReserveScreen(api: _Api())));
      await t.pumpAndSettle();
      expect(find.text('Contrôler les suggestions traitées'), findsNothing);
      DroitsModules.instance.fixer(reserveDedie: false, reserveSuggestions: true, adminLocal: true);
      await t.pumpWidget(_app(ReserveScreen(api: _Api())));
      await t.pumpAndSettle();
      expect(find.text('Contrôler les suggestions traitées'), findsNothing);
    });

    for (final taille in const [Size(360, 720), Size(1280, 800)]) {
      testWidgets('liste, filtres, détail, confirmation avec observation, un seul envoi ($taille)', (t) async {
        _taille(t, taille);
        final api = _Api();
        await t.pumpWidget(_app(ReserveControleScreen(api: api)));
        await t.pumpAndSettle();
        expect(api.listes.single, (controlees: false, sens: null));
        expect(find.text('SR-RAY-261128-101500'), findsOneWidget);
        expect(find.text('À contrôler'), findsWidgets);
        expect(find.textContaining('traitée le 28/11/2026 11:02 · par Magasinier Fictif'), findsOneWidget);
        await t.ensureVisible(find.byKey(const ValueKey('controle-sens-versReserve')));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('controle-sens-versReserve')));
        await t.pumpAndSettle();
        expect(find.byKey(const ValueKey('controle-vide')), findsOneWidget);
        await t.ensureVisible(find.byKey(const ValueKey('controle-sens-tous')));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('controle-sens-tous')));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('controle-carte-S-CTL-1')));
        await t.pumpAndSettle();
        // Détail en lecture : quantités déplacées, emplacements, consigne.
        expect(find.textContaining('Vérifiez sur place, ligne par ligne'), findsOneWidget);
        expect(t.widget<Text>(find.byKey(const ValueKey('controle-qte-1'))).data, '4');
        expect(find.text('Réserve : R-03'), findsOneWidget);
        expect(find.text('7 boîte(s) déplacée(s) · 2 produit(s)'), findsOneWidget);
        api.attenteControle = Completer<void>();
        await t.tap(find.byKey(const ValueKey('controle-confirmer')));
        await t.pumpAndSettle();
        expect(find.text(TextesControle.consigne('SR-RAY-261128-101500')), findsOneWidget);
        await t.enterText(find.byKey(const ValueKey('controle-observation')), 'Une boîte en trop en réserve');
        await t.tap(find.byKey(const ValueKey('controle-valider')));
        await t.pump();
        await t.tap(find.byKey(const ValueKey('controle-confirmer')), warnIfMissed: false);
        await t.pump();
        api.attenteControle!.complete();
        await t.pumpAndSettle();
        expect(api.controles, [(id: 'S-CTL-1', observation: 'Une boîte en trop en réserve')], reason: 'un seul envoi');
        expect(find.text('Contrôle enregistré par Contrôleur Fictif le 28/11/2026 15:40.'), findsOneWidget);
        expect(find.text('Contrôlée par Contrôleur Fictif le 28/11/2026 15:40 — Une boîte en trop en réserve'), findsOneWidget);
        expect(find.byKey(const ValueKey('controle-confirmer')), findsNothing, reason: 'jamais remplacé');
        await t.tap(find.byTooltip('Fermer'));
        await t.pumpAndSettle();
        expect(find.byKey(const ValueKey('controle-vide')), findsOneWidget, reason: 'liste relue : plus rien à contrôler');
        await t.ensureVisible(find.byKey(const ValueKey('controle-filtre-controlees')));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('controle-filtre-controlees')));
        await t.pumpAndSettle();
        expect(find.text('Contrôlée'), findsNWidgets(2));
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('annuler la confirmation : rien n\'est envoyé ; refus du serveur affiché tel quel', (t) async {
      _taille(t, const Size(360, 720));
      final api = _Api();
      await t.pumpWidget(_app(ReserveControleDetailScreen(api: api, entete: EnteteSuggestion.fromJson(enteteFictif()))));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('controle-confirmer')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('controle-annuler')));
      await t.pumpAndSettle();
      expect(api.controles, isEmpty);
      api.refusControle = const RefusMetier('Seule une suggestion traitee peut etre controlee.');
      await t.tap(find.byKey(const ValueKey('controle-confirmer')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('controle-valider')));
      await t.pumpAndSettle();
      expect(find.textContaining('Seule une suggestion traitee peut etre controlee.'), findsOneWidget);
      expect(api.controles, hasLength(1));
    });

    testWidgets('suggestion déjà contrôlée : « Contrôlée par … — observation », aucune action', (t) async {
      _taille(t, const Size(360, 720));
      final api = _Api();
      await t.pumpWidget(_app(ReserveControleDetailScreen(api: api, entete: EnteteSuggestion.fromJson(api.entetes['S-CTL-2']!))));
      await t.pumpAndSettle();
      expect(find.text('Contrôlée par Contrôleur Fictif le 28/11/2026 15:40 — Une boîte en trop en réserve'), findsOneWidget);
      expect(find.byKey(const ValueKey('controle-confirmer')), findsNothing);
      expect(find.textContaining('Rayon → Réserve'), findsWidgets);
    });
  });
}
