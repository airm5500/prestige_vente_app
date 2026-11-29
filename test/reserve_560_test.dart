// UNITAIRES — 5.6.0 (Réserve) : code géographique de la RÉSERVE lu sans exiger le serveur (demande 74 :
// `str_CODE_GEO_ARTICLE_RESERVE`, colonne de la fiche article V6.9.78) ; textes d'emplacement ; champs du contrôle d'une
// suggestion traitée (comme l'onglet Suggestions du web) ; droit du contrôle (voir ET traiter). Données fictives.
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/droits/droits_modules.dart';
import 'package:prestige_vente_app/reserve/reserve_models.dart';
import 'package:prestige_vente_app/reserve/reserve_widgets.dart';

import 'outils/reserve_560_fictive.dart';

void main() {
  tearDown(DroitsModules.instance.oublier);

  group('emplacement de la réserve (demande 74)', () {
    test('article : champ présent → lu ; absent (serveur actuel) → null, rien d\'affiché ; vide → « non renseigné »', () {
      expect(ArticleReserve.fromJson(articleFictif()).emplacementReserve, 'R-03');
      expect(ArticleReserve.fromJson(articleFictif()).zone, 'A12');
      expect(ArticleReserve.fromJson(articleFictif(codeReserve: null)).emplacementReserve, isNull);
      expect(ArticleReserve.fromJson(articleFictif(codeReserve: '')).emplacementReserve, '');
      expect(ArticleReserve.fromJson({...articleFictif(codeReserve: null), 'str_CODE_GEO_RESERVE': ' R-9 '}).emplacementReserve, 'R-9');
      expect(texteEmplacement('Réserve', null), isNull);
      expect(texteEmplacement('Réserve', ''), 'Réserve : non renseigné');
      expect(texteEmplacement('Réserve', 'R-03'), 'Réserve : R-03');
      expect(texteEmplacement('Rayon', ''), isNull, reason: 'rayon sans zone : rien, comme avant');
      expect(texteEmplacement('Rayon', 'A12'), 'Rayon : A12');
    });

    test('ligne de suggestion : emplacements lus s\'ils existent ; gardés par avecQuantite ; complétés par l\'article', () {
      final l = LigneSuggestion.fromJson(ligneFictive('1'));
      expect((l.emplacementRayon, l.emplacementReserve), ('A12', 'R-03'));
      expect(l.avecQuantite(2).emplacementReserve, 'R-03');
      final sans = LigneSuggestion.fromJson(ligneFictive('2', emplacements: false));
      expect((sans.emplacementRayon, sans.emplacementReserve), (null, null));
      final c = sans.avecEmplacements(rayon: 'B4', reserve: 'R-7');
      expect((c.emplacementRayon, c.emplacementReserve, c.qteDeplacee, c.etat), ('B4', 'R-7', 4, 'TRAITEE'));
      expect(l.avecEmplacements(rayon: 'X', reserve: 'Y').emplacementReserve, 'R-03', reason: 'la ligne du serveur l\'emporte');
    });
  });

  group('contrôle d\'une suggestion traitée', () {
    test('à contrôler : TRAITÉE sans contrôle ; contrôlée : jamais deux fois ; texte comme la bulle du web', () {
      final a = EnteteSuggestion.fromJson(enteteFictif());
      expect(a.aControler, isTrue);
      expect(a.texteControle, 'À contrôler');
      final c = EnteteSuggestion.fromJson(enteteFictif(controlee: true, observation: 'Une boîte en trop'));
      expect(c.aControler, isFalse);
      expect(c.texteControle, 'Contrôlée par Contrôleur Fictif le 28/11/2026 15:40 — Une boîte en trop');
      for (final s in ['A_TRAITER', 'EN_COURS', 'ANNULEE', 'SUPPRIMEE']) {
        final e = EnteteSuggestion.fromJson(enteteFictif(statut: s));
        expect(e.aControler, isFalse, reason: s);
        expect(e.texteControle, '', reason: s);
      }
      // Serveur sans bl_CONTROLEE : la date du contrôle suffit.
      expect(EnteteSuggestion.fromJson({...enteteFictif(controlee: true)}..remove('bl_CONTROLEE')).controlee, isTrue);
      expect(EnteteSuggestion.fromJson({'lg_SUGGESTION_RESERVE_ID': 'X', 'str_STATUT': 'TRAITEE'}).aControler, isTrue);
    });

    test('page de la liste et réponse du contrôle', () {
      final p = PageSuggestions.fromJson({
        'total': 7,
        'results': [enteteFictif(), {'str_REF': 'sans id'}]
      });
      expect(p.suggestions.single.id, 'S-CTL-1');
      expect(p.total, 7);
      final r = ResultatControle.fromJson({'success': true, 'str_USER_CONTROLE': 'Contrôleur Fictif', 'dt_CONTROLE': '28/11/2026 15:40', 'message': 'Controle enregistre.'});
      expect((r.controleur, r.date), ('Contrôleur Fictif', '28/11/2026 15:40'));
    });

    test('droit : voir les suggestions ET traiter la réserve (inconnu : pas d\'obstacle)', () {
      final d = DroitsModules.instance;
      d.fixer(reserveDedie: true, reserveSuggestions: true);
      expect(d.reserveControle, isTrue);
      d.fixer(reserveDedie: null, reserveSuggestions: null);
      expect(d.reserveControle, isTrue, reason: 'serveur ancien');
      d.fixer(reserveDedie: false, reserveSuggestions: true, adminLocal: true);
      expect(d.reserveControle, isFalse, reason: 'sans P_TRAITER_RESERVE / P_SM_RESERVE');
      d.fixer(reserveDedie: true, reserveSuggestions: false);
      expect(d.reserveControle, isFalse, reason: 'sans P_RESERVE_SUGGESTION');
    });
  });
}
