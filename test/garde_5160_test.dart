// NON-RÉGRESSION (garde-fous) — Prestige Mobile V3 5.16.0 : messagerie entre collègues (lot M1, mode compatible) :
//  - version 5.16.0+70 et note ; Prestige Pointage inchangée (1.5.3+13) ; demandes TestFlight non modifiées ;
//  - présence : activée par lib/main.dart SEULEMENT (Prestige Mobile) ; jamais dans Prestige Pointage (aucun fichier de
//    lib/messagerie/ dans ses imports) ; jamais dans PrestigePOS (aucune activation) ; suspendue quand la borne est
//    ouverte (compteur posé par BorneHote) ;
//  - mode compatible : aucun appel à `a-signaler` hors du mode version ≥ 1 ; aucun envoi automatique en mode compatible ;
//  - sécurité : aucun journal, print ni rapport dans lib/messagerie/ ; affichage en Text (pas de lien, pas de HTML) ;
//    l'expéditeur n'est jamais envoyé ; stockage par flutter_secure_storage (déjà une dépendance) ;
//  - aucune nouvelle dépendance ; cahier copié dans docs/serveur ; anciennes notes intactes.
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
  test('version 5.16.0+70 puis 5.17.0+71 puis 5.18.0+72 puis 5.19.0+73 puis 5.20.0+74 puis 5.21.0+75 puis 5.22.0+76 puis 5.23.0+77 puis 5.24.0+78 puis 5.25.0+79 puis 5.26.0+80 puis 5.27.0+81 puis 5.28.0+82 (pubspec.yaml) ; note ; Prestige Pointage 1.5.3+13 ; demandes TestFlight inchangées', () {
    expect(RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1), '5.28.0+82');
    expect(File('docs/NOTE_VERSION_5.16.0.md').existsSync(), isTrue);
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('**5.16.0+70**'));
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('Avant : **5.15.1+69**'));
    final p = _lire('android/app/prestigepointage-version.properties');
    expect(RegExp(r'^nomVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '1.5.3');
    expect(RegExp(r'^codeVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '13');
    expect(_lire('ios/DEMANDE_TESTFLIGHT_MOBILE').split('\n').first.trim(), '5.8.1+61');
  });

  test('présence : activée par lib/main.dart seulement ; absente de Prestige Pointage ; jamais activée par PrestigePOS', () {
    final activations = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      if (RegExp(r'^\s*activerMessagerie\(\);', multiLine: true).hasMatch(f.readAsStringSync())) activations.add(f.path.replaceAll('\\', '/'));
    }
    expect(activations, ['lib/main.dart']);
    expect(_lire('lib/main.dart'), contains('MessagerieScope('));
    // Les écrans partagés (accueil, vente) n'ont qu'un emplacement vide, rempli par activerMessagerie.
    for (final f in ['lib/accueil/accueil_screen.dart', 'lib/ventes/prevente/vente_screen.dart', 'lib/screens/home/home_screen.dart']) {
      expect(_lire(f), contains('EmplacementMessages('), reason: f);
      expect(_lire(f), isNot(contains('package:prestige_vente_app/messagerie/')), reason: f);
    }
    expect(_atteints('lib/main.dart').where((f) => f.startsWith('lib/messagerie/')), isNotEmpty);
    // Prestige Pointage (et PrestigePOS, branche prestigepos : lib/main_pos.dart) : aucun fichier de la messagerie.
    for (final entree in ['lib/main_pointage.dart', 'lib/main_pos.dart']) {
      if (!File(entree).existsSync()) continue;
      expect(_atteints(entree).where((f) => f.startsWith('lib/messagerie/')), isEmpty, reason: '$entree ne contient pas la messagerie');
    }
    // Borne : compteur posé à l'ouverture, retiré à la fermeture ; la messagerie le suit.
    final borne = _lire('lib/borne/borne_launcher.dart');
    expect(borne, contains('BorneLauncher.bornesOuvertes.value++;'));
    expect(borne, contains('BorneLauncher.bornesOuvertes.value--;'));
    expect(_lire('lib/messagerie/messagerie_service.dart'), contains('bool get borneOuverte => BorneLauncher.bornesOuvertes.value > 0;'));
  });

  test('mode compatible : a-signaler seulement en version ≥ 1 ; jamais d\'envoi automatique en mode compatible', () {
    final svc = _lire('lib/messagerie/messagerie_service.dart');
    expect(RegExp(r'aSignalerMobile\(\)').allMatches(svc), hasLength(1));
    expect(svc, contains('await (modeCompatible ? _tourCompatible(api) : _tourVersion1(api)).timeout(tourMax);'));
    expect(svc, contains('return EnvoiNonEnvoye(await _garder(saisie.copie(auto: !modeCompatible)));'));
    expect(svc, contains('if (modeCompatible) return;'), reason: '_renvoyerFileAuto inactif en mode compatible');
    expect(_lire('lib/messagerie/messagerie_api.dart'), contains("queryParameters: {'canal': 'mobile'}"));
  });

  test('sécurité : rien de journalisé dans lib/messagerie ; texte brut ; expéditeur jamais envoyé ; stockage sûr', () {
    for (final f in Directory('lib/messagerie').listSync().whereType<File>()) {
      final s = f.readAsStringSync();
      expect(s, isNot(matches(RegExp(r'JournalTerminal|journal\w*\(|debugPrint\(|print\(|SupportCentre|log\('))), reason: f.path);
      expect(s, isNot(contains('url_launcher')), reason: '${f.path} : aucun lien ouvert');
      expect(s, isNot(contains('Linkify')));
      expect(s, isNot(contains('Html(')));
    }
    final api = _lire('lib/messagerie/messagerie_api.dart');
    expect(api, contains("data: {'destinataire': destinataire, 'texte': texte}"));
    expect(api, isNot(contains("'expediteur'")));
    expect(_lire('lib/messagerie/messagerie_stockage.dart'), contains('const CoffreIdentifiantsSecurise()'));
    // La session absente des routes de la messagerie passe par l'intercepteur de session existant.
    expect(_lire('lib/api/session_expiree.dart'), contains("contains('/messages-internes/')"));
  });

  test('aucune nouvelle dépendance ; flutter_secure_storage déjà présent', () {
    final deps = RegExp(r'^dependencies:\n([\s\S]*?)^dev_dependencies:', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1)!;
    final noms = RegExp(r'^  ([a-z_0-9]+):', multiLine: true).allMatches(deps).map((m) => m.group(1)).toList();
    expect(noms, contains('flutter_secure_storage'));
    // PrestigePOS (branche prestigepos) : `qr` en plus depuis 1.0 (tickets ESC/POS), rien d'autre.
    final pos = File('lib/main_pos.dart').existsSync();
    expect(noms, hasLength(pos ? 33 : 32), reason: 'mêmes dépendances qu\'en 5.15.1 / PrestigePOS 1.28.1 : $noms');
    if (pos) expect(noms, contains('qr'));
  });

  test('cahier copié ; demande 87 (précisions au cahier) avant le récapitulatif et dans le tableau ; anciennes notes intactes', () {
    expect(File('docs/serveur/CAHIER_MESSAGERIE_MOBILE_2026-12-21.md').existsSync(), isTrue);
    final t = _lire('docs/serveur/TRANSMISSION_SERVEUR_2026-10-15.md');
    expect(t.indexOf('### Demande 87 '), greaterThan(0));
    expect(t.indexOf('### Demande 87 '), lessThan(t.indexOf('## 5. Récapitulatif')));
    expect(t, contains('\n| 87 | Messagerie entre collègues'));
    expect(_lire('docs/NOTE_VERSION_5.16.0.md'), contains('**Demande 87**'));
    expect(_lire('docs/serveur/CAHIER_MESSAGERIE_MOBILE_2026-12-21.md'), contains('## 12. Questions ouvertes'));
    expect(_lire('docs/NOTE_VERSION_5.16.0.md'), startsWith('# Prestige Mobile V3 5.16.0+70'));
    expect(_lire('docs/NOTE_VERSION_5.15.1.md'), contains('Aucune demande au serveur.'));
    expect(_lire('docs/NOTE_VERSION_5.15.1.md'), startsWith('# Prestige Mobile V3 5.15.1+69'));
  });
}
