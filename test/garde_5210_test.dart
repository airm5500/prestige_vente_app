// NON-RÉGRESSION (garde-fous) — Prestige Mobile V3 5.21.0 : répartition entre assurances (prix de référence).
//  - version 5.21.0+75 et note ; Prestige Pointage inchangée (1.5.3+13) ; demandes TestFlight non modifiées ;
//  - fonction confinée à la vente assurance : comptant, carnet, borne et Prestige Pointage n'en ont rien ; panier
//    commun : sans le nouveau champ, exactement le panier d'avant ;
//  - le téléphone ne calcule aucune part (aucune opération sur `demande` / `part` / `avant` / `apres`) ;
//  - aucun journal, aucun cache durable : la répartition vit en mémoire, jamais dans la vente gardée sur l'appareil ;
//  - POST …/parts : lecture seule, seulement si le prix de référence n'a pas changé ; délai de 0,7 s inchangé.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/ventes/assurance/prise_en_charge_panel.dart';

String _lire(String p) => File(p).readAsStringSync();

final _journalisation = RegExp(r'journal\w*\(|debugPrint\(|print\(|\blog\(|JournalTerminal');

String _section(String s, String debut, String fin) => s.substring(s.indexOf(debut), s.indexOf(fin, s.indexOf(debut)));

void main() {
  test('version 5.21.0+75 puis 5.22.0+76 puis 5.23.0+77 puis 5.24.0+78 puis 5.25.0+79 puis 5.26.0+80 puis 5.27.0+81 puis 5.28.0+82 (pubspec.yaml) ; note ; Prestige Pointage 1.5.3+13 ; demandes TestFlight inchangées', () {
    expect(RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1), '5.28.0+82');
    final note = _lire('docs/NOTE_VERSION_5.21.0.md');
    expect(note, startsWith('# Prestige Mobile V3 5.21.0+75'));
    for (final m in ['parts', 'POST', 'plafonné', 'avant → après', '3032e0de8']) {
      expect(note, contains(m), reason: m);
    }
    expect(_lire('docs/NOTE_VERSION_5.20.0.md'), startsWith('# Prestige Mobile V3 5.20.0+74'), reason: 'ancienne note intacte');
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('**5.21.0+75**'));
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('Avant : **5.20.0+74**'));
    final p = _lire('android/app/prestigepointage-version.properties');
    expect(RegExp(r'^nomVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '1.5.3');
    expect(RegExp(r'^codeVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '13');
    expect(_lire('ios/DEMANDE_TESTFLIGHT_MOBILE').split('\n').first.trim(), '5.8.1+61');
  });

  test('fonction confinée à la vente assurance ; panier commun d\'avant sans le nouveau champ', () {
    const motif = r'repartition|Repartition|avantApres|partsSiPremier';
    for (final f in [
      'lib/ventes/prevente/vente_screen.dart',
      'lib/ventes/prevente/vente_controller.dart',
      'lib/ventes/carnet/carnet_products.dart',
      'lib/ventes/carnet/carnet_controller.dart',
      'lib/main_pointage.dart',
      ...Directory('lib/borne').listSync().whereType<File>().map((f) => f.path),
      ...Directory('lib/prestigepointage').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart')).map((f) => f.path),
    ]) {
      expect(_lire(f), isNot(matches(RegExp(motif))), reason: f);
    }
    final cart = _lire('lib/ventes/prevente/vente_cart.dart');
    expect(RegExp(r'if \(repartition case final r\? when r\.isNotEmpty\) _Repartition\(r\),').allMatches(cart), hasLength(2));
    expect(cart, contains('repartition: c.repartition?.call(item)'));
    final etape = _lire('lib/ventes/assurance/assurance_step_produits.dart');
    expect(etape, contains('repartition: c.prixReferenceActif ? (item) => _repartition(c, item) : null,'));
  });

  test('aucune part calculée : montants du serveur rangés et mis en forme seulement', () {
    final r = _lire('lib/ventes/assurance/prix_reference.dart');
    final s = r.substring(r.indexOf('// 5.21.0 — répartition entre assurances'));
    final calcul = RegExp(r'(\bdemande|\bpart|\bavant|\bapres|\.part|\.demande)\s*[-+*/%]\s*\w|\w\s*[-+*/%]\s*(\bdemande|\bpart\b|\.part|\.demande)|\.fold\(|\.reduce\(|\bsum\b');
    expect(s, isNot(matches(calcul)));
    final c = _lire('lib/ventes/assurance/assurance_controller.dart');
    final rep = _section(c, '// 5.21.0 — répartition entre assurances rendue par le PUT', '/// § 7 : parts si [ref] passait en premier');
    expect(rep, isNot(matches(calcul)));
  });

  test('aucun journal, aucun cache durable (mémoire seulement, jamais dans la vente gardée)', () {
    for (final f in ['lib/ventes/assurance/prix_reference.dart', 'lib/ventes/assurance/prise_en_charge_panel.dart', 'lib/ventes/prevente/vente_cart.dart']) {
      final s = _lire(f);
      expect(s, isNot(matches(_journalisation)), reason: f);
      expect(s, isNot(matches(RegExp(r'SharedPreferences|FlutterSecureStorage|PendingSaleStore|HorsLigne\.instance\.ventes'))), reason: f);
    }
    final c = _lire('lib/ventes/assurance/assurance_controller.dart');
    final section = _section(c, '// 5.20.0 — prix et taux de référence', '// Fin de vente');
    expect(section, isNot(matches(_journalisation)));
    expect(section, isNot(contains('SharedPreferences')));
    expect(section, contains('final Map<String, ({String venteId, int changes, List<ReferenceTp> refs, List<PartLigneTp> parts})> _repartitions = {};'));
    final garde = _section(c, 'Future<void> _remember() async {', '\n  }\n');
    expect(garde, isNot(contains('_repartitions')));
    expect(garde, isNot(contains('parts')));
    expect(RegExp(r'_repartitions\.clear\(\);').allMatches(c), hasLength(2), reason: 'nouvelle vente / vente reprise');
  });

  test('POST …/parts : lecture seule, prix inchangé seulement ; délai de 0,7 s inchangé', () {
    expect(delaiConfirmationPremier, const Duration(milliseconds: 700));
    final p = _lire('lib/ventes/assurance/prise_en_charge_panel.dart');
    // 5.28.0 : « prix inchangé » devient « aucune référence à enregistrer » (prix OU taux, toutes assurances du plan).
    expect(p, contains('if (referenceModifiee || _refs.any((r) => r.premier && r.tpId != choisie.tpId)) return;'));
    final apercu = _section(p, 'final demande = ++_demandeEffets;', 'await _envoyer(plan);');
    expect(apercu, isNot(contains('_envoyer')));
    expect(apercu, isNot(contains('enregistrerPriseEnCharge')));
    final g = _lire('lib/ventes/core/vente_gateway.dart');
    // 5.28.0 : le POST est dans apercuPremier (partsSiPremier en reprend la répartition).
    final post = _section(g, 'Future<ApercuPremier?> apercuPremier({', '\n  }\n');
    expect(post, contains('_dio.post<dynamic>('));
    expect(post, isNot(matches(RegExp(r'_dio\.(put|delete)|SaleOpQueue|PendingSaleStore'))));
    expect(post, contains('} catch (_) {\n      return null;'));
  });
}
