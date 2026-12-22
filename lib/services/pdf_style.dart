// lib/services/pdf_style.dart
// 5.14.0 — Style commun des rapports PDF « de pointage » (Pointage BL, Contrôle de réception, Produits périmés).
//
// Retour du pharmacien : « PDF généré pour les rapports de pointage : trop de couleurs, et pas très ergonomique. »
//  - sobre et imprimable en noir et blanc : noir et niveaux de gris UNIQUEMENT (aucun bleu, aucun rouge) ; un écart
//    se lit par son signe (+3 / -5) et le gras, jamais par la couleur ;
//  - en-tête de document (titre, bloc « Informations »), bloc de synthèse, tableau 9 pt avec en-tête gris clair
//    répété sur chaque page, nombres alignés à droite, désignation qui passe à la ligne, pied « Page x / y » ;
//  - police standard Helvetica (Latin-1) : les caractères hors Latin-1 (apostrophe typographique, tirets, espace fine
//    du format monétaire…) sont remplacés par leur équivalent simple au lieu d'un carré vide.
// Ce module ne lit ni l'écran ni la session : uniquement la présentation (testable sans téléphone).
//
// 5.15.1 — Défaut signalé par le pharmacien : un intertitre (« Conformes (n) », « Emplacement : … · n lignes »…) pouvait
// rester seul en bas de page avec la ligne de titres du tableau, ses lignes partant sur la page suivante. Le paquet
// `pdf` découpe un pw.Table ligne par ligne et pose sa ligne de titres même quand aucune ligne de données ne tient
// après elle ; l'intertitre, widget séparé, ne sait rien du tableau qui le suit. BlocTableauPdf réunit le ou les
// intertitres et le tableau en un seul widget « à cheval sur plusieurs pages » : le premier morceau (intertitres +
// titres + au moins les [BlocTableauPdf.lignesMini] premières lignes) est inséparable ; s'il ne tient pas, rien n'est
// posé et tout le bloc passe à la page suivante. La suite du tableau se découpe comme avant (titres répétés).
import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Couple libellé / valeur du bloc « Informations » ou du bloc de synthèse.
typedef InfoPdf = (String libelle, String valeur);

class PdfStyle {
  PdfStyle._();

  // --- Couleurs : noir et gris neutres seulement (r = g = b). -------------------------------------------------------
  static const PdfColor encre = PdfColors.black;
  static const PdfColor texteSecondaire = PdfColors.grey700;
  static const PdfColor fondEnTete = PdfColors.grey200;
  static const PdfColor fondAlterne = PdfColors.grey100;
  static const PdfColor filet = PdfColors.grey500;
  static const PdfColor filetLeger = PdfColors.grey300;

  /// Toutes les couleurs employées par les rapports de pointage (garde-fou des tests : saturation nulle).
  static const List<PdfColor> palette = [encre, texteSecondaire, fondEnTete, fondAlterne, filet, filetLeger];

  // --- Tailles (pt). ----------------------------------------------------------------------------------------------
  static const double titre = 16;
  static const double corps = 9; // corps du tableau et des informations : 9 pt minimum
  static const double petit = 8; // libellés secondaires, légende, pied de page : jamais moins de 8 pt
  static const double valeurSynthese = 13;

  /// Marges A4 : ~11 mm sur les côtés, ~10 mm en haut et en bas.
  static const pw.EdgeInsets marges = pw.EdgeInsets.fromLTRB(32, 28, 32, 28);

  /// Largeur minimale laissée à la désignation avant de passer en paysage.
  static const double largeurMiniDesignation = 200;

  static final DateFormat _dateHeure = DateFormat("dd/MM/yyyy 'à' HH:mm");
  static final DateFormat _jourFichier = DateFormat('yyyyMMdd');

  static String dateEdition(DateTime d) => _dateHeure.format(d);

  /// Portrait si la désignation garde au moins [largeurMiniDesignation] pt une fois les colonnes fixes posées, sinon
  /// paysage (beaucoup de colonnes).
  static PdfPageFormat formatPour(double largeurColonnesFixes) {
    final utile = PdfPageFormat.a4.width - marges.horizontal;
    return utile - largeurColonnesFixes >= largeurMiniDesignation ? PdfPageFormat.a4 : PdfPageFormat.a4.landscape;
  }

