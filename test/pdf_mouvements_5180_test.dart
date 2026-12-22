// 5.18.0 — Rapport PDF du pointage BL : colonnes « Vendu » et « Entré » (demande 81), les quantités déjà affichées à
// l'écran depuis 5.10.0 (« -5 » vendu, « +3 » entré). Données FICTIVES uniquement (générées ici).
//  - colonnes après « Écart », signe comme à l'écran, noir et gris seulement, cellule vide si 0 ou inconnu ;
//  - colonnes seulement si la capacité est là (lecture réussie) ET qu'au moins une ligne imprimée a un mouvement ;
//    sinon PDF identique à la 5.17.0 ; lecture impossible : mention « Quantités vendues/entrées indisponibles » ;
//  - mention de la référence (stock théorique : depuis la création de la ligne ; machine : depuis la lecture du stock) ;
//  - largeur : en-têtes entiers (police réelle), portrait gardé quand il l'était (filtre d'emplacement, groupé sans
//    écart), colonne Zone du mode groupé conservée, aucun intertitre seul en bas de page (1 à 80 lignes).
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:prestige_vente_app/api/models/bon_livraison_item.dart';
import 'package:prestige_vente_app/reception/mouvements_pointage.dart';
import 'package:prestige_vente_app/services/pdf_service.dart';
import 'package:prestige_vente_app/services/pdf_style.dart';

import 'outils/pdf_pointage_fictif.dart';
import 'pdf_sauts_page_5151_test.dart' show defautsSautsDePage, textePages;

final _edition = DateTime(2026, 12, 22, 9, 41);

/// Mouvements fictifs : une ligne sur 4 vendue, une sur 5 entrée, les autres sans mouvement.
Map<String, MouvementsLigne> mouvementsFictifs(List<BonLivraisonItem> items) => {
      for (var i = 0; i < items.length; i++)
        items[i].id: MouvementsLigne(vendu: i % 4 == 0 ? 1 + i % 6 : 0, entre: i % 5 == 1 ? 2 + i % 3 : 0),
    };

/// Octets sans l'identifiant ni les dates propres à chaque document.
String _stable(Uint8List o) =>
    latin1.decode(o).replaceAll(RegExp(r'/ID\s*\[[^\]]*\]'), '').replaceAll(RegExp(r'/(CreationDate|ModDate)\s*\([^)]*\)'), '');

bool _paysage(Uint8List o) => latin1.decode(o).contains('/MediaBox[0 0 ${PdfPageFormat.a4.height.toInt()}.');

