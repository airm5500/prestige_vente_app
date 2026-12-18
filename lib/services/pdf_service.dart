// lib/services/pdf_service.dart
// Rapports PDF « de pointage » : Pointage BL (BlReportScreen), Contrôle de réception (ReceptionReportScreen) et
// Produits périmés (RecherchePerimesTab).
//
// 5.14.0 — présentation seule (retour du pharmacien : « trop de couleurs, et pas très ergonomique ») : noir et gris
// uniquement, en-tête de document et bloc « Informations », bloc de synthèse, tableau 9 pt (en-tête répété, nombres à
// droite, désignation sur plusieurs lignes), pied « Page x / y ». Style commun : lib/services/pdf_style.dart.
// Données et calculs INCHANGÉS : mêmes lignes, dans le même ordre (celui de l'écran ; mode groupé : par emplacement
// puis par nom, comme avant), mêmes quantités (entrée = reçu + UG ; écart = compté - stock de référence Théorique ou
// Machine ; réception : écart = reçu - qté BL, contrôlé si reçu > 0). Impression / partage : Printing.layoutPdf.
import 'dart:typed_data';

import 'package:collection/collection.dart';
import 'package:flutter/widgets.dart' show BuildContext;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import 'package:prestige_vente_app/api/models/bon_livraison.dart';
import 'package:prestige_vente_app/api/models/bon_livraison_item.dart';
import 'package:prestige_vente_app/api/models/reception_model.dart';
import 'package:prestige_vente_app/api/models/perime_models.dart';
import 'package:prestige_vente_app/providers/auth_provider.dart';
import 'package:prestige_vente_app/services/pdf_style.dart';

/// Impression / partage d'un PDF déjà construit (par défaut : Printing.layoutPdf, comme avant).
typedef ImpressionPdf = Future<void> Function(Uint8List octets, String nomFichier);

/// Officine et utilisateur connectés, pour l'en-tête des rapports (vides hors session ou sans AuthProvider).
({String officine, String utilisateur}) infosSessionPdf(BuildContext context) {
  try {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final officine = (auth.officine?.nomComplet ?? '').trim();
    return (
      officine: officine.isNotEmpty ? officine : (auth.user?.officineName ?? '').trim(),
      utilisateur: (auth.user?.fullName ?? '').trim(),
    );
  } catch (_) {
    return (officine: '', utilisateur: '');
  }
}

/// Une ligne du rapport de pointage BL (valeurs déjà calculées, comme avant 5.14.0).
class LigneRapportBl {
  final String cip;
  final String designation;
  final String zone;
  final int avant;
  final int entree; // reçu + UG
  final int machine;
  final int? compte; // null : non contrôlée
  final int? ecart; // compté - stock de référence ; null : non contrôlée
  const LigneRapportBl({
    required this.cip,
    required this.designation,
    required this.zone,
    required this.avant,
    required this.entree,
    required this.machine,
    required this.compte,
    required this.ecart,
  });

  bool get controlee => compte != null;
  bool get enEcart => (ecart ?? 0) != 0;
}

/// Une ligne du rapport de contrôle de réception.
class LigneRapportReception {
  final String cip;
  final String designation;
  final String zone;
  final int qteBl;
  final int? recu; // null : non contrôlée (reçu = 0)
  final int? ecart; // reçu - qté BL ; null : non contrôlée
  const LigneRapportReception({
    required this.cip,
    required this.designation,
    required this.zone,
    required this.qteBl,
    required this.recu,
    required this.ecart,
  });

  bool get controlee => recu != null;
  bool get enEcart => (ecart ?? 0) != 0;
}

/// Synthèse commune aux rapports de pointage.
class SyntheseRapport {
  final int lignes;
  final int controlees;
  final int conformes;
  final int enPlus;
  final int enMoins;
  final int totalEcartPlus;
  final int totalEcartMoins;
  const SyntheseRapport({
    required this.lignes,
    required this.controlees,
    required this.conformes,
    required this.enPlus,
    required this.enMoins,
    required this.totalEcartPlus,
    required this.totalEcartMoins,
  });

  int get enEcart => enPlus + enMoins;
  int get nonControlees => lignes - controlees;

  static SyntheseRapport de(Iterable<({bool controlee, int? ecart})> lignes) {
    var n = 0, c = 0, ok = 0, p = 0, m = 0, tp = 0, tm = 0;
    for (final l in lignes) {
      n++;
      if (!l.controlee) continue;
      c++;
      final e = l.ecart ?? 0;
      if (e == 0) {
        ok++;
      } else if (e > 0) {
        p++;
        tp += e;
      } else {
        m++;
        tm += e;
      }
    }
    return SyntheseRapport(lignes: n, controlees: c, conformes: ok, enPlus: p, enMoins: m, totalEcartPlus: tp, totalEcartMoins: tm);
  }
}

