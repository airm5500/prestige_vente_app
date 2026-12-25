// NON-RÉGRESSION (garde-fous) — Prestige Mobile V3 5.23.0 : explications d'écart du pointage BL gardées sur le serveur
// (demande 89, contrat définitif du 23/12, recette 1410420ca).
//  - version 5.23.0+77 et note ; Prestige Pointage inchangée (1.5.3+13) ; demandes TestFlight non modifiées ; anciennes
//    notes intactes ;
//  - bascule SEULEMENT sur `explicationsEcartsV2` (le nom de départ `explicationsEcarts` n'est plus lu) ;
//  - sans V2 : chemin du terminal de la 5.22 (troncature à 200, effacement par le statut, suppression locale) ;
//  - n'effacer la copie du terminal que sur 200 (et sur un 409 BL_CLOS explicite) ; reprise des copies d'avant la
//    bascule sans écraser le serveur ;
//  - sécurité : rien de journalisé dans le code des explications (ni commentaire, ni auteur, ni appareil) ;
//  - documentation : ligne « Réponse du serveur (23/12) » dans la demande 89 ; contrat joint ; demande 90 transmise
//    (documentaire, l'application n'a rien à changer).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _lire(String p) => File(p).readAsStringSync();

final _journalisation = RegExp(r'journal\w*\(|debugPrint\(|print\(|\blog\(|JournalTerminal\.instance\.(ajouter|noter)');

String _section(String s, String debut, String fin) => s.substring(s.indexOf(debut), s.indexOf(fin, s.indexOf(debut)));

