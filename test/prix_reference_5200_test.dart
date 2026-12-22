// 5.20.0 — prix et taux de référence en vente assurance : règles PURES (transmission du 22/12/2026).
//  - lecture tolérante de `referencesTp` (§ 3.2, § 6.2) : champ inconnu ignoré, champ absent jamais une erreur ;
//  - bornes du § 4.2 contrôlées sur le téléphone (prix 4, prix > prix de vente, taux 4 ou 101, champ vide) ;
//  - plan d'envoi : rien sans changement, valeur et taux ensemble, seulement les assurances modifiées, 100 % avec
//    confirmation (prix d'abord avec le taux D'AVANT, puis `premier`), 100 % ordinaire sans le réglage ;
//  - textes : petite ligne (§ 5.1), avertissement `parts` (§ 7), effets annoncés à la confirmation (§ 7).
// Données fictives seulement.
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/models/reference_tp.dart';
import 'package:prestige_vente_app/api/models/sale.dart';
import 'package:prestige_vente_app/ventes/assurance/prix_reference.dart';

ReferenceTp _ref(String tp, {String nom = 'ASSUREUR A', int valeur = 1000, int taux = 80, bool defaut = true, bool premier = false}) =>
    ReferenceTp(detailId: 'L1', tpId: tp, compteTpId: 'CPT-$tp', libelle: nom, valeur: valeur, taux: taux, defaut: defaut, premier: premier);

SaisieTp _s(Object v, Object t) => (valeur: '$v', taux: '$t');

