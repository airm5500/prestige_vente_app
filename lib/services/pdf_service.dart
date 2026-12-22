// lib/services/pdf_service.dart
// Rapports PDF « de pointage » : Pointage BL (BlReportScreen), Contrôle de réception (ReceptionReportScreen) et
// Produits périmés (RecherchePerimesTab).
//
// 5.14.0 — présentation seule (retour du pharmacien : « trop de couleurs, et pas très ergonomique ») : noir et gris
// uniquement, en-tête de document et bloc « Informations », bloc de synthèse, tableau 9 pt (en-tête répété, nombres à
// droite, désignation sur plusieurs lignes), pied « Page x / y ». Style commun : lib/services/pdf_style.dart.
// Données et calculs INCHANGÉS : mêmes lignes, mêmes quantités (entrée = reçu + UG ; écart = compté - stock de
// référence Théorique ou Machine ; réception : écart = reçu - qté BL, contrôlé si reçu > 0), mêmes totaux.
// Impression / partage : Printing.layoutPdf.
//
// 5.15.0 — « Mets les écarts en premier dans le PDF » (pointage BL et contrôle de réception ; périmés non concernés) :
// trois parties, dans cet ordre : « Écarts (n) » (contrôlées avec écart ≠ 0), « Conformes (n) », « Non contrôlées (n) ».
// Dans chaque partie, l'ordre de l'écran est gardé (répartition stable : tri choisi, ou emplacement puis nom en mode
// groupé). Mode groupé par emplacement : les écarts viennent en tête toutes zones confondues, avec la colonne Zone ;
// conformes puis non contrôlées restent groupés par emplacement comme avant (sous-intertitre par emplacement).
//
// 5.15.1 — Un intertitre (partie ou emplacement) n'est plus jamais laissé seul en bas de page : il fait bloc avec la
// ligne de titres du tableau et ses premières lignes (PdfStyle.blocTableau / BlocTableauPdf). Rapport des périmés :
// un seul tableau sous la synthèse, sans intertitre, non concerné.
//
// 5.18.0 — Pointage BL (demande 81, quantités déjà affichées à l'écran depuis 5.10.0) : colonnes « Vendu » et « Entré »
// après « Écart », mêmes valeurs et même référence que l'écran (stock théorique : depuis la création de la ligne ;
// stock machine : depuis la lecture du stock), relues juste avant l'édition (BlControlProvider.mouvementsPourRapport).
// Rendu signé comme à l'écran (« -5 » vendu, « +3 » entré), en noir, cellule vide si 0 ou inconnu. Colonnes posées
// seulement si le serveur a la capacité ET qu'au moins une ligne imprimée a un mouvement ; sinon PDF identique à la
// 5.17.0 (lecture impossible : mention discrète « Quantités vendues/entrées indisponibles »). Avec les colonnes, les
// colonnes de nombres sont resserrées (en-têtes entiers, marge 4 pt) : un rapport en portrait le reste.
//
// 5.19.0 — Pointage BL (demandes du pharmacien du 22/12) :
//  - section « Écarts qui se compensent peut-être » juste après la partie « Écarts » : paires de lignes d'écarts de
//    même valeur et de sens opposé (règle de lib/reception/ecarts_compenses.dart, sur toutes les lignes du BL), au
//    moins une des deux imprimée ; « A -1 <-> B +1 · même produit, autre dosage » ; pistes « à vérifier », aucune
//    correction ; absente s'il n'y a aucune paire ;
//  - explications des écarts saisies au pointage (lib/reception/explications_ecarts.dart) : colonne « Motif » courte
//    (seulement si au moins une ligne imprimée en écart est expliquée) et section « Remarques du pointage » à la fin
//    (produit, motif, produit confondu, commentaire, auteur, heure).
// Même mise en page qu'avant : noir et gris, intertitre jamais seul en bas de page (PdfStyle.blocTableau) ; sans paire
// ni explication, PDF identique à celui de la 5.18.0. La colonne « Motif » élargit le tableau : la règle de la
// 5.14.0 (désignation d'au moins 200 pt, sinon paysage) s'applique comme pour les autres colonnes.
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
import 'package:prestige_vente_app/reception/ecarts_compenses.dart';
import 'package:prestige_vente_app/reception/explications_ecarts.dart';
import 'package:prestige_vente_app/reception/mouvements_pointage.dart' show MouvementsLigne, MouvementsRapport, TextesMouvements;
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

