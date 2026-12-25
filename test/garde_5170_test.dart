// NON-RÉGRESSION (garde-fous) — Prestige Mobile V3 5.17.0 : Pointage BL ouvert sur un seul terminal à la fois :
//  - version 5.17.0+71 et note ; Prestige Pointage inchangée (1.5.3+13) et sans Pointage BL ; demandes TestFlight non
//    modifiées ;
//  - vérification branchée par lib/main.dart seulement ; écran de détail du BL relié à la garde (refus, lecture seule,
//    cycle de vie) ; routes existantes seulement (aucune route de libération appelée tant que le serveur ne l'a pas) ;
//  - sécurité : rien de journalisé dans lib/reception/presence_bl.dart (ni nom, ni identifiant d'appareil) ;
//    identifiant = empreinte de l'appareil, à défaut identifiant du journal du terminal ;
//  - aucune nouvelle dépendance ; demande 88 avant le récapitulatif et dans le tableau ; anciennes notes intactes.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _lire(String p) => File(p).readAsStringSync();

/// Fichiers de lib/ atteints (imports « package:prestige_vente_app/… » et relatifs) depuis [depart].
Set<String> _atteints(String depart) {
  final vus = <String>{};
  final pile = [depart];
  while (pile.isNotEmpty) {
    final f = pile.removeLast();
    if (!vus.add(f) || !File(f).existsSync()) continue;
    for (final m in RegExp(r'''^(?:import|export)\s+'([^']+)'.*;''', multiLine: true).allMatches(_lire(f))) {
      final u = m.group(1)!;
      if (u.startsWith('package:prestige_vente_app/')) {
        pile.add('lib/${u.substring('package:prestige_vente_app/'.length)}');
      } else if (!u.contains(':')) {
        pile.add(File(f).parent.uri.resolve(u).toFilePath().replaceFirst(RegExp(r'^.*?/lib/'), 'lib/'));
      }
    }
  }
  return vus;
}