class PdfService {
  PdfService({ImpressionPdf? impression}) : _impression = impression ?? _imprimerParDefaut;

  final ImpressionPdf _impression;

  static Future<void> _imprimerParDefaut(Uint8List octets, String nomFichier) async {
    await Printing.layoutPdf(onLayout: (PdfPageFormat format) async => octets, name: nomFichier);
  }

  final NumberFormat _currencyFormat = NumberFormat.currency(locale: 'fr_FR', symbol: 'FCFA', decimalDigits: 0);
  final NumberFormat _nombre = NumberFormat.decimalPattern('fr_FR');

  static const double _largeurCip = 70;
  static const double _largeurZone = 72;
  static const double _largeurNombre = 50;

  String _n(int v) => _nombre.format(v);

  // ===========================================================================
  // 1. RAPPORT DE POINTAGE BL
  // ===========================================================================

  /// Lignes du rapport BL, dans l'ordre reçu (calculs identiques à ceux d'avant 5.14.0).
  static List<LigneRapportBl> lignesRapportBl(List<BonLivraisonItem> items, Map<String, int> checkedQuantities, String comparisonMode) {
    return [
      for (final item in items)
        () {
          final controlee = checkedQuantities.containsKey(item.id);
          final checkedQty = checkedQuantities[item.id] ?? 0;
          final refStock = comparisonMode == 'machine' ? item.stockFinal : item.stockFinalTheorique;
          return LigneRapportBl(
            cip: item.cip,
            designation: item.nomProduit,
            zone: item.zoneGeoName,
            avant: item.stockInitialReel,
            entree: item.qteRecue + item.freeQty,
            machine: item.stockFinal,
            compte: controlee ? checkedQty : null,
            ecart: controlee ? checkedQty - refStock : null,
          );
        }(),
    ];
  }

  static String nomFichierBl(BonLivraison bl, DateTime edition) => PdfStyle.nomFichier('Pointage_BL', edition, reference: bl.ref);

