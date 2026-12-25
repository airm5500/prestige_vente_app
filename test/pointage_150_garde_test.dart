// NON-RÉGRESSION (garde-fous) — Prestige Pointage 1.5.0 (avec Prestige Mobile V3 5.8.0) : appareil autorisé et
// demandes RH (plan du serveur du 03/12, point 21) :
//  - versions 1.5.0+10 / 5.8.0+60 ; note de version ;
//  - X-Appareil = empreinte de v1/appareil/nom (FingerprintService.empreinteAppareil), lue au lancement, jamais
//    journalisée ; nom de l'appareil existant (NomAppareil) ;
//  - refus du pointage pour l'appareil : rien gardé en file ; serveur sans `appareil` : rien de bloqué ;
//  - demandes : ni employeId ni id envoyés ; X-Client-Ref ; confirmation du retrait dans le bouton (aucune fenêtre) ;
//  - aucun journal dans les nouveaux fichiers.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _lire(String p) => File(p).readAsStringSync();

void main() {
  test('versions : Prestige Pointage 1.5.0+10 puis 1.5.1+11 puis 1.5.2+12 puis 1.5.3+13 ; Prestige Mobile V3 5.8.0+60 puis 5.8.1+61 puis 5.9.0+62 puis 5.10.0+63 puis 5.11.0+64 puis 5.12.0+65 puis 5.13.0+66 puis 5.14.0+67 puis 5.15.0+68 puis 5.15.1+69 puis 5.16.0+70 puis 5.17.0+71 puis 5.18.0+72 puis 5.19.0+73 puis 5.20.0+74 puis 5.21.0+75 puis 5.22.0+76 puis 5.23.0+77 puis 5.24.0+78 puis 5.25.0+79 puis 5.26.0+80 puis 5.27.0+81 puis 5.28.0+82 ; note de version', () {
    final p = _lire('android/app/prestigepointage-version.properties');
    expect(RegExp(r'^nomVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '1.5.3');
    expect(RegExp(r'^codeVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '13');
    expect(RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1), '5.28.0+82');
    expect(File('docs/prestigepointage/NOTE_VERSION_1.5.0.md').existsSync(), isTrue);
  });

  test('X-Appareil : empreinte de v1/appareil/nom lue au lancement ; nom de l\'appareil existant', () {
    final s = _lire('lib/prestigepointage/employe/session_employe.dart');
    expect(s, contains('static Future<void> chargerEmpreinte([Future<String?> Function() lire = FingerprintService.empreinteAppareil])'));
    expect(_lire('lib/serveur/nom_appareil_serveur.dart'), contains('Future<String?> Function() empreinte = FingerprintService.empreinteAppareil;'));
    expect(_lire('lib/main_pointage.dart'), contains('await SessionEmploye.chargerEmpreinte();'));
    expect(s, contains('appareil: () => _appareil,'));
    expect(s, contains("nomAppareil: () => NomAppareil.instance.effectif ?? '',"));
  });

  test('refus pour l\'appareil : rien gardé ; serveur sans objet `appareil` : rien de bloqué', () {
    final s = _lire('lib/prestigepointage/employe/session_employe.dart');
    final i = s.indexOf('if (r.refusAppareil != null) {');
    expect(i, greaterThan(0));
    expect(s.indexOf('await _garder(null);', i), lessThan(s.indexOf('return IssuePointage(false, m);', i)));
    expect(_lire('lib/rh/rh_models.dart'), contains('bool get appareilBloque => appareil != null && !appareil!.autorise;'));
  });

  test('demandes : corps sans employeId ni id, X-Client-Ref, retrait confirmé dans le bouton', () {
    final d = _lire('lib/prestigepointage/employe/mes_demandes.dart');
    final corps = RegExp(r'Map<String, dynamic> toJson\(\) => \{[\s\S]*?\};').firstMatch(d)!.group(0)!;
    expect(corps, isNot(contains('employeId')));
    expect(corps, isNot(contains("'id'")));
    expect(d, contains("_appel('POST', 'moi/demandes', corps: d.toJson(), clientRef: cle)"));
    final e = _lire('lib/prestigepointage/employe/mes_demandes_screen.dart');
    expect(e, contains("'Confirmer le retrait ?'"));
    expect(RegExp(r'showDialog').allMatches(e), hasLength(1), reason: 'seulement le calendrier');
  });

  test('aucun journal dans les fichiers de 1.5.0', () {
    for (final f in [
      'lib/prestigepointage/employe/mes_demandes.dart',
      'lib/prestigepointage/employe/mes_demandes_screen.dart',
      'lib/prestigepointage/employe/session_employe.dart',
      'lib/prestigepointage/employe/pointage_employe_screen.dart',
    ]) {
      expect(_lire(f), isNot(contains(RegExp(r'\b(debugPrint|print|journalErreur|developer\.log)\('))), reason: f);
    }
  });
}