/// 5.15.0 — Partie du rapport de pointage, dans l'ordre d'impression.
enum PartieRapport {
  ecarts('Écarts'),
  conformes('Conformes'),
  nonControlees('Non contrôlées');

  const PartieRapport(this.titre);
  final String titre;
}

/// Ligne d'un rapport de pointage : contrôlée ou non, en écart ou non.
abstract class LignePointee {
  const LignePointee();

  bool get controlee;
  bool get enEcart;

  /// Partie du rapport où la ligne est imprimée.
  PartieRapport get partie => !controlee ? PartieRapport.nonControlees : (enEcart ? PartieRapport.ecarts : PartieRapport.conformes);
}

/// 5.15.0 — Répartit [lignes] (dans l'ordre de l'écran) en trois parties : écarts, conformes, non contrôlées.
/// Répartition stable : chaque partie garde l'ordre reçu. Aucune ligne ajoutée ni retirée.
Map<PartieRapport, List<T>> partiesRapport<T>(List<T> lignes, LignePointee Function(T) ligne) => {
      for (final p in PartieRapport.values) p: [for (final l in lignes) if (ligne(l).partie == p) l],
    };

/// 5.15.0 — Lignes dans l'ordre d'impression : écarts, puis conformes, puis non contrôlées (ordre reçu dans chacune).
List<T> ordreRapport<T extends LignePointee>(List<T> lignes) => partiesRapport<T>(lignes, (l) => l).values.expand((l) => l).toList();

final NumberFormat _nombreFr = NumberFormat.decimalPattern('fr_FR');

/// Une ligne du rapport de pointage BL (valeurs déjà calculées, comme avant 5.14.0).
class LigneRapportBl extends LignePointee {
  final String cip;
  final String designation;
  final String zone;
  final int avant;
  final int entree; // reçu + UG
  final int machine;
  final int? compte; // null : non contrôlée
  final int? ecart; // compté - stock de référence ; null : non contrôlée
  /// 5.18.0 : quantités vendue et entrée depuis la référence du stock comparé ; null : inconnues.
  final MouvementsLigne? mouvement;

  /// 5.19.0 : identifiant de la ligne du BL (explications, paires) ; vide si inconnu.
  final String id;
  const LigneRapportBl({
    this.id = '',
    required this.cip,
    required this.designation,
    required this.zone,
    required this.avant,
    required this.entree,
    required this.machine,
    required this.compte,
    required this.ecart,
    this.mouvement,
  });

  @override
  bool get controlee => compte != null;
  @override
  bool get enEcart => (ecart ?? 0) != 0;

  /// 5.18.0 : la ligne a une quantité vendue ou entrée non nulle.
  bool get aMouvement => !(mouvement?.vide ?? true);

  /// 5.18.0 : cellule « Vendu » : « -5 », vide si 0 ou inconnu.
  String get celluleVendu => (mouvement?.vendu ?? 0) > 0 ? '-${_nombreFr.format(mouvement!.vendu)}' : '';

  /// 5.18.0 : cellule « Entré » : « +3 », vide si 0 ou inconnu.
  String get celluleEntre => (mouvement?.entre ?? 0) > 0 ? '+${_nombreFr.format(mouvement!.entre)}' : '';
}

/// Une ligne du rapport de contrôle de réception.
class LigneRapportReception extends LignePointee {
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

  @override
  bool get controlee => recu != null;
  @override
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

  /// 5.18.0 — Largeurs des colonnes de nombres du pointage BL avec « Vendu » / « Entré » (marge intérieure 4 pt) :
  /// chaque en-tête tient entier sur une ligne (vérifié par les tests avec la police réelle) et la désignation garde
  /// au moins PdfStyle.largeurMiniDesignation en portrait sans colonne Zone (CIP 70 + nombres 260 = 330 pt fixes,
  /// désignation 201 pt sur 531 pt utiles), comme avant l'ajout des colonnes (320 pt fixes).
  static const Map<String, double> largeursMouvements = {
    'Avant': 34,
    'Entrée': 37,
    'Machine': 45,
    'Compté': 43,
    'Écart': 32,
    'Vendu': 37,
    'Entré': 32,
  };
  static const double espaceMouvements = 4;