void main() {
  test('version 5.17.0+71 puis 5.18.0+72 puis 5.19.0+73 puis 5.20.0+74 puis 5.21.0+75 puis 5.22.0+76 puis 5.23.0+77 puis 5.24.0+78 puis 5.25.0+79 puis 5.26.0+80 puis 5.27.0+81 puis 5.28.0+82 (pubspec.yaml) ; note ; Prestige Pointage 1.5.3+13 ; demandes TestFlight inchangées', () {
    expect(RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1), '5.28.0+82');
    expect(File('docs/NOTE_VERSION_5.17.0.md').existsSync(), isTrue);
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('**5.17.0+71**'));
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('Avant : **5.16.0+70**'));
    final p = _lire('android/app/prestigepointage-version.properties');
    expect(RegExp(r'^nomVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '1.5.3');
    expect(RegExp(r'^codeVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '13');
    expect(_lire('ios/DEMANDE_TESTFLIGHT_MOBILE').split('\n').first.trim(), '5.8.1+61');
  });

  test('Prestige Pointage n\'ouvre jamais le Pointage BL ni ne branche la vérification (pas de nouvelle version pour elle)', () {
    // Le code partagé de la connexion (connexion_commun → interface_version) compile l'accueil de Prestige Mobile dans
    // Prestige Pointage, mais aucun de ses écrans ne l'ouvre : l'espace employé n'a ni accueil ni Pointage BL.
    for (final f in [File('lib/main_pointage.dart'), ...Directory('lib/prestigepointage').listSync(recursive: true).whereType<File>()]) {
      if (!f.path.endsWith('.dart')) continue;
      final s = f.readAsStringSync();
      expect(s, isNot(matches(RegExp(r'BlListScreen|BlDetailScreen|AccueilScreen|HomeScreen|InterfaceVersion|ecranAccueil'))), reason: f.path);
      expect(s, isNot(contains('activerPresencePointageBl')), reason: f.path);
    }
    expect(_atteints('lib/main.dart'), contains('lib/screens/bl_control/bl_detail_screen.dart'));
  });

  test('branchement : lib/main.dart seulement ; écran du BL relié à la garde ; routes existantes seulement', () {
    final activations = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      if (RegExp(r'^\s*activerPresencePointageBl\(\);', multiLine: true).hasMatch(f.readAsStringSync())) activations.add(f.path.replaceAll('\\', '/'));
    }
    expect(activations, ['lib/main.dart']);
    final ecran = _lire('lib/screens/bl_control/bl_detail_screen.dart');
    // 5.22.0 : la garde attend la lecture des capacités (réservation du serveur, demande 88, si elle est annoncée).
    expect(ecran, contains('GardePresenceBl(blId: bl.id, api: fabrique(), capacites: () => capacites)'));
    expect(ecran, contains('final bool isEnabled = (canEdit || !isChecked) && !_saisieBloquee;'));
    expect(ecran, contains('WidgetsBinding.instance.addObserver(this);'));
    expect(ecran, contains('WidgetsBinding.instance.removeObserver(this);'));
    expect(ecran, contains('g.dispose();'));
    final presence = _lire('lib/reception/presence_bl.dart');
    expect(presence, contains("'/reception/\${Uri.encodeComponent(blId)}/presence'"));
    // 5.22.0 : la libération (demande 88, livrée par le serveur) n'est appelée que par le détenteur d'une réservation,
    // donc jamais sans l'annonce `reservationBl` (garde_5220).
    expect(RegExp(r'\.delete<').allMatches(presence), hasLength(1));
    expect(presence, contains('if (_detenteur && app != null) _liberer(app);'));
    expect(presence, contains('static Duration intervalle = const Duration(seconds: 20);'));
    expect(presence, contains('const Duration dureeVieSignalPresence = Duration(seconds: 120);'));
    // Session absente : intercepteur existant (pas de cleRejouee qui le court-circuiterait), sauf pour la libération
    // de la 5.22.0 (déconnexion en cours : aucune reconnexion pour rendre le BL).
    expect(RegExp(r'cleRejouee').allMatches(presence), hasLength(1));
    final liberer = presence.substring(presence.indexOf('Future<bool> liberer(String blId, {required String appareil}) async {'));
    expect(liberer.substring(0, liberer.indexOf('\n  }\n')), contains('cleRejouee'));
  });

  test('sécurité : rien de journalisé ; identifiant = empreinte, à défaut journal du terminal ; aucune donnée personnelle', () {
    final s = _lire('lib/reception/presence_bl.dart');
    expect(s, isNot(matches(RegExp(r'journal\w*\(|debugPrint\(|print\(|SupportCentre|log\(|JournalTerminal\.instance\.(ajouter|noter)'))));
    expect(s, contains('FingerprintService.empreinteAppareil()'));
    expect(s, contains('JournalTerminal.instance.terminalId'));
    // 5.24.0 (demande 90) : l'utilisateur de la session est lu UNE fois, pour une comparaison locale avant tout DELETE
    // (jamais sous la session d'un autre compte) ; il n'est ajouté à aucune requête de présence (garde_5240).
    expect(RegExp(r'UtilisateurSession\.id').allMatches(s), hasLength(2), reason: 'déclaration et réinitialisation du réglage');
    expect(s, contains('static String? Function() utilisateur = () => UtilisateurSession.id;'));
    expect(s, isNot(contains("'utilisateur':")), reason: 'l\'appareil identifie ce terminal ; aucun identifiant de personne n\'est ajouté');
  });

  test('aucune nouvelle dépendance', () {
    final deps = RegExp(r'^dependencies:\n([\s\S]*?)^dev_dependencies:', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1)!;
    final noms = RegExp(r'^  ([a-z_0-9]+):', multiLine: true).allMatches(deps).map((m) => m.group(1)).toList();
    // PrestigePOS (branche prestigepos) : `qr` en plus depuis 1.0 (tickets ESC/POS), rien d'autre.
    final pos = File('lib/main_pos.dart').existsSync();
    expect(noms, hasLength(pos ? 33 : 32), reason: 'mêmes dépendances qu\'en 5.16.0 : $noms');
    if (pos) expect(noms, contains('qr'));
  });

  test('demande 88 avant le récapitulatif et dans le tableau ; consolidé non modifié ; anciennes notes intactes', () {
    final t = _lire('docs/serveur/TRANSMISSION_SERVEUR_2026-10-15.md');
    expect(t.indexOf('### Demande 88 '), greaterThan(t.indexOf('### Demande 87 ')));
    expect(t.indexOf('### Demande 88 '), lessThan(t.indexOf('## 5. Récapitulatif')));
    expect(t, contains('\n| 88 | Pointage BL : ouverture exclusive'));
    expect(t, contains('DELETE v1/reception/{blId}/presence'));
    expect(_lire('docs/NOTE_VERSION_5.17.0.md'), startsWith('# Prestige Mobile V3 5.17.0+71'));
    expect(_lire('docs/NOTE_VERSION_5.17.0.md'), contains('**Demande 88**'));
    expect(_lire('docs/NOTE_VERSION_5.16.0.md'), startsWith('# Prestige Mobile V3 5.16.0+70'));
    expect(_lire('docs/NOTE_VERSION_5.15.1.md'), startsWith('# Prestige Mobile V3 5.15.1+69'));
  });
}
