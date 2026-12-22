// UNITAIRES — Prestige Mobile V3 5.19.0 : rapport PDF du pointage BL (lib/services/pdf_service.dart).
//  - section « Écarts qui se compensent peut-être » juste après la partie « Écarts » (avant « Conformes ») :
//    « A -1 <-> B +1 · même produit, autre dosage », pistes à vérifier ; absente sans paire ; paire avec au moins une
//    ligne imprimée ;
//  - colonne « Motif » courte seulement si une ligne imprimée en écart est expliquée ; section « Remarques du
//    pointage » (produit, motif, produit confondu, commentaire, auteur, heure) ;
//  - sans paire ni explication : PDF identique à celui de la 5.18.0 ; noir et gris ; en-têtes entiers (police réelle) ;
//    intertitres jamais seuls en bas de page (1 à 60 lignes avant).
// Données FICTIVES uniquement.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:prestige_vente_app/api/models/bon_livraison_item.dart';
import 'package:prestige_vente_app/reception/explications_ecarts.dart';
import 'package:prestige_vente_app/reception/mouvements_pointage.dart';
import 'package:prestige_vente_app/services/pdf_service.dart';
import 'package:prestige_vente_app/services/pdf_style.dart';

import 'outils/pdf_pointage_fictif.dart';
import 'pdf_sauts_page_5151_test.dart' show textePages;

final _edition = DateTime(2026, 12, 22, 11, 5);

/// Théorique = 5 + 5 = 10 (quantités pointées dans la table du BL).
BonLivraisonItem _it(String id, String nom, {String zone = 'RAYON A1', int prix = 1500, String? cip}) => BonLivraisonItem(
    id: id, produitId: 'P$id', nomProduit: nom, cip: cip ?? '7700${id.hashCode.abs() % 1000}', qteCommandee: 5, qteRecue: 5,
    stockFinal: 10, stockInitialReel: 5, freeQty: 0, isChecked: false, checkedQuantity: 0, prixAchat: 1000, prixVente: prix, zoneGeoName: zone);

/// A (-1) / B (+1) : même produit autre dosage ; C (-2) / D (+2) : même rayon ; [n] lignes conformes ; une non pointée.
({List<BonLivraisonItem> items, Map<String, int> pointees}) _bl({int n = 6}) {
  final items = [
    _it('A', 'PAIRE FICTIVE 500MG CPR', cip: '9100001'),
    _it('B', 'PAIRE FICTIVE 1000MG CPR', zone: 'RAYON B2', cip: '9100002'),
    _it('C', 'ALPHA FICTIF SIROP', zone: 'FRIGO', prix: 500, cip: '9100003'),
    _it('D', 'BETA FICTIF GEL', zone: 'FRIGO', prix: 9000, cip: '9100004'),
    for (var i = 0; i < n; i++) _it('K$i', 'CONFORME FICTIF ${i.toString().padLeft(2, '0')}', zone: 'RAYON C${i % 3}', cip: '92${i.toString().padLeft(5, '0')}'),
    _it('N', 'NON POINTE FICTIF', cip: '9300001'),
  ];
  return (items: items, pointees: {'A': 9, 'B': 11, 'C': 8, 'D': 12, for (var i = 0; i < n; i++) 'K$i': 10});
}

String _stable(Uint8List o) =>
    latin1.decode(o).replaceAll(RegExp(r'/ID\s*\[[^\]]*\]'), '').replaceAll(RegExp(r'/(CreationDate|ModDate)\s*\([^)]*\)'), '');

/// Texte des pages, espaces multiples réduites (cellule de la flèche dessinée : aucun texte).
String _texte(Uint8List o) => textePages(o).join(' ').replaceAll(RegExp(r' {2,}'), ' ');

bool _paysage(Uint8List o) => latin1.decode(o).contains('/MediaBox[0 0 ${PdfPageFormat.a4.height.toInt()}.');

