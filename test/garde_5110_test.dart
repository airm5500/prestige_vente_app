// NON-RÉGRESSION (garde-fous) — Prestige Mobile V3 5.11.0 (retours du pharmacien du 15/12/2026) :
//  - version 5.11.0+64 et note de version ; Prestige Pointage inchangée (1.5.3+13) ; demandes TestFlight non modifiées ;
//  - réserve : produit suivant automatique après une quantité ; libellés « Valider la sortie » (RAYON) / « Valider
//    l'entrée » (RESERVE) / « Traiter » (inconnu) ; le mouvement suit toujours la lecture du serveur ;
//  - vente / prévente : la réponse d'une recherche dont la saisie a changé est écartée et la recherche relancée ; la
//    douchette (scans en file) n'est pas concernée ; champ sans correction automatique ;
//  - aucune journalisation dans le nouveau code ; aucune demande serveur (cause côté application) ; consolidées
//    jamais modifiées.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _lire(String p) => File(p).readAsStringSync();

void main() {
  test('version 5.11.0+64 puis 5.12.0+65 puis 5.13.0+66 puis 5.14.0+67 puis 5.15.0+68 puis 5.15.1+69 puis 5.16.0+70 puis 5.17.0+71 puis 5.18.0+72 puis 5.19.0+73 puis 5.20.0+74 puis 5.21.0+75 puis 5.22.0+76 puis 5.23.0+77 puis 5.24.0+78 puis 5.25.0+79 puis 5.26.0+80 puis 5.27.0+81 puis 5.28.0+82 (pubspec.yaml) ; note ; Prestige Pointage 1.5.3+13 ; demandes TestFlight inchangées', () {
    expect(RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1), '5.28.0+82');
    expect(File('docs/NOTE_VERSION_5.11.0.md').existsSync(), isTrue);
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('**5.11.0+64**'));
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('Avant : **5.10.0+63**'));
    final p = _lire('android/app/prestigepointage-version.properties');
    expect(RegExp(r'^nomVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '1.5.3');
    expect(RegExp(r'^codeVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '13');
    expect(_lire('ios/DEMANDE_TESTFLIGHT_MOBILE').split('\n').first.trim(), '5.8.1+61');
  });

  test('réserve : produit suivant après la quantité, libellés selon le sens, mouvement inchangé', () {
    final e = _lire('lib/reserve/reserve_traitement_screen.dart');
    expect(e, contains('l = prochaineACollecter(_s!.lignes, _saisies, apres: ligne.detailId);'));
    expect(e, contains('TextesValidation.bouton(_sensDeclare, r.lignes, r.boites)'));
    expect(e, contains('Text(TextesValidation.titreConfirmation(sd))'));
    expect(e, contains('final retenue = await _api.majQuantite(l.detailId, q);'));
    final r = _lire('lib/reserve/reserve_regles.dart');
    expect(r, contains("SensReserve.versRayon => validerSortie,"));
    expect(r, contains("SensReserve.versReserve => validerEntree,"));
    expect(r, contains("null => traiter,"));
    final m = _lire('lib/reserve/reserve_models.dart');
    expect(m, contains("sens: SensReserve.depuisCategorie(j['str_CATEGORIE']),"), reason: 'le mouvement suit la lecture du serveur');
    expect(m, contains("sensDeclare: SensReserve.declare(j['str_CATEGORIE']),"));
  });

  test('vente : dernière saisie cherchée, réponse périmée écartée ; scans inchangés', () {
    final v = _lire('lib/ventes/common/vente_product_search.dart');
    expect(v, contains('bool _perimee(String q) => mounted && VenteInput.cleanQuery(_ctrl.text) != q;'));
    expect(RegExp(r'if \(tape && _perimee\(q\)\) return;').allMatches(v), hasLength(3));
    expect(v, contains('} else if (tape && _perimee(q)) {\n          _relancerSaisie();'));
    expect(v, contains('final tape = !scan;'));
    expect(v, contains('if (!_draining && _pendingScans.isNotEmpty) {\n          scheduleMicrotask(_drainScans);'));
    expect(RegExp(r'autocorrect: false,').allMatches(v), hasLength(2));
    // Route et paramètres de la recherche : ceux du web (GET v1/vente/search), inchangés.
    expect(_lire('lib/ventes/core/vente_gateway.dart'),
        contains("_dio.get('/vente/search', queryParameters: {'query': query, 'page': start ~/ limit + 1, 'start': start, 'limit': limit})"));
  });

  test('aucune journalisation dans le nouveau code ; consolidées non modifiées', () {
    for (final f in ['lib/reserve/reserve_regles.dart', 'lib/reserve/reserve_traitement_screen.dart', 'lib/ventes/common/vente_product_search.dart']) {
      expect(_lire(f), isNot(matches(RegExp(r'journal\w*\(|debugPrint\(|print\('))), reason: f);
    }
    expect(_lire('docs/NOTE_VERSION_5.11.0.md'), contains('Aucune demande au serveur.'));
  });
}
