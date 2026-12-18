// 5.14.0 — Rapports PDF « de pointage » sobres et lisibles (retour du pharmacien : « trop de couleurs, et pas très
// ergonomique »). Données FICTIVES uniquement (test/outils/pdf_pointage_fictif.dart).
// Vérifie sur les PDF réellement produits (non compressés, police standard : texte et couleurs lisibles dans le flux) :
//  - noir et gris uniquement (toute couleur « r g b rg/RG » a r = g = b) ; aucune PdfColors colorée dans le code ;
//  - police 8 pt minimum, corps du tableau en 9 pt ;
//  - en-tête du tableau répété sur chaque page, pied « Page x / y » et date d'édition sur chaque page ;
//  - mêmes lignes, mêmes quantités qu'avant (formules d'avant 5.14.0 recalculées ici) ; ordre : 5.15.0 (écarts
//    d'abord, puis conformes, puis non contrôlées, ordre de l'écran dans chaque partie : test/pdf_ordre_5150_test.dart) ;
//  - nom de fichier lisible, impression par le même chemin (une seule impression, octets PDF).
// Échoue sur la 5.13.0 (bandeau bleu / rouge, texte 7 pt, pas de pied de page, pas de construireRapport*).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:prestige_vente_app/api/models/bon_livraison_item.dart';
import 'package:prestige_vente_app/services/pdf_service.dart';
import 'package:prestige_vente_app/services/pdf_style.dart';

import 'outils/pdf_pointage_fictif.dart';

final _edition = DateTime(2026, 12, 18, 9, 41);

/// Pages d'un PDF non compressé : texte de chaque page (mots dans l'ordre, séparés par une espace).
List<String> _pages(Uint8List octets) {
  final s = latin1.decode(octets);
  final flux = RegExp(r'stream\n([\s\S]*?)endstream').allMatches(s).map((m) => m.group(1)!).where((f) => f.contains('TJ'));
  return [
    for (final f in flux) RegExp(r'\[\((.*?)\)\]TJ').allMatches(f).map((m) => m.group(1)!.replaceAll(r'\(', '(').replaceAll(r'\)', ')')).join(' '),
  ];
}

/// Couleurs (r, g, b) et tailles de police employées dans le PDF.
({List<List<double>> couleurs, List<double> tailles}) _graphisme(Uint8List octets) {
  final s = latin1.decode(octets);
  return (
    couleurs: [
      for (final m in RegExp(r'(-?[\d.]+) (-?[\d.]+) (-?[\d.]+) (?:rg|RG)\b').allMatches(s))
        [double.parse(m.group(1)!), double.parse(m.group(2)!), double.parse(m.group(3)!)],
    ],
    tailles: [for (final m in RegExp(r'/F\d+ ([\d.]+) Tf').allMatches(s)) double.parse(m.group(1)!)],
  );
}

Future<Map<String, Uint8List>> _rapports(int n) async {
  final s = PdfService();
  final b = blItemsFictifs(n);
  final r = receptionFictive(n);
  return {
    'bl $n': await s.construireRapportBl(
        bl: blFictif, items: b.items, checkedQuantities: b.pointees, filterTitle: 'Tous - Tout', comparisonMode: 'theorique',
        officine: 'PHARMACIE FICTIVE', utilisateur: 'Agent Essai', edition: _edition, compress: false),
    'bl groupé $n': await s.construireRapportBl(
        bl: blFictif, items: b.items, checkedQuantities: b.pointees, filterTitle: 'Tous (Groupés) - Tout', comparisonMode: 'machine',
        edition: _edition, compress: false),
    'réception $n': await s.construireRapportReception(bon: r, items: r.details, filterTitle: 'Tous', edition: _edition, compress: false),
    'réception groupée $n':
        await s.construireRapportReception(bon: r, items: r.details, filterTitle: 'Tous (Groupés)', edition: _edition, compress: false),
    'périmés $n': await s.construireRapportPerimes(perimesFictifs(n), 'Périmés dans les 3 mois',
        totalAchat: 1234500, totalVente: 1850000, edition: _edition, compress: false),
  };
}

