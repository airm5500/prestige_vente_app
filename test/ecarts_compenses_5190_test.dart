// UNITAIRES — Prestige Mobile V3 5.19.0 : écarts qui se compensent peut-être (pointage BL, demande du pharmacien du
// 22/12 : « une confusion à la vente ou à l'entrée donne -1 sur A et +1 sur B »). Règle pure de
// lib/reception/ecarts_compenses.dart :
//  - paires de même valeur absolue et de signe opposé seulement ;
//  - classement : noms (même racine : autre dosage / autre forme), emplacement (même / voisin), prix proches, vente ou
//    entrée non nulle ; seuil 2 (aucun indice : pas de paire) ;
//  - appariement glouton par score, une ligne jamais utilisée deux fois ; ordre déterministe.
// Données fictives.
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/models/bon_livraison_item.dart';
import 'package:prestige_vente_app/reception/ecarts_compenses.dart';
import 'package:prestige_vente_app/reception/mouvements_pointage.dart';

LigneEcart _l(String id, String nom, int ecart, {String zone = 'RAYON A1', int prix = 1500, MouvementsLigne? m}) =>
    LigneEcart(id: id, designation: nom, zone: zone, prix: prix, ecart: ecart, mouvement: m);

void main() {
  group('désignations', () {
    test('racine : premier mot de 3 lettres au moins, sans chiffre ni forme ; accents et casse ignorés', () {
      expect(racineDesignation('DOLIFICTIF 500MG CPR B/16'), 'DOLIFICTIF');
      expect(racineDesignation('éfferalgan fictif 1g'), 'EFFERALGAN');
      expect(racineDesignation('CPR 10 ALPHAFICTIF'), 'ALPHAFICTIF');
      expect(racineDesignation('5 G'), '');
    });

    test('même produit, autre dosage / autre forme / les deux / même nom', () {
      expect(indiceNom('DOLIFICTIF 500MG CPR B/16', 'DOLIFICTIF 1000MG CPR B/8')!.$1, IndicePaire.autreDosage);
      expect(indiceNom('DOLIFICTIF 500 MG CPR', 'DOLIFICTIF 500 MG GELULE')!.$1, IndicePaire.autreForme);
      expect(indiceNom('DOLIFICTIF 500MG CPR', 'DOLIFICTIF 2,4% SIROP')!.$1, IndicePaire.autreDosageForme);
      expect(indiceNom('DOLIFICTIF FRAISE', 'DOLIFICTIF ORANGE')!.$1, IndicePaire.memeNom);
      expect(indiceNom('AMOXIFICTINE 500', 'AMOXIFICTAL 1G')!.$1, IndicePaire.nomsProches);
      expect(indiceNom('ALPHA FICTIF', 'BETA FICTIF'), isNull);
      expect(indiceNom('DOLIFICTIF 500MG', 'DOLIFICTIF 1G')!.$2, 4);
      expect(indiceNom('AMOXIFICTINE', 'AMOXIFICTAL')!.$2, 2);
    });

    test('emplacements : même (+2), voisin (+1), sans rapport ou non défini : rien', () {
      expect(indiceEmplacement('RAYON A1', 'rayon a1'), (IndicePaire.memeEmplacement, 2.0));
      expect(indiceEmplacement('RAYON A1', 'RAYON A2'), (IndicePaire.emplacementVoisin, 1.0));
      expect(indiceEmplacement('ETAGERE 12', 'ETAGERE 11'), (IndicePaire.emplacementVoisin, 1.0));
      expect(indiceEmplacement('RAYON A1', 'RAYON A3'), isNull);
      expect(indiceEmplacement('RAYON A1', 'FRIGO'), isNull);
      expect(indiceEmplacement('Non défini', 'Non défini'), isNull, reason: 'emplacement inconnu : aucun indice');
      expect(indiceEmplacement('', ''), isNull);
    });

    test('prix proches : 15 % au plus ; prix nul : non', () {
      expect(prixProches(1000, 1150), isTrue);
      expect(prixProches(1000, 1200), isFalse);
      expect(prixProches(0, 0), isFalse);
    });
  });

  group('paires', () {
    test('-1 sur A et +1 sur B, même produit autre dosage : une paire, A en moins, B en plus', () {
      final p = ecartsCompenses([
        _l('A', 'DOLIFICTIF 500MG CPR', -1),
        _l('B', 'DOLIFICTIF 1000MG CPR', 1),
      ]);
      expect(p, hasLength(1));
      expect(p.single.moins.id, 'A');
      expect(p.single.plus.id, 'B');
      expect(p.single.valeur, 1);
      expect(p.single.libelle, 'même produit, autre dosage, même emplacement, prix proches');
      expect(p.single.probable, isTrue);
      expect(p.single.autre('A').id, 'B');
      expect(textePeutEtreConfondu(p.single, 'A'), 'Peut-être confondu avec DOLIFICTIF 1000MG CPR (+1)');
      expect(textePeutEtreConfondu(p.single, 'B'), 'Peut-être confondu avec DOLIFICTIF 500MG CPR (-1)');
    });

    test('valeurs absolues différentes ou même signe : aucune paire', () {
      expect(ecartsCompenses([_l('A', 'DOLIFICTIF 500MG', -1), _l('B', 'DOLIFICTIF 1G', 2)]), isEmpty);
      expect(ecartsCompenses([_l('A', 'DOLIFICTIF 500MG', 1), _l('B', 'DOLIFICTIF 1G', 1)]), isEmpty);
      expect(ecartsCompenses([_l('A', 'DOLIFICTIF 500MG', -1), _l('B', 'DOLIFICTIF 1G', 0)]), isEmpty);
    });

    test('aucun indice (noms, emplacement, prix sans rapport) : pas de paire ; prix proches seuls : pas assez', () {
      expect(ecartsCompenses([_l('A', 'ALPHA FICTIF', -2, zone: 'RAYON A1', prix: 500), _l('B', 'BETA FICTIF', 2, zone: 'FRIGO', prix: 9000)]), isEmpty);
      expect(ecartsCompenses([_l('A', 'ALPHA FICTIF', -2, zone: 'RAYON A1'), _l('B', 'BETA FICTIF', 2, zone: 'FRIGO')]), isEmpty,
          reason: 'prix proches seuls : score 1 < 2');
      final memeRayon = ecartsCompenses([_l('A', 'ALPHA FICTIF', -2), _l('B', 'BETA FICTIF', 2, prix: 9000)]);
      expect(memeRayon, hasLength(1), reason: 'même emplacement : score 2, piste possible');
      expect(memeRayon.single.probable, isFalse);
    });

    test('vente ou entrée non nulle renforcent (sens d\'une confusion : +1, autre : +0,5)', () {
      final base = evaluerPaire(_l('A', 'ALPHA FICTIF', -1, zone: 'FRIGO'), _l('B', 'BETA FICTIF', 1));
      expect(base.score, 1, reason: 'prix proches seulement');
      final vente = evaluerPaire(_l('A', 'ALPHA FICTIF', -1, zone: 'FRIGO'), _l('B', 'BETA FICTIF', 1, m: const MouvementsLigne(vendu: 2)));
      expect(vente.score, 2);
      expect(vente.indices, contains(IndicePaire.mouvement));
      final entree = evaluerPaire(_l('A', 'ALPHA FICTIF', -1, zone: 'FRIGO', m: const MouvementsLigne(entre: 3)), _l('B', 'BETA FICTIF', 1));
      expect(entree.score, 2);
      final autre = evaluerPaire(_l('A', 'ALPHA FICTIF', -1, zone: 'FRIGO', m: const MouvementsLigne(vendu: 1)), _l('B', 'BETA FICTIF', 1));
      expect(autre.score, 1.5);
    });

    test('appariement glouton par score : une ligne n\'est jamais utilisée deux fois', () {
      // A (-1) peut aller avec B (+1, même produit) ou C (+1, même rayon) ; D (-1) avec C seulement.
      final p = ecartsCompenses([
        _l('A', 'DOLIFICTIF 500MG CPR', -1),
        _l('B', 'DOLIFICTIF 1000MG CPR', 1, zone: 'RAYON B4', prix: 3000),
        _l('C', 'GAMMA FICTIF GEL', 1),
        _l('D', 'GAMMA FICTIF CREME', -1),
      ]);
      expect(p, hasLength(2));
      expect({for (final x in p) '${x.moins.id}${x.plus.id}'}, {'AB', 'DC'});
      final ids = [for (final x in p) ...[x.moins.id, x.plus.id]];
      expect(ids.toSet(), hasLength(ids.length), reason: 'aucune ligne dans deux paires');
      // Plus probable d'abord.
      expect(p.first.score, greaterThanOrEqualTo(p.last.score));
    });

    test('trois lignes pour une place : la paire la plus probable gagne, la troisième reste seule', () {
      final p = ecartsCompenses([
        _l('A', 'DOLIFICTIF 500MG CPR', -3),
        _l('B', 'DOLIFICTIF 1000MG CPR', 3, zone: 'FRIGO'),
        _l('C', 'DOLIFICTIF 500MG SIROP', 3),
      ]);
      expect(p, hasLength(1));
      expect(p.single.plus.id, 'C', reason: 'même produit + même rayon + prix > même produit seul');
      expect(pairesParLigne(p).keys, unorderedEquals(['A', 'C']));
    });

    test('ordre déterministe à égalité (plus grand écart, puis ordre des lignes)', () {
      final lignes = [
        _l('A', 'ALPHA FICTIF', -1),
        _l('B', 'BETA FICTIF', 1, prix: 9000),
        _l('C', 'GAMMA FICTIF', -2),
        _l('D', 'DELTA FICTIF', 2, prix: 9000),
      ];
      final p1 = ecartsCompenses(lignes);
      final p2 = ecartsCompenses(lignes.reversed);
      expect(p1.map((p) => '${p.moins.id}${p.plus.id}').toList(), ['CD', 'AB']);
      expect(p2.map((p) => '${p.moins.id}${p.plus.id}').toSet(), {'CD', 'AB'});
    });

    test('beaucoup de lignes (300) : rapide, résultat cohérent', () {
      final lignes = [for (var i = 0; i < 300; i++) _l('L$i', 'PRODUIT FICTIF ${i % 40} MG', i.isEven ? -(1 + i % 3) : (1 + i % 3), zone: 'RAYON ${i % 7}')];
      final sw = Stopwatch()..start();
      final p = ecartsCompenses(lignes);
      expect(sw.elapsedMilliseconds, lessThan(2000));
      final ids = [for (final x in p) ...[x.moins.id, x.plus.id]];
      expect(ids.toSet(), hasLength(ids.length));
      for (final x in p) {
        expect(x.moins.ecart, -x.plus.ecart);
        expect(x.score, greaterThanOrEqualTo(seuilPaire));
      }
    });
  });

  test('lignes du BL : contrôlées et en écart seulement, référence théorique ou machine', () {
    BonLivraisonItem it(String id, {int init = 5, int recu = 5, int machine = 10}) => BonLivraisonItem(
        id: id, produitId: 'P$id', nomProduit: 'FICTIF $id', cip: '1', qteCommandee: recu, qteRecue: recu, stockFinal: machine,
        stockInitialReel: init, freeQty: 0, isChecked: false, checkedQuantity: 0, prixAchat: 1, prixVente: 2, zoneGeoName: 'Z');
    final items = [it('a'), it('b'), it('c'), it('d', machine: 9)];
    final comptees = {'a': 9, 'b': 10, 'd': 10}; // théorique 10 partout ; c non contrôlée
    final t = lignesEcartDuBl(items, comptees, 'theorique', mouvement: (id) => id == 'a' ? const MouvementsLigne(vendu: 1) : null);
    expect(t.map((l) => (l.id, l.ecart)), [('a', -1)]);
    expect(t.single.mouvement, const MouvementsLigne(vendu: 1));
    final m = lignesEcartDuBl(items, comptees, 'machine');
    expect(m.map((l) => (l.id, l.ecart)), [('a', -1), ('d', 1)]);
  });
}