void main() {
  final service = PdfService();

  Future<Uint8List> pdf(
    ({List<BonLivraisonItem> items, Map<String, int> pointees}) b, {
    String filtre = 'Tous - Tout',
    Map<String, ExplicationEcart> explications = const {},
    List<BonLivraisonItem>? items,
    MouvementsRapport mouvements = MouvementsRapport.aucun,
  }) =>
      service.construireRapportBl(
          bl: blFictif, items: items ?? b.items, checkedQuantities: b.pointees, filterTitle: filtre, comparisonMode: 'theorique',
          officine: 'PHARMACIE FICTIVE', utilisateur: 'Agent Essai', edition: _edition, compress: false,
          explications: explications, lignesBl: b.items, mouvements: mouvements);

  ExplicationEcart expl(String id, MotifEcart m, {String? confondu, String commentaire = ''}) => ExplicationEcart(
      detailId: id, motif: m, detailConfonduId: confondu, commentaire: commentaire, auteur: 'Agent Essai', le: DateTime(2026, 12, 22, 10, 42));

  group('écarts qui se compensent peut-être', () {
    test('section juste après « Écarts », avant « Conformes » ; paires les plus probables d\'abord ; à vérifier', () async {
      final t = _texte(await pdf(_bl()));
      final ecarts = t.indexOf('Écarts (4)');
      final paires = t.indexOf('Écarts qui se compensent peut-être (2)');
      final conformes = t.indexOf('Conformes (6)');
      expect(ecarts, greaterThan(0));
      expect(paires, greaterThan(ecarts));
      expect(conformes, greaterThan(paires));
      final section = t.substring(paires, conformes);
      expect(section, contains('Ligne en moins Écart Ligne en plus Écart À vérifier'));
      expect(section, contains('PAIRE FICTIVE 500MG CPR -1 PAIRE FICTIVE 1000MG CPR +1 même produit, autre dosage, prix proches'));
      expect(section, contains('ALPHA FICTIF SIROP -2 BETA FICTIF GEL +2 même emplacement'));
      expect(section.indexOf('PAIRE FICTIVE 500MG'), lessThan(section.indexOf('ALPHA FICTIF SIROP')), reason: 'la plus probable d\'abord');
      expect(section, contains('à vérifier'));
      expect(section, contains('Aucune quantité n\'est corrigée.'));
    });

    test('mode groupé : après « Écarts · toutes zones », avant les conformes groupés', () async {
      final t = _texte(await pdf(_bl(), filtre: 'Tous (Groupés) - Tout'));
      final ecarts = t.indexOf('Écarts (4) · toutes zones');
      final paires = t.indexOf('Écarts qui se compensent peut-être (2)');
      expect(ecarts, greaterThan(0));
      expect(paires, greaterThan(ecarts));
      expect(t.indexOf('Conformes (6)'), greaterThan(paires));
    });

    test('absente sans paire : PDF identique à celui de la 5.18.0 (mêmes octets)', () async {
      final b = blItemsFictifs(60); // écarts +3 et -5 : aucune paire
      final avant = await service.construireRapportBl(
          bl: blFictif, items: b.items, checkedQuantities: b.pointees, filterTitle: 'Tous - Tout', comparisonMode: 'theorique',
          officine: 'PHARMACIE FICTIVE', utilisateur: 'Agent Essai', edition: _edition, compress: false);
      final apres = await pdf(b);
      expect(_stable(apres), _stable(avant));
      expect(_texte(apres), isNot(contains('compensent')));
      expect(_texte(apres), isNot(contains('Remarques du pointage')));
    });

    test('filtre : paire gardée si une des deux lignes est imprimée ; aucune ligne en écart imprimée : pas de section', () async {
      final b = _bl();
      final seulA = await pdf(b, items: [b.items[0], ...b.items.sublist(4)]);
      final t = _texte(seulA);
      expect(t, contains('Écarts qui se compensent peut-être (1)'));
      expect(t, contains('PAIRE FICTIVE 500MG CPR -1 PAIRE FICTIVE 1000MG CPR +1'), reason: 'B nommée même hors du filtre');
      final conformes = await pdf(b, items: b.items.sublist(4));
      expect(_texte(conformes), isNot(contains('compensent')));
    });

    test('quantités vendues / entrées relues : elles renforcent une paire (mêmes valeurs que les colonnes)', () async {
      final b = (
        items: [_it('A', 'ALPHA FICTIF', zone: 'FRIGO', cip: '9100001'), _it('B', 'BETA FICTIF', cip: '9100002')],
        pointees: {'A': 9, 'B': 11}
      );
      expect(_texte(await pdf(b)), isNot(contains('compensent')), reason: 'prix proches seuls');
      final t = _texte(await pdf(b, mouvements: MouvementsRapport.lus({'B': const MouvementsLigne(vendu: 1)})));
      expect(t, contains('ALPHA FICTIF -1 BETA FICTIF +1 prix proches, vente ou entrée sur l\'une des lignes'));
    });
  });

  group('explications', () {
    test('colonne « Motif » (libellé court) et « Remarques du pointage » ; lignes non expliquées : cellule vide', () async {
      final o = await pdf(_bl(), explications: {
        'A': expl('A', MotifEcart.confusion, confondu: 'B', commentaire: 'Rangés côte à côte, boîtes proches'),
        'C': expl('C', MotifEcart.cassePerime),
        'K0': expl('K0', MotifEcart.autre), // ligne conforme : ignorée
      });
      final t = _texte(o);
      expect(t, contains('Compté Écart Motif'));
      expect(t, contains('9100001 PAIRE FICTIVE 500MG CPR RAYON A1 5 5 10 9 -1 Confusion'));
      expect(t, contains('9100003 ALPHA FICTIF SIROP FRIGO 5 5 10 8 -2 Casse/pér.'));
      expect(t, contains('9100002 PAIRE FICTIVE 1000MG CPR RAYON B2 5 5 10 11 +1 9100003'), reason: 'B sans explication : cellule vide');
      expect(t, contains('Motif : explication de l\'écart saisie au pointage'));
      final r = t.indexOf('Remarques du pointage (2)');
      expect(r, greaterThan(t.indexOf('Non contrôlées (1)')), reason: 'à la fin du rapport');
      final rem = t.substring(r);
      expect(rem, contains('Produit Motif Produit confondu Commentaire Par Heure'));
      expect(rem, contains('PAIRE FICTIVE 500MG CPR Confusion avec un autre produit PAIRE FICTIVE 1000MG CPR Rangés côte à côte, boîtes proches Agent Essai 22/12 10:42'));
      expect(rem, contains('ALPHA FICTIF SIROP Casse ou périmé Agent Essai 22/12 10:42'));
      expect(rem, isNot(contains('CONFORME FICTIF 00')), reason: 'explication d\'une ligne sans écart : ignorée');
      expect(_paysage(o), isTrue, reason: 'Zone + Motif : désignation trop étroite en portrait (règle de la 5.14.0)');
    });

    test('aucune explication d\'une ligne imprimée en écart : ni colonne, ni section ; PDF identique', () async {
      final b = _bl();
      expect(_stable(await pdf(b, explications: {'K1': expl('K1', MotifEcart.autre)})), _stable(await pdf(b)));
    });

    test('commentaire hors Latin-1 : imprimable (équivalents simples), jamais un carré', () async {
      final t = _texte(await pdf(_bl(), explications: {'D': expl('D', MotifEcart.autre, commentaire: 'Écart « vu » — l’étiquette…')}));
      expect(t, contains('Écart « vu » - l\'étiquette...'));
    });
  });

  group('mise en page', () {
    test('« Motif » : chaque libellé court tient en gras sur une ligne (Helvetica gras 9 pt, marge 4 pt)', () {
      final f = PdfFont.helveticaBold(PdfDocument());
      for (final m in [...MotifEcart.values.map((m) => m.court), 'Motif']) {
        final l = f.stringMetrics(PdfStyle.imprimable(m)).advanceWidth * PdfStyle.corps;
        expect(l + 2 * 5 + 0.5, lessThanOrEqualTo(PdfService.largeurMotif), reason: m);
      }
    });

    test('noir et gris seulement', () async {
      final o = await pdf(_bl(), explications: {'A': expl('A', MotifEcart.confusion, confondu: 'B')});
      final couleurs = RegExp(r'(\d*\.?\d+) (\d*\.?\d+) (\d*\.?\d+) (rg|RG)').allMatches(latin1.decode(o));
      expect(couleurs, isNotEmpty);
      for (final c in couleurs) {
        expect({c.group(1), c.group(2), c.group(3)}, hasLength(1), reason: 'couleur non grise : ${c.group(0)}');
      }
    });

    test('1 à 60 lignes avant : intertitres des deux sections jamais seuls en bas de page', () async {
      final defauts = <String>[];
      for (var n = 1; n <= 60; n++) {
        final b = _bl(n: n);
        final o = await pdf(b, explications: {
          'A': expl('A', MotifEcart.confusion, confondu: 'B'),
          'B': expl('B', MotifEcart.erreurLivraison),
          'C': expl('C', MotifEcart.erreurVente),
          'D': expl('D', MotifEcart.autre),
        });
        final pages = textePages(o).map((p) => p.replaceAll(RegExp(r' {2,}'), ' ')).toList();
        var vuesPaires = 0, vuesRemarques = 0;
        for (var p = 0; p < pages.length; p++) {
          final page = pages[p];
          final ip = page.indexOf('Écarts qui se compensent');
          if (ip >= 0) {
            vuesPaires++;
            if (!RegExp(r'Ligne en plus Écart À vérifier .*FICTI').hasMatch(page.substring(ip))) defauts.add('$n : paires seules page ${p + 1}');
          }
          final ir = page.indexOf(RegExp(r'Remarques du pointage \(\d'));
          if (ir >= 0) {
            vuesRemarques++;
            if (!RegExp(r'Par Heure .*Agent Essai').hasMatch(page.substring(ir))) defauts.add('$n : remarques seules page ${p + 1}');
          }
        }
        if (vuesPaires != 1 || vuesRemarques != 1) defauts.add('$n : sections vues $vuesPaires / $vuesRemarques fois');
      }
      expect(defauts, isEmpty, reason: defauts.take(8).join('\n'));
    });
  });
}