  String _n(int v) => _nombre.format(v);

  static String _lignes(int n) => '$n ligne${n > 1 ? 's' : ''}';

  /// 5.15.0 — Tableau en trois parties (écarts, conformes, non contrôlées), chacune précédée de son intertitre ; les
  /// parties vides sont omises. [lignes] : couples (emplacement, ligne) dans l'ordre de l'écran.
  /// Mode [groupe] : écarts toutes zones confondues avec la colonne Zone, puis conformes et non contrôlées groupés par
  /// emplacement (sous-intertitre, sans colonne Zone), comme avant.
  /// 5.15.1 — Chaque intertitre (partie, emplacement) forme un bloc avec son tableau (PdfStyle.blocTableau) : il n'est
  /// jamais laissé seul en bas de page ; il reste avec la ligne de titres et au moins les 2 premières lignes (1 si le
  /// groupe n'en a qu'une), sinon tout le bloc passe à la page suivante. Mêmes lignes, même ordre qu'en 5.15.0.
  static List<pw.Widget> _parties<L extends LignePointee>({
    required List<(String, L)> lignes,
    required bool groupe,
    required bool sansZone,
    required pw.Table Function(List<L> lignes, {required bool sansZone}) table,
    List<pw.Widget> apresEcarts = const [],
  }) {
    final widgets = <pw.Widget>[];
    for (final MapEntry(key: partie, value: part) in partiesRapport<(String, L)>(lignes, (e) => e.$2).entries) {
      if (part.isEmpty) continue;
      final enTete = groupe && partie == PartieRapport.ecarts;
      final intertitre = PdfStyle.intertitrePartie('${partie.titre} (${part.length})${enTete ? ' · toutes zones' : ''}');
      if (!groupe || enTete) {
        widgets.add(PdfStyle.blocTableau(
            intertitres: [intertitre], tableau: table([for (final e in part) e.$2], sansZone: groupe ? false : sansZone)));
        // 5.19.0 : sections posées juste après les écarts (pointage BL : écarts qui se compensent peut-être).
        if (partie == PartieRapport.ecarts) widgets.addAll(apresEcarts);
        continue;
      }
      // Emplacements dans l'ordre de l'écran (déjà triés) : groupBy garde l'ordre d'apparition. L'intertitre de la
      // partie fait bloc avec le premier emplacement.
      var premier = true;
      for (final MapEntry(key: emplacement, value: zone) in groupBy(part, (e) => e.$1).entries) {
        widgets.add(PdfStyle.blocTableau(
          intertitres: [
            if (premier) intertitre,
            PdfStyle.sousIntertitre('Emplacement : $emplacement · ${_lignes(zone.length)}'),
          ],
          tableau: table([for (final e in zone) e.$2], sansZone: true),
        ));
        premier = false;
      }
    }
    return widgets;
  }

  static const String _legendeOrdre = 'Lignes classées : écarts d\'abord, puis conformes, puis non contrôlées '
      '(ordre de l\'écran dans chaque partie).';
  static const String _legendeOrdreGroupe = 'Lignes classées : écarts d\'abord, toutes zones confondues (colonne Zone), '
      'puis conformes et non contrôlées groupées par emplacement (emplacement puis nom).';

  // ===========================================================================
  // 1. RAPPORT DE POINTAGE BL
  // ===========================================================================

