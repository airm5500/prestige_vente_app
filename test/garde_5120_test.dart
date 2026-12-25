// NON-RÉGRESSION (garde-fous) — Prestige Mobile V3 5.12.0 (demande du pharmacien du 17/12/2026, Mise à jour
// Emplacement) :
//  - version 5.12.0+65 et note de version ; Prestige Pointage inchangée (1.5.3+13) ; demandes TestFlight non modifiées ;
//  - défaut corrigé : le FocusNode du champ « Nouvel Emplacement » est réarmé avant chaque construction (sinon
//    DropdownMenu reste en lecture seule après le premier envoi) ;
//  - mode « Par emplacement » : même menu, même route (POST fichearticle/produit/update-lite-info, { id, rayonId }),
//    produits envoyés UN PAR UN (jamais en parallèle), erreur notée sur la ligne sans arrêter les suivants, lignes
//    réussies retirées, « Tous » (ALL) jamais proposé ni envoyé ; recherche produit commune (PagedProductSearch :
//    CIP, EAN, DataMatrix GS1) ; le champ de scan garde le focus ;
//  - aucune journalisation dans le nouveau code d'écran ; aucune demande serveur ; consolidées jamais modifiées.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _lire(String p) => File(p).readAsStringSync();

void main() {
  test('version 5.12.0+65 puis 5.13.0+66 puis 5.14.0+67 puis 5.15.0+68 puis 5.15.1+69 puis 5.16.0+70 puis 5.17.0+71 puis 5.18.0+72 puis 5.19.0+73 puis 5.20.0+74 puis 5.21.0+75 puis 5.22.0+76 puis 5.23.0+77 puis 5.24.0+78 puis 5.25.0+79 puis 5.26.0+80 puis 5.27.0+81 puis 5.28.0+82 (pubspec.yaml) ; note ; Prestige Pointage 1.5.3+13 ; demandes TestFlight inchangées', () {
    expect(RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1), '5.28.0+82');
    expect(File('docs/NOTE_VERSION_5.12.0.md').existsSync(), isTrue);
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('**5.12.0+65**'));
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('Avant : **5.11.0+64**'));
    final p = _lire('android/app/prestigepointage-version.properties');
    expect(RegExp(r'^nomVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '1.5.3');
    expect(RegExp(r'^codeVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '13');
    expect(_lire('ios/DEMANDE_TESTFLIGHT_MOBILE').split('\n').first.trim(), '5.8.1+61');
  });

  test('défaut corrigé : champ emplacement réarmé avant chaque produit ; « Tous » écarté', () {
    final e = _lire('lib/screens/product_update/emplacement_update_screen.dart');
    expect(e, contains('if (!_rayonFocusNode.canRequestFocus) _rayonFocusNode.canRequestFocus = true;'));
    expect(e, contains('    _searchFocusNode.unfocus();\n    _rearmerChampEmplacement();'));
    expect(e, contains('    if (!_sending) _rearmerChampEmplacement();'));
    expect(e, contains('final rayons = provider.rayons.where(rayonAssignable).toList();'));
    expect(e, contains("title: 'Mise à jour Emplacement',"));
    expect(_lire('lib/screens/product_update/emplacement_lot.dart'), contains("const String rayonTousId = 'ALL';"));
  });

  test('mode « Par emplacement » : route existante, un par un, erreurs non bloquantes, focus gardé', () {
    final api = _lire('lib/api/api_service.dart');
    expect(api, contains("final r = await _dio.post('/fichearticle/produit/update-lite-info', data: {'id': produitId, 'rayonId': rayonId});"));
    final lot = _lire('lib/screens/product_update/emplacement_lot.dart');
    expect(lot, contains('for (final l in aEnvoyer) {'));
    expect(lot, contains('erreur = await maj(l.produit, cible);'), reason: 'un envoi attendu avant le suivant');
    expect(lot, isNot(contains('Future.wait')), reason: 'jamais en parallèle');
    expect(lot, contains('_lignes.removeWhere((l) => l.etat == EtatLigneLot.ok);'));
    expect(lot, contains('if (_envoi || cible == null || _lignes.isEmpty) return null;'), reason: 'pas de double envoi');
    expect(lot, contains('if (ligneDe(p) != null) return AjoutLot.doublon;'));
    final prov = _lire('lib/providers/product_update_provider.dart');
    expect(prov, contains('late final PagedProductSearch lotSearch = PagedProductSearch(() => _apiService);'));
    expect(prov, contains('return _apiService.majEmplacementProduit(p.lgFAMILLEID, rayon.id);'));
    expect(prov, contains('await StockHorsLigne.instance.queue.setEmplacement('), reason: 'hors ligne : même file que l\'existant');
    final v = _lire('lib/screens/product_update/emplacement_lot_view.dart');
    expect(v, contains('onEditingComplete: () {}, // Entrée (douchette) ne retire pas le focus'));
    expect(v, contains('_saisieFocus.requestFocus(); // on scanne ou on tape le suivant sans toucher l\'écran'));
    expect(v, contains('final resume = await lot.valider(provider.majEmplacementLot);'));
    expect(v, contains("title: Text('Mettre \${nProduits(n)} dans \${cible.libelle} ?'),"));
    // Même menu (mêmes droits) : aucune entrée de menu ajoutée.
    expect(RegExp("id: 'update_emplacement'").allMatches(_lire('lib/accueil/accueil_menus.dart')), hasLength(1));
  });

  test('aucune journalisation dans le nouveau code ; aucune demande serveur', () {
    for (final f in [
      'lib/screens/product_update/emplacement_lot.dart',
      'lib/screens/product_update/emplacement_lot_view.dart',
      'lib/screens/product_update/emplacement_update_screen.dart',
      'lib/providers/product_update_provider.dart',
    ]) {
      expect(_lire(f), isNot(matches(RegExp(r'journal\w*\(|debugPrint\(|print\('))), reason: f);
    }
    expect(_lire('docs/NOTE_VERSION_5.12.0.md'), contains('Aucune demande au serveur.'));
  });
}
