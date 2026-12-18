// 5.15.0 — « Mets les écarts en premier dans le PDF » (demande du pharmacien) : rapports de pointage BL et de contrôle
// de réception. Données FICTIVES uniquement (test/outils/pdf_pointage_fictif.dart).
// Vérifie sur le texte des PDF réellement produits (non compressés) :
//  - trois parties dans cet ordre : « Écarts (n) », « Conformes (n) », « Non contrôlées (n) » (parties vides omises) ;
//  - dans chaque partie, l'ordre de l'écran (ordre reçu ; mode groupé : emplacement puis nom) : répartition stable ;
//  - mode groupé : écarts en tête toutes zones confondues AVEC la colonne Zone, puis conformes et non contrôlées
//    groupés par emplacement (« Emplacement : … · n lignes ») ;
//  - mêmes lignes (une fois chacune), mêmes quantités, même synthèse et mêmes totaux ; couleurs r = g = b ;
//  - rapport des périmés non concerné.
// Échoue sur la 5.14.0 (PDF dans l'ordre de l'écran, sans intertitre de partie).
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:prestige_vente_app/api/models/bon_livraison_item.dart';
import 'package:prestige_vente_app/api/models/reception_model.dart';
import 'package:prestige_vente_app/services/pdf_service.dart';

import 'outils/pdf_pointage_fictif.dart';

final _edition = DateTime(2026, 12, 18, 9, 41);

/// Texte de tout le PDF non compressé (mots dans l'ordre, séparés par une espace).
String _texte(Uint8List octets) {
  final s = latin1.decode(octets);
  final flux = RegExp(r'stream\n([\s\S]*?)endstream').allMatches(s).map((m) => m.group(1)!).where((f) => f.contains('TJ'));
  return [
    for (final f in flux) RegExp(r'\[\((.*?)\)\]TJ').allMatches(f).map((m) => m.group(1)!.replaceAll(r'\(', '(').replaceAll(r'\)', ')')).join(' '),
  ].join(' ');
}

/// Vérifie que [jetons] apparaissent dans [texte] dans cet ordre (chacun après le précédent).
void _dansLOrdre(String texte, List<String> jetons, String quoi) {
  var pos = -1;
  for (final j in jetons) {
    final p = texte.indexOf(j, pos + 1);
    expect(p, greaterThan(pos), reason: '$quoi : « $j » absent ou hors ordre');
    pos = p;
  }
}

String _lignes(int n) => '$n ligne${n > 1 ? 's' : ''}';

