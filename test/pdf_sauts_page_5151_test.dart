// 5.15.1 — Défaut signalé par le pharmacien : dans les PDF de pointage (Pointage BL, Contrôle de réception), un
// intertitre (« Écarts (n) », « Conformes (n) », « Non contrôlées (n) », « Emplacement : … · n lignes ») pouvait
// rester SEUL en bas de page avec la ligne de titres du tableau, ses lignes partant sur la page suivante.
// Données FICTIVES uniquement (générées ici).
//
// Balayage : 1 à 80 lignes, plusieurs répartitions par emplacement et par état (écart / conforme / non contrôlée),
// désignations longues (2 à 3 lignes) plus ou moins fréquentes, mode groupé et mode liste. Pour chaque PDF produit
// (non compressé), le texte est lu PAGE PAR PAGE (un flux de contenu par page) et le test vérifie :
//  - aucune page ne se termine par un intertitre ou une ligne de titres du tableau ;
//  - un intertitre est toujours suivi, sur la même page, de la ligne de titres puis d'au moins min(2, n) lignes de
//    données de son groupe ; une ligne de titres répétée est toujours suivie d'au moins une ligne de données ;
//  - l'ensemble des lignes est inchangé : chaque ligne une seule fois, dans l'ordre de la 5.15.0 (écarts, conformes,
//    non contrôlées ; ordre de l'écran dans chaque partie).
// Échoue sur la 5.15.0 (intertitre et titres du tableau seuls en bas de page dans plusieurs cas).
import 'dart:convert';
import 'dart:typed_data';

import 'package:collection/collection.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:prestige_vente_app/api/models/bon_livraison.dart';
import 'package:prestige_vente_app/api/models/bon_livraison_item.dart';
import 'package:prestige_vente_app/api/models/perime_models.dart';
import 'package:prestige_vente_app/api/models/reception_model.dart';
import 'package:prestige_vente_app/services/pdf_service.dart';
import 'package:prestige_vente_app/services/pdf_style.dart';

final _edition = DateTime(2026, 12, 18, 9, 41);

const _nomLong = 'PRODUIT FICTIF DE DÉMONSTRATION 250 MG GÉLULES GASTRO-RÉSISTANTES BOÎTE DE 28 LIBELLÉ VOLONTAIREMENT '
    'TRÈS LONG POUR OCCUPER PLUSIEURS LIGNES DANS LA COLONNE DÉSIGNATION';

final _bl = BonLivraison(
  id: 'BL-ID-FICTIF-5151',
  ref: 'BL-2026/5151',
  grossiste: 'GROSSISTE FICTIF SA',
  date: '18/12/2026',
  nbreLignes: 0,
  montantTotal: 0,
  statutTraitement: 'A_FAIRE',
  strStatut: '',
);

/// Une répartition fictive : nombre d'emplacements, rythme des états, fréquence des désignations longues.
class _Repartition {
  final String nom;
  final List<String> zones;
  final int Function(int i) etat; // 0 : écart, 1 : conforme, 2 : non contrôlée
  final int longTous; // une désignation longue toutes les [longTous] lignes (0 : aucune)
  const _Repartition(this.nom, this.zones, this.etat, this.longTous);
}

final _repartitions = <_Repartition>[
  _Repartition('3 zones, mélange régulier', const ['RAYON A', 'RAYON B', 'FRIGO'], (i) => i % 4 == 0 ? 0 : (i % 3 == 2 ? 2 : 1), 7),
  _Repartition('7 zones, beaucoup de petits groupes', const ['A1', 'A2', 'B1', 'B2', 'C', 'FRIGO', 'RÉSERVE'],
      (i) => i % 5 == 1 ? 0 : (i % 2 == 0 ? 1 : 2), 4),
  _Repartition('1 zone, noms longs fréquents', const ['RAYON UNIQUE'], (i) => i % 6 == 0 ? 0 : (i % 4 == 3 ? 2 : 1), 2),
  _Repartition('2 zones dont une à nom long, peu d\'écarts', const ['ZONE FICTIVE AU NOM PARTICULIÈREMENT LONG', 'RAYON B'],
      (i) => i % 11 == 5 ? 0 : (i % 3 == 0 ? 2 : 1), 0),
];

String _cip(int i) => (9100000 + i).toString(); // 7 chiffres commençant par 91 : rien d'autre dans le PDF n'y ressemble
String _nom(_Repartition r, int i) =>
    r.longTous > 0 && i % r.longTous == 1 ? '$_nomLong ${i.toString().padLeft(3, '0')}' : 'PRODUIT FICTIF ${i.toString().padLeft(3, '0')} 10 MG';

