// UNITAIRES — 5.8.0 (Réserve) : contrôle d'une suggestion par POINTAGE (plan du serveur du 03/12, point 2) : lecture
// de GET {id}/pointage (avant / après le contrôle, ancien contrôle sans pointage), corps de PUT {id}/controler (stocks
// réels en NOMBRES, observation bornée), saisie du réel, écart, CIP scanné (EAN 13, CIP 7, DataMatrix, douchette dans
// le champ). Données fictives.
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/reserve/reserve_models.dart';
import 'package:prestige_vente_app/reserve/reserve_pointage.dart';

import 'outils/reserve_580_fictive.dart';

void main() {
  group('lecture de GET {id}/pointage', () {
    test('avant le contrôle : théorique de la destination, réel null, lignes déplacées seulement', () {
      final sim = SimulationPointage();
      final p = PointageSuggestion.fromJson(sim.pointage('S-PT-1'));
      expect(p.sens, SensReserve.versRayon);
      expect(p.destination, 'rayon');
      expect(p.controlee, isFalse);
      expect(p.aPointer, isTrue);
      expect([for (final l in p.lignes) l.detailId], ['D1', 'D2', 'D3'], reason: 'supprimée et en échec absentes');
      expect(p.lignes.first.qteSortie, 4);
      expect(p.lignes.first.theorique, 9, reason: 'stock rayon');
      expect(p.lignes.first.reel, isNull);
      expect(p.bilan, isNull);
    });

    test('« rayon → réserve » : théorique de la réserve', () {
      final p = PointageSuggestion.fromJson(SimulationPointage().pointage('S-PT-2'));
      expect(p.sens, SensReserve.versReserve);
      expect(p.destination, 'réserve');
      expect(p.lignes.single.theorique, 20);
    });

    test('après le contrôle : rapport (écart, verdict, bilan)', () {
      final sim = SimulationPointage();
      sim.controler('S-PT-1', corpsControlePointage({'D1': 9, 'D2': 3, 'D3': 1}, observation: 'Une boîte abîmée'));
      final p = PointageSuggestion.fromJson(sim.pointage('S-PT-1'));
      expect(p.controlee, isTrue);
      expect(p.pointage, isTrue);
      expect(p.texteControleur, 'Contrôlée par Contrôleur Fictif le 03/12/2026 17:42');
      expect(p.observation, 'Une boîte abîmée');
      expect([for (final l in p.lignes) (l.ecartRapport, l.verdict)], [(0, 'Conforme'), (-2, 'Écart'), (1, 'Écart')]);
      expect(p.bilan!.texte, '3 produits : 1 conforme, 2 en écart, total −1');
    });

    test('contrôle d\'avant le 03/12 : pas de pointage, stocks null, pas de bilan', () {
      final p = PointageSuggestion.fromJson(SimulationPointage().pointage('S-PT-3'));
      expect(p.controlee, isTrue);
      expect(p.pointage, isFalse);
      expect(p.bilan, isNull);
      expect(p.lignes.single.theorique, isNull);
      expect(p.lignes.single.ecartRapport, isNull);
    });

    test('rien à pointer (aucun produit déplacé) : pas de pointage proposé', () {
      expect(PointageSuggestion.fromJson(SimulationPointage().pointage('S-PT-4')).aPointer, isFalse);
    });

    test('champs absents ou d\'un autre type : tolérant', () {
      final p = PointageSuggestion.fromJson({
        'entete': {'lg_SUGGESTION_RESERVE_ID': 'X', 'str_CATEGORIE': 'RESERVE', 'str_STATUT': 'traitee', 'bl_CONTROLEE': 'false'},
        'lignes': [
          {'lg_SUGGESTION_RESERVE_DETAIL_ID': 'L', 'int_QTE_SORTIE': '3', 'int_STOCK_THEORIQUE': '7'},
          {'str_NAME': 'sans identifiant'},
          'illisible',
        ],
      });
      expect(p.destination, 'réserve');
      expect(p.aPointer, isTrue);
      expect(p.lignes.single.qteSortie, 3);
      expect(p.lignes.single.theorique, 7);
    });
  });

  group('validation', () {
    test('corps : stocks réels en nombres, observation bornée à 500, théorique jamais envoyé', () {
      final c = corpsControlePointage({'D1': 0, 'D2': 12}, observation: '  ${'x' * 600}  ');
      expect(c['lignes'], [
        {'lg_SUGGESTION_RESERVE_DETAIL_ID': 'D1', 'int_STOCK_REEL': 0},
        {'lg_SUGGESTION_RESERVE_DETAIL_ID': 'D2', 'int_STOCK_REEL': 12},
      ]);
      expect((c['observation'] as String).length, 500);
      expect(c.toString(), isNot(contains('THEORIQUE')));
    });

    test('serveur : un réel en texte n\'est pas lu (refus « Stock réel non saisi »), d\'où les nombres', () {
      final sim = SimulationPointage();
      final r = sim.controler('S-PT-2', {
        'lignes': [
          {'lg_SUGGESTION_RESERVE_DETAIL_ID': 'E1', 'int_STOCK_REEL': '20'}
        ]
      });
      expect(r['message'], startsWith('Stock réel non saisi.'));
      expect(r['lg_SUGGESTION_RESERVE_DETAIL_ID'], 'E1');
    });

    test('réponse de la validation : message et bilan', () {
      final sim = SimulationPointage();
      final r = ResultatPointage.fromJson(sim.controler('S-PT-1', corpsControlePointage({'D1': 9, 'D2': 5, 'D3': 0})));
      expect(r.message, 'Contrôle enregistré : 3 produit(s), 3 conforme(s), 0 en écart.');
      expect(r.bilan!.ecarts, 0);
      expect(r.controleur, 'Contrôleur Fictif');
    });
  });

  group('saisie', () {
    test('réel : vide, entier de 0 à 999 999, sinon erreur', () {
      expect(lireReel(''), (null, null));
      expect(lireReel(' 0 '), (0, null));
      expect(lireReel('999999'), (999999, null));
      expect(lireReel('1000000').$2, isNotNull);
      expect(lireReel('-1').$2, 'Nombre entier attendu');
      expect(lireReel('2,5').$2, 'Nombre entier attendu');
    });

    test('écart : 0 ✓, +n, −n', () {
      expect(texteEcart(0), '0 ✓');
      expect(texteEcart(3), '+3');
      expect(texteEcart(-2), '−2');
    });

    test('CIP : EAN 13, CIP 7, DataMatrix, code inconnu', () {
      final l = PointageSuggestion.fromJson(SimulationPointage().pointage('S-PT-1')).lignes;
      expect(indexDuCode('3400930000021', l), 1);
      expect(indexDuCode('3000003', l), 2, reason: 'CIP 7 contenu dans l\'EAN 13 34009 3000003 5');
      expect(indexDuCode('010340093000001417271231101LOTFICTIF', l), 0);
      expect(indexDuCode('3400939999999', l), isNull);
      expect(memeProduit('3400930000014', '3000001'), isTrue);
    });

    test('douchette dans le champ « Réel compté » : produit trouvé, saisie d\'avant rendue', () {
      final l = PointageSuggestion.fromJson(SimulationPointage().pointage('S-PT-1')).lignes;
      expect(scanDansSaisie('93400930000038', l), (2, '9'));
      expect(scanDansSaisie('3400930000021', l), (1, ''));
      expect(scanDansSaisie('12', l), isNull);
      expect(scanDansSaisie('3400939999999', l), isNull);
    });
  });
}
