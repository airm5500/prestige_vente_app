// NON-RÉGRESSION (garde-fous) — Prestige Pointage 1.5.2 (Prestige Mobile V3 inchangée, 5.8.0+60) :
//  - versions 1.5.2+12 / 5.8.0+60 ; note de version ; demande d'envoi TestFlight (1re ligne = version, historique
//    gardé, ligne datée du 2026-12-05) ;
//  - badge : `format` reste la SEULE information qui décide de l'affichage (règle inchangée) ; `imprime` ne sert
//    qu'à la mention, vraie seulement si la clé est présente et vaut null ;
//  - mention exacte, sous le code, dans la branche du badge affiché (disparaît avec lui) ;
//  - aucun journal dans les fichiers modifiés ; contenu du badge jamais affiché en clair ni écrit.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _lire(String p) => File(p).readAsStringSync();

void main() {
  test('versions : Prestige Pointage 1.5.2+12 puis 1.5.3+13 ; Prestige Mobile V3 5.8.0+60 puis 5.8.1+61 puis 5.9.0+62 puis 5.10.0+63 puis 5.11.0+64 puis 5.12.0+65 puis 5.13.0+66 puis 5.14.0+67 puis 5.15.0+68 puis 5.15.1+69 puis 5.16.0+70 puis 5.17.0+71 puis 5.18.0+72 puis 5.19.0+73 puis 5.20.0+74 puis 5.21.0+75 puis 5.22.0+76 puis 5.23.0+77 puis 5.24.0+78 puis 5.25.0+79 puis 5.26.0+80 puis 5.27.0+81 puis 5.28.0+82 ; note ; demande TestFlight', () {
    final p = _lire('android/app/prestigepointage-version.properties');
    expect(RegExp(r'^nomVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '1.5.3');
    expect(RegExp(r'^codeVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '13');
    expect(RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1), '5.28.0+82');
    expect(File('docs/prestigepointage/NOTE_VERSION_1.5.2.md').existsSync(), isTrue);
    final demande = _lire('ios/DEMANDE_TESTFLIGHT_POINTAGE').split('\n');
    expect(demande.first.trim(), anyOf('1.5.2+12', '1.5.3+13'), reason: '1.5.3 : demande d\'envoi dans un commit séparé');
    final historique = demande.skip(1).join('\n');
    expect(historique, contains('# 2026-12-05 : 1.5.2+12'));
    expect(historique, contains('# 1.5.1+11'), reason: 'historique gardé');
    expect(historique, contains('# 1.5.0+10'), reason: 'historique gardé');
  });

  test('badge : `format` seul décide de l\'affichage ; `imprime` seulement pour la mention (clé présente et null)', () {
    final s = _lire('lib/prestigepointage/employe/session_employe.dart');
    expect(s, contains("final barres = '\${j['format'] ?? 'QR'}'.toUpperCase() == 'CODE_BARRES';"));
    expect(s, contains("barres ? 'CODE128' : 'QR'"));
    expect(s, contains("static bool pasEncoreImprimeDe(Map<String, dynamic> j) => j.containsKey('imprime') && j['imprime'] == null;"));
    expect(s, contains('pasEncoreImprime: BadgeAffiche.pasEncoreImprimeDe(j)'));
    expect(RegExp(r"j\['imprime'\]").allMatches(s), hasLength(1), reason: '`imprime` lu à un seul endroit');
    expect(s, contains("String toString() => 'BadgeAffiche(***)'"));
  });

  test('écran : mention exacte, sous le code, dans la branche du badge affiché', () {
    final e = _lire('lib/prestigepointage/employe/badge_employe_screen.dart');
    expect(e, contains("'Badge pas encore imprimé : la carte n\\'a pas encore été imprimée par l\\'administrateur. Ce code est valable dès maintenant.'"));
    final code = e.indexOf('child: _code(b, cote),');
    final mention = e.indexOf("key: const Key('pe_badge_pas_imprime')");
    expect(code, greaterThan(0));
    expect(mention, greaterThan(code), reason: 'sous le code');
    expect(mention, lessThan(e.indexOf("key: const Key('pe_badge_reste')")));
    expect(e, contains('if (b.pasEncoreImprime) ...['));
    expect(e, contains('Icons.info_outline'));
  });

  test('TestFlight : archive sans signature (aucun certificat créé sur la machine), signée à l\'export par Apple', () {
    final w = _lire('.github/workflows/testflight-pointage.yml');
    final a = w.substring(w.indexOf('      - name: Archive'), w.indexOf('      - name: Export de l\'IPA'));
    expect(a, contains('CODE_SIGNING_ALLOWED=NO'));
    expect(a, isNot(contains('-allowProvisioningUpdates')), reason: 'plus de certificat Apple Development par machine');
    final e = w.substring(w.indexOf('      - name: Export de l\'IPA'), w.indexOf('      - name: Envoi vers TestFlight'));
    expect(e, contains('-allowProvisioningUpdates'));
    expect(e, contains('plutil -insert signingStyle -string automatic'));
  });

  test('aucun journal dans les fichiers de 1.5.2', () {
    for (final f in [
      'lib/prestigepointage/employe/session_employe.dart',
      'lib/prestigepointage/employe/badge_employe_screen.dart',
    ]) {
      expect(_lire(f), isNot(contains(RegExp(r'\b(debugPrint|print|developer\.log)\('))), reason: f);
    }
  });
}