  /// Nombre signé : « +3 », « -5 », « 0 » (le signe porte le sens de l'écart, pas la couleur).
  static String signe(int v) => v > 0 ? '+$v' : '$v';

  /// Texte affichable avec la police standard (Latin-1) : équivalents simples des caractères courants, « ? » sinon.
  static String imprimable(String s) {
    if (s.isEmpty) return s;
    final b = StringBuffer();
    for (final r in s.runes) {
      if (r <= 0xff) {
        b.writeCharCode(r);
        continue;
      }
      b.write(switch (r) {
        0x2018 || 0x2019 || 0x201A || 0x2032 => "'",
        0x201C || 0x201D || 0x201E || 0x2033 => '"',
        0x2010 || 0x2011 || 0x2012 || 0x2013 || 0x2014 || 0x2015 || 0x2212 => '-',
        0x2026 => '...',
        0x2022 || 0x2027 => '·',
        0x2192 => '->',
        0x2190 => '<-',
        0x2194 => '<->',
        0x202F || 0x2007 || 0x2009 || 0x200A || 0x2002 || 0x2003 => ' ',
        0x200B || 0x200C || 0x200D || 0xFEFF => '',
        0x0152 => 'OE',
        0x0153 => 'oe',
        0x20AC => 'EUR',
        _ => '?',
      });
    }
    return b.toString();
  }

