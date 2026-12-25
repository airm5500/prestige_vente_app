// NON-RÉGRESSION (garde-fous) — Prestige Mobile V3 5.26.0 : le mode de recherche texte se choisit seulement dans les
// Réglages (interrupteur « Recherche : contient ») ; la puce « Début / Contient » des champs de recherche est retirée.
//  - version 5.26.0+80 et note ; Prestige Pointage inchangée (1.5.3+13) ; demandes TestFlight non modifiées ; anciennes
//    notes intactes ;
//  - même préférence qu'avant (clé recherche_mode_v1, valeurs commencePar / contient, défaut « Contient ») : aucune
//    migration ni nouvelle clé ;
//  - plus aucune puce dans le code ; le champ de la vente n'a que « Effacer » en suffixe ;
//  - logique des recherches inchangée (texte envoyé, paramètres de client/all, listes filtrées sur l'appareil) ;
//  - sécurité : rien n'est journalisé par le réglage ni par les écrans touchés.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _lire(String p) => File(p).readAsStringSync();

final _journalisation = RegExp(r'journal\w*\(|debugPrint\(|print\(|\blog\(|JournalTerminal\.instance\.(ajouter|noter)');

void main() {
  test('version 5.26.0+80 puis 5.27.0+81 puis 5.28.0+82 (pubspec.yaml) ; note ; Prestige Pointage 1.5.3+13 ; demandes TestFlight inchangées', () {
    expect(RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1), '5.28.0+82');
    final note = _lire('docs/NOTE_VERSION_5.26.0.md');
    expect(note, startsWith('# Prestige Mobile V3 5.26.0+80'));
    for (final m in [
      'Recherche : contient',
      'Activé : trouve les produits, clients et tiers payants dont le nom contient le texte saisi. Désactivé : commence par.',
      'recherche_mode_v1',
      'mode=contient',
      'PrestigePOS',
    ]) {
      expect(note, contains(m), reason: m);
    }
    expect(_lire('docs/NOTE_VERSION_5.25.0.md'), startsWith('# Prestige Mobile V3 5.25.0+79'), reason: 'ancienne note intacte');
    expect(_lire('docs/NOTE_VERSION_5.13.0.md'), contains('Contient'), reason: 'ancienne note intacte');
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('**5.26.0+80**'));
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('Avant : **5.25.0+79**'));
    final p = _lire('android/app/prestigepointage-version.properties');
    expect(RegExp(r'^nomVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '1.5.3');
    expect(RegExp(r'^codeVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '13');
    expect(_lire('ios/DEMANDE_TESTFLIGHT_MOBILE').split('\n').first.trim(), '5.8.1+61');
  });

  test('même préférence qu\'avant : clé, valeurs, défaut ; interrupteur des Réglages branché dessus', () {
    final sm = _lire('lib/services/search_mode.dart');
    expect(sm, contains("static const key = 'recherche_mode_v1';"));
    expect(sm, contains('static const SearchMode parDefaut = SearchMode.contient;'));
    expect(sm, contains('await (await SharedPreferences.getInstance()).setString(key, value.name);'));
    expect(sm, contains('static Future<void> activerContient(bool actif) => save(actif ? SearchMode.contient : SearchMode.commencePar);'));
    expect(RegExp(r"setString\(").allMatches(sm), hasLength(1), reason: 'aucune autre clé écrite');
    final r = _lire('lib/parametres/rubriques_pages.dart');
    expect(r, contains("static const titre = 'Recherche : contient';"));
    expect(r, contains('onChanged: SearchModePrefs.activerContient,'));
    expect(r, contains('value: mode == SearchMode.contient,'));
    expect(r, contains('const SearchModeSetting(),'));
  });

  test('puce retirée partout ; champ de la vente : « Effacer » seul en suffixe', () {
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final s = f.readAsStringSync();
      expect(s, isNot(contains('SearchModeChip')), reason: f.path);
      expect(s, isNot(contains("'recherche-mode'")), reason: f.path);
      expect(s, isNot(contains('SearchModePrefs.toggle()')), reason: '${f.path} : bascule seulement dans les Réglages');
    }
    final v = _lire('lib/ventes/common/vente_product_search.dart');
    expect(v, contains('Widget _suffix() => _clearButton();'));
    expect(v, contains('final mode = modeFor(q);'), reason: 'mode lu au moment de la recherche, comme avant');
  });

  test('logique des recherches inchangée', () {
    final sm = _lire('lib/services/search_mode.dart');
    expect(sm, contains("return words.isEmpty ? '' : '%\${words.join('%')}';"));
    expect(sm, contains("return {'query': envoye, 'mode': 'contient'};"));
    expect(sm, contains('const int contientMinLength = 3;'));
    expect(_lire('lib/services/product_finder.dart'), contains('final pager = ProductPager(search, q, mode: modeFor(q));'));
    expect(_lire('lib/ventes/carnet/carnet_controller.dart'), contains('final sent = serverQuery(q, modeFor(q));'));
    expect(_lire('lib/ventes/assurance/assurance_controller.dart'), contains('final q = serverQuery(query, modeFor(query));'));
    expect(_lire('lib/screens/delivery_control/delivery_detail_screen.dart'),
        contains('filtrerContient(provider.items, _searchController.text, (item) => [item.nomProduit, item.cip], code: (item) => item.cip);'));
  });

  test('sécurité : rien n\'est journalisé par le réglage ni par les écrans touchés', () {
    for (final f in [
      'lib/services/search_mode.dart',
      'lib/accueil/recherche_globale_screen.dart',
    ]) {
      expect(_lire(f), isNot(matches(_journalisation)), reason: f);
    }
    final r = _lire('lib/parametres/rubriques_pages.dart');
    final reglage = r.substring(r.indexOf('class SearchModeSetting'), r.indexOf('// Équipe & pointage'));
    expect(reglage, isNot(matches(_journalisation)));
  });
}