void main() {
  test('version 5.23.0+77 puis 5.24.0+78 puis 5.25.0+79 puis 5.26.0+80 puis 5.27.0+81 puis 5.28.0+82 (pubspec.yaml) ; note ; Prestige Pointage 1.5.3+13 ; demandes TestFlight inchangées', () {
    expect(RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1), '5.28.0+82');
    final note = _lire('docs/NOTE_VERSION_5.23.0.md');
    expect(note, startsWith('# Prestige Mobile V3 5.23.0+77'));
    for (final m in ['explicationsEcartsV2', 'demande 89', '1410420ca', 'le serveur fait foi', 'CLIENT_REF', 'BL_OCCUPE', 'COMMENTAIRE', 'au pixel']) {
      expect(note, contains(m), reason: m);
    }
    expect(_lire('docs/NOTE_VERSION_5.22.0.md'), startsWith('# Prestige Mobile V3 5.22.0+76'), reason: 'ancienne note intacte');
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('**5.23.0+77**'));
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('Avant : **5.22.0+76**'));
    final p = _lire('android/app/prestigepointage-version.properties');
    expect(RegExp(r'^nomVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '1.5.3');
    expect(RegExp(r'^codeVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '13');
    expect(_lire('ios/DEMANDE_TESTFLIGHT_MOBILE').split('\n').first.trim(), '5.8.1+61');
  });

  test('bascule : `explicationsEcartsV2` seulement ; `explicationsEcarts` n\'est plus lu', () {
    final c = _lire('lib/reception/controle_bl_serveur.dart');
    expect(c, contains("explications: j['explicationsEcartsV2'] == true,"));
    expect(c, isNot(contains("j['explicationsEcarts']")));
    final x = _lire('lib/reception/explications_ecarts.dart');
    expect(x, contains('capacite = capacite ?? (() => ControleBlServeur.instance.explicationsEcarts),'));
    expect(x, isNot(contains("['explicationsEcarts']")));
  });

  test('sans V2 : chemin du terminal de la 5.22 (troncature, statut du BL, suppression locale)', () {
    final x = _lire('lib/reception/explications_ecarts.dart');
    expect(x, contains('commentaire: _serveurV2 ? nettoyerCommentaireEcart(e.commentaire) : normaliserCommentaireEcart(e.commentaire),'));
    expect(x, contains('final connueDuServeur = existante != null && (!existante.aEnvoyer || _serveurV2);'));
    expect(x, contains('if (!connueDuServeur || !_serveurV2) {'));
    final p = _lire('lib/providers/bl_control_provider.dart');
    expect(p, contains('if (!explicationsEcarts().capacite() && blClosPourExplications(statutTraitement: bl.statutTraitement)) {'));
    final e = _lire('lib/screens/bl_control/bl_detail_screen.dart');
    expect(e, contains('else if (ControleBlServeur.instance.explicationsEcartsV2 && auteurHeureExplication(e).isNotEmpty)'));
    final d = _lire('lib/screens/bl_control/explication_ecart_dialog.dart');
    expect(d, contains('maxLength: longueurMaxCommentaireEcart,'), reason: 'saisie limitée à 200, compteur');
  });

  test('copie du terminal effacée seulement sur 200 ; refus gardés ; reprise sans écraser le serveur', () {
    final x = _lire('lib/reception/explications_ecarts.dart');
    final envoi = _section(x, 'Future<int> envoyerEnAttente(', 'Future<void> effacerBl(');
    expect(RegExp(r'_oublierLocale\(').allMatches(envoi), hasLength(1), reason: 'seulement dans le cas 200');
    expect(envoi, contains("refus: r.message ?? 'Refusée par le serveur.'"));
    final reprise = _section(x, 'Future<bool> _reprendre(', 'Future<ResultatExplication> enregistrer(');
    expect(reprise, contains('if (surLeServeur.contains(l.detailId)) {'));
    expect(RegExp(r'effacerBl\(').allMatches(x.substring(x.indexOf('class ExplicationsEcarts {'))).length, 6,
        reason: 'appels de effacerBl : 409 BL_CLOS seulement (lecture, reprise, écriture, suppression, renvoi) + définition');
    expect(x, contains("if (code == 'CLIENT_REF') return IssueExplication.cleClient;"));
    expect(x, contains("if (code == 'BL_INCONNU' || code == 'LIGNE_INCONNUE') return IssueExplication.refusee;"));
    expect(x, contains("String nouvelleCleExplication() => 'BLE-\${const Uuid().v4()}';"));
    expect(x, contains('const int longueurMaxCleExplication = 64;'));
  });

  test('sécurité : rien de journalisé (ni commentaire, ni auteur, ni appareil)', () {
    for (final f in [
      'lib/reception/explications_ecarts.dart',
      'lib/reception/controle_bl_serveur.dart',
      'lib/screens/bl_control/explication_ecart_dialog.dart',
    ]) {
      expect(_lire(f), isNot(matches(_journalisation)), reason: f);
    }
    final prov = _section(_lire('lib/providers/bl_control_provider.dart'), 'Future<void> chargerExplications()', 'bool get isLoading');
    expect(prov, isNot(matches(_journalisation)));
    final e = _section(_lire('lib/screens/bl_control/bl_detail_screen.dart'), 'Future<void> _expliquer(', 'Widget _buildItemTile(');
    expect(e, isNot(matches(_journalisation)));
  });

  test('documentation : réponse du serveur dans la demande 89 (sans réécrire la demande) ; contrat joint', () {
    final t = _lire('docs/serveur/TRANSMISSION_SERVEUR_2026-10-15.md');
    final d = t.indexOf('### Demande 89 — Pointage BL : explication des écarts');
    final section = t.substring(d, t.indexOf('## 5. Récapitulatif'));
    expect(section, contains('\nRéponse du serveur (23/12) : contrat définitif, capacité explicationsEcartsV2, livré en recette 1410420ca\n'));
    expect(section, contains('Capacité dans `GET v1/reception/parametres` : `"explicationsEcarts": true`'), reason: 'demande d\'origine non réécrite');
    expect(_lire('docs/serveur/CONTRAT_SERVEUR_2026-12-23_demande89.md'), contains('explicationsEcartsV2'));
    // Demande 90 (documentaire, validée par le pharmacien le 23/12) : section avant le récapitulatif, ligne | 90 |.
    final d90 = t.indexOf('### Demande 90 — Réservation d\'un BL, un même terminal ne se bloque jamais lui-même');
    expect(d90, greaterThan(d));
    expect(d90, lessThan(t.indexOf('## 5. Récapitulatif')));
    expect(t, isNot(contains('Message de la session Prestige Mobile (validé par le pharmacien le 23/12)')));
    expect(t, contains('\n| 90 | Réservation BL : un même terminal ne se bloque jamais lui-même'));
    expect(t, contains('| Mobile, PrestigePOS | P2 |\n'));
    expect(_lire('docs/NOTE_VERSION_5.23.0.md'), contains('**L\'application n\'a rien à changer**'));
  });
}