  /// Construit le PDF du rapport de pointage BL (sans l'imprimer).
  Future<Uint8List> construireRapportBl({
    required BonLivraison bl,
    required List<BonLivraisonItem> items,
    required Map<String, int> checkedQuantities,
    String filterTitle = "Tous",
    required String comparisonMode,
    String officine = '',
    String utilisateur = '',
    DateTime? edition,
    bool compress = true,
  }) {
    final quand = edition ?? DateTime.now();
    final bool isGroupedMode = filterTitle.contains("Tous (Groupés)");
    final bool isSpecificLocation = filterTitle.contains("Emplacement");
    final bool hideLocationColumn = isGroupedMode || isSpecificLocation;
    final toutes = lignesRapportBl(items, checkedQuantities, comparisonMode);
    final synthese = SyntheseRapport.de(toutes.map((l) => (controlee: l.controlee, ecart: l.ecart)));
    final modeStr = comparisonMode == 'machine' ? "Machine (stock actuel)" : "Théorique (avant + entrée)";
    final rappel = 'Rapport de pointage BL · BL n° ${bl.ref}';

    final fixes = _largeurCip + (hideLocationColumn ? 0 : _largeurZone) + 5 * _largeurNombre;
    final doc = pw.Document(compress: compress, title: 'Rapport de pointage BL ${bl.ref}');

    pw.Widget table(List<LigneRapportBl> lignes, {required bool sansZone}) {
      final entetes = ['CIP', 'Désignation', if (!sansZone) 'Zone', 'Avant', 'Entrée', 'Machine', 'Compté', 'Écart'];
      final premierNombre = sansZone ? 2 : 3;
      return PdfStyle.tableau(
        entetes: entetes,
        largeurs: {
          0: const pw.FixedColumnWidth(_largeurCip),
          1: const pw.FlexColumnWidth(1),
          if (!sansZone) 2: const pw.FixedColumnWidth(_largeurZone),
          for (var c = premierNombre; c < entetes.length; c++) c: const pw.FixedColumnWidth(_largeurNombre),
        },
        numeriques: {for (var c = premierNombre; c < entetes.length; c++) c},
        enGras: {for (var i = 0; i < lignes.length; i++) if (lignes[i].enEcart) i},
        lignes: [
          for (final l in lignes)
            [
              l.cip,
              l.designation,
              if (!sansZone) l.zone,
              _n(l.avant),
              _n(l.entree),
              _n(l.machine),
              l.compte == null ? '-' : _n(l.compte!),
              l.ecart == null ? '-' : PdfStyle.signe(l.ecart!),
            ],
        ],
      );
    }

    doc.addPage(
      pw.MultiPage(
        pageTheme: PdfStyle.theme(PdfStyle.formatPour(fixes)),
        header: (context) => PdfStyle.enTetePage(context, rappel),
        footer: (context) => PdfStyle.piedDePage(context, rappel, quand),
        build: (pw.Context context) {
          final content = <pw.Widget>[
            PdfStyle.titreDocument('Rapport de pointage BL'),
            pw.SizedBox(height: 8),
            PdfStyle.blocInformations([
              ('Officine', officine),
              ('N° BL', bl.ref),
              ('Grossiste', bl.grossiste),
              ('Date du BL', bl.date),
              ('Édité le', PdfStyle.dateEdition(quand)),
              ('Par', utilisateur),
              ('Filtre', filterTitle),
              ('Stock comparé', modeStr),
            ]),
            pw.SizedBox(height: 8),
            PdfStyle.blocSynthese([
              [
                ('Lignes', _n(synthese.lignes)),
                ('Contrôlées', _n(synthese.controlees)),
                ('Conformes', _n(synthese.conformes)),
                ('En écart (+ / -)', '${_n(synthese.enEcart)}  (${synthese.enPlus} / ${synthese.enMoins})'),
                ('Non contrôlées', _n(synthese.nonControlees)),
              ],
              [
                ('Qté entrée (reçu + UG)', _n(toutes.fold(0, (s, l) => s + l.entree))),
                ('Qté comptée', _n(toutes.fold(0, (s, l) => s + (l.compte ?? 0)))),
                ('Écarts en plus', PdfStyle.signe(synthese.totalEcartPlus)),
                ('Écarts en moins', PdfStyle.signe(synthese.totalEcartMoins)),
                ('Écart net', PdfStyle.signe(synthese.totalEcartPlus + synthese.totalEcartMoins)),
              ],
            ]),
            PdfStyle.legende('Écart = compté - stock ${comparisonMode == 'machine' ? 'machine' : 'théorique (avant + entrée)'} : '
                '« + » en plus, « - » en moins ; lignes en écart en gras ; « - » dans Compté : ligne non contrôlée.'),
            pw.SizedBox(height: 8),
          ];

          if (isGroupedMode) {
            final groupedItems = groupBy(items, (BonLivraisonItem item) => item.zoneGeoName);
            final sortedKeys = groupedItems.keys.toList()..sort();
            for (var location in sortedKeys) {
              final groupItems = groupedItems[location] ?? [];
              groupItems.sort((a, b) => a.nomProduit.compareTo(b.nomProduit));
              final lignes = lignesRapportBl(groupItems, checkedQuantities, comparisonMode);
              content
                ..add(PdfStyle.intertitre('Emplacement : $location · ${lignes.length} ligne${lignes.length > 1 ? 's' : ''}'))
                ..add(table(lignes, sansZone: true));
            }
          } else {
            content.add(table(toutes, sansZone: hideLocationColumn));
          }
          return content;
        },
      ),
    );
    return doc.save();
  }

  Future<void> generateAndPrintBlReport({
    required BonLivraison bl,
    required List<BonLivraisonItem> items,
    required Map<String, int> checkedQuantities,
    String filterTitle = "Tous",
    required String comparisonMode,
    String officine = '',
    String utilisateur = '',
  }) async {
    final edition = DateTime.now();
    final octets = await construireRapportBl(
      bl: bl,
      items: items,
      checkedQuantities: checkedQuantities,
      filterTitle: filterTitle,
      comparisonMode: comparisonMode,
      officine: officine,
      utilisateur: utilisateur,
      edition: edition,
    );
    await _impression(octets, nomFichierBl(bl, edition));
  }

  // ===========================================================================
  // 2. RAPPORT DE CONTRÔLE DE RÉCEPTION
  // ===========================================================================

  /// Lignes du rapport de réception, dans l'ordre reçu (calculs identiques à ceux d'avant 5.14.0).
  static List<LigneRapportReception> lignesRapportReception(List<ReceptionItem> items) {
    return [
      for (final item in items)
        () {
          final checkedQty = item.quantiteControle;
          final controlee = checkedQty > 0;
          return LigneRapportReception(
            cip: item.cip,
            designation: item.nomProduit,
            zone: item.emplacement.isEmpty ? '-' : item.emplacement,
            qteBl: item.qteRecue,
            recu: controlee ? checkedQty : null,
            ecart: controlee ? checkedQty - item.qteRecue : null,
          );
        }(),
    ];
  }

