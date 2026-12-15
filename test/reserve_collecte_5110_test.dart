// 5.11.0 — Suggestion de réappro réserve ↔ rayon (retour du pharmacien du 15/12) :
//  - collecte au terminal : après une quantité, la fenêtre passe d'elle-même au produit suivant non saisi
//    (« Produit 2 / 3 »), « Passer », code scanné à la douchette dans le champ, « n / total » à côté du bouton ;
//  - libellés selon le sens annoncé par le serveur (str_CATEGORIE) : RAYON (Réserve → Rayon) « Valider la sortie »,
//    RESERVE (Rayon → Réserve) « Valider l'entrée », absent ou inconnu : « Traiter » (repli), confirmation et compte
//    rendu assortis.
// Données fictives uniquement.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/reserve/reserve_api.dart';
import 'package:prestige_vente_app/reserve/reserve_models.dart';
import 'package:prestige_vente_app/reserve/reserve_regles.dart';
import 'package:prestige_vente_app/reserve/reserve_traitement_screen.dart';
import 'package:prestige_vente_app/serveur/client_prestige.dart';

Map<String, dynamic> _entete(String? cat) => {
      'lg_SUGGESTION_RESERVE_ID': 'S-FICTIVE',
      'str_REF': 'SR-FICTIVE-1',
      if (cat != null) 'str_CATEGORIE': cat,
      'str_ORIGINE': 'MANUELLE',
      'str_STATUT': 'A_TRAITER',
    };

Map<String, dynamic> _ligne(String id, {String etat = 'PROPOSEE', int proposee = 3}) => {
      'lg_SUGGESTION_RESERVE_DETAIL_ID': id,
      'lg_FAMILLE_ID': 'F$id',
      'int_CIP': '900000$id',
      'str_NAME': 'PRODUIT FICTIF $id',
      'int_QTE_PROPOSEE': proposee,
      'int_STOCK_RAYON': 20,
      'int_STOCK_RESERVE': 20,
      'str_ETAT': etat,
    };

LigneSuggestion _l(String id, {String etat = 'PROPOSEE'}) => LigneSuggestion.fromJson(_ligne(id, etat: etat));

class _Api extends ReserveApi {
  final String? categorie;
  _Api(this.categorie) : super(ClientPrestige(() => 'http://127.0.0.1:1/prestige/api/v1'));

  final quantites = <String, int>{};
  int traitements = 0;

  @override
  Future<SuggestionOuverte> ouvrir(String id) async =>
      SuggestionOuverte.fromJson({'entete': _entete(categorie), 'lignes': [_ligne('1'), _ligne('2'), _ligne('3')], 'modifiable': true});
  @override
  Future<void> liberer(String id) async {}
  @override
  Future<int> majQuantite(String detailId, int quantite) async => quantites[detailId] = quantite;
  @override
  Future<CompteRendu> traiter(String id) async {
    traitements++;
    return CompteRendu.fromJson({
      'entete': _entete(categorie),
      'total_reussi': 3,
      'articles_traites': [for (final i in ['1', '2', '3']) _ligne(i, etat: 'TRAITEE')..['int_QTE_DEPLACEE'] = 3],
    });
  }
}

Future<void> _monter(WidgetTester t, _Api api, {Size taille = const Size(360, 720), double texte = 1}) async {
  t.view.physicalSize = taille * 2;
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(size: taille, textScaler: TextScaler.linear(texte)),
      child: ReserveTraitementScreen(suggestionId: 'S-FICTIVE', api: api),
    ),
  ));
  await t.pumpAndSettle();
}

Future<void> _saisir(WidgetTester t, String texte) async {
  await t.enterText(find.byKey(const ValueKey('reserve-quantite')), texte);
  await t.testTextInput.receiveAction(TextInputAction.next);
  await t.pumpAndSettle();
}