  /// Nom de fichier lisible, sans donnée de client : « Pointage_BL_<n°>_<aaaammjj>.pdf ».
  static String nomFichier(String prefixe, DateTime edition, {String? reference}) {
    final ref = (reference ?? '').replaceAll(RegExp(r'[^A-Za-z0-9-]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
    return '${prefixe}_${ref.isEmpty ? '' : '${ref}_'}${_jourFichier.format(edition)}.pdf';
  }

  static pw.TextStyle style({double taille = corps, bool gras = false, PdfColor couleur = encre}) =>
      pw.TextStyle(fontSize: taille, fontWeight: gras ? pw.FontWeight.bold : pw.FontWeight.normal, color: couleur);

  /// Thème de page commun : A4 (ou paysage), marges, police 9 pt noire par défaut.
  static pw.PageTheme theme(PdfPageFormat format) => pw.PageTheme(
        pageFormat: format,
        margin: marges,
        theme: pw.ThemeData.withFont().copyWith(defaultTextStyle: style()),
      );

  /// Titre du document, filet noir dessous.
  static pw.Widget titreDocument(String texte) => pw.Container(
        width: double.infinity,
        padding: const pw.EdgeInsets.only(bottom: 4),
        decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: encre, width: 1))),
        child: pw.Text(imprimable(texte), style: style(taille: titre, gras: true)),
      );

  /// Bloc « Informations » : libellé gris, valeur noire, deux couples par ligne. Les valeurs vides sont omises.
  static pw.Widget blocInformations(List<InfoPdf> infos) {
    final utiles = infos.where((i) => i.$2.trim().isNotEmpty).toList();
    final lignes = <pw.TableRow>[];
    for (var i = 0; i < utiles.length; i += 2) {
      final cellules = <pw.Widget>[];
      for (final info in [utiles[i], if (i + 1 < utiles.length) utiles[i + 1]]) {
        cellules
          ..add(pw.Padding(
              padding: const pw.EdgeInsets.only(top: 1.5, bottom: 1.5, right: 6),
              child: pw.Text(imprimable(info.$1), style: style(couleur: texteSecondaire))))
          ..add(pw.Padding(
              padding: const pw.EdgeInsets.only(top: 1.5, bottom: 1.5, right: 8),
              child: pw.Text(imprimable(info.$2), style: style(gras: true))));
      }
      while (cellules.length < 4) {
        cellules.add(pw.SizedBox());
      }
      lignes.add(pw.TableRow(children: cellules));
    }
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.fromLTRB(8, 5, 8, 5),
      decoration: pw.BoxDecoration(border: pw.Border.all(color: filet, width: 0.5)),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text('Informations', style: style(taille: petit, gras: true, couleur: texteSecondaire)),
        pw.SizedBox(height: 3),
        pw.Table(
          columnWidths: const {
            0: pw.IntrinsicColumnWidth(),
            1: pw.FlexColumnWidth(1),
            2: pw.IntrinsicColumnWidth(),
            3: pw.FlexColumnWidth(1),
          },
          children: lignes,
        ),
      ]),
    );
  }

  /// Bloc de synthèse : une ou plusieurs rangées de cases « valeur en gras / libellé ».
  static pw.Widget blocSynthese(List<List<InfoPdf>> rangees) => pw.Column(children: [
        for (var r = 0; r < rangees.length; r++)
          pw.Padding(
            padding: pw.EdgeInsets.only(top: r == 0 ? 0 : 4),
            child: pw.Row(children: [
              for (var i = 0; i < rangees[r].length; i++) ...[
                if (i > 0) pw.SizedBox(width: 4),
                pw.Expanded(
                  child: pw.Container(
                    padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                    decoration: pw.BoxDecoration(border: pw.Border.all(color: filet, width: 0.5)),
                    child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                      pw.Text(imprimable(rangees[r][i].$2), style: style(taille: valeurSynthese, gras: true)),
                      pw.Text(imprimable(rangees[r][i].$1), style: style(taille: petit, couleur: texteSecondaire)),
                    ]),
                  ),
                ),
              ],
            ]),
          ),
      ]);

  /// Légende sous la synthèse (8 pt, gris foncé).
  static pw.Widget legende(String texte) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 4),
        child: pw.Text(imprimable(texte), style: style(taille: petit, couleur: texteSecondaire)),
      );

  /// 5.15.0 — Intertitre d'une partie du rapport (« Écarts (13) », « Conformes (27) », « Non contrôlées (20) ») :
  /// noir, gras, filet fin dessous ; aucune couleur.
  static pw.Widget intertitrePartie(String texte) => pw.Container(
        width: double.infinity,
        margin: const pw.EdgeInsets.only(top: 12, bottom: 3),
        padding: const pw.EdgeInsets.only(bottom: 2),
        decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: filet, width: 0.5))),
        child: pw.Text(imprimable(texte), style: style(taille: 11, gras: true)),
      );

  /// 5.15.0 — Sous-intertitre (emplacement à l'intérieur d'une partie) : 9 pt gras, gris foncé.
  static pw.Widget sousIntertitre(String texte) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 6, bottom: 2),
        child: pw.Text(imprimable(texte), style: style(gras: true, couleur: texteSecondaire)),
      );

  /// Rappel en haut des pages 2 et suivantes (la page 1 porte déjà le titre complet).
  static pw.Widget enTetePage(pw.Context context, String rappel) {
    if (context.pageNumber == 1) return pw.SizedBox();
    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 6),
      padding: const pw.EdgeInsets.only(bottom: 2),
      decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: filet, width: 0.5))),
      child: pw.Text(imprimable(rappel), style: style(taille: petit, couleur: texteSecondaire)),
    );
  }

  /// Pied de chaque page : rappel du document à gauche, « Édité le … · Page x / y » à droite.
  static pw.Widget piedDePage(pw.Context context, String rappel, DateTime edition) => pw.Container(
        margin: const pw.EdgeInsets.only(top: 6),
        padding: const pw.EdgeInsets.only(top: 3),
        decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: filet, width: 0.5))),
        child: pw.Row(children: [
          pw.Expanded(child: pw.Text(imprimable(rappel), style: style(taille: petit, couleur: texteSecondaire))),
          pw.Text('Édité le ${dateEdition(edition)} · Page ${context.pageNumber} / ${context.pagesCount}',
              style: style(taille: petit, couleur: texteSecondaire)),
        ]),
      );

  /// Tableau du rapport : en-tête gris clair texte noir gras (répété sur chaque page), filets fins, lignes alternées
  /// très légères, nombres alignés à droite ([numeriques]), lignes de [enGras] en gras (écarts).
  /// 5.18.0 : [espaceH] = marge intérieure gauche / droite des cellules (5 pt ; 4 pt pour le pointage BL avec les
  /// colonnes « Vendu » / « Entré », qui tient ainsi en portrait quand il y tenait avant).
  static pw.Table tableau({
    required List<String> entetes,
    required Map<int, pw.TableColumnWidth> largeurs,
    required Set<int> numeriques,
    required List<List<String>> lignes,
    Set<int> enGras = const {},
    double espaceH = 5,
    Map<int, pw.Widget Function()> dessins = const {},
  }) {
    final alignements = {for (var c = 0; c < entetes.length; c++) c: numeriques.contains(c) ? pw.Alignment.centerRight : pw.Alignment.centerLeft};
    final normal = style();
    final gras = style(gras: true);
    return pw.TableHelper.fromTextArray(
      headers: entetes.map(imprimable).toList(),
      // 5.19.0 : [dessins] : colonne dont chaque cellule est un dessin (flèche des paires d'écarts) au lieu d'un texte.
      data: [
        for (final l in lignes)
          [for (var c = 0; c < l.length; c++) dessins[c] != null ? dessins[c]!() : imprimable(l[c])],
      ],
      columnWidths: largeurs,
      border: const pw.TableBorder(
        top: pw.BorderSide(color: encre, width: 0.8),
        bottom: pw.BorderSide(color: encre, width: 0.8),
        horizontalInside: pw.BorderSide(color: filetLeger, width: 0.4),
      ),
      headerStyle: style(gras: true),
      headerDecoration: const pw.BoxDecoration(color: fondEnTete),
      headerAlignments: alignements,
      cellAlignments: alignements,
      cellAlignment: pw.Alignment.centerLeft,
      headerPadding: pw.EdgeInsets.symmetric(vertical: 4, horizontal: espaceH),
      cellPadding: pw.EdgeInsets.symmetric(vertical: 3, horizontal: espaceH),
      cellStyle: normal,
      oddRowDecoration: const pw.BoxDecoration(color: fondAlterne),
      // rowNum compte la ligne d'en-tête : la 1re ligne de données vaut 1.
      textStyleBuilder: (col, cell, rowNum) => enGras.contains(rowNum - 1) ? gras : normal,
    );
  }

  /// 5.15.1 — [intertitres] (partie, emplacement) + [tableau], jamais séparés de la ligne de titres et des premières
  /// lignes de données : voir [BlocTableauPdf].
  static pw.Widget blocTableau({required List<pw.Widget> intertitres, required pw.Table tableau, int lignesMini = 2}) =>
      BlocTableauPdf(
        tete: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: intertitres),
        tableau: tableau,
        lignesMini: lignesMini,
      );
}