  static String nomFichierReception(ReceptionBon bon, DateTime edition) =>
      PdfStyle.nomFichier('Controle_reception', edition, reference: bon.ref);

  /// Construit le PDF du rapport de contrôle de réception (sans l'imprimer).
  Future<Uint8List> construireRapportReception({
    required ReceptionBon bon,
    required List<ReceptionItem> items,
    String filterTitle = "Tous",
    String officine = '',
    String utilisateur = '',
    DateTime? edition,
    bool compress = true,
  }) {
    final quand = edition ?? DateTime.now();
    final bool isGroupedMode = filterTitle.contains("Tous (Groupés)");
    final bool isSpecificLocation = filterTitle.contains("Emplacement");
    final bool hideLocationColumn = isGroupedMode || isSpecificLocation;
    final toutes = lignesRapportReception(items);
    final synthese = SyntheseRapport.de(toutes.map((l) => (controlee: l.controlee, ecart: l.ecart)));
    final rappel = 'Rapport de contrôle de réception · BL n° ${bon.ref}';
    final fixes = _largeurCip + (hideLocationColumn ? 0 : _largeurZone) + 3 * _largeurNombre;
    final doc = pw.Document(compress: compress, title: 'Rapport de contrôle de réception ${bon.ref}');

    pw.Widget table(List<LigneRapportReception> lignes, {required bool sansZone}) {
      final entetes = ['CIP', 'Désignation', if (!sansZone) 'Zone', 'Qté BL', 'Reçu', 'Écart'];
      final premierNombre = sansZone ? 2 : 3;
      return PdfStyle.tableau(
        entetes: entetes,
        largeurs: {
          0: const pw.FixedColumnWidth(_largeurCip),
          1: const pw.FlexColumnWidth(1),
          if (!sansZone) 2: const pw.FixedColumnWidth(_largeurZone),
          for (var c = premierNombre; c < entetes.length; c++) c: const pw.FixedColumnWidth(_largeurNombre),
        },
        numeriques: {for (var c = premierNombre; c < entetes.length; c++) c},
        enGras: {for (var i = 0; i < lignes.length; i++) if (lignes[i].enEcart) i},
        lignes: [
          for (final l in lignes)
            [
              l.cip,
              l.designation,
              if (!sansZone) l.zone,
              _n(l.qteBl),
              l.recu == null ? '-' : _n(l.recu!),
              l.ecart == null ? '-' : PdfStyle.signe(l.ecart!),
            ],
        ],
      );
    }

    doc.addPage(
      pw.MultiPage(
        pageTheme: PdfStyle.theme(PdfStyle.formatPour(fixes)),
        header: (context) => PdfStyle.enTetePage(context, rappel),
        footer: (context) => PdfStyle.piedDePage(context, rappel, quand),
        build: (pw.Context context) {
          final content = <pw.Widget>[
            PdfStyle.titreDocument('Rapport de contrôle de réception'),
            pw.SizedBox(height: 8),
            PdfStyle.blocInformations([
              ('Officine', officine),
              ('N° BL', bon.ref),
              ('Grossiste', bon.grossiste),
              ('Date du BL', bon.dateLivraison),
              ('Édité le', PdfStyle.dateEdition(quand)),
              ('Par', utilisateur),
              ('Filtre', filterTitle),
              ('Comparaison', 'Reçu / quantité du BL'),
            ]),
            pw.SizedBox(height: 8),
            PdfStyle.blocSynthese([
              [
                ('Lignes', _n(synthese.lignes)),
                ('Contrôlées', _n(synthese.controlees)),
                ('Conformes', _n(synthese.conformes)),
                ('En écart (+ / -)', '${_n(synthese.enEcart)}  (${synthese.enPlus} / ${synthese.enMoins})'),
                ('Non contrôlées', _n(synthese.nonControlees)),
              ],
              [
                ('Qté BL', _n(toutes.fold(0, (s, l) => s + l.qteBl))),
                ('Qté reçue', _n(toutes.fold(0, (s, l) => s + (l.recu ?? 0)))),
                ('Écarts en plus', PdfStyle.signe(synthese.totalEcartPlus)),
                ('Écarts en moins', PdfStyle.signe(synthese.totalEcartMoins)),
                ('Écart net', PdfStyle.signe(synthese.totalEcartPlus + synthese.totalEcartMoins)),
              ],
            ]),
            PdfStyle.legende('Écart = reçu - quantité du BL : « + » en plus, « - » en moins ; lignes en écart en gras ; '
                '« - » dans Reçu : ligne non contrôlée.'),
            pw.SizedBox(height: 8),
          ];

          if (isGroupedMode) {
            final groupedItems = groupBy(items, (ReceptionItem item) => item.emplacement.isEmpty ? "Sans Emplacement" : item.emplacement);
            final sortedKeys = groupedItems.keys.toList()..sort();
            for (var location in sortedKeys) {
              final groupItems = groupedItems[location] ?? [];
              groupItems.sort((a, b) => a.nomProduit.compareTo(b.nomProduit));
              final lignes = lignesRapportReception(groupItems);
              content
                ..add(PdfStyle.intertitre('Emplacement : $location · ${lignes.length} ligne${lignes.length > 1 ? 's' : ''}'))
                ..add(table(lignes, sansZone: true));
            }
          } else {
            content.add(table(toutes, sansZone: hideLocationColumn));
          }
          return content;
        },
      ),
    );
    return doc.save();
  }

