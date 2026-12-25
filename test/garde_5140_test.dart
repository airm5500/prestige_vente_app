// NON-RÉGRESSION (garde-fous) — Prestige Mobile V3 5.14.0 (retour du pharmacien du 18/12/2026 : « PDF généré pour
// les rapports de pointage : trop de couleurs, et pas très ergonomique ») :
//  - version 5.14.0+67 et note de version ; Prestige Pointage inchangée (1.5.3+13) ; demandes TestFlight non modifiées ;
//  - rapports Pointage BL, Contrôle de réception, Produits périmés : style commun lib/services/pdf_style.dart, noir et
//    gris seulement, 9 pt, pied « Page x / y », impression toujours par Printing.layoutPdf ;
//  - écrans appelants : officine / utilisateur dans l'en-tête, signature de l'impression remplaçable inchangée ;
//  - rien n'est journalisé ; aucune demande serveur.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _lire(String p) => File(p).readAsStringSync();

void main() {
  test('version 5.14.0+67 puis 5.15.0+68 puis 5.15.1+69 puis 5.16.0+70 puis 5.17.0+71 puis 5.18.0+72 puis 5.19.0+73 puis 5.20.0+74 puis 5.21.0+75 puis 5.22.0+76 puis 5.23.0+77 puis 5.24.0+78 puis 5.25.0+79 puis 5.26.0+80 puis 5.27.0+81 puis 5.28.0+82 (pubspec.yaml) ; note ; Prestige Pointage 1.5.3+13 ; demandes TestFlight inchangées', () {
    expect(RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1), '5.28.0+82');
    expect(File('docs/NOTE_VERSION_5.14.0.md').existsSync(), isTrue);
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('**5.14.0+67**'));
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('Avant : **5.13.0+66**'));
    final p = _lire('android/app/prestigepointage-version.properties');
    expect(RegExp(r'^nomVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '1.5.3');
    expect(RegExp(r'^codeVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '13');
    expect(_lire('ios/DEMANDE_TESTFLIGHT_MOBILE').split('\n').first.trim(), '5.8.1+61');
  });

  test('rapports de pointage : style commun, noir et gris seulement, 9 pt, pied « Page x / y »', () {
    final style = _lire('lib/services/pdf_style.dart');
    final service = _lire('lib/services/pdf_service.dart');
    final coloree = RegExp(r'PdfColors\.(?!black\b|white\b|grey\d*\b)\w+');
    expect(coloree.hasMatch(style), isFalse, reason: coloree.firstMatch(style)?.group(0));
    expect(coloree.hasMatch(service), isFalse, reason: coloree.firstMatch(service)?.group(0));
    expect(style, contains('static const double corps = 9;'));
    expect(style, contains('static const double petit = 8;'));
    expect(style, contains("'Édité le \${dateEdition(edition)} · Page \${context.pageNumber} / \${context.pagesCount}'"));
    expect(style, contains('headerDecoration: const pw.BoxDecoration(color: fondEnTete),'));
    // Trois rapports construits avec le style commun, imprimés par le même service qu'avant.
    expect(RegExp(r'pageTheme: PdfStyle\.theme\(').allMatches(service), hasLength(3));
    expect(RegExp(r'footer: \(context\) => PdfStyle\.piedDePage\(').allMatches(service), hasLength(3));
    expect(service, contains('await Printing.layoutPdf(onLayout: (PdfPageFormat format) async => octets, name: nomFichier);'));
    expect(service, isNot(contains('fontSize: 7')));
    // Calculs inchangés (mêmes formules qu'en 5.13.0).
    expect(service, contains("final refStock = comparisonMode == 'machine' ? item.stockFinal : item.stockFinalTheorique;"));
    expect(service, contains('entree: item.qteRecue + item.freeQty,'));
    expect(service, contains('ecart: controlee ? checkedQty - refStock : null,'));
    expect(service, contains('final controlee = checkedQty > 0;'));
    expect(service, contains('ecart: controlee ? checkedQty - item.qteRecue : null,'));
    for (final f in ['lib/services/pdf_style.dart', 'lib/services/pdf_service.dart']) {
      expect(_lire(f), isNot(matches(RegExp(r'journal\w*\(|debugPrint\(|print\('))), reason: f);
    }
  });

  test('écrans appelants : officine et utilisateur transmis, impression remplaçable inchangée', () {
    expect(_lire('lib/screens/bl_control/bl_report_screen.dart'), contains('final session = infosSessionPdf(context);'));
    expect(_lire('lib/screens/perimes/tabs/recherche_perimes_tab.dart'), contains('final session = infosSessionPdf(context);'));
    final rec = _lire('lib/screens/reception_control/reception_report_screen.dart');
    expect(rec, contains('typedef ReceptionReportPrinter = Future<void> Function({\n  required ReceptionBon bon,'));
    expect(rec, contains('final printer = widget.printer ??'));
    expect(rec, contains('utilisateur: session.utilisateur'));
  });

  test('aucune demande serveur ; note de la 5.13.0 intacte', () {
    expect(_lire('docs/NOTE_VERSION_5.14.0.md'), contains('Aucune demande au serveur.'));
    expect(_lire('docs/NOTE_VERSION_5.13.0.md'), contains('Demande au serveur : 86'));
  });
}