void main() {
  final service = PdfService();
  final b = blItemsFictifs(60);

  Future<Uint8List> pdf({
    String filtre = 'Tous - Tout',
    String comparaison = 'theorique',
    MouvementsRapport mouvements = MouvementsRapport.aucun,
    List<BonLivraisonItem>? items,
  }) =>
      service.construireRapportBl(
          bl: blFictif, items: items ?? b.items, checkedQuantities: b.pointees, filterTitle: filtre, comparisonMode: comparaison,
          officine: 'PHARMACIE FICTIVE', utilisateur: 'Agent Essai', edition: _edition, compress: false, mouvements: mouvements);

  group('conditions d\'affichage', () {
    test('sans capacité (par défaut) : PDF identique à la 5.17.0, aucune mention', () async {
      final defaut = await service.construireRapportBl(
          bl: blFictif, items: b.items, checkedQuantities: b.pointees, filterTitle: 'Tous - Tout', comparisonMode: 'theorique',
          officine: 'PHARMACIE FICTIVE', utilisateur: 'Agent Essai', edition: _edition, compress: false);
      expect(_stable(await pdf()), _stable(defaut));
      final t = textePages(defaut).join(' ');
      expect(t, isNot(contains('Vendu')));
      expect(t, isNot(contains('indisponibles')));
    });

    test('capacité présente mais aucun mouvement non nul : PDF identique', () async {
      final zeros = {for (final i in b.items) i.id: const MouvementsLigne()};
      for (final f in ['Tous - Tout', 'Tous (Groupés) - Tout']) {
        expect(_stable(await pdf(filtre: f, mouvements: MouvementsRapport.lus(zeros))), _stable(await pdf(filtre: f)), reason: f);
        expect(_stable(await pdf(filtre: f, mouvements: MouvementsRapport.lus(const {}))), _stable(await pdf(filtre: f)), reason: f);
      }
    });

    test('mouvement seulement sur une ligne NON imprimée (filtre) : pas de colonnes', () async {
      final m = {b.items[0].id: const MouvementsLigne(vendu: 4)};
      final autres = b.items.sublist(1);
      expect(_stable(await pdf(items: autres, mouvements: MouvementsRapport.lus(m))), _stable(await pdf(items: autres)));
    });

    test('lecture impossible : pas de colonnes, mention discrète « Quantités vendues/entrées indisponibles »', () async {
      final o = await pdf(mouvements: MouvementsRapport.lectureImpossible);
      final t = textePages(o).join(' ');
      expect(t, contains('Quantités vendues/entrées indisponibles.'));
      expect(t, isNot(contains('Vendu Entré')));
      expect(t, contains('Machine Compté Écart 8000000'), reason: 'tableau de la 5.17.0');
    });
  });

  group('colonnes Vendu / Entré', () {
    test('mode liste : après Écart, « -n » / « +n » comme à l\'écran, vide si 0, référence théorique', () async {
      final m = mouvementsFictifs(b.items);
      final o = await pdf(mouvements: MouvementsRapport.lus(m));
      final t = textePages(o).join(' ');
      expect(t, contains('CIP Désignation Zone Avant Entrée Machine Compté Écart Vendu Entré'));
      expect(t, contains('Vendu / Entré : depuis la création de la ligne (stock théorique) : « -5 » = 5 vendus, « +3 » = 3 entrés ; '
          'vide : aucun mouvement.'));
      expect(t, isNot(contains('indisponibles')));
      // Ligne 0 (8000000) : écart +3, vendu 1, pas d'entrée → « +3 -1 » puis la ligne suivante.
      final lignes = PdfService.lignesRapportBl(b.items, b.pointees, 'theorique', mouvements: m);
      for (final l in lignes) {
        final v = m[b.items[lignes.indexOf(l)].id]!;
        expect(l.celluleVendu, v.vendu > 0 ? '-${v.vendu}' : '');
        expect(l.celluleEntre, v.entre > 0 ? '+${v.entre}' : '');
      }
      expect(t, contains('8000000 PRODUIT FICTIF A00 10 MG RAYON A 0 3 1 6 +3 -1 '));
      // Ligne 1 (8000137) : vendu 0, entrée 3 → cellule Vendu vide.
      expect(t, contains('RAYON B 7 3 10 5 -5 +3 '));
      expect(_paysage(o), isTrue, reason: 'colonne Zone : paysage, comme en 5.17.0');
      expect(_paysage(await pdf()), isTrue);
    });

    test('référence machine : mention « depuis la lecture du stock (stock machine) »', () async {
      final t = textePages(await pdf(comparaison: 'machine', mouvements: MouvementsRapport.lus(mouvementsFictifs(b.items)))).join(' ');
      expect(t, contains('Vendu / Entré : depuis la lecture du stock (stock machine)'));
      expect(t, isNot(contains('stock théorique)')));
    });

    test('grands nombres : séparateur des milliers, toujours sur une ligne', () {
      const l = LigneRapportBl(
          cip: '1', designation: 'X', zone: 'A', avant: 0, entree: 0, machine: 0, compte: null, ecart: null,
          mouvement: MouvementsLigne(vendu: 1250, entre: 3));
      expect(PdfStyle.imprimable(l.celluleVendu), '-1 250');
      expect(l.celluleEntre, '+3');
      const inconnu = LigneRapportBl(cip: '1', designation: 'X', zone: 'A', avant: 0, entree: 0, machine: 0, compte: 1, ecart: 0);
      expect(inconnu.celluleVendu, '');
      expect(inconnu.celluleEntre, '');
      expect(inconnu.aMouvement, isFalse);
    });

    test('mode groupé : colonne Zone gardée dans « Écarts · toutes zones », colonnes Vendu / Entré partout', () async {
      final o = await pdf(filtre: 'Tous (Groupés) - Tout', mouvements: MouvementsRapport.lus(mouvementsFictifs(b.items)));
      final t = textePages(o).join(' ');
      expect(t, contains('Écarts (13) · toutes zones CIP Désignation Zone Avant Entrée Machine Compté Écart Vendu Entré'));
      expect(t, contains('Emplacement : FRIGO'));
      expect(RegExp(r'Emplacement : [A-Z ]+ · \d+ lignes CIP Désignation Avant Entrée Machine Compté Écart Vendu Entré').hasMatch(t), isTrue);
    });

    test('noir et gris seulement (aucune couleur saturée)', () async {
      for (final f in ['Tous - Tout', 'Tous (Groupés) - Tout']) {
        final s = latin1.decode(await pdf(filtre: f, mouvements: MouvementsRapport.lus(mouvementsFictifs(b.items))));
        final couleurs = RegExp(r'(-?[\d.]+) (-?[\d.]+) (-?[\d.]+) (?:rg|RG)\b').allMatches(s).toList();
        expect(couleurs, isNotEmpty);
        for (final m in couleurs) {
          expect(m.group(1), m.group(2), reason: m.group(0));
          expect(m.group(2), m.group(3), reason: m.group(0));
        }
      }
    });
  });

  group('largeur', () {
    test('chaque en-tête tient entier dans sa colonne (Helvetica gras 9 pt, marge 4 pt)', () {
      final f = PdfFont.helveticaBold(PdfDocument());
      PdfService.largeursMouvements.forEach((entete, largeur) {
        final texte = f.stringMetrics(PdfStyle.imprimable(entete)).width * PdfStyle.corps;
        // 0,5 pt de jeu au moins : sans jeu, la mise en page coupe le mot (« Avan t »).
        expect(texte + 2 * PdfService.espaceMouvements + 0.5, lessThanOrEqualTo(largeur), reason: entete);
      });
      // Nombres courants (stock de 4 chiffres, écart de 3 chiffres, vente de 4 chiffres) en gras (ligne en écart).
      double l(String s) => f.stringMetrics(s).width * PdfStyle.corps + 2 * PdfService.espaceMouvements + 0.5;
      expect(l('9 999'), lessThanOrEqualTo(PdfService.largeursMouvements['Avant']!));
      expect(l('-999'), lessThanOrEqualTo(PdfService.largeursMouvements['Écart']!));
      expect(l('-1 250'), lessThanOrEqualTo(PdfService.largeursMouvements['Vendu']!));
      expect(l('+999'), lessThanOrEqualTo(PdfService.largeursMouvements['Entré']!));
    });

    test('sans colonne Zone, la désignation garde au moins 200 pt en portrait', () {
      final double fixes = 70 + PdfService.largeursMouvements.values.fold(0.0, (s, l) => s + l);
      expect(PdfStyle.formatPour(fixes), PdfPageFormat.a4);
      expect(PdfPageFormat.a4.width - PdfStyle.marges.horizontal - fixes, greaterThanOrEqualTo(PdfStyle.largeurMiniDesignation));
    });

    test('filtre d\'emplacement et groupé sans écart : portrait avant ET après l\'ajout des colonnes', () async {
      final rayonA = [for (final i in b.items) if (i.zoneGeoName == 'RAYON A') i];
      final m = MouvementsRapport.lus(mouvementsFictifs(b.items));
      expect(_paysage(await pdf(filtre: 'Emplacement RAYON A - Tout', items: rayonA)), isFalse);
      final o = await pdf(filtre: 'Emplacement RAYON A - Tout', items: rayonA, mouvements: m);
      expect(_paysage(o), isFalse);
      expect(textePages(o).join(' '), contains('CIP Désignation Avant Entrée Machine Compté Écart Vendu Entré'));
      final sansEcart = [for (final l in PdfService.lignesRapportBl(b.items, b.pointees, 'theorique')) if (!l.enEcart) l.cip];
      final items = [for (final i in b.items) if (sansEcart.contains(i.cip)) i];
      expect(_paysage(await pdf(filtre: 'Tous (Groupés) - Sans Écarts', items: items)), isFalse);
      expect(_paysage(await pdf(filtre: 'Tous (Groupés) - Sans Écarts', items: items, mouvements: m)), isFalse);
    });

    test('1 à 80 lignes, groupé et liste, avec les colonnes : aucun intertitre ni titres seuls en bas de page, lignes inchangées',
        () async {
      final defauts = <String>[];
      for (final f in ['Tous (Groupés) - Tout', 'Tous - Tout']) {
        for (var n = 1; n <= 80; n++) {
          final x = blItemsFictifs(n);
          final avec = textePages(await service.construireRapportBl(
              bl: blFictif, items: x.items, checkedQuantities: x.pointees, filterTitle: f, comparisonMode: 'theorique',
              edition: _edition, compress: false, mouvements: MouvementsRapport.lus(mouvementsFictifs(x.items))));
          final sans = textePages(await service.construireRapportBl(
              bl: blFictif, items: x.items, checkedQuantities: x.pointees, filterTitle: f, comparisonMode: 'theorique',
              edition: _edition, compress: false));
          final c1 = <String>[], c2 = <String>[];
          defauts.addAll(defautsSautsDePage(_cip91(avec), c1).map((d) => '$f, $n lignes : $d'));
          defautsSautsDePage(_cip91(sans), c2);
          expect(c1, c2, reason: '$f, $n lignes : mêmes lignes, même ordre qu\'en 5.17.0');
          expect(c1, hasLength(n));
        }
      }
      expect(defauts, isEmpty, reason: defauts.take(8).join('\n'));
    });
  });

  group('textes', () {
    test('références et mention', () {
      expect(TextesMouvements.referencePdf('theorique'), 'Vendu / Entré : depuis la création de la ligne (stock théorique)');
      expect(TextesMouvements.referencePdf('machine'), 'Vendu / Entré : depuis la lecture du stock (stock machine)');
      expect(TextesMouvements.indisponiblesPdf, 'Quantités vendues/entrées indisponibles');
    });
  });
}

/// Les CIP fictifs (80000xx…) sont réécrits « 91xxxxx » pour le contrôle des sauts de page de la 5.15.1.
List<String> _cip91(List<String> pages) =>
    [for (final p in pages) p.replaceAllMapped(RegExp(r'\b8(\d{6})\b'), (m) => '91${(int.parse(m.group(1)!) % 100000).toString().padLeft(5, '0')}')];