void main() {
  group('lecture de referencesTp (§ 3.2, § 6.2)', () {
    test('ligne sans le champ : null (serveur ancien, fonction inactive) ; ligne lue comme avant', () {
      final l = SaleItemDetail.fromJson({
        'lgPREENREGISTREMENTDETAILID': 'L1',
        'lgFAMILLEID': 'PF-1',
        'strNAME': 'PRODUIT FICTIF',
        'intCIP': '9990001',
        'intQUANTITY': 2,
        'intPRICEUNITAIR': 1000,
        'intPRICE': 2000,
        'strREF': 'REF-FICT',
      });
      expect(l.referencesTp, isNull);
      expect(l.comptant, isFalse);
      expect(l.intPRICE, 2000);
    });

    test('champs inconnus ignorés, champs absents tolérés, nombres en texte acceptés, élément sans tpId écarté', () {
      final l = SaleItemDetail.fromJson({
        'lgPREENREGISTREMENTDETAILID': 'L7',
        'intQUANTITY': 1,
        'intPRICEUNITAIR': 1000,
        'intPRICE': 1000,
        'comptant': true,
        'referencesTp': [
          {'tpId': 'TP-A', 'libelle': 'ASSUREUR A', 'valeur': '800', 'taux': 80.0, 'defaut': false, 'inconnu': [1, 2]},
          {'tpId': 'TP-B'},
          {'libelle': 'SANS IDENTIFIANT'},
          'pas un objet',
        ],
      });
      final r = l.referencesTp!;
      expect(r, hasLength(2));
      expect(r[0].detailId, 'L7', reason: 'detailId absent : celui de la ligne');
      expect((r[0].valeur, r[0].taux, r[0].defaut, r[0].premier), (800, 80, false, false));
      expect((r[1].valeur, r[1].taux, r[1].defaut), (0, 0, true), reason: 'defaut absent = valeur par défaut');
      expect(r[1].nom, 'TP-B', reason: 'nom de repli jamais vide');
      expect(l.comptant, isTrue);
    });

    test('referencesTp illisible (pas une liste) : null, la ligne reste lisible', () {
      final l = SaleItemDetail.fromJson({'lgPREENREGISTREMENTDETAILID': 'L1', 'referencesTp': 'cassé', 'intQUANTITY': 1});
      expect(l.referencesTp, isNull);
      expect(l.intQUANTITY, 1);
    });

    test('toString ne montre aucun contenu (journaux)', () {
      expect('${_ref('TP-A')}', 'ReferenceTp(…)');
      expect('${const PartLigneTp(tiersPayantId: 'TP-A', demande: 800, part: 200)}', 'PartLigneTp(…)');
    });

    test('parts : absent ou illisible → null ; élément sans part écarté', () {
      expect(PartLigneTp.listeDepuis(null), isNull);
      expect(PartLigneTp.listeDepuis('x'), isNull);
      final p = PartLigneTp.listeDepuis([
        {'tiersPayantId': 'TP-B', 'demande': 800, 'part': 200, 'plafonne': true},
        {'tiersPayantId': 'TP-A', 'demande': 800},
      ])!;
      expect(p, hasLength(1));
      expect((p[0].demande, p[0].part, p[0].plafonne), (800, 200, true));
    });
  });

  group('contrôle de la saisie (§ 4.2) : refus sur le téléphone, rien d\'envoyé', () {
    final refs = [_ref('TP-A')];
    PlanReference plan(SaisieTp s, {bool pec = true}) => planReference(refs, {'TP-A': s}, prixVente: 1000, priseEnChargeTotale: pec);

    test('prix 4 refusé', () {
      final p = plan(_s(4, 80));
      expect(p.refus, 'Le prix de référence (4) doit être d\'au moins 5.');
      expect(p.etapes, isEmpty);
    });
    test('prix supérieur au prix de vente refusé', () {
      expect(plan(_s(1001, 80)).refus, contains('dépasse le prix de vente'));
      expect(plan(_s(1001, 80)).etapes, isEmpty);
    });
    test('taux 4 et taux 101 refusés', () {
      expect(plan(_s(1000, 4)).refus, 'Le taux (4) doit être compris entre 5 et 100.');
      expect(plan(_s(1000, 101)).refus, 'Le taux (101) doit être compris entre 5 et 100.');
    });
    test('champ vide refusé', () {
      expect(plan(_s('', 80)).refus, 'Le prix de référence et le taux sont obligatoires.');
      expect(plan(_s(1000, ' ')).refus, 'Le prix de référence et le taux sont obligatoires.');
    });
    test('bornes acceptées : prix 5 et prix de vente, taux 5 et 100 (sans prise en charge totale)', () {
      expect(plan(_s(5, 5)).refus, isNull);
      expect(plan(_s(1000, 100), pec: false).etapes.single.toString(), 'saisie(TP-A, 1000, 100)');
    });
    test('prix de vente 0 : pas de borne haute (comme le serveur)', () {
      expect(motifSaisie(_s(99999, 50), prixVente: 0), isNull);
    });
    test('deux assurances : le motif nomme l\'assurance', () {
      final p = planReference([_ref('TP-A'), _ref('TP-B', nom: 'MUTUELLE B', taux: 20)], {'TP-A': _s(1000, 80), 'TP-B': _s(4, 20)},
          prixVente: 1000, priseEnChargeTotale: true);
      expect(p.refus, startsWith('MUTUELLE B : '));
    });
  });

  group('plan d\'envoi (§ 3.3, § 4.3, § 5.2, § 5.3)', () {
    test('« Enregistrer » sans changement : rien d\'envoyé (une valeur par défaut ne devient jamais une référence)', () {
      final p = planReference([_ref('TP-A')], {'TP-A': _s(1000, 80)}, prixVente: 1000, priseEnChargeTotale: true);
      expect(p.vide, isTrue);
      expect(saisieModifiee(_ref('TP-A'), _s(' 1000 ', '80')), isFalse);
    });

    test('valeur et taux partent ensemble, seulement les assurances modifiées, dans l\'ordre affiché', () {
      final refs = [_ref('TP-A'), _ref('TP-B', nom: 'MUTUELLE B', taux: 20)];
      final p1 = planReference(refs, {'TP-A': _s(1000, 80), 'TP-B': _s(1000, 30)}, prixVente: 1000, priseEnChargeTotale: true);
      expect(p1.etapes.map((e) => '$e'), ['saisie(TP-B, 1000, 30)'], reason: 'prix inchangé envoyé avec le taux');
      final p2 = planReference(refs, {'TP-A': _s(800, 80), 'TP-B': _s(600, 20)}, prixVente: 1000, priseEnChargeTotale: true);
      expect(p2.etapes.map((e) => '$e'), ['saisie(TP-A, 800, 80)', 'saisie(TP-B, 600, 20)']);
    });

    test('taux mis à 100 (réglage à 1) : confirmation, `premier` seul si le prix n\'a pas changé', () {
      final refs = [_ref('TP-A'), _ref('TP-B', nom: 'MUTUELLE B', taux: 20)];
      final p = planReference(refs, {'TP-A': _s(1000, 80), 'TP-B': _s(1000, 100)}, prixVente: 1000, priseEnChargeTotale: true);
      expect(p.aConfirmer?.tpId, 'TP-B');
      expect(p.etapes.map((e) => '$e'), ['premier(TP-B)']);
    });

    test('taux 100 + prix changé : prix d\'abord avec le taux D\'AVANT, puis `premier` ; jamais 100 par § 3.3', () {
      final p = planReference([_ref('TP-B', nom: 'MUTUELLE B', taux: 20)], {'TP-B': _s(700, 100)}, prixVente: 1000, priseEnChargeTotale: true);
      expect(p.etapes.map((e) => '$e'), ['saisie(TP-B, 700, 20)', 'premier(TP-B)']);
      expect(p.etapes.where((e) => !e.premier).every((e) => e.taux != 100), isTrue);
    });

    test('réglage à 0 : 100 est un taux comme un autre (§ 3.3, sans question)', () {
      final p = planReference([_ref('TP-B', taux: 20)], {'TP-B': _s(1000, 100)}, prixVente: 1000, priseEnChargeTotale: false);
      expect(p.aConfirmer, isNull);
      expect(p.etapes.map((e) => '$e'), ['saisie(TP-B, 1000, 100)']);
    });

    test('assurance qui passe déjà en premier : pas de nouvelle confirmation ; retour à 30 par § 3.3', () {
      final premier = _ref('TP-B', taux: 100, premier: true);
      final p1 = planReference([premier], {'TP-B': _s(800, 100)}, prixVente: 1000, priseEnChargeTotale: true);
      expect(p1.aConfirmer, isNull);
      expect(p1.etapes.map((e) => '$e'), ['saisie(TP-B, 800, 100)'], reason: 'le serveur garde le taux d\'avant la marque');
      final p2 = planReference([premier], {'TP-B': _s(1000, 30)}, prixVente: 1000, priseEnChargeTotale: true);
      expect(p2.etapes.map((e) => '$e'), ['saisie(TP-B, 1000, 30)']);
    });

    test('taux du client déjà à 100 (sans marque) : le prix part avec 100, sans confirmation', () {
      final p = planReference([_ref('TP-A', taux: 100)], {'TP-A': _s(900, 100)}, prixVente: 1000, priseEnChargeTotale: true);
      expect(p.aConfirmer, isNull);
      expect(p.etapes.map((e) => '$e'), ['saisie(TP-A, 900, 100)']);
    });

    test('deux taux de 80 % avec deux prix à 60 % : accepté, jamais de somme des taux (§ 4.4)', () {
      final refs = [_ref('TP-A'), _ref('TP-B', nom: 'MUTUELLE B', taux: 20)];
      final p = planReference(refs, {'TP-A': _s(600, 80), 'TP-B': _s(600, 80)}, prixVente: 1000, priseEnChargeTotale: true);
      expect(p.refus, isNull);
      expect(p.etapes, hasLength(2));
    });
  });

  group('textes', () {
    test('petite ligne : rien aux valeurs par défaut ; « A 80 % sur 800 » ; « B passe en premier »', () {
      expect(resumeReferences([_ref('TP-A')]), isNull);
      expect(resumeReferences(const []), isNull);
      expect(resumeReferences([_ref('TP-A', valeur: 800, defaut: false)]), 'ASSUREUR A 80 % sur 800');
      expect(resumeReferences([_ref('TP-A'), _ref('TP-B', nom: 'MUTUELLE B', taux: 100, premier: true)]), 'MUTUELLE B passe en premier');
      expect(resumeReferences([_ref('TP-A', valeur: 1500, defaut: false, taux: 70)]), contains('sur 1'));
    });

    test('avertissement § 7 : texte du pharmacien ; « avant son plafond » ; rien sans `parts` ou sans dépassement', () {
      final b = _ref('TP-B', nom: 'MUTUELLE B', taux: 20);
      const parts = [PartLigneTp(tiersPayantId: 'TP-B', demande: 800, part: 200)];
      expect(avertissementParts(parts, b, 80), '80 % demandé, soit 800, mais il ne reste que 200 à payer sur cette ligne.');
      expect(avertissementParts(const [PartLigneTp(tiersPayantId: 'TP-B', demande: 800, part: 200, plafonne: true)], b, 80),
          '80 % demandé, soit 800, mais il ne reste que 200 à payer sur cette ligne avant son plafond.');
      expect(avertissementParts(parts, b, 80, avecNom: true), startsWith('MUTUELLE B : 80 %'));
      expect(avertissementParts(null, b, 80), isNull);
      expect(avertissementParts(const [PartLigneTp(tiersPayantId: 'TP-B', demande: 480, part: 480)], b, 80), isNull);
    });

    test('effets annoncés à la confirmation (§ 7) ; rien sans la route', () {
      final a = _ref('TP-A'), b = _ref('TP-B', nom: 'MUTUELLE B', taux: 20);
      const p = (
        avant: [PartLigneTp(tiersPayantId: 'TP-A', demande: 800, part: 800), PartLigneTp(tiersPayantId: 'TP-B', demande: 200, part: 200)],
        parts: [PartLigneTp(tiersPayantId: 'TP-B', demande: 1000, part: 1000), PartLigneTp(tiersPayantId: 'TP-A', demande: 800, part: 0)],
      );
      expect(effetsPremier(p, b, [a, b]), ['ASSUREUR A ne paiera plus rien (800 avant)']);
      expect(effetsPremier(null, b, [a, b]), isEmpty);
    });

    test('corps des écritures : tous les tiers payants de la vente (taux de la vente), remiseId null', () {
      final c = corpsSaisieReference(tiersPayantId: 'TP-B', valeur: 800, taux: 80, tierspayants: [
        (compteTp: 'CPT-A', numBon: 'BON-FICT-1', taux: 80),
        (compteTp: 'CPT-B', numBon: 'BON-FICT-2', taux: 20),
      ]);
      expect(c['tiersPayantId'], 'TP-B');
      expect((c['valeur'], c['taux']), (800, 80));
      expect(c.containsKey('remiseId'), isTrue);
      expect(c['remiseId'], isNull);
      expect((c['tierspayants'] as List).map((e) => (e as Map)['taux']), [80, 20], reason: 'taux de la vente, pas celui de la ligne');
    });
  });
}