/// 5.15.1 — État d'un [BlocTableauPdf] d'une page à l'autre : position dans le tableau (lignes déjà posées) et refus
/// du morceau courant (bloc de tête renvoyé à la page suivante).
class _EtatBloc extends pw.WidgetContext {
  _EtatBloc(this.table);

  /// État du tableau intérieur (même objet que celui du tableau : le modifier modifie le tableau).
  final pw.TableContext table;

  /// Le morceau mis en page n'a rien posé : intertitres, titres et premières lignes partent à la page suivante.
  bool refuse = false;

  /// Le morceau précédent a été refusé : ce morceau commence une page neuve, il est posé quoi qu'il arrive (garde-fou
  /// contre une boucle si un bloc de tête dépassait une page entière).
  bool apresRefus = false;

  /// Les intertitres ont déjà été posés (morceaux suivants : le tableau seul).
  bool teteFaite = false;

  @override
  void apply(_EtatBloc other) {
    table.apply(other.table);
    refuse = other.refuse;
    apresRefus = other.apresRefus;
    teteFaite = other.teteFaite;
  }

  @override
  pw.WidgetContext clone() => _EtatBloc(pw.TableContext()..apply(table))
    ..refuse = refuse
    ..apresRefus = apresRefus
    ..teteFaite = teteFaite;
}

/// Tableau du paquet `pdf` dont l'état de découpage est accessible au bloc (mêmes lignes, mêmes réglages).
class _TableDuBloc extends pw.Table {
  _TableDuBloc(pw.Table t)
      : super(
          children: t.children,
          border: t.border,
          defaultVerticalAlignment: t.defaultVerticalAlignment,
          columnWidths: t.columnWidths,
          defaultColumnWidth: t.defaultColumnWidth,
          tableWidth: t.tableWidth,
        );

  pw.TableContext get etat => saveContext() as pw.TableContext;

  void reprendre(pw.TableContext etat) => restoreContext(etat);
}

