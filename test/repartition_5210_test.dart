// 5.21.0 — répartition entre assurances (prix de référence) : fonctions PURES de mise en forme.
// Règle d'or : le téléphone ne calcule aucune part. Ces fonctions rangent les éléments rendus par le serveur dans
// l'ordre des assurances affichées et mettent les montants en forme ; elles ne font ni somme, ni différence, ni
// pourcentage. Données fictives seulement.
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/models/reference_tp.dart';
import 'package:prestige_vente_app/utils/constants.dart';
import 'package:prestige_vente_app/ventes/assurance/prix_reference.dart';

const _a = ReferenceTp(detailId: 'L1', tpId: 'TP-A', compteTpId: 'CPT-A', libelle: 'ASSUREUR A', valeur: 1000, taux: 80);
const _b = ReferenceTp(detailId: 'L1', tpId: 'TP-B', compteTpId: 'CPT-B', libelle: 'MUTUELLE B', valeur: 1000, taux: 80, defaut: false);

void main() {
  group('lecture de `parts` (forme du serveur, PartLigneTp : tiersPayantId, demande, part, plafonne)', () {
    test('éléments complets, `plafonne` booléen ou texte, champs inconnus ignorés', () {
      final l = PartLigneTp.listeDepuis([
        {'tiersPayantId': 'TP-A', 'demande': 800, 'part': 800, 'plafonne': false},
        {'tiersPayantId': 'TP-B', 'demande': 800, 'part': 200, 'plafonne': true, 'autre': 'x'},
        {'tiersPayantId': 'TP-C', 'demande': '300', 'part': '300', 'plafonne': 'true'},
      ])!;
      expect([for (final p in l) (p.tiersPayantId, p.demande, p.part, p.plafonne)],
          [('TP-A', 800, 800, false), ('TP-B', 800, 200, true), ('TP-C', 300, 300, true)]);
    });

    test('absent, illisible ou vide : rien (affichage simple)', () {
      expect(PartLigneTp.listeDepuis(null), isNull);
      expect(PartLigneTp.listeDepuis('x'), isNull);
      expect(PartLigneTp.listeDepuis(const []), isEmpty);
      expect(PartLigneTp.listeDepuis([
        {'demande': 800, 'part': 800}, // sans assurance
        {'tiersPayantId': 'TP-A', 'demande': 800}, // sans part
      ]), isEmpty);
    });
  });

  group('repartitionAffichee (PUT de saisie)', () {
    test('dans l\'ordre des assurances affichées, montants tels que rendus', () {
      const parts = [
        PartLigneTp(tiersPayantId: 'TP-B', demande: 800, part: 200, plafonne: true),
        PartLigneTp(tiersPayantId: 'TP-A', demande: 800, part: 800),
      ];
      final l = repartitionAffichee(parts, const [_a, _b]);
      expect([for (final x in l) (x.tpId, x.nom, x.demande, x.part, x.plafonne)],
          [('TP-A', 'ASSUREUR A', 800, 800, false), ('TP-B', 'MUTUELLE B', 800, 200, true)]);
      expect(l[1].montants, '800 demandé, 200 pris en charge');
      expect(repartitionAffichee(const [PartLigneTp(tiersPayantId: 'TP-A', demande: 12345, part: 6789)], const [_a]).single.montants,
          '${Constants.formatNumber(12345)} demandé, ${Constants.formatNumber(6789)} pris en charge');
    });

    test('aucun calcul : une assurance absente de `parts` n\'est pas déduite des autres', () {
      final l = repartitionAffichee(const [PartLigneTp(tiersPayantId: 'TP-B', demande: 800, part: 200)], const [_a, _b]);
      expect(l.map((x) => x.tpId), ['TP-B']);
    });

    test('`parts` absent, vide, ou sans assurance de la ligne : rien', () {
      expect(repartitionAffichee(null, const [_a, _b]), isEmpty);
      expect(repartitionAffichee(const [], const [_a, _b]), isEmpty);
      expect(repartitionAffichee(const [PartLigneTp(tiersPayantId: 'TP-X', demande: 1, part: 1)], const [_a, _b]), isEmpty);
      expect(repartitionAffichee(const [PartLigneTp(tiersPayantId: 'TP-A', demande: 1, part: 1)], const []), isEmpty);
    });
  });

  group('avantApresPremier (POST …/parts)', () {
    test('toutes les assurances de la ligne, avant → après, tels que rendus', () {
      const p = (
        avant: [PartLigneTp(tiersPayantId: 'TP-A', demande: 800, part: 800), PartLigneTp(tiersPayantId: 'TP-B', demande: 800, part: 200)],
        parts: [PartLigneTp(tiersPayantId: 'TP-B', demande: 1000, part: 1000), PartLigneTp(tiersPayantId: 'TP-A', demande: 800, part: 0)],
      );
      final l = avantApresPremier(p, const [_a, _b]);
      expect([for (final x in l) (x.tpId, x.nom, x.avant, x.apres)], [('TP-A', 'ASSUREUR A', 800, 0), ('TP-B', 'MUTUELLE B', 200, 1000)]);
    });

    test('assurance absente d\'un des deux côtés : omise ; aucune : rien (confirmation de la 5.20.0)', () {
      const p = (
        avant: [PartLigneTp(tiersPayantId: 'TP-A', demande: 800, part: 800)],
        parts: [PartLigneTp(tiersPayantId: 'TP-A', demande: 800, part: 0), PartLigneTp(tiersPayantId: 'TP-B', demande: 1000, part: 1000)],
      );
      expect(avantApresPremier(p, const [_a, _b]).map((x) => x.tpId), ['TP-A']);
      expect(avantApresPremier(null, const [_a, _b]), isEmpty);
      expect(avantApresPremier((avant: const <PartLigneTp>[], parts: const <PartLigneTp>[]), const [_a, _b]), isEmpty);
      expect(avantApresPremier((avant: const [PartLigneTp(tiersPayantId: 'TP-A', demande: 1, part: 1)], parts: const <PartLigneTp>[]), const [_a]),
          isEmpty);
    });
  });

  test('jamais de montant ni de nom dans un texte de journal par erreur (toString)', () {
    const r = LigneRepartition(tpId: 'TP-A', nom: 'ASSUREUR A', demande: 800, part: 200, plafonne: true);
    const a = LigneAvantApres(tpId: 'TP-A', nom: 'ASSUREUR A', avant: 800, apres: 0);
    for (final s in ['$r', '$a', '${const PartLigneTp(tiersPayantId: 'TP-A', demande: 800, part: 200)}']) {
      expect(s, isNot(contains('800')));
      expect(s, isNot(contains('ASSUREUR')));
    }
  });
}