({List<BonLivraisonItem> items, Map<String, int> pointees}) _blFictif(int n, _Repartition r) {
  final items = <BonLivraisonItem>[];
  final pointees = <String, int>{};
  for (var i = 0; i < n; i++) {
    final avant = i % 9, recu = 1 + i % 4;
    final it = BonLivraisonItem(
      id: 'L$i',
      produitId: 'P$i',
      nomProduit: _nom(r, i),
      cip: _cip(i),
      qteCommandee: recu,
      qteRecue: recu,
      stockFinal: avant + recu,
      stockInitialReel: avant,
      freeQty: 0,
      isChecked: false,
      checkedQuantity: 0,
      prixAchat: 1000,
      prixVente: 1500,
      zoneGeoName: r.zones[(i * 5 + i ~/ 3) % r.zones.length],
    );
    items.add(it);
    final e = r.etat(i);
    if (e != 2) pointees[it.id] = avant + recu + (e == 0 ? (i.isEven ? 2 : -1) : 0);
  }
  return (items: items, pointees: pointees);
}

List<ReceptionItem> _receptionFictive(int n, _Repartition r) => [
      for (var i = 0; i < n; i++)
        ReceptionItem(
          id: 'R$i',
          produitId: 'P$i',
          nomProduit: _nom(r, i),
          cip: _cip(i),
          ean: '',
          qteCommandee: 3 + i % 4,
          qteRecue: 3 + i % 4,
          quantiteControle: switch (r.etat(i)) { 0 => 3 + i % 4 + (i.isEven ? 1 : -1), 1 => 3 + i % 4, _ => 0 },
          prixAchat: 1000,
          prixVente: 1500,
          // Une ligne sur 9 sans emplacement (« Sans Emplacement »).
          emplacement: i % 9 == 8 ? '' : r.zones[(i * 5 + i ~/ 3) % r.zones.length],
        ),
    ];

ReceptionBon _bon(List<ReceptionItem> d) => ReceptionBon(
      id: 'REC-FICTIF-5151',
      ref: 'BL-2026/5152',
      grossiste: 'GROSSISTE FICTIF SA',
      dateLivraison: '18/12/2026',
      dateCreation: '18/12/2026',
      statutTraitement: 'NON_TRAITE',
      nbreLignes: d.length,
      montantHt: 0,
      details: d,
    );

/// Texte de chaque page d'un PDF non compressé : un flux de contenu par page, mots séparés par une espace.
List<String> textePages(Uint8List octets) {
  final s = latin1.decode(octets);
  final flux = RegExp(r'stream\n([\s\S]*?)endstream').allMatches(s).map((m) => m.group(1)!).where((f) => f.contains('TJ'));
  return [
    for (final f in flux)
      RegExp(r'\[\((.*?)\)\]TJ').allMatches(f).map((m) => m.group(1)!.replaceAll(r'\(', '(').replaceAll(r'\)', ')')).join(' '),
  ];
}

enum _Type { intertitre, titres, donnee }

typedef _Evenement = ({_Type type, String texte, int? n});

final _motif = RegExp(r'(Écarts|Conformes|Non contrôlées) \((\d+)\)|Emplacement : .*? · (\d+) lignes?|CIP Désignation|\b(91\d{5})\b');

List<_Evenement> _evenements(String page) => [
      for (final m in _motif.allMatches(page))
        if (m.group(4) != null)
          (type: _Type.donnee, texte: m.group(4)!, n: null)
        else if (m.group(0) == 'CIP Désignation')
          (type: _Type.titres, texte: m.group(0)!, n: null)
        else
          (type: _Type.intertitre, texte: m.group(0)!, n: int.parse(m.group(2) ?? m.group(3)!)),
    ];

