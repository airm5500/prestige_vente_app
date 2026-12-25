// NON-RÉGRESSION (garde-fous) — Prestige Mobile V3 5.9.0 (synchronisations des terminaux, transmission du serveur du
// 05/12/2026) :
//  - version 5.9.0+62 et note de version ; Prestige Pointage inchangée (1.5.2+12) ; demandes TestFlight non modifiées ;
//  - les trois files (ventes, stock, pointages RH) passent par SynchroOfficine : officine gardée à la mise en file,
//    envoi dans depuisFile, refus 409 traités sans arrêter la file ;
//  - l'intercepteur des en-têtes est posé sur tous les clients de Prestige (avecDeploiement) et n'agit que dans la zone
//    d'un envoi depuis la file, jamais sur une lecture ;
//  - annonce de la file à la connexion ; ancien serveur : rien ;
//  - réponse au serveur (demande 80) dans la transmission.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _lire(String p) => File(p).readAsStringSync();

void main() {
  test('version 5.9.0+62 puis 5.10.0+63 puis 5.11.0+64 puis 5.12.0+65 puis 5.13.0+66 puis 5.14.0+67 puis 5.15.0+68 puis 5.15.1+69 puis 5.16.0+70 puis 5.17.0+71 puis 5.18.0+72 puis 5.19.0+73 puis 5.20.0+74 puis 5.21.0+75 puis 5.22.0+76 puis 5.23.0+77 puis 5.24.0+78 puis 5.25.0+79 puis 5.26.0+80 puis 5.27.0+81 puis 5.28.0+82 (pubspec.yaml) ; note ; Prestige Pointage 1.5.2+12 puis 1.5.3+13 ; demande TestFlight Mobile inchangée', () {
    expect(RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1), '5.28.0+82');
    expect(File('docs/NOTE_VERSION_5.9.0.md').existsSync(), isTrue);
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('**5.9.0+62**'));
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('Avant : **5.8.1+61**'));
    final p = _lire('android/app/prestigepointage-version.properties');
    expect(RegExp(r'^nomVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '1.5.3');
    expect(RegExp(r'^codeVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '13');
    expect(_lire('ios/DEMANDE_TESTFLIGHT_POINTAGE').split('\n').first.trim(), anyOf('1.5.2+12', '1.5.3+13'), reason: '1.5.3 : demande d\'envoi dans un commit séparé');
    expect(_lire('ios/DEMANDE_TESTFLIGHT_MOBILE').split('\n').first.trim(), '5.8.1+61');
  });

  test('files : officine gardée à la mise en file, envoi dans depuisFile, refus 409 sans arrêt de la file', () {
    final v = _lire('lib/horsligne/ventes_sync.dart');
    expect(v, contains('SynchroOfficine.instance.marqueMiseEnFile()'));
    expect(v, contains('await SynchroOfficine.instance.depuisFile(_officineDe(v), v.createdAt, () => _envoyerUne(gw, v));'));
    expect(v, contains('} on _RefusOfficine catch (e) {'));
    expect(v, contains('v.aFaire && duCompteCourant(v) && envoyableIci(v)'));
    final s = _lire('lib/horsligne/stock/stock_queue.dart');
    expect(s, contains('SynchroOfficine.instance.marqueMiseEnFile()'));
    expect(s, contains('await SynchroOfficine.instance.depuisFile(_officineDe(op), op.createdAt, () => sender.apply(op));'));
    expect(s, contains('} on StockRefusOfficine catch (e) {\n            await _refusOfficine(op, e.refus);\n            continue;'));
    final r = _lire('lib/rh/pointage_rh.dart');
    expect(r, contains("SynchroOfficine.instance.depuisFile(o, p.lu, () => s.post('/rh/pointages', p.corps))"));
    expect(r, contains('SynchroOfficine.instance.marqueMiseEnFile()'));
    // Pointage fait en ligne : jamais dans depuisFile.
    expect(RegExp(r"depuisFile\(").allMatches(r), hasLength(1));
  });

  test('intercepteur sur tous les clients de Prestige ; écritures de la zone seulement ; refus lus partout', () {
    expect(_lire('lib/serveur/panne_serveur.dart'), contains('  IntercepteurSynchro.brancher(d);'));
    final o = _lire('lib/horsligne/synchro_officine.dart');
    expect(o, contains("!const {'GET', 'HEAD', 'OPTIONS'}.contains(options.method.toUpperCase())"));
    expect(o, contains('if (officine == null || decision(officine.id) != DecisionEnvoi.avecEntetes) return f();'));
    expect(o, contains("j['synchronisation'] == true && version >= versionSynchronisation"));
    expect(_lire('lib/ventes/core/vente_gateway.dart'), contains('final synchro = SynchroOfficine.refusDe(code, body);'));
    expect(_lire('lib/horsligne/stock/stock_sender.dart'), contains('if (synchro != null) throw StockRefusOfficine(synchro);'));
    expect(_lire('lib/horsligne/routes_app_vente.dart'), contains('SynchroOfficine.instance.noterCapacites(serveur, a.body);'));
  });

  test('annonce à la connexion et au retour du serveur ; rien sur un ancien serveur ; journal sans contenu', () {
    expect(_lire('lib/horsligne/horsligne_ui.dart'), contains('_bound.sync.syncIfStale().then((_) => _bound.annoncerSynchro(), onError: (_) => _bound.annoncerSynchro());'));
    expect(_lire('lib/horsligne/horsligne.dart'), contains('annoncerSynchro(relire: false);'));
    final h = _lire('lib/horsligne/horsligne.dart');
    expect(h, contains('Future<bool> annoncerSynchro({bool relire = true}) async {'));
    expect(h, contains('if (relire && !RoutesAppVente.luesRecemment(_baseUrl, const Duration(minutes: 10))) await _capacites();'));
    expect(h, contains('RoutesAppVente.synchronisationEtat()'));
    final o = _lire('lib/horsligne/synchro_officine.dart');
    expect(o, contains('final c = courante;\n    if (c == null) return false;'));
    // Journal : jamais le message du serveur dans les appels du journal des refus 409.
    for (final f in ['lib/horsligne/ventes_sync.dart', 'lib/horsligne/stock/stock_queue.dart', 'lib/rh/pointage_rh.dart']) {
      final t = _lire(f);
      final debut = t.indexOf('Future<void> _refusOfficine(');
      expect(debut, greaterThan(0), reason: f);
      final bloc = t.substring(debut, t.indexOf('\n  }\n', debut));
      final appels = RegExp(r'(journalVenteHL|journalStockOp|_noter)\(([^;]*);').allMatches(bloc).toList();
      expect(appels, hasLength(2), reason: f);
      for (final m in appels) {
        expect(m.group(0), isNot(contains('r.message')), reason: f);
      }
    }
  });

  test('réponse au serveur : demande 80 dans la transmission', () {
    final t = _lire('docs/serveur/TRANSMISSION_SERVEUR_2026-10-15.md');
    expect(t, contains('Demande 80 — Synchronisations des terminaux : réponses de l\'équipe mobile'));
  });
}