  Future<void> generateAndPrintReceptionReport({
    required ReceptionBon bon,
    required List<ReceptionItem> items,
    String filterTitle = "Tous",
    String officine = '',
    String utilisateur = '',
  }) async {
    final edition = DateTime.now();
    final octets = await construireRapportReception(
      bon: bon,
      items: items,
      filterTitle: filterTitle,
      officine: officine,
      utilisateur: utilisateur,
      edition: edition,
    );
    await _impression(octets, nomFichierReception(bon, edition));
  }

  // ===========================================================================
  // 3. RAPPORT DES PRODUITS PÉRIMÉS
  // ===========================================================================

  static String nomFichierPerimes(DateTime edition) => PdfStyle.nomFichier('Perimes', edition);

  String _montant(int v) => _currencyFormat.format(v).replaceAll('FCFA', ' F').replaceAll(RegExp(r'\s+F$'), ' F');

  /// Construit le PDF du rapport des produits périmés (sans l'imprimer).
  Future<Uint8List> construireRapportPerimes(
    List<ProduitPerime> items,
    String filterLabel, {
    required int totalAchat,
    required int totalVente,
    String officine = '',
    String utilisateur = '',
    DateTime? edition,
    bool compress = true,
  }) {
    final quand = edition ?? DateTime.now();
    const rappel = 'Rapport des produits périmés';
    final doc = pw.Document(compress: compress, title: rappel);
    doc.addPage(
      pw.MultiPage(
        pageTheme: PdfStyle.theme(PdfPageFormat.a4),
        header: (context) => PdfStyle.enTetePage(context, rappel),
        footer: (context) => PdfStyle.piedDePage(context, rappel, quand),
        build: (pw.Context context) => [
          PdfStyle.titreDocument(rappel),
          pw.SizedBox(height: 8),
          PdfStyle.blocInformations([
            ('Officine', officine),
            ('Filtre', filterLabel),
            ('Édité le', PdfStyle.dateEdition(quand)),
            ('Par', utilisateur),
          ]),
          pw.SizedBox(height: 8),
          PdfStyle.blocSynthese([
            [
              ('Lignes', _n(items.length)),
              ('Quantité', _n(items.fold(0, (s, p) => s + p.quantiteLot))),
              ('Valeur achat', _montant(totalAchat)),
              ('Valeur vente', _montant(totalVente)),
            ],
          ]),
          pw.SizedBox(height: 8),
          PdfStyle.tableau(
            entetes: const ['CIP', 'Désignation', 'Lot', 'Date pér.', 'Qté', 'Statut'],
            largeurs: const {
              0: pw.FixedColumnWidth(_largeurCip),
              1: pw.FlexColumnWidth(3),
              2: pw.FixedColumnWidth(58),
              3: pw.FixedColumnWidth(62),
              4: pw.FixedColumnWidth(36),
              5: pw.FlexColumnWidth(2),
            },
            numeriques: const {4},
            lignes: [
              for (final item in items) [item.codeCip, item.libelle, item.numLot, item.datePerement, _n(item.quantiteLot), item.statut],
            ],
          ),
        ],
      ),
    );
    return doc.save();
  }

  Future<void> generateAndPrintPerimesReport(
    List<ProduitPerime> items,
    String filterLabel, {
    required int totalAchat,
    required int totalVente,
    String officine = '',
    String utilisateur = '',
  }) async {
    final edition = DateTime.now();
    final octets = await construireRapportPerimes(items, filterLabel,
        totalAchat: totalAchat, totalVente: totalVente, officine: officine, utilisateur: utilisateur, edition: edition);
    await _impression(octets, nomFichierPerimes(edition));
  }
}
