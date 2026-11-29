// ÉCRANS — 5.6.1 : demande 74 livrée (serveur integration 936be80) : lignes de PUT v1/suggestion-reserve/{id}/ouvrir
// avec `lg_ZONE_GEO_ID` et `str_CODE_GEO_ARTICLE_RESERVE` sous les trois formes du serveur : présent (« Rayon : A12 »,
// « Réserve : R-03 ») ; "" (pas de zone rayon : rien ; réserve non saisie : « Réserve : non renseigné ») ; absent
// (serveur antérieur : rien, comme en 5.6.0). Sunmi 360 dp, deux sens. Données fictives.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/droits/droits_modules.dart';
import 'package:prestige_vente_app/reserve/reserve_models.dart';
import 'package:prestige_vente_app/reserve/reserve_traitement_screen.dart';

import 'outils/reserve_560_fictive.dart';

Map<String, dynamic> _ligne(String id, {String? rayon, String? reserve}) => {
      ...ligneFictive(id, etat: 'PROPOSEE', deplacee: 0, emplacements: false),
      if (rayon != null) 'lg_ZONE_GEO_ID': rayon,
      if (reserve != null) 'str_CODE_GEO_ARTICLE_RESERVE': reserve,
    };

class _Api extends ApiControleFictive {
  final String categorie;
  _Api(this.categorie);
  @override
  Future<SuggestionOuverte> ouvrir(String id) async => SuggestionOuverte.fromJson({
        'entete': enteteFictif(statut: 'A_TRAITER', cat: categorie),
        'lignes': [_ligne('1', rayon: 'A12', reserve: 'R-03'), _ligne('2', rayon: '', reserve: ''), _ligne('3')],
        'modifiable': true,
      });
  @override
  Future<void> liberer(String id) async {}
}

void main() {
  setUp(() => DroitsModules.instance.fixer(reserveDedie: true, reserveSuggestions: true));
  tearDown(DroitsModules.instance.oublier);

  for (final cat in const ['RAYON', 'RESERVE']) {
    testWidgets('traitement ($cat) : champ présent, "" et absent', (t) async {
      t.view.physicalSize = const Size(360, 720) * 2;
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(home: ReserveTraitementScreen(suggestionId: 'S-CTL-1', api: _Api(cat))));
      await t.pumpAndSettle();
      expect(find.text('Rayon : A12'), findsOneWidget);
      expect(find.text('Réserve : R-03'), findsOneWidget);
      expect(find.text('Réserve : non renseigné'), findsOneWidget, reason: 'ligne 2 seulement (ligne 3 : champ absent)');
      expect(find.byKey(const ValueKey('reserve-empl-rayon')), findsOneWidget, reason: '"" = pas de zone rayon : rien d\'affiché');
      expect(find.byKey(const ValueKey('reserve-empl-reserve')), findsNWidgets(2), reason: 'champ absent (ligne 3) : rien');
      for (final p in ['PRODUIT FICTIF 1', 'PRODUIT FICTIF 2']) {
        expect(find.text(p), findsOneWidget);
      }
      await t.scrollUntilVisible(find.text('PRODUIT FICTIF 3'), 200, scrollable: find.byType(Scrollable).first);
      expect(find.text('PRODUIT FICTIF 3'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
