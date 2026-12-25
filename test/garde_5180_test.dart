// NON-RÉGRESSION (garde-fous) — Prestige Mobile V3 5.18.0 : quantités vendue et entrée dans le PDF du pointage BL :
//  - version 5.18.0+72 et note ; Prestige Pointage inchangée (1.5.3+13), sans rapport de pointage BL ; demandes
//    TestFlight non modifiées ; aucune nouvelle dépendance ; anciennes notes intactes ;
//  - écran du rapport relié à la relecture avant l'édition (mouvementsPourRapport, jamais bloquante) ;
//  - PDF : colonnes conditionnelles, noir et gris (aucune couleur des indicateurs de l'écran), textes de référence ;
//  - contrôle réserve : pas de rapport PDF (rien à y ajouter) ;
//  - sécurité : rien de journalisé dans le rapport ni la relecture.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _lire(String p) => File(p).readAsStringSync();

void main() {
  test('version 5.18.0+72 puis 5.19.0+73 puis 5.20.0+74 puis 5.21.0+75 puis 5.22.0+76 puis 5.23.0+77 puis 5.24.0+78 puis 5.25.0+79 puis 5.26.0+80 puis 5.27.0+81 puis 5.28.0+82 (pubspec.yaml) ; note ; Prestige Pointage 1.5.3+13 ; demandes TestFlight inchangées', () {
    expect(RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1), '5.28.0+82');
    expect(_lire('docs/NOTE_VERSION_5.18.0.md'), startsWith('# Prestige Mobile V3 5.18.0+72'));
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('**5.18.0+72**'));
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('Avant : **5.17.0+71**'));
    final p = _lire('android/app/prestigepointage-version.properties');
    expect(RegExp(r'^nomVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '1.5.3');
    expect(RegExp(r'^codeVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '13');
    expect(_lire('ios/DEMANDE_TESTFLIGHT_MOBILE').split('\n').first.trim(), '5.8.1+61');
  });

  test('Prestige Pointage n\'ouvre ni le rapport de pointage BL ni le PDF (pas de nouvelle version pour elle)', () {
    for (final f in [File('lib/main_pointage.dart'), ...Directory('lib/prestigepointage').listSync(recursive: true).whereType<File>()]) {
      if (!f.path.endsWith('.dart')) continue;
      expect(f.readAsStringSync(), isNot(matches(RegExp(r'BlReportScreen|PdfService|generateAndPrintBlReport|mouvementsPourRapport'))),
          reason: f.path);
    }
  });

  test('rapport : relecture avant l\'édition, quantités remises au PDF, échec non bloquant', () {
    final e = _lire('lib/screens/bl_control/bl_report_screen.dart');
    expect(e, contains('final mouvements = await provider.mouvementsPourRapport(comparaison: settings.blStockComparisonMode);'));
    expect(e, contains('mouvements: mouvements,'));
    final p = _lire('lib/providers/bl_control_provider.dart');
    expect(p, contains('Future<MouvementsRapport> mouvementsPourRapport({required String comparaison}) async {'));
    expect(p, contains('return lu ? MouvementsRapport.lus(_mouvements) : MouvementsRapport.lectureImpossible;'));
    expect(p, contains('Future<bool> chargerMouvements({required String comparaison, String? detailId}) async {'));
    // Écran du pointage : relectures de la 5.10.0 inchangées.
    final d = _lire('lib/screens/bl_control/bl_detail_screen.dart');
    expect(d, contains('_provider.chargerMouvements(comparaison: _settings.blStockComparisonMode);'));
    // 5.19.0 : pastilles sous la quantité (mêmes valeurs, même capacité).
    expect(d, contains('final m = ControleBlServeur.instance.mouvementsPointage ? provider.mouvement(item.id) : null;'));
  });

  test('PDF : colonnes conditionnelles, noir et gris, réception et périmés sans les colonnes', () {
    final s = _lire('lib/services/pdf_service.dart');
    expect(s, contains('final avecMouvements = mouvements.lignes != null && toutes.any((l) => l.aMouvement);'));
    expect(s, contains("if (avecMouvements) ...['Vendu', 'Entré'],"));
    expect(s, contains('TextesMouvements.referencePdf(comparisonMode)'));
    expect(s, contains('TextesMouvements.indisponiblesPdf'));
    expect(s, isNot(contains('couleurVendu')));
    expect(s, isNot(contains('couleurEntre')));
    expect(s, isNot(matches(RegExp(r'PdfColors\.(red|green|blue|orange|amber|teal)'))));
    final reception = s.substring(s.indexOf('2. RAPPORT DE CONTRÔLE DE RÉCEPTION'));
    expect(reception, isNot(contains('Vendu')));
    final m = _lire('lib/reception/mouvements_pointage.dart');
    expect(m, contains("'Vendu / Entré : depuis la lecture du stock (stock machine)'"));
    expect(m, contains("'Vendu / Entré : depuis la création de la ligne (stock théorique)'"));
    expect(m, contains("static const String indisponiblesPdf = 'Quantités vendues/entrées indisponibles';"));
  });

  test('contrôle réserve : aucun rapport PDF (les quantités restent à l\'écran seulement)', () {
    for (final f in Directory('lib/reserve').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      expect(f.readAsStringSync(), isNot(matches(RegExp(r"package:pdf/|package:printing/|PdfService"))), reason: f.path);
    }
  });

  test('sécurité : rien de journalisé dans le rapport ni la relecture', () {
    for (final f in ['lib/screens/bl_control/bl_report_screen.dart', 'lib/reception/mouvements_pointage.dart']) {
      expect(_lire(f), isNot(matches(RegExp(r'journal\w*\(|debugPrint\(|print\(|\blog\('))), reason: f);
    }
    final p = _lire('lib/providers/bl_control_provider.dart');
    final relecture = p.substring(p.indexOf('Future<MouvementsRapport> mouvementsPourRapport'), p.indexOf('int? localQuantity'));
    expect(relecture, isNot(matches(RegExp(r'journal\w*\(|debugPrint\(|print\(|\blog\('))));
  });

  test('aucune nouvelle dépendance ; anciennes notes intactes', () {
    final deps = RegExp(r'^dependencies:\n([\s\S]*?)^dev_dependencies:', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1)!;
    final noms = RegExp(r'^  ([a-z_0-9]+):', multiLine: true).allMatches(deps).map((m) => m.group(1)).toList();
    final pos = File('lib/main_pos.dart').existsSync();
    expect(noms, hasLength(pos ? 33 : 32), reason: 'mêmes dépendances qu\'en 5.17.0 : $noms');
    expect(_lire('docs/NOTE_VERSION_5.17.0.md'), startsWith('# Prestige Mobile V3 5.17.0+71'));
    expect(_lire('docs/NOTE_VERSION_5.15.1.md'), startsWith('# Prestige Mobile V3 5.15.1+69'));
    expect(_lire('docs/NOTE_VERSION_5.10.0.md'), contains('81'));
  });
}
