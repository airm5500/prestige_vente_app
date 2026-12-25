// NON-RÉGRESSION (garde-fous) — Prestige Pointage 1.4.2 (décision du pharmacien du 02/12 : « cette application sera
// uniquement pour les employés et sur leur téléphone ») :
//  - version 1.4.2+8 ; Prestige Mobile V3 INCHANGÉE (5.7.1+59) : aucun code partagé modifié (la borne de Prestige
//    Mobile, lib/rh, reste telle quelle) ;
//  - plus de borne dans Prestige Pointage : ni terminal, ni assistant d'enrôlement, ni administration, ni menu
//    « Borne de l'officine (administrateur) » ; l'usage enregistré ne décide plus de l'écran d'ouverture ;
//  - migration d'une ancienne borne : identité effacée SEULEMENT quand la file est vide ; jamais de journal
//    (debugPrint) ni de journal du terminal enregistré pour ses envois ; secret lu seulement par la signature ;
//  - transmission : fusion des demandes 76 à 78 notée (0746ac5, ec0d613, b3e3fcf) ; fichier consolidé non modifié.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _lire(String p) => File(p).readAsStringSync();

void main() {
  test('versions : Prestige Pointage 1.4.2+8 puis 1.4.3+9 puis 1.5.0+10 puis 1.5.1+11 puis 1.5.2+12 puis 1.5.3+13 ; Prestige Mobile V3 5.7.1+59 puis 5.8.0+60 puis 5.8.0+60 (code partagé de 1.5.0) puis 5.8.1+61 puis 5.9.0+62 puis 5.10.0+63 puis 5.11.0+64 puis 5.12.0+65 puis 5.13.0+66 puis 5.14.0+67 puis 5.15.0+68 puis 5.15.1+69 puis 5.16.0+70 puis 5.17.0+71 puis 5.18.0+72 puis 5.19.0+73 puis 5.20.0+74 puis 5.21.0+75 puis 5.22.0+76 puis 5.23.0+77 puis 5.24.0+78 puis 5.25.0+79 puis 5.26.0+80 puis 5.27.0+81 puis 5.28.0+82 ; note de version', () {
    final p = _lire('android/app/prestigepointage-version.properties');
    expect(RegExp(r'^nomVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '1.5.3');
    expect(RegExp(r'^codeVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '13');
    expect(RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1), '5.28.0+82');
    expect(File('docs/prestigepointage/NOTE_VERSION_1.4.2.md').existsSync(), isTrue);
  });

  test('plus de borne dans Prestige Pointage : ni terminal, ni assistant, ni administration, ni menu', () {
    expect(File('lib/prestigepointage/enrolement_borne.dart').existsSync(), isFalse);
    expect(File('lib/prestigepointage/controleur_borne.dart').existsSync(), isFalse);
    final fichiers = [
      for (final f in Directory('lib/prestigepointage').listSync(recursive: true).whereType<File>())
        if (!f.path.endsWith('lanceur_pointage.dart')) f,
    ];
    for (final f in [...fichiers, File('lib/main_pointage.dart')]) {
      final s = f.readAsStringSync();
      for (final interdit in [
        'TerminalPointageScreen',
        'AssistantEnrolement',
        'EcranAdministrationBorne',
        'EnrolementBorne',
        "Key('pe_mode_borne')",
        'onModeBorne',
        'ModePointage.choisir',
        'ModePointage.usage',
        'rh/terminal_pointage_screen.dart',
        'rh/empreintes_screen.dart',
      ]) {
        expect(s.contains(interdit), isFalse, reason: '${f.path} : $interdit');
      }
    }
    final app = _lire('lib/prestigepointage/pointage_app.dart');
    expect(app, contains("AccueilEmploye(key: const Key('pe_accueil')"));
    expect(app, isNot(contains('ModePointage')), reason: 'l\'usage enregistré ne décide plus de l\'écran');
  });

  test('migration : identité effacée seulement file vide ; aucun journal ; secret jamais lu', () {
    final m = _lire('lib/prestigepointage/ancienne_borne.dart');
    expect(RegExp(r'coffre\.effacer\(\)').allMatches(m), hasLength(1));
    expect(m, contains('if (effacerIdentite) await coffre.effacer();'));
    expect(RegExp(r'_terminer\(effacerIdentite: true\)').allMatches(m), hasLength(1));
    final i = m.indexOf('_terminer(effacerIdentite: true)');
    expect(m.lastIndexOf('if (_enAttente == 0) {', i), greaterThan(0), reason: 'effacement derrière « file vide »');
    expect(m, contains('final JournalTerminal _journal = JournalTerminal();'), reason: 'journal en mémoire, jamais enregistré');
    expect(m, contains('journal: () => _journal'));
    expect(m, isNot(contains(RegExp(r'\b(debugPrint|print)\('))));
    expect(m, isNot(contains('.secret')));
  });

  test('code partagé inchangé : lanceur de Prestige Mobile, terminal de pointage de lib/rh', () {
    expect(_lire('lib/prestigepointage/lanceur_pointage.dart'), contains("static const paquet = 'com.dici.prestigepointage';"));
    final t = _lire('lib/rh/terminal_pointage_screen.dart');
    expect(t, contains('borneAuDemarrage'), reason: 'borne de Prestige Mobile gardée');
  });

  test('transmission : fusion des demandes 76 à 78 notée (0746ac5, ec0d613, b3e3fcf) ; fichier consolidé non touché', () {
    final t = _lire('docs/serveur/TRANSMISSION_SERVEUR_2026-10-15.md');
    for (final c in ['0746ac5', 'ec0d613', 'b3e3fcf']) {
      expect(t, contains(c));
    }
    expect(_lire('docs/serveur/DEMANDES_SERVEUR_CONSOLIDEES.md'), isNot(contains('b3e3fcf')));
  });
}