/// 5.15.1 — Intertitre(s) + tableau inséparables de leurs premières lignes.
///
/// Dans un pw.MultiPage, ce widget se découpe comme un pw.Table (il en contient un) :
///  - premier morceau : [tete] (intertitres), puis la ligne de titres et autant de lignes que la place le permet ; s'il
///    tient moins de min([lignesMini], nombre de lignes) lignes de données, le morceau est REFUSÉ : rien n'est posé
///    (hauteur nulle), le MultiPage ouvre une nouvelle page et le bloc entier y recommence ;
///  - morceaux suivants : le tableau seul, titres répétés en haut de page (comportement du paquet `pdf`).
/// Chaque ligne de données est posée une seule fois, dans l'ordre. Les hauteurs sont mesurées par la mise en page
/// réelle (désignations sur plusieurs lignes comprises) : aucun calcul approché.
class BlocTableauPdf extends pw.Widget with pw.SpanningWidget {
  BlocTableauPdf({required this.tete, required pw.Table tableau, this.lignesMini = 2}) : _table = _TableDuBloc(tableau) {
    _etat = _EtatBloc(_table.etat);
  }

  /// Intertitres posés au-dessus du premier morceau du tableau.
  final pw.Widget tete;

  /// Nombre de lignes de données qui accompagnent toujours la tête (moins si le tableau en a moins).
  final int lignesMini;

  final _TableDuBloc _table;
  late final _EtatBloc _etat;
  double _hauteurTete = 0;

  int get _lignesTitres => _table.children.takeWhile((r) => r.repeat).length;
  int get _lignesDonnees => _table.children.length - _lignesTitres;

  @override
  bool get canSpan => true;

  @override
  bool get hasMoreWidgets => _table.hasMoreWidgets;

  @override
  pw.WidgetContext saveContext() => _etat;

  @override
  void restoreContext(pw.WidgetContext context) {
    // Page suivante : le refus du morceau précédent devient « apresRefus », puis le tableau reprend où il s'était arrêté
    // (aucune ligne posée si le morceau a été refusé).
    final precedent = context as _EtatBloc;
    final refuse = precedent.refuse;
    _table.reprendre(precedent.table);
    _etat
      ..apresRefus = refuse
      ..teteFaite = !refuse
      ..refuse = false;
  }

  @override
  void layout(pw.Context context, pw.BoxConstraints constraints, {bool parentUsesSize = false}) {
    final premierMorceau = !_etat.teteFaite;
    _hauteurTete = 0;
    if (premierMorceau) {
      tete.layout(context, pw.BoxConstraints(maxWidth: constraints.maxWidth), parentUsesSize: false);
      _hauteurTete = tete.box!.height;
    }
    final reste = constraints.hasBoundedHeight ? math.max(0.0, constraints.maxHeight - _hauteurTete) : double.infinity;
    _table.layout(context, constraints.copyWith(maxHeight: reste), parentUsesSize: false);

    final posees = _etat.table.lastLine - _lignesTitres;
    final mini = math.min(lignesMini, _lignesDonnees);
    _etat.refuse = premierMorceau && !_etat.apresRefus && posees < mini;
    if (_etat.refuse) {
      _etat.table.lastLine = 0; // rien de posé : le tableau recommencera à sa première ligne
      _hauteurTete = 0;
      box = PdfRect(0, 0, constraints.maxWidth, 0);
      return;
    }
    box = PdfRect(0, 0, math.max(_table.box!.width, premierMorceau ? tete.box!.width : 0), _table.box!.height + _hauteurTete);
  }

  @override
  void paint(pw.Context context) {
    super.paint(context);
    if (_etat.refuse) return;
    // Convention du paquet `pdf` : chaque widget se peint à la position de sa boîte ; tableau en bas, tête au-dessus.
    // Tête peinte d'abord : le texte du PDF garde l'ordre de lecture (intertitres, titres, lignes).
    final b = box!;
    if (_hauteurTete > 0) {
      tete.box = PdfRect(b.x, b.y + _table.box!.height, tete.box!.width, tete.box!.height);
      tete.paint(context);
    }
    _table.box = PdfRect(b.x, b.y, _table.box!.width, _table.box!.height);
    _table.paint(context);
  }
}