/// Défauts de mise en page d'un PDF (vide si aucun) ; [cips] reçoit les lignes de données dans l'ordre d'impression.
List<String> defautsSautsDePage(List<String> pages, List<String> cips) {
  final defauts = <String>[];
  for (var p = 0; p < pages.length; p++) {
    final ev = _evenements(pages[p]);
    cips.addAll([for (final e in ev) if (e.type == _Type.donnee) e.texte]);
    if (ev.isEmpty) continue;
    if (ev.last.type != _Type.donnee) {
      defauts.add('page ${p + 1} / ${pages.length} se termine par « ${ev.last.texte} » sans ligne de données après');
    }
    int? groupe; // taille du groupe annoncé par le dernier intertitre (emplacement prioritaire)
    for (var i = 0; i < ev.length; i++) {
      final e = ev[i];
      if (e.type == _Type.intertitre) {
        groupe = e.n;
        final suivant = i + 1 < ev.length ? ev[i + 1] : null;
        if (suivant == null || (suivant.type != _Type.titres && suivant.type != _Type.intertitre)) {
          defauts.add('page ${p + 1} : « ${e.texte} » non suivi de la ligne de titres');
        }
      } else if (e.type == _Type.titres) {
        var donnees = 0;
        for (var j = i + 1; j < ev.length && ev[j].type == _Type.donnee; j++) {
          donnees++;
        }
        final apresIntertitre = i > 0 && ev[i - 1].type == _Type.intertitre;
        final mini = apresIntertitre ? (groupe! < 2 ? groupe : 2) : 1;
        if (donnees < mini) {
          defauts.add('page ${p + 1} / ${pages.length} : ${apresIntertitre ? '« ${ev[i - 1].texte} » + ' : ''}titres du '
              'tableau suivis de $donnees ligne(s) de données (au moins $mini attendue(s))');
        }
      }
    }
  }
  return defauts;
}

/// Ordre attendu (celui de la 5.15.0) : ordre de l'écran (mode groupé : emplacement puis nom), puis écarts, conformes,
/// non contrôlées.
List<String> _ordreAttendu<I, L extends LignePointee>(
    List<I> items, bool groupe, String Function(I) zone, String Function(I) nom, List<L> Function(List<I>) lignes, String Function(L) cip) {
  final List<I> ecran;
  if (groupe) {
    final g = groupBy(items, zone);
    ecran = [for (final k in g.keys.toList()..sort()) ...(g[k]!..sort((a, b) => nom(a).compareTo(nom(b))))];
  } else {
    ecran = items;
  }
  return ordreRapport(lignes(ecran)).map(cip).toList();
}

