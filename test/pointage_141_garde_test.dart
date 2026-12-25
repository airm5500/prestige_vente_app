// NON-RÉGRESSION (garde-fous) — Prestige Pointage 1.4.1 (serveur : demandes 76, 77 et 78 livrées, branche
// PRES-/demandes-76-77-pointage, acdf470, pas encore fusionnée dans integration) :
//  - version 1.4.1+7 ; Prestige Mobile V3 INCHANGÉE (5.7.1+59) : aucun code partagé modifié (lib/rh, lib/api,
//    Android) ;
//  - badge : lu UNE fois par geste de l'employé (aucune relecture par minuteur ni au retour au premier plan), refus
//    `message` lu en premier (contrat du serveur), jamais journalisé ni écrit ;
//  - un seul écran du badge à la fois (double appui) ;
//  - transmission : 76, 77, 78 livrées (acdf470) et 75 fusionnée notées ; DEMANDES_SERVEUR_CONSOLIDEES.md non modifié.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _lire(String p) => File(p).readAsStringSync();

void main() {
  // 1.4.2 : version suivante (1.4.2+8, pointage_142_garde) ; Prestige Mobile toujours inchangée.
  test('versions : Prestige Pointage 1.4.1+7 puis 1.4.2+8 puis 1.4.3+9 puis 1.5.0+10 puis 1.5.1+11 puis 1.5.2+12 puis 1.5.3+13 ; Prestige Mobile V3 5.7.1+59 puis 5.8.0+60 puis 5.8.0+60 (code partagé de 1.5.0) puis 5.8.1+61 puis 5.9.0+62 puis 5.10.0+63 puis 5.11.0+64 puis 5.12.0+65 puis 5.13.0+66 puis 5.14.0+67 puis 5.15.0+68 puis 5.15.1+69 puis 5.16.0+70 puis 5.17.0+71 puis 5.18.0+72 puis 5.19.0+73 puis 5.20.0+74 puis 5.21.0+75 puis 5.22.0+76 puis 5.23.0+77 puis 5.24.0+78 puis 5.25.0+79 puis 5.26.0+80 puis 5.27.0+81 puis 5.28.0+82', () {
    final p = _lire('android/app/prestigepointage-version.properties');
    expect(RegExp(r'^nomVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '1.5.3');
    expect(RegExp(r'^codeVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '13');
    expect(RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1), '5.28.0+82');
    expect(File('docs/prestigepointage/NOTE_VERSION_1.4.1.md').existsSync(), isTrue);
  });

  test('badge : une lecture par geste — jamais par minuteur ni au retour au premier plan', () {
    final b = _lire('lib/prestigepointage/employe/badge_employe_screen.dart');
    expect(RegExp(r'monBadge\(').allMatches(b), hasLength(1), reason: 'une seule lecture, dans _demander');
    final cycle = RegExp(r'void didChangeAppLifecycleState[\s\S]*?\n  }').firstMatch(b)!.group(0)!;
    expect(cycle, isNot(contains('_demander')));
    for (final m in RegExp(r'Timer\.periodic\([\s\S]*?\n    \}\);').allMatches(b)) {
      expect(m.group(0), isNot(contains('_demander')), reason: 'minuteur sans relecture');
    }
    expect(b, contains('onPressed: _attente > 0 ? null : _demander'));
    expect(b, isNot(contains(RegExp(r'\b(print|debugPrint|journal\w*)\('))));
  });

  test('refus du badge : clé `message` d\'abord (demande 77), « Trop d\'affichages » reconnu ; rien de journalisé', () {
    final s = _lire('lib/prestigepointage/employe/session_employe.dart');
    expect(s, contains("'\${j['message'] ?? j['msg'] ?? ''}'"));
    expect(s, contains('IssueBadgeType.tropDAffichages'));
    expect(s, isNot(contains(RegExp(r'\b(print|debugPrint)\('))));
  });

  test('un seul écran du badge à la fois ; historique : « hier » (demande 76), titre du jour gardé', () {
    final e = _lire('lib/prestigepointage/employe/pointage_employe_screen.dart');
    expect(e, contains('if (_badgeOuvert) return;'));
    expect(e, contains("'MES POINTAGES DU JOUR'"));
    expect(_lire('lib/prestigepointage/employe/session_employe.dart'), contains("return 'hier';"));
  });

  test('aucun code partagé modifié par 1.4.1 : MobileApi et PointageMobile lisent déjà date et motif (5.7.1)', () {
    expect(_lire('lib/rh/rh_models.dart'), contains("date: _s(j['date']).trim(), motif: _s(j['motif']).trim()"));
    expect(_lire('lib/rh/mobile_api.dart'), contains("if (motif != null && motif.trim().isNotEmpty) 'motif': motif.trim(),"));
  });

  test('transmission : 76, 77, 78 livrées (acdf470, non fusionnée) et 75 fusionnée ; fichier consolidé non touché', () {
    final t = _lire('docs/serveur/TRANSMISSION_SERVEUR_2026-10-15.md');
    expect(t, contains('acdf470'));
    expect(t, contains('PRES-/demandes-76-77-pointage'));
    expect(t, contains('a4793a7'));
    expect(_lire('docs/serveur/DEMANDES_SERVEUR_CONSOLIDEES.md'), isNot(contains('acdf470')));
  });
}