void main() {
  group('règles', () {
    test('sens annoncé : RAYON = Valider la sortie, RESERVE = Valider l\'entrée, sinon Traiter', () {
      String libelle(Object? cat) => TextesValidation.action(EnteteSuggestion.fromJson({if (cat != null) 'str_CATEGORIE': cat}).sensDeclare);
      expect(libelle('RAYON'), 'Valider la sortie');
      expect(libelle(' rayon '), 'Valider la sortie');
      expect(libelle('RESERVE'), 'Valider l\'entrée');
      expect(libelle('reserve'), 'Valider l\'entrée');
      expect(libelle(null), 'Traiter');
      expect(libelle(''), 'Traiter');
      expect(libelle('AUTRE'), 'Traiter');
      // Le mouvement lui-même suit toujours la lecture du serveur (tout ce qui n'est pas RESERVE est RAYON).
      expect(EnteteSuggestion.fromJson({'str_CATEGORIE': 'AUTRE'}).sens, SensReserve.versRayon);
      expect(TextesValidation.bouton(SensReserve.versRayon, 2, 9), 'Valider la sortie : 2 ligne(s), 9 boîte(s)');
      expect(TextesValidation.bouton(null, 2, 9), 'Traiter : 2 ligne(s), 9 boîte(s)');
      expect(TextesValidation.titreConfirmation(SensReserve.versReserve), 'Valider l\'entrée ?');
      expect(TextesValidation.titreConfirmation(null), 'Déplacer le stock ?');
      expect(TextesValidation.oui(SensReserve.versRayon), 'Oui, valider la sortie');
      expect(TextesValidation.oui(null), 'Oui, déplacer');
      expect(TextesValidation.titreCompteRendu(SensReserve.versReserve, partiel: false), 'Entrée validée');
      expect(TextesValidation.titreCompteRendu(null, partiel: true), 'Traitement partiel');
    });

    test('produit suivant : premier non saisi après le courant, reprise au début, lignes closes ignorées', () {
      final lignes = [_l('1'), _l('2', etat: 'TRAITEE'), _l('3'), _l('4', etat: 'SUPPRIMEE'), _l('5')];
      expect(prochaineACollecter(lignes, {})!.detailId, '1');
      expect(prochaineACollecter(lignes, {}, apres: '1')!.detailId, '3');
      expect(prochaineACollecter(lignes, {'3'}, apres: '1')!.detailId, '5');
      expect(prochaineACollecter(lignes, {'1'}, apres: '5')!.detailId, '3', reason: 'reprise au début');
      expect(prochaineACollecter(lignes, {'1', '3'}, apres: '5'), isNull, reason: 'jamais la ligne courante');
      expect(prochaineACollecter(lignes, {'1', '3', '5'}), isNull);
      expect(progressionCollecte(lignes, {'1', '2'}), (saisis: 1, total: 3));
    });

    test('quantité ou code scanné', () {
      expect(ressembleCode('12'), isFalse);
      expect(ressembleCode('99999'), isFalse);
      expect(ressembleCode('9000003'), isTrue);
      expect(ressembleCode('3400990000034'), isTrue);
    });
  });

  group('écran (Sunmi 360 dp)', () {
    testWidgets('collecte : quantité puis produit suivant automatiquement, Passer, reprise, progression', (t) async {
      final api = _Api('RAYON');
      await _monter(t, api);
      expect(find.text('0 / 3'), findsOneWidget);
      expect(find.text('Valider la sortie : 3 ligne(s), 9 boîte(s)'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('reserve-collecte-commencer')));
      await t.pumpAndSettle();
      expect(find.text('Produit 1 / 3'), findsOneWidget);
      await _saisir(t, '4');
      expect(api.quantites, {'1': 4});
      expect(find.text('Produit 2 / 3'), findsOneWidget, reason: 'passage automatique au produit suivant');
      await t.tap(find.byKey(const ValueKey('reserve-collecte-passer')));
      await t.pumpAndSettle();
      expect(find.text('Produit 3 / 3'), findsOneWidget);
      await _saisir(t, '2');
      expect(find.text('Produit 2 / 3'), findsOneWidget, reason: 'reprise du produit passé');
      await t.tap(find.byKey(const ValueKey('reserve-collecte-arreter')));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('reserve-collecte')), findsNothing);
      expect(find.text('2 / 3'), findsOneWidget);
      expect(api.quantites, {'1': 4, '3': 2});
      expect(t.takeException(), isNull);
    });

    testWidgets('entrée validée telle quelle (quantité proposée) : comptée comme saisie, sans écriture', (t) async {
      final api = _Api('RAYON');
      await _monter(t, api);
      await t.tap(find.byKey(const ValueKey('reserve-qte-1')));
      await t.pumpAndSettle();
      await _saisir(t, '3');
      expect(api.quantites, {'1': 3}, reason: 'ligne proposée : la quantité retenue est enregistrée');
      await _saisir(t, '3');
      await _saisir(t, '3');
      expect(find.byKey(const ValueKey('reserve-collecte')), findsNothing, reason: 'tout est saisi : fin de la collecte');
      expect(find.textContaining('Toutes les quantités sont saisies'), findsOneWidget);
      expect(find.text('3 / 3'), findsOneWidget);
    });

    testWidgets('douchette dans le champ quantité : code d\'un autre produit → ce produit ; code inconnu → message', (t) async {
      final api = _Api('RAYON');
      await _monter(t, api);
      await t.tap(find.byKey(const ValueKey('reserve-collecte-commencer')));
      await t.pumpAndSettle();
      await _saisir(t, '9000003');
      expect(find.text('Produit 3 / 3'), findsOneWidget);
      expect(find.text('PRODUIT FICTIF 3'), findsWidgets);
      await _saisir(t, '1234567');
      expect(find.textContaining('n\'est pas dans cette suggestion'), findsOneWidget);
      expect(find.text('Produit 3 / 3'), findsOneWidget, reason: 'on reste sur le produit');
      expect(api.quantites, isEmpty, reason: 'un code n\'est jamais pris pour une quantité');
    });

    testWidgets('Réserve → Rayon : « Valider la sortie », confirmation et compte rendu assortis', (t) async {
      final api = _Api('RAYON');
      await _monter(t, api);
      await t.tap(find.byKey(const ValueKey('reserve-collecte-commencer')));
      await t.pumpAndSettle();
      await _saisir(t, '3');
      await t.tap(find.byKey(const ValueKey('reserve-collecte-arreter')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('reserve-traiter')));
      await t.pumpAndSettle();
      expect(find.text('Valider la sortie ?'), findsOneWidget);
      expect(find.text('Oui, valider la sortie'), findsOneWidget);
      expect(find.byKey(const ValueKey('reserve-confirmer-non-saisis')), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('reserve-confirmer-traiter')));
      await t.pumpAndSettle();
      expect(api.traitements, 1);
      expect(find.text('Sortie validée'), findsOneWidget);
    });

    testWidgets('Rayon → Réserve : « Valider l\'entrée »', (t) async {
      final api = _Api('RESERVE');
      await _monter(t, api);
      expect(find.text('Valider l\'entrée : 3 ligne(s), 9 boîte(s)'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('reserve-traiter')));
      await t.pumpAndSettle();
      expect(find.text('Valider l\'entrée ?'), findsOneWidget);
      expect(find.byKey(const ValueKey('reserve-confirmer-non-saisis')), findsNothing, reason: 'collecte non commencée');
      await t.tap(find.byKey(const ValueKey('reserve-confirmer-traiter')));
      await t.pumpAndSettle();
      expect(find.text('Entrée validée'), findsOneWidget);
    });

    for (final cat in [null, '', 'AUTRE']) {
      testWidgets('sens inconnu ($cat) : « Traiter » gardé', (t) async {
        await _monter(t, _Api(cat));
        expect(find.text('Traiter : 3 ligne(s), 9 boîte(s)'), findsOneWidget);
        await t.tap(find.byKey(const ValueKey('reserve-traiter')));
        await t.pumpAndSettle();
        expect(find.text('Déplacer le stock ?'), findsOneWidget);
        expect(find.text('Oui, déplacer'), findsOneWidget);
      });
    }

    testWidgets('texte agrandi x 1,3 : ni débordement du bas ni de la fenêtre de quantité', (t) async {
      await _monter(t, _Api('RESERVE'), texte: 1.3);
      expect(t.takeException(), isNull);
      await t.tap(find.byKey(const ValueKey('reserve-collecte-commencer')));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('reserve-collecte-valider')), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });
}