void main() {
  final service = PdfService();

  for (final r in _repartitions) {
    for (final groupe in [true, false]) {
      final mode = groupe ? 'Tous (Groupés)' : 'Tous';
      test('Pointage BL — $mode — ${r.nom} : 1 à 80 lignes, jamais d\'intertitre ni de titres seuls en bas de page', () async {
        final defauts = <String>[];
        for (var n = 1; n <= 80; n++) {
          final b = _blFictif(n, r);
          final pages = textePages(await service.construireRapportBl(
              bl: _bl, items: b.items, checkedQuantities: b.pointees, filterTitle: '$mode - Tout', comparisonMode: 'theorique',
              edition: _edition, compress: false));
          final cips = <String>[];
          defauts.addAll(defautsSautsDePage(pages, cips).map((d) => '$n lignes : $d'));
          expect(cips, _ordreAttendu<BonLivraisonItem, LigneRapportBl>(b.items, groupe, (i) => i.zoneGeoName, (i) => i.nomProduit,
              (l) => PdfService.lignesRapportBl(l, b.pointees, 'theorique'), (l) => l.cip),
              reason: '$n lignes : lignes perdues, dupliquées ou déplacées');
        }
        expect(defauts, isEmpty, reason: defauts.take(8).join('\n'));
      });

      test('Contrôle de réception — $mode — ${r.nom} : 1 à 80 lignes, jamais d\'intertitre ni de titres seuls en bas de page',
          () async {
        final defauts = <String>[];
        for (var n = 1; n <= 80; n++) {
          final d = _receptionFictive(n, r);
          final pages = textePages(
              await service.construireRapportReception(bon: _bon(d), items: d, filterTitle: mode, edition: _edition, compress: false));
          final cips = <String>[];
          defauts.addAll(defautsSautsDePage(pages, cips).map((x) => '$n lignes : $x'));
          expect(
              cips,
              _ordreAttendu<ReceptionItem, LigneRapportReception>(d, groupe, (i) => i.emplacement.isEmpty ? 'Sans Emplacement' : i.emplacement,
                  (i) => i.nomProduit, PdfService.lignesRapportReception, (l) => l.cip),
              reason: '$n lignes : lignes perdues, dupliquées ou déplacées');
        }
        expect(defauts, isEmpty, reason: defauts.take(8).join('\n'));
      });
    }
  }

  test('BlocTableauPdf seul : bloc posé à chaque hauteur de la page (pas de 3 pt), groupes de 1 à 4 lignes', () async {
    final defauts = <String>[];
    for (final n in [1, 2, 3, 4]) {
      for (var h = 0.0; h <= 720; h += 3) {
        final doc = pw.Document(compress: false);
        pw.Table tableau() => PdfStyle.tableau(
              entetes: const ['CIP', 'Désignation', 'Qté'],
              largeurs: const {0: pw.FixedColumnWidth(70), 1: pw.FlexColumnWidth(1), 2: pw.FixedColumnWidth(50)},
              numeriques: const {2},
              lignes: [for (var i = 0; i < n; i++) [_cip(i), i == 0 ? _nomLong : 'PRODUIT FICTIF $i', '$i']],
            );
        doc.addPage(pw.MultiPage(
          pageTheme: PdfStyle.theme(PdfPageFormat.a4),
          footer: (c) => PdfStyle.piedDePage(c, 'Essai', _edition),
          build: (c) => [
            pw.SizedBox(height: h),
            PdfStyle.blocTableau(
              intertitres: [PdfStyle.intertitrePartie('Conformes ($n)'), PdfStyle.sousIntertitre('Emplacement : RAYON A · $n lignes')],
              tableau: tableau(),
            ),
          ],
        ));
        final cips = <String>[];
        defauts.addAll(defautsSautsDePage(textePages(await doc.save()), cips).map((d) => 'n = $n, h = $h : $d'));
        expect(cips, [for (var i = 0; i < n; i++) _cip(i)], reason: 'n = $n, h = $h');
      }
    }
    expect(defauts, isEmpty, reason: defauts.take(8).join('\n'));
  });

  test('BlocTableauPdf : tête plus haute qu\'une page (cas extrême) posée sur une page neuve, sans boucle ni ligne perdue',
      () async {
    final doc = pw.Document(compress: false);
    doc.addPage(pw.MultiPage(
      pageTheme: PdfStyle.theme(PdfPageFormat.a4),
      build: (c) => [
        pw.SizedBox(height: 100),
        PdfStyle.blocTableau(
          intertitres: [PdfStyle.intertitrePartie('Conformes (3)'), pw.SizedBox(height: 900)],
          tableau: PdfStyle.tableau(
            entetes: const ['CIP', 'Désignation'],
            largeurs: const {0: pw.FixedColumnWidth(70), 1: pw.FlexColumnWidth(1)},
            numeriques: const {},
            lignes: [for (var i = 0; i < 3; i++) [_cip(i), 'PRODUIT FICTIF $i']],
          ),
        ),
      ],
    ));
    final pages = textePages(await doc.save());
    final cips = <String>[];
    defautsSautsDePage(pages, cips);
    expect(cips, [for (var i = 0; i < 3; i++) _cip(i)]);
    expect(pages.length, lessThanOrEqualTo(4));
  });

  test('le contrôle détecte bien un intertitre ou des titres seuls en bas de page (témoin)', () {
    final cips = <String>[];
    expect(defautsSautsDePage(['x Conformes (3) CIP Désignation Qté', 'CIP Désignation 9100001 a 9100002 b 9100003 c'], cips),
        hasLength(2));
    expect(defautsSautsDePage(['Emplacement : A · 2 lignes CIP Désignation 9100004 a', 'CIP Désignation 9100005 b'], []),
        hasLength(1)); // une seule ligne du groupe de 2 avec l'intertitre
    expect(defautsSautsDePage(['Non contrôlées (1) CIP Désignation 9100006 a', 'CIP Désignation 9100007 b 9100008 c'], []), isEmpty);
    expect(cips, ['9100001', '9100002', '9100003']);
  });

  test('périmés : un seul tableau sous la synthèse (pas d\'intertitre), titres jamais seuls en bas de page, lignes inchangées',
      () async {
    for (final n in [1, 2, 30, 41, 42, 43, 44, 45, 80, 120]) {
      final items = [
        for (var i = 0; i < n; i++)
          ProduitPerime(
            libelleRayon: 'RAYON A',
            numLot: 'LOT${1000 + i}',
            datePerement: '01/0${i % 9 + 1}/2027',
            libelleGrossiste: 'GROSSISTE FICTIF SA',
            libelle: i % 5 == 1 ? _nomLong : 'PRODUIT FICTIF $i',
            statut: 'Périme dans ${i % 5 + 1} mois',
            libelleFamille: 'FAMILLE FICTIVE',
            quantiteLot: 1 + i % 9,
            codeCip: _cip(i),
            valeurVente: 1500,
            valeurAchat: 1000,
          ),
      ];
      final pages = textePages(await service.construireRapportPerimes(items, 'Tous', totalAchat: 0, totalVente: 0, edition: _edition, compress: false));
      final cips = <String>[];
      expect(defautsSautsDePage(pages, cips), isEmpty, reason: '$n lignes');
      expect(cips, [for (var i = 0; i < n; i++) _cip(i)]);
    }
  });
}