void main() {
  group('répartition (ordreRapport / partiesRapport)', () {
    LigneRapportBl l(String cip, int? compte, int? ecart) =>
        LigneRapportBl(cip: cip, designation: cip, zone: 'Z', avant: 0, entree: 0, machine: 0, compte: compte, ecart: ecart);

    test('écarts, puis conformes, puis non contrôlées ; ordre reçu gardé dans chaque partie ; aucune ligne perdue', () {
      final lignes = [
        l('a', null, null), l('b', 5, 0), l('c', 3, -2), l('d', null, null), l('e', 9, 4), l('f', 1, 0), l('g', 0, -1),
      ];
      expect(ordreRapport(lignes).map((x) => x.cip), ['c', 'e', 'g', 'b', 'f', 'a', 'd']);
      final parties = partiesRapport(lignes, (x) => x);
      expect(parties.keys, PartieRapport.values);
      expect(parties[PartieRapport.ecarts]!.map((x) => x.cip), ['c', 'e', 'g']);
      expect(parties[PartieRapport.conformes]!.map((x) => x.cip), ['b', 'f']);
      expect(parties[PartieRapport.nonControlees]!.map((x) => x.cip), ['a', 'd']);
      expect([for (final p in PartieRapport.values) p.titre], ['Écarts', 'Conformes', 'Non contrôlées']);
      // Déjà dans le bon ordre : inchangé ; liste vide : vide.
      final trie = ordreRapport(lignes);
      expect(ordreRapport(trie).map((x) => x.cip), trie.map((x) => x.cip));
      expect(ordreRapport(<LigneRapportBl>[]), isEmpty);
    });
  });

  group('pointage BL (60 lignes fictives)', () {
    final b = blItemsFictifs(60);

    for (final mode in ['theorique', 'machine']) {
      test('liste ($mode) : « Écarts (n) » puis « Conformes (n) » puis « Non contrôlées (n) », ordre de l\'écran dans chaque partie',
          () async {
        final lignes = PdfService.lignesRapportBl(b.items, b.pointees, mode);
        final parties = partiesRapport(lignes, (l) => l);
        final ne = parties[PartieRapport.ecarts]!.length, nc = parties[PartieRapport.conformes]!.length;
        final nn = parties[PartieRapport.nonControlees]!.length;
        expect(ne, greaterThan(0));
        expect(nc, greaterThan(0));
        expect(nn, greaterThan(0));
        expect(ne + nc + nn, 60);

        final texte = _texte(await PdfService().construireRapportBl(
            bl: blFictif, items: b.items, checkedQuantities: b.pointees, filterTitle: 'Tous - Tout', comparisonMode: mode,
            edition: _edition, compress: false));
        _dansLOrdre(texte, [
          'Écarts ($ne)',
          for (final l in parties[PartieRapport.ecarts]!) '${l.cip} ',
          'Conformes ($nc)',
          for (final l in parties[PartieRapport.conformes]!) '${l.cip} ',
          'Non contrôlées ($nn)',
          for (final l in parties[PartieRapport.nonControlees]!) '${l.cip} ',
        ], 'BL $mode');
        // Chaque ligne une seule fois.
        for (final it in b.items) {
          expect(RegExp('${it.cip} ').allMatches(texte).length, 1, reason: it.cip);
        }
        // Écarts : chaque ligne contrôlée avec écart ≠ 0 ; la partie « Écarts » ne contient que celles-là.
        for (final l in parties[PartieRapport.ecarts]!) {
          expect(l.controlee && l.ecart != 0, isTrue);
        }
        // Synthèse inchangée (mêmes nombres que les parties).
        final s = SyntheseRapport.de(lignes.map((l) => (controlee: l.controlee, ecart: l.ecart)));
        expect(s.enEcart, ne);
        expect(s.conformes, nc);
        expect(s.nonControlees, nn);
        expect(texte, contains('60 Lignes ${s.controlees} Contrôlées $nc Conformes $ne (${s.enPlus} / ${s.enMoins})'));
        expect(texte, contains("Lignes classées : écarts d'abord, puis conformes, puis non contrôlées"));
      });
    }

    test('groupé par emplacement : écarts en tête toutes zones (colonne Zone), puis conformes et non contrôlées par emplacement',
        () async {
      // Ordre de l'écran en mode groupé : emplacement puis nom.
      final ecran = [...b.items]..sort((x, y) {
          final c = x.zoneGeoName.compareTo(y.zoneGeoName);
          return c != 0 ? c : x.nomProduit.compareTo(y.nomProduit);
        });
      final lignes = PdfService.lignesRapportBl(ecran, b.pointees, 'theorique');
      final parties = partiesRapport([for (var i = 0; i < ecran.length; i++) (ecran[i], lignes[i])], (e) => e.$2);
      final ecarts = parties[PartieRapport.ecarts]!;

      final octets = await PdfService().construireRapportBl(
          bl: blFictif, items: b.items, checkedQuantities: b.pointees, filterTitle: 'Tous (Groupés) - Tout', comparisonMode: 'theorique',
          edition: _edition, compress: false);
      final texte = _texte(octets);
      final jetons = <String>['Écarts (${ecarts.length}) · toutes zones', 'CIP Désignation Zone Avant'];
      for (final (it, l) in ecarts) {
        // Colonne Zone visible dans la partie « Écarts ».
        jetons.add(it.nomProduit == nomTresLong ? '${l.cip} ' : '${l.cip} ${it.nomProduit} ${it.zoneGeoName} ');
      }
      for (final p in [PartieRapport.conformes, PartieRapport.nonControlees]) {
        final part = parties[p]!;
        jetons.add('${p.titre} (${part.length})');
        String? zone;
        for (final (it, l) in part) {
          if (it.zoneGeoName != zone) {
            zone = it.zoneGeoName;
            jetons
              ..add('Emplacement : $zone · ${_lignes(part.where((e) => e.$1.zoneGeoName == zone).length)}')
              ..add('CIP Désignation Avant'); // sans colonne Zone, comme avant
          }
          jetons.add('${l.cip} ');
        }
      }
      _dansLOrdre(texte, jetons, 'BL groupé');
      expect(texte, contains("Lignes classées : écarts d'abord, toutes zones confondues (colonne Zone), puis conformes et non"));
      // Colonne Zone affichée : paysage (désignation < 200 pt en portrait), comme le pointage BL non groupé.
      expect(latin1.decode(octets), contains('/MediaBox[0 0 ${PdfPageFormat.a4.height.toInt()}.'));
    });

    test('filtre « Avec écart » : une seule partie ; filtre « Non contrôlés » : une seule partie', () async {
      final lignes = PdfService.lignesRapportBl(b.items, b.pointees, 'theorique');
      final avecEcart = [for (var i = 0; i < b.items.length; i++) if (lignes[i].partie == PartieRapport.ecarts) b.items[i]];
      final t1 = _texte(await PdfService().construireRapportBl(
          bl: blFictif, items: avecEcart, checkedQuantities: b.pointees, filterTitle: 'Tous - Avec Écarts', comparisonMode: 'theorique',
          edition: _edition, compress: false));
      expect(t1, contains('Écarts (${avecEcart.length})'));
      expect(t1, isNot(contains('Conformes (')));
      expect(t1, isNot(contains('Non contrôlées (')));
      final non = [for (var i = 0; i < b.items.length; i++) if (!lignes[i].controlee) b.items[i]];
      final t2 = _texte(await PdfService().construireRapportBl(
          bl: blFictif, items: non, checkedQuantities: b.pointees, filterTitle: 'Emplacement FRIGO - Non Contrôlés',
          comparisonMode: 'theorique', edition: _edition, compress: false));
      expect(t2, contains('Non contrôlées (${non.length})'));
      expect(t2, isNot(contains('Écarts (')));
    });
  });

  group('contrôle de réception (60 lignes fictives)', () {
    final r = receptionFictive(60);

    test('liste : écarts, conformes, non contrôlées ; ordre reçu dans chaque partie ; mêmes totaux', () async {
      final lignes = PdfService.lignesRapportReception(r.details);
      final parties = partiesRapport(lignes, (l) => l);
      final texte = _texte(await PdfService().construireRapportReception(bon: r, items: r.details, edition: _edition, compress: false));
      _dansLOrdre(texte, [
        for (final p in PartieRapport.values) ...[
          '${p.titre} (${parties[p]!.length})',
          for (final l in parties[p]!) '${l.cip} ',
        ],
      ], 'réception');
      for (final it in r.details) {
        expect(RegExp('${it.cip} ').allMatches(texte).length, 1, reason: it.cip);
      }
      final qteBl = lignes.fold(0, (s, l) => s + l.qteBl), recu = lignes.fold(0, (s, l) => s + (l.recu ?? 0));
      expect(texte, contains('$qteBl Qté BL $recu Qté reçue'));
    });

    test('groupé : écarts toutes zones avec la colonne Zone, puis conformes et non contrôlées par emplacement', () async {
      String cle(ReceptionItem i) => i.emplacement.isEmpty ? 'Sans Emplacement' : i.emplacement;
      final ecran = [...r.details]..sort((x, y) {
          final c = cle(x).compareTo(cle(y));
          return c != 0 ? c : x.nomProduit.compareTo(y.nomProduit);
        });
      final lignes = PdfService.lignesRapportReception(ecran);
      final parties = partiesRapport([for (var i = 0; i < ecran.length; i++) (ecran[i], lignes[i])], (e) => e.$2);
      final texte = _texte(await PdfService().construireRapportReception(
          bon: r, items: r.details, filterTitle: 'Tous (Groupés)', edition: _edition, compress: false));
      final jetons = <String>['Écarts (${parties[PartieRapport.ecarts]!.length}) · toutes zones', 'CIP Désignation Zone Qté BL'];
      for (final (it, l) in parties[PartieRapport.ecarts]!) {
        jetons.add(it.nomProduit == nomTresLong ? '${l.cip} ' : '${l.cip} ${it.nomProduit} ${l.zone} ');
      }
      for (final p in [PartieRapport.conformes, PartieRapport.nonControlees]) {
        final part = parties[p]!;
        jetons.add('${p.titre} (${part.length})');
        String? zone;
        for (final (it, l) in part) {
          if (cle(it) != zone) {
            zone = cle(it);
            jetons.add('Emplacement : $zone · ${_lignes(part.where((e) => cle(e.$1) == zone).length)}');
          }
          jetons.add('${l.cip} ');
        }
      }
      _dansLOrdre(texte, jetons, 'réception groupée');
    });
  });

  test('périmés non concernés : pas de parties « Écarts / Conformes / Non contrôlées »', () async {
    final s = latin1.decode(await PdfService().construireRapportPerimes(perimesFictifs(20), 'Tous',
        totalAchat: 0, totalVente: 0, edition: _edition, compress: false));
    for (final t in ['Écarts (', 'Conformes (', 'Non contrôlées (', 'Lignes classées']) {
      expect(s, isNot(contains(t)));
    }
  });

  test('nouveaux intertitres : noir et gris seulement (r = g = b)', () async {
    final b = blItemsFictifs(60);
    for (final titre in ['Tous - Tout', 'Tous (Groupés) - Tout']) {
      final s = latin1.decode(await PdfService().construireRapportBl(
          bl: blFictif, items: b.items, checkedQuantities: b.pointees, filterTitle: titre, comparisonMode: 'theorique',
          edition: _edition, compress: false));
      for (final m in RegExp(r'(-?[\d.]+) (-?[\d.]+) (-?[\d.]+) (?:rg|RG)\b').allMatches(s)) {
        expect(m.group(1), m.group(2), reason: '$titre : ${m.group(0)}');
        expect(m.group(2), m.group(3), reason: '$titre : ${m.group(0)}');
      }
    }
  });

  test('mêmes quantités : chaque ligne garde ses valeurs (seul l\'ordre change)', () {
    final b = blItemsFictifs(60);
    final lignes = PdfService.lignesRapportBl(b.items, b.pointees, 'theorique');
    final parCip = {for (final l in lignes) l.cip: l};
    for (final l in ordreRapport(lignes)) {
      final BonLivraisonItem it = b.items.firstWhere((i) => i.cip == l.cip);
      expect(identical(parCip[l.cip], l), isTrue);
      expect(l.entree, it.qteRecue + it.freeQty);
    }
  });
}
