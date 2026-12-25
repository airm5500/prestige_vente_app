// NON-RÉGRESSION (garde-fous) — Prestige Mobile V3 5.15.1 (défaut signalé par le pharmacien) :
//  - PDF de pointage (Pointage BL, Contrôle de réception) : chaque intertitre (partie, emplacement) forme un bloc avec
//    son tableau (PdfStyle.blocTableau / BlocTableauPdf), jamais seul en bas de page ; au moins 2 lignes avec la tête ;
//  - ordre et contenu des parties inchangés (5.15.0) ; périmés inchangés ; noir et gris seulement ;
//  - version 5.15.1+69 et note ; Prestige Pointage inchangée (1.5.3+13) ; demandes TestFlight non modifiées ;
//  - rien n'est journalisé ; aucune demande serveur ; anciennes notes intactes.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _lire(String p) => File(p).readAsStringSync();

void main() {
  test('version 5.15.1+69 puis 5.16.0+70 puis 5.17.0+71 puis 5.18.0+72 puis 5.19.0+73 puis 5.20.0+74 puis 5.21.0+75 puis 5.22.0+76 puis 5.23.0+77 puis 5.24.0+78 puis 5.25.0+79 puis 5.26.0+80 puis 5.27.0+81 puis 5.28.0+82 (pubspec.yaml) ; note ; Prestige Pointage 1.5.3+13 ; demandes TestFlight inchangées', () {
    expect(RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1), '5.28.0+82');
    expect(File('docs/NOTE_VERSION_5.15.1.md').existsSync(), isTrue);
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('**5.15.1+69**'));
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('Avant : **5.15.0+68**'));
    final p = _lire('android/app/prestigepointage-version.properties');
    expect(RegExp(r'^nomVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '1.5.3');
    expect(RegExp(r'^codeVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '13');
    expect(_lire('ios/DEMANDE_TESTFLIGHT_MOBILE').split('\n').first.trim(), '5.8.1+61');
  });

  test('PDF : intertitres en bloc avec leur tableau (BL et réception), 2 lignes minimum, ordre 5.15.0 gardé', () {
    final service = _lire('lib/services/pdf_service.dart');
    final style = _lire('lib/services/pdf_style.dart');
    // Plus aucun intertitre ni tableau ajouté seul : tout passe par PdfStyle.blocTableau.
    final parties = service.substring(service.indexOf('static List<pw.Widget> _parties<'), service.indexOf('static const String _legendeOrdre'));
    expect(RegExp(r'PdfStyle\.blocTableau\(').allMatches(parties), hasLength(2));
    expect(parties, isNot(contains('widgets.add(PdfStyle.intertitrePartie')));
    expect(parties, isNot(contains('..add(PdfStyle.sousIntertitre')));
    expect(parties, contains('if (premier) intertitre,'));
    expect(RegExp(r'content\.addAll\(_parties<').allMatches(service), hasLength(2));
    // Répartition 5.15.0 inchangée.
    expect(service, contains('for (final p in PartieRapport.values) p: [for (final l in lignes) if (ligne(l).partie == p) l],'));
    // Bloc : premier morceau refusé s'il ne tient pas assez de lignes, garde-fou de page neuve, état repris.
    expect(style, contains('class BlocTableauPdf extends pw.Widget with pw.SpanningWidget {'));
    expect(style, contains('int lignesMini = 2'));
    expect(style, contains('_etat.refuse = premierMorceau && !_etat.apresRefus && posees < mini;'));
    expect(style, contains('_etat.table.lastLine = 0;'));
    // Périmés : un seul tableau, pas de parties ni de bloc.
    final perimes = service.substring(service.indexOf('Future<Uint8List> construireRapportPerimes('));
    expect(perimes, isNot(contains('_parties')));
    expect(perimes, isNot(contains('blocTableau')));
    // Noir et gris seulement ; rien de journalisé.
    final coloree = RegExp(r'PdfColors\.(?!black\b|white\b|grey\d*\b)\w+');
    expect(coloree.hasMatch(style), isFalse);
    expect(coloree.hasMatch(service), isFalse);
    for (final f in ['lib/services/pdf_style.dart', 'lib/services/pdf_service.dart']) {
      expect(_lire(f), isNot(matches(RegExp(r'journal\w*\(|debugPrint\(|print\('))), reason: f);
    }
  });

  test('aucune demande serveur ; notes 5.15.0 et 5.14.0 intactes', () {
    expect(_lire('docs/NOTE_VERSION_5.15.1.md'), contains('Aucune demande au serveur.'));
    expect(_lire('docs/NOTE_VERSION_5.15.0.md'), contains('Aucune demande au serveur.'));
    expect(_lire('docs/NOTE_VERSION_5.15.0.md'), startsWith('# Prestige Mobile V3 5.15.0+68'));
    expect(_lire('docs/NOTE_VERSION_5.14.0.md'), contains('Aucune demande au serveur.'));
  });
}
