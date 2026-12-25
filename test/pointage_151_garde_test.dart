// NON-RÉGRESSION (garde-fous) — Prestige Pointage 1.5.1 (Prestige Mobile V3 inchangée, 5.8.0+60) :
//  - versions 1.5.1+11 / 5.8.0+60 ; note de version ; demande d'envoi TestFlight (1re ligne = version, historique
//    gardé) ;
//  - « Nouvelle demande » toujours construit (jamais conditionné à la lecture) ; désactivé seulement pendant la
//    première lecture et si la route est absente ; phrase de la route absente ;
//  - badge : l'application suit toujours `format` du serveur (code-barres seulement sur CODE_BARRES ; elle n'invente
//    jamais de QR, impossible sans le secret du badge : demande serveur 79) ;
//  - TestFlight : image GitHub `macos-26` (le libellé `xcode-27` n'est servi par aucune machine), Xcode stable 27 ou plus (repli 26 avec avertissement), `xcodebuild -version`
//    affiché dans la compilation de contrôle et dans l'envoi ;
//  - aucun journal dans les fichiers modifiés.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _lire(String p) => File(p).readAsStringSync();

void main() {
  test('versions : Prestige Pointage 1.5.1+11 puis 1.5.2+12 puis 1.5.3+13 ; Prestige Mobile V3 5.8.0+60 puis 5.8.1+61 puis 5.9.0+62 puis 5.10.0+63 puis 5.11.0+64 puis 5.12.0+65 puis 5.13.0+66 puis 5.14.0+67 puis 5.15.0+68 puis 5.15.1+69 puis 5.16.0+70 puis 5.17.0+71 puis 5.18.0+72 puis 5.19.0+73 puis 5.20.0+74 puis 5.21.0+75 puis 5.22.0+76 puis 5.23.0+77 puis 5.24.0+78 puis 5.25.0+79 puis 5.26.0+80 puis 5.27.0+81 puis 5.28.0+82 ; note ; demande TestFlight', () {
    final p = _lire('android/app/prestigepointage-version.properties');
    expect(RegExp(r'^nomVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '1.5.3');
    expect(RegExp(r'^codeVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '13');
    expect(RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1), '5.28.0+82');
    expect(File('docs/prestigepointage/NOTE_VERSION_1.5.1.md').existsSync(), isTrue);
    final demande = _lire('ios/DEMANDE_TESTFLIGHT_POINTAGE').split('\n');
    expect(demande.first.trim(), anyOf('1.5.2+12', '1.5.3+13'), reason: '1.5.3 : demande d\'envoi dans un commit séparé');
    expect(demande.skip(1).join('\n'), contains('# 1.5.0+10'), reason: 'historique gardé');
    expect(demande.skip(1).join('\n'), contains('# 1.5.1+11'), reason: 'historique gardé (1.5.2)');
  });

  test('« Nouvelle demande » toujours construit ; désactivé seulement en lecture et route absente ; phrase claire', () {
    final e = _lire('lib/prestigepointage/employe/mes_demandes_screen.dart');
    expect(e, contains('bottomNavigationBar: SafeArea('), reason: 'plus de « peutDemander ? … : null »');
    expect(e, isNot(contains('bottomNavigationBar: peutDemander')));
    expect(e, contains('final peutDemander = i != null && !routeAbsente;'));
    expect(e, contains('onPressed: peutDemander ? _nouvelle : null,'));
    final i = e.indexOf("key: const Key('pd_route_absente')");
    expect(i, greaterThan(0));
    expect(i, lessThan(e.indexOf("key: const Key('pd_nouvelle')")), reason: 'phrase au-dessus du bouton');
    expect(_lire('lib/prestigepointage/employe/mes_demandes.dart'),
        contains("'Les demandes RH ne sont pas encore activées sur le serveur de l\\'officine (mise à jour du serveur nécessaire).'"));
  });

  test('badge : format du serveur suivi tel quel (code-barres seulement sur CODE_BARRES, QR par défaut)', () {
    final s = _lire('lib/prestigepointage/employe/session_employe.dart');
    expect(s, contains("final barres = '\${j['format'] ?? 'QR'}'.toUpperCase() == 'CODE_BARRES';"));
    expect(s, contains("barres ? 'CODE128' : 'QR'"));
  });

  test('TestFlight : image macos-26, Xcode stable 27 ou plus (repli 26 avec avertissement), version affichée', () {
    final w = _lire('.github/workflows/testflight-pointage.yml');
    expect(RegExp(r'^    runs-on: macos-26$', multiLine: true).allMatches(w), hasLength(2), reason: 'compilation-ios et testflight');
    expect(w, isNot(contains('runs-on: macos-15')));
    expect(w, isNot(contains('runs-on: xcode-27')), reason: 'libellé non servi : job jamais démarré');
    expect(RegExp(r"stables '2\[7-9\]\|\[3-9\]\[0-9\]'").allMatches(w), hasLength(2));
    expect(RegExp(r"stables '2\[6-9\]\|\[3-9\]\[0-9\]'").allMatches(w), hasLength(2));
    expect(RegExp(r'grep -v -i -E .beta\|_rc.').allMatches(w), hasLength(2), reason: 'jamais de bêta');
    expect(RegExp(r'::warning title=Xcode 27::').allMatches(w), hasLength(2));
    expect(RegExp(r'^          xcodebuild -version$', multiLine: true).allMatches(w), hasLength(2));
    final c = w.substring(w.indexOf('  compilation-ios:'), w.indexOf('  testflight:'));
    expect(c, contains('xcodebuild -version'));
  });

  test('aucun journal dans les fichiers de 1.5.1', () {
    for (final f in [
      'lib/prestigepointage/employe/mes_demandes.dart',
      'lib/prestigepointage/employe/mes_demandes_screen.dart',
    ]) {
      expect(_lire(f), isNot(contains(RegExp(r'\b(debugPrint|print|journalErreur|developer\.log)\('))), reason: f);
    }
  });
}
