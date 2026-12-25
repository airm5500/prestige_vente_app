// NON-RÉGRESSION (garde-fous) — Prestige Mobile V3 5.15.0 (demandes du pharmacien) :
//  - « Mets les écarts en premier dans le PDF » : rapports Pointage BL et Contrôle de réception en trois parties
//    (écarts, conformes, non contrôlées), répartition stable (ordre de l'écran gardé), mêmes calculs qu'en 5.14.0 ;
//    rapport des périmés inchangé ; noir et gris seulement ;
//  - « À l'ouverture d'un BL, qu'il soit groupé par défaut » : BlDetailScreen démarre en « Tous (Groupés) », sans
//    préférence enregistrée ; Contrôle Réception déjà groupé ;
//  - version 5.15.0+68 et note ; Prestige Pointage inchangée (1.5.3+13) ; demandes TestFlight non modifiées ;
//  - rien n'est journalisé ; aucune demande serveur ; anciennes notes intactes.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _lire(String p) => File(p).readAsStringSync();

void main() {
  test('version 5.15.0+68 puis 5.15.1+69 puis 5.16.0+70 puis 5.17.0+71 puis 5.18.0+72 puis 5.19.0+73 puis 5.20.0+74 puis 5.21.0+75 puis 5.22.0+76 puis 5.23.0+77 puis 5.24.0+78 puis 5.25.0+79 puis 5.26.0+80 puis 5.27.0+81 puis 5.28.0+82 (pubspec.yaml) ; note ; Prestige Pointage 1.5.3+13 ; demandes TestFlight inchangées', () {
    expect(RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1), '5.28.0+82');
    expect(File('docs/NOTE_VERSION_5.15.0.md').existsSync(), isTrue);
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('**5.15.0+68**'));
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('Avant : **5.14.0+67**'));
    final p = _lire('android/app/prestigepointage-version.properties');
    expect(RegExp(r'^nomVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '1.5.3');
    expect(RegExp(r'^codeVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '13');
    expect(_lire('ios/DEMANDE_TESTFLIGHT_MOBILE').split('\n').first.trim(), '5.8.1+61');
  });

  test('PDF : écarts en premier (BL et réception), répartition stable, calculs et périmés inchangés', () {
    final service = _lire('lib/services/pdf_service.dart');
    final style = _lire('lib/services/pdf_style.dart');
    expect(service, contains("ecarts('Écarts'),"));
    expect(service, contains("conformes('Conformes'),"));
    expect(service, contains("nonControlees('Non contrôlées');"));
    // Répartition stable : un filtre par partie sur la liste dans l'ordre de l'écran (aucun tri).
    expect(service, contains('for (final p in PartieRapport.values) p: [for (final l in lignes) if (ligne(l).partie == p) l],'));
    expect(RegExp(r'content\.addAll\(_parties<').allMatches(service), hasLength(2));
    // Calculs inchangés (mêmes formules qu'en 5.13.0 / 5.14.0).
    expect(service, contains("final refStock = comparisonMode == 'machine' ? item.stockFinal : item.stockFinalTheorique;"));
    expect(service, contains('entree: item.qteRecue + item.freeQty,'));
    expect(service, contains('ecart: controlee ? checkedQty - refStock : null,'));
    expect(service, contains('final controlee = checkedQty > 0;'));
    expect(service, contains('ecart: controlee ? checkedQty - item.qteRecue : null,'));
    // Périmés : un seul tableau, pas de parties.
    final perimes = service.substring(service.indexOf('Future<Uint8List> construireRapportPerimes('));
    expect(perimes, isNot(contains('_parties')));
    // Noir et gris seulement ; rien de journalisé.
    final coloree = RegExp(r'PdfColors\.(?!black\b|white\b|grey\d*\b)\w+');
    expect(coloree.hasMatch(style), isFalse);
    expect(coloree.hasMatch(service), isFalse);
    for (final f in ['lib/services/pdf_style.dart', 'lib/services/pdf_service.dart', 'lib/screens/bl_control/bl_detail_screen.dart']) {
      expect(_lire(f), isNot(matches(RegExp(r'journal\w*\(|debugPrint\(|print\('))), reason: f);
    }
  });

  test('Pointage BL ouvert en « Tous (Groupés) », sans préférence enregistrée ; Contrôle Réception déjà groupé', () {
    final bl = _lire('lib/screens/bl_control/bl_detail_screen.dart');
    expect(bl, contains('String? _selectedEmplacement = _groupAllKey; // Par défaut : Groupé'));
    expect(bl, contains('filterName = "Tous (Groupés)";'));
    expect(bl, isNot(contains('SharedPreferences')));
    expect(_lire('lib/screens/reception_control/reception_detail_screen.dart'),
        contains('String _selectedEmplacement = "__GROUP_ALL__"; // Par défaut : Groupé'));
    expect(_lire('lib/screens/reception_control/reception_report_screen.dart'),
        contains('String _selectedEmplacementFilter = "__GROUP_ALL__"; // Par défaut : Groupé'));
  });

  test('aucune demande serveur ; notes 5.13.0 et 5.14.0 intactes', () {
    expect(_lire('docs/NOTE_VERSION_5.15.0.md'), contains('Aucune demande au serveur.'));
    expect(_lire('docs/NOTE_VERSION_5.14.0.md'), contains('Aucune demande au serveur.'));
    expect(_lire('docs/NOTE_VERSION_5.14.0.md'), contains('Les lignes en écart ne sont **pas** remontées'));
    expect(_lire('docs/NOTE_VERSION_5.13.0.md'), contains('Demande au serveur : 86'));
  });
}