void main() {
  group('sobre, imprimable en noir et blanc', () {
    test('palette commune : noir et gris neutres uniquement', () {
      for (final c in PdfStyle.palette) {
        expect(c.red, c.green, reason: '$c');
        expect(c.green, c.blue, reason: '$c');
      }
    });

    test('PDF produits (3 et 60 lignes) : toute couleur a r = g = b ; police 8 pt minimum, corps 9 pt', () async {
      for (final n in [3, 60]) {
        for (final e in (await _rapports(n)).entries) {
          final g = _graphisme(e.value);
          expect(g.couleurs, isNotEmpty, reason: e.key);
          for (final c in g.couleurs) {
            expect(c[0], closeTo(c[1], 1e-6), reason: '${e.key} : couleur $c');
            expect(c[1], closeTo(c[2], 1e-6), reason: '${e.key} : couleur $c');
          }
          expect(g.tailles.reduce((a, b) => a < b ? a : b), greaterThanOrEqualTo(8), reason: e.key);
          expect(g.tailles, contains(9.0), reason: '${e.key} : corps en 9 pt');
          expect(g.tailles.where((t) => t < 9).toSet(), anyOf(isEmpty, equals({8.0})), reason: '${e.key} : 8 pt réservé aux libellés secondaires');
        }
      }
    });

    test('code des rapports : aucune PdfColors colorée (bleu, rouge…), seulement noir / blanc / gris', () {
      final coloree = RegExp(r'PdfColors\.(?!black\b|white\b|grey\d*\b)\w+');
      for (final f in ['lib/services/pdf_service.dart', 'lib/services/pdf_style.dart']) {
        final src = File(f).readAsStringSync();
        expect(coloree.firstMatch(src)?.group(0), isNull, reason: f);
        expect(src.contains('PdfColor.fromHex') || src.contains('PdfColor('), isFalse, reason: f);
      }
    });
  });

  group('ergonomie', () {
    test('60 lignes : plusieurs pages, en-tête du tableau répété, « Page x / y » et date d\'édition sur chaque page', () async {
      for (final e in (await _rapports(60)).entries) {
        final pages = _pages(e.value);
        expect(pages.length, greaterThan(1), reason: e.key);
        for (var i = 0; i < pages.length; i++) {
          expect(pages[i], contains('Page ${i + 1} / ${pages.length}'), reason: '${e.key} p. ${i + 1}');
          expect(pages[i], contains('Édité le 18/12/2026 à 09:41'), reason: '${e.key} p. ${i + 1}');
          expect(pages[i], contains('CIP Désignation'), reason: '${e.key} p. ${i + 1} : en-tête du tableau');
        }
        // Titre et blocs « Informations » / synthèse en tête de la première page seulement.
        expect(pages.first, contains('Informations'), reason: e.key);
        expect(pages.first, contains('Lignes'), reason: e.key);
      }
    });

    test('3 lignes : une page ; titre, informations (n° BL, grossiste, date, filtre, stock comparé) et synthèse', () async {
      final b = blItemsFictifs(3);
      final pages = _pages(await PdfService().construireRapportBl(
          bl: blFictif, items: b.items, checkedQuantities: b.pointees, filterTitle: 'Tous - Tout', comparisonMode: 'theorique',
          officine: 'PHARMACIE FICTIVE', utilisateur: 'Agent Essai', edition: _edition, compress: false));
      expect(pages, hasLength(1));
      final p = pages.single;
      for (final attendu in [
        'Rapport de pointage BL',
        'Officine PHARMACIE FICTIVE',
        'N° BL BL-2026/0042',
        'Grossiste GROSSISTE FICTIF SA',
        'Date du BL 17/12/2026',
        'Par Agent Essai',
        'Filtre Tous - Tout',
        'Stock comparé Théorique (avant + entrée)',
        'Page 1 / 1',
      ]) {
        expect(p, contains(attendu));
      }
      // Synthèse : 3 lignes, 2 contrôlées, 0 conforme, 2 en écart (1 en plus / 1 en moins), 1 non contrôlée.
      expect(p, contains('3 Lignes 2 Contrôlées 0 Conformes 2 (1 / 1) En écart (+ / -) 1 Non contrôlées'));
      expect(p, contains('+3 Écarts en plus -5 Écarts en moins -2 Écart net'));
      // Écarts signés, sans couleur ; nom très long entier (passe à la ligne), caractères hors Latin-1 remplacés.
      expect(p, contains('8000000 PRODUIT FICTIF A00 10 MG RAYON A 0 3 1 6 +3'));
      expect(p, contains("D'ESSAI"));
      expect(p, contains('LIBELLÉ VOLONTAIREMENT TRÈS LONG POUR VÉRIFIER LE RETOUR À LA LIGNE'));
      expect(p, contains('8000274 PRODUIT FICTIF C02 10 MG FRIGO 14 4 18 - -'));
    });

    test('orientation : paysage seulement quand la désignation manquerait de place (colonne Zone du pointage BL)', () {
      expect(PdfStyle.formatPour(70 + 72 + 5 * 50), PdfPageFormat.a4.landscape);
      expect(PdfStyle.formatPour(70 + 5 * 50), PdfPageFormat.a4);
      expect(PdfStyle.formatPour(70 + 72 + 3 * 50), PdfPageFormat.a4);
    });

    test('nom de fichier lisible, sans donnée de client', () {
      expect(PdfService.nomFichierBl(blFictif, _edition), 'Pointage_BL_BL-2026-0042_20261218.pdf');
      expect(PdfService.nomFichierReception(receptionFictive(1), _edition), 'Controle_reception_BL-2026-0077_20261218.pdf');
      expect(PdfService.nomFichierPerimes(_edition), 'Perimes_20261218.pdf');
    });

    test('texte imprimable (Latin-1) et nombres signés', () {
      expect(PdfStyle.imprimable('D’ESSAI — 1\u202f500 … œuf'), "D'ESSAI - 1 500 ... oeuf");
      expect(PdfStyle.imprimable('Écart à 5 °C'), 'Écart à 5 °C');
      expect([PdfStyle.signe(3), PdfStyle.signe(-5), PdfStyle.signe(0)], ['+3', '-5', '0']);
    });
  });

  group('données inchangées (présentation seule)', () {
    test('pointage BL : mêmes lignes, mêmes quantités qu\'avant (Théorique et Machine) ; ordre 5.15.0 (écarts d\'abord)', () async {
      final b = blItemsFictifs(60);
      for (final mode in ['theorique', 'machine']) {
        final lignes = PdfService.lignesRapportBl(b.items, b.pointees, mode);
        expect(lignes.map((l) => l.cip), b.items.map((i) => i.cip));
        for (var i = 0; i < b.items.length; i++) {
          final BonLivraisonItem it = b.items[i];
          final pointe = b.pointees.containsKey(it.id);
          // Formules de la 5.13.0 (lib/services/pdf_service.dart, _buildBlTable).
          final ref = mode == 'machine' ? it.stockFinal : it.stockFinalTheorique;
          expect(lignes[i].avant, it.stockInitialReel);
          expect(lignes[i].entree, it.qteRecue + it.freeQty);
          expect(lignes[i].machine, it.stockFinal);
          expect(lignes[i].compte, pointe ? b.pointees[it.id] : null);
          expect(lignes[i].ecart, pointe ? (b.pointees[it.id] ?? 0) - ref : null);
        }
        // Le PDF reprend toutes les lignes, une seule fois chacune ; 5.15.0 : écarts d'abord, puis conformes, puis non
        // contrôlées, l'ordre de l'écran gardé dans chaque partie (avant : l'ordre de l'écran seul).
        final texte = _pages(await PdfService().construireRapportBl(
                bl: blFictif, items: b.items, checkedQuantities: b.pointees, comparisonMode: mode, edition: _edition, compress: false))
            .join(' ');
        final attendu = ordreRapport(lignes);
        expect(attendu.map((l) => l.cip).toSet(), b.items.map((i) => i.cip).toSet());
        var pos = -1;
        for (final l in attendu) {
          final p = texte.indexOf('${l.cip} ', pos + 1);
          expect(p, greaterThan(pos), reason: '${l.cip} absent ou hors ordre');
          expect(texte.indexOf('${l.cip} ', p + 1), -1, reason: '${l.cip} imprimé deux fois');
          pos = p;
        }
      }
    });

    test('réception : mêmes lignes et quantités (écart = reçu - qté BL, contrôlé si reçu > 0)', () {
      final r = receptionFictive(60);
      final lignes = PdfService.lignesRapportReception(r.details);
      expect(lignes.map((l) => l.cip), r.details.map((i) => i.cip));
      for (var i = 0; i < r.details.length; i++) {
        final it = r.details[i];
        expect(lignes[i].qteBl, it.qteRecue);
        expect(lignes[i].recu, it.quantiteControle > 0 ? it.quantiteControle : null);
        expect(lignes[i].ecart, it.quantiteControle > 0 ? it.quantiteControle - it.qteRecue : null);
        expect(lignes[i].zone, it.emplacement.isEmpty ? '-' : it.emplacement);
      }
    });

    test('impression : un seul envoi au service d\'impression, octets PDF et nom lisible (3 rapports)', () async {
      final envois = <(int, String)>[];
      final s = PdfService(impression: (octets, nom) async => envois.add((octets.length, nom)));
      final b = blItemsFictifs(3);
      final r = receptionFictive(3);
      await s.generateAndPrintBlReport(bl: blFictif, items: b.items, checkedQuantities: b.pointees, comparisonMode: 'theorique');
      await s.generateAndPrintReceptionReport(bon: r, items: r.details);
      await s.generateAndPrintPerimesReport(perimesFictifs(3), 'Produits déjà périmés', totalAchat: 0, totalVente: 0);
      expect(envois, hasLength(3));
      expect(envois[0].$2, matches(RegExp(r'^Pointage_BL_BL-2026-0042_\d{8}\.pdf$')));
      expect(envois[1].$2, matches(RegExp(r'^Controle_reception_BL-2026-0077_\d{8}\.pdf$')));
      expect(envois[2].$2, matches(RegExp(r'^Perimes_\d{8}\.pdf$')));
      expect(envois.every((e) => e.$1 > 1000), isTrue);
    });
  });
}