  /// Lignes du rapport BL, dans l'ordre reçu (calculs identiques à ceux d'avant 5.14.0).
  /// 5.18.0 : [mouvements] (ligne → quantités vendue et entrée) recopiés dans chaque ligne ; null : inconnus.
  static List<LigneRapportBl> lignesRapportBl(List<BonLivraisonItem> items, Map<String, int> checkedQuantities, String comparisonMode,
      {Map<String, MouvementsLigne>? mouvements}) {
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
            mouvement: mouvements?[item.id],
            id: item.id,
          );
        }(),
    ];
  }

  /// 5.19.0 — Largeur de la colonne « Motif » (libellés courts de MotifEcart, en gras sur une ligne en écart ; vérifié
  /// par les tests avec la police réelle).
  static const double largeurMotif = 58;

  /// 5.19.0 — Paires d'écarts à imprimer : règle sur toutes les lignes du BL ([lignesBl]), au moins une des deux lignes
  /// imprimée ([imprimees]).
  static List<PaireEcarts> pairesRapportBl(List<BonLivraisonItem> lignesBl, Map<String, int> checkedQuantities, String comparisonMode,
      {Map<String, MouvementsLigne>? mouvements, required Set<String> imprimees}) {
    final paires = ecartsCompenses(lignesEcartDuBl(lignesBl, checkedQuantities, comparisonMode, mouvement: (id) => mouvements?[id]));
    return [for (final p in paires) if (imprimees.contains(p.moins.id) || imprimees.contains(p.plus.id)) p];
  }

  static final DateFormat _heureRemarque = DateFormat('dd/MM HH:mm');

  /// 5.19.0 — Flèche double dessinée (la police standard n'a pas « ↔ »), noire.
  static pw.Widget flecheDouble() => pw.CustomPaint(
        size: const PdfPoint(12, 6),
        painter: (PdfGraphics g, PdfPoint t) {
          final y = t.y / 2;
          g
            ..setStrokeColor(PdfStyle.encre)
            ..setFillColor(PdfStyle.encre)
            ..setLineWidth(0.7)
            ..moveTo(2.5, y)
            ..lineTo(t.x - 2.5, y)
            ..strokePath()
            ..moveTo(0, y)
            ..lineTo(3, y + 2.2)
            ..lineTo(3, y - 2.2)
            ..closePath()
            ..fillPath()
            ..moveTo(t.x, y)
            ..lineTo(t.x - 3, y + 2.2)
            ..lineTo(t.x - 3, y - 2.2)
            ..closePath()
            ..fillPath();
        },
      );

  /// 5.19.0 — Section « Écarts qui se compensent peut-être » (bloc inséparable de son intertitre).
  static pw.Widget sectionPairesBl(List<PaireEcarts> paires) => PdfStyle.blocTableau(
        intertitres: [
          PdfStyle.intertitrePartie('Écarts qui se compensent peut-être (${paires.length})'),
          PdfStyle.legende('Écarts de même valeur et de sens opposé, les plus probables d\'abord (noms, emplacement, prix, '
              'vente ou entrée) : confusion possible à la vente ou à l\'entrée, à vérifier. Aucune quantité n\'est corrigée.'),
          pw.SizedBox(height: 3),
        ],
        tableau: PdfStyle.tableau(
          entetes: const ['Ligne en moins', 'Écart', '', 'Ligne en plus', 'Écart', 'À vérifier'],
          largeurs: const {
            0: pw.FlexColumnWidth(1.3),
            1: pw.FixedColumnWidth(34),
            2: pw.FixedColumnWidth(20),
            3: pw.FlexColumnWidth(1.3),
            4: pw.FixedColumnWidth(34),
            5: pw.FlexColumnWidth(1.2),
          },
          numeriques: const {1, 4},
          dessins: {2: flecheDouble},
          lignes: [
            for (final p in paires)
              [p.moins.designation, ecartSigne(p.moins.ecart), '', p.plus.designation, ecartSigne(p.plus.ecart), p.libelle],
          ],
        ),
      );

  /// 5.19.0 — Section « Remarques du pointage » : une ligne par explication d'une ligne imprimée en écart.
  static pw.Widget sectionRemarquesBl(List<(LigneRapportBl, ExplicationEcart)> remarques, Map<String, String> noms) => PdfStyle.blocTableau(
        intertitres: [PdfStyle.intertitrePartie('Remarques du pointage (${remarques.length})')],
        tableau: PdfStyle.tableau(
          entetes: const ['Produit', 'Motif', 'Produit confondu', 'Commentaire', 'Par', 'Heure'],
          largeurs: const {
            0: pw.FlexColumnWidth(1.2),
            1: pw.FixedColumnWidth(86),
            2: pw.FlexColumnWidth(1),
            3: pw.FlexColumnWidth(1.3),
            4: pw.FixedColumnWidth(62),
            5: pw.FixedColumnWidth(62),
          },
          numeriques: const {},
          lignes: [
            for (final (l, e) in remarques)
              [
                l.designation,
                e.motif.libelle,
                e.detailConfonduId == null ? '' : (noms[e.detailConfonduId] ?? '-'),
                e.commentaire,
                e.auteur,
                e.le.millisecondsSinceEpoch == 0 ? '' : _heureRemarque.format(e.le),
              ],
          ],
        ),
      );

  static String nomFichierBl(BonLivraison bl, DateTime edition) => PdfStyle.nomFichier('Pointage_BL', edition, reference: bl.ref);

  /// Construit le PDF du rapport de pointage BL (sans l'imprimer).
  /// 5.18.0 : [mouvements] : quantités vendue et entrée relues avant l'édition (par défaut : aucune, PDF d'avant).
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
    MouvementsRapport mouvements = MouvementsRapport.aucun,
    Map<String, ExplicationEcart> explications = const {},
    List<BonLivraisonItem>? lignesBl,
  }) {
    final quand = edition ?? DateTime.now();
    final bool isGroupedMode = filterTitle.contains("Tous (Groupés)");
    final bool isSpecificLocation = filterTitle.contains("Emplacement");
    final bool hideLocationColumn = isGroupedMode || isSpecificLocation;
    final toutes = lignesRapportBl(items, checkedQuantities, comparisonMode, mouvements: mouvements.lignes);
    // 5.18.0 : colonnes « Vendu » / « Entré » seulement si au moins une ligne imprimée a un mouvement non nul.
    final avecMouvements = mouvements.lignes != null && toutes.any((l) => l.aMouvement);
    // 5.19.0 : explications des lignes imprimées en écart ; colonne « Motif » seulement s'il y en a au moins une.
    String? motif(LigneRapportBl l) => l.enEcart ? explications[l.id]?.motif.court : null;
    final avecMotif = toutes.any((l) => motif(l) != null);
    final tousLesItems = lignesBl ?? items;
    final noms = {for (final i in tousLesItems) i.id: i.nomProduit};
    final paires = pairesRapportBl(tousLesItems, checkedQuantities, comparisonMode,
        mouvements: mouvements.lignes, imprimees: {for (final l in toutes) if (l.enEcart) l.id});
    final synthese = SyntheseRapport.de(toutes.map((l) => (controlee: l.controlee, ecart: l.ecart)));
    final modeStr = comparisonMode == 'machine' ? "Machine (stock actuel)" : "Théorique (avant + entrée)";
    final rappel = 'Rapport de pointage BL · BL n° ${bl.ref}';

    // Ordre de l'écran : mode groupé = emplacement puis nom (comme avant) ; sinon l'ordre reçu.
    final List<BonLivraisonItem> ordreEcran;
    if (isGroupedMode) {
      final groupedItems = groupBy(items, (BonLivraisonItem item) => item.zoneGeoName);
      final sortedKeys = groupedItems.keys.toList()..sort();
      ordreEcran = [
        for (final location in sortedKeys) ...(groupedItems[location]!..sort((a, b) => a.nomProduit.compareTo(b.nomProduit))),
      ];
    } else {
      ordreEcran = items;
    }
    final lignesEcran = lignesRapportBl(ordreEcran, checkedQuantities, comparisonMode, mouvements: mouvements.lignes);
    // 5.15.0 : en mode groupé, la partie « Écarts » montre la colonne Zone.
    final zoneVisible = !hideLocationColumn || (isGroupedMode && toutes.any((l) => l.partie == PartieRapport.ecarts));

    final fixes = _largeurCip +
        (zoneVisible ? _largeurZone : 0) +
        (avecMouvements ? largeursMouvements.values.fold(0.0, (s, l) => s + l) : 5 * _largeurNombre) +
        (avecMotif ? largeurMotif : 0);
    final doc = pw.Document(compress: compress, title: 'Rapport de pointage BL ${bl.ref}');

    pw.Table table(List<LigneRapportBl> lignes, {required bool sansZone}) {
      final entetes = [
        'CIP', 'Désignation', if (!sansZone) 'Zone', 'Avant', 'Entrée', 'Machine', 'Compté', 'Écart',
        if (avecMouvements) ...['Vendu', 'Entré'],
        if (avecMotif) 'Motif',
      ];
      final premierNombre = sansZone ? 2 : 3;
      final derniereNombre = entetes.length - (avecMotif ? 1 : 0);
      return PdfStyle.tableau(
        entetes: entetes,
        largeurs: {
          0: const pw.FixedColumnWidth(_largeurCip),
          1: const pw.FlexColumnWidth(1),
          if (!sansZone) 2: const pw.FixedColumnWidth(_largeurZone),
          for (var c = premierNombre; c < derniereNombre; c++)
            c: pw.FixedColumnWidth(avecMouvements ? largeursMouvements[entetes[c]]! : _largeurNombre),
          if (avecMotif) entetes.length - 1: const pw.FixedColumnWidth(largeurMotif),
        },
        numeriques: {for (var c = premierNombre; c < derniereNombre; c++) c},
        enGras: {for (var i = 0; i < lignes.length; i++) if (lignes[i].enEcart) i},
        espaceH: avecMouvements ? espaceMouvements : 5,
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
              if (avecMouvements) ...[l.celluleVendu, l.celluleEntre],
              if (avecMotif) motif(l) ?? '',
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
            PdfStyle.legende(isGroupedMode ? _legendeOrdreGroupe : _legendeOrdre),
            // 5.18.0 : référence des quantités vendue / entrée (celle de l'écran), ou lecture impossible.
            if (avecMouvements)
              PdfStyle.legende('${TextesMouvements.referencePdf(comparisonMode)} : « -5 » = 5 vendus, « +3 » = 3 entrés ; '
                  'vide : aucun mouvement.')
            else if (mouvements.indisponibles)
              PdfStyle.legende('${TextesMouvements.indisponiblesPdf}.'),
            // 5.19.0 : motif saisi au pointage.
            if (avecMotif)
              PdfStyle.legende('Motif : explication de l\'écart saisie au pointage (détail dans « Remarques du pointage »).'),
            pw.SizedBox(height: 4),
          ];

          content.addAll(_parties<LigneRapportBl>(
            lignes: [for (var i = 0; i < ordreEcran.length; i++) (ordreEcran[i].zoneGeoName, lignesEcran[i])],
            groupe: isGroupedMode,
            sansZone: hideLocationColumn,
            table: table,
            apresEcarts: [if (paires.isNotEmpty) sectionPairesBl(paires)],
          ));
          // 5.19.0 : remarques du pointage (lignes imprimées en écart et expliquées), dans l'ordre d'impression.
          final remarques = [
            for (final l in ordreRapport(lignesEcran))
              if (l.enEcart && explications[l.id] != null) (l, explications[l.id]!),
          ];
          if (remarques.isNotEmpty) content.add(sectionRemarquesBl(remarques, noms));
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
    MouvementsRapport mouvements = MouvementsRapport.aucun,
    Map<String, ExplicationEcart> explications = const {},
    List<BonLivraisonItem>? lignesBl,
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
      mouvements: mouvements,
      explications: explications,
      lignesBl: lignesBl,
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

    // Ordre de l'écran : mode groupé = emplacement puis nom (comme avant) ; sinon l'ordre reçu.
    String emplacementDe(ReceptionItem item) => item.emplacement.isEmpty ? "Sans Emplacement" : item.emplacement;
    final List<ReceptionItem> ordreEcran;
    if (isGroupedMode) {
      final groupedItems = groupBy(items, emplacementDe);
      final sortedKeys = groupedItems.keys.toList()..sort();
      ordreEcran = [
        for (final location in sortedKeys) ...(groupedItems[location]!..sort((a, b) => a.nomProduit.compareTo(b.nomProduit))),
      ];
    } else {
      ordreEcran = items;
    }
    final lignesEcran = lignesRapportReception(ordreEcran);
    final zoneVisible = !hideLocationColumn || (isGroupedMode && toutes.any((l) => l.partie == PartieRapport.ecarts));
    final fixes = _largeurCip + (zoneVisible ? _largeurZone : 0) + 3 * _largeurNombre;
    final doc = pw.Document(compress: compress, title: 'Rapport de contrôle de réception ${bon.ref}');

    pw.Table table(List<LigneRapportReception> lignes, {required bool sansZone}) {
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
            PdfStyle.legende(isGroupedMode ? _legendeOrdreGroupe : _legendeOrdre),
            pw.SizedBox(height: 4),
          ];

          content.addAll(_parties<LigneRapportReception>(
            lignes: [for (var i = 0; i < ordreEcran.length; i++) (emplacementDe(ordreEcran[i]), lignesEcran[i])],
            groupe: isGroupedMode,
            sansZone: hideLocationColumn,
            table: table,
          ));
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
