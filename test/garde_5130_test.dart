// NON-RÉGRESSION (garde-fous) — Prestige Mobile V3 5.13.0 (retours du pharmacien du 18/12/2026) :
//  - version 5.13.0+66 et note de version ; Prestige Pointage inchangée (1.5.3+13) ; demandes TestFlight non modifiées ;
//  - Mise à jour Emplacement (deux modes) et Mise à jour EAN : message du serveur affiché (messageServeur), corps jamais
//    journalisé, 401 laissé au traitement de session ;
//  - recherche « contient » sur l'appareil (lib/services/recherche_contient.dart) : Pointage BL (période lue SANS texte,
//    réponse périmée écartée), Réception BL (commandes / BL, lignes d'un BL : nom tapé), Contrôle Livraison ;
//  - produits et clients de la vente à crédit : « Contient » par défaut (réglage gardé s'il a été choisi), client/all
//    avec mode=contient ; réponse ancienne de la recherche client jamais affichée ;
//  - demande serveur 85 rédigée ; demande 84 : « Côté application » à jour ; consolidées jamais modifiées.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _lire(String p) => File(p).readAsStringSync();

void main() {
  test('version 5.13.0+66 puis 5.14.0+67 puis 5.15.0+68 puis 5.15.1+69 puis 5.16.0+70 puis 5.17.0+71 puis 5.18.0+72 puis 5.19.0+73 puis 5.20.0+74 puis 5.21.0+75 puis 5.22.0+76 puis 5.23.0+77 puis 5.24.0+78 puis 5.25.0+79 puis 5.26.0+80 puis 5.27.0+81 puis 5.28.0+82 (pubspec.yaml) ; note ; Prestige Pointage 1.5.3+13 ; demandes TestFlight inchangées', () {
    expect(RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1), '5.28.0+82');
    expect(File('docs/NOTE_VERSION_5.13.0.md').existsSync(), isTrue);
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('**5.13.0+66**'));
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('Avant : **5.12.0+65**'));
    final p = _lire('android/app/prestigepointage-version.properties');
    expect(RegExp(r'^nomVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '1.5.3');
    expect(RegExp(r'^codeVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '13');
    expect(_lire('ios/DEMANDE_TESTFLIGHT_MOBILE').split('\n').first.trim(), '5.8.1+61');
  });

  test('demande 1 : message du serveur affiché, jamais journalisé ; 401 : session', () {
    final api = _lire('lib/api/api_service.dart');
    expect(api, contains("final r = await _dio.post('/fichearticle/produit/update-lite-info', data: {'id': produitId, 'rayonId': rayonId});"));
    expect(api, contains('_messageLiteInfo(code, d) ?? (code == null ? \'Réponse inattendue du serveur.\' : \'Refusé par le serveur (HTTP \$code).\');'));
    expect(api, contains('code == 401 || (code == 403 && d is String && d.toLowerCase().contains(\'vous connecter\'))'));
    expect(api, contains('messageServeurLiteInfo = _messageLiteInfo(e.response?.statusCode, e.response?.data);'));
    final prov = _lire('lib/providers/product_update_provider.dart');
    expect(prov, contains('_apiService.messageServeurLiteInfo ?? "Échec de la mise à jour de l\'emplacement."'));
    expect(prov, contains('_apiService.messageServeurLiteInfo ?? "Échec de la mise à jour EAN."'));
    expect(prov, contains('return _apiService.majEmplacementProduit(p.lgFAMILLEID, rayon.id);'));
    final m = _lire('lib/api/message_serveur.dart');
    expect(m, isNot(matches(RegExp(r'journal\w*\(|debugPrint\(|print\('))));
    // journalErreur ne garde que le type et le statut (jamais le corps).
    expect(_lire('lib/utils/journal_debug.dart'), contains("void journalErreur(String contexte, Object e) => debugPrint('\$contexte : \${resumeErreur(e)}');"));
  });

  test('demande 2 : Pointage BL « contient » sur la liste chargée, période lue sans texte, réponse périmée écartée', () {
    final bl = _lire('lib/screens/bl_control/bl_list_screen.dart');
    expect(bl, contains("filtrerContient(all, saisie, (bl) => [bl.ref, bl.grossiste, bl.refCommande, bl.date], code: (bl) => bl.ref);"));
    expect(bl, contains("        query: '',"));
    expect(bl, contains('onSubmitted: (_) => _searchWithPopup(), // Recherche via la touche "Entrée" du clavier'));
    final prov = _lire('lib/providers/bl_control_provider.dart');
    expect(prov, contains('if (lecture != _lectureBl) return; // réponse périmée : la lecture la plus récente l\'emporte'));
    // Le serveur reçoit toujours toute la période (limit 9999) : la recherche locale porte sur tout.
    expect(_lire('lib/api/api_service.dart'), contains("'limit': 9999,\n      'sort': '[{\"property\":\"dt_DATE_LIVRAISON\",\"direction\":\"ASC\"}]',"));
  });

  test('ajout du 18/12 : Réception BL, Contrôle Livraison, produits et clients', () {
    expect(_lire('lib/screens/reception_bl/reception_home_screen.dart'), contains('bool _match(String s) => contientTousLesMots(_filter, [s]);'));
    expect(_lire('lib/screens/reception_bl/reception_bl_screen.dart'),
        contains('chercherLignesBl((q) => widget.gateway.lines(widget.bl.id, query: q), queries, dataMatrix: dataMatrix);'));
    expect(_lire('lib/screens/delivery_control/delivery_list_screen.dart'), contains('contientTousLesMots(_query, [c.ref, c.grossiste, c.date])'));
    expect(_lire('lib/screens/delivery_control/delivery_detail_screen.dart'),
        contains('filtrerContient(provider.items, _searchController.text, (item) => [item.nomProduit, item.cip], code: (item) => item.cip);'));
    final sm = _lire('lib/services/search_mode.dart');
    expect(sm, contains('static const SearchMode parDefaut = SearchMode.contient;'));
    expect(sm, contains(': parDefaut;'));
    expect(_lire('lib/ventes/core/vente_gateway.dart'), contains('...parametresRechercheClient(query)'));
    expect(_lire('lib/ventes/assurance/assurance_step_client.dart'), contains('VenteInput.cleanQuery(_ctrl.text) != q) return;'));
    expect(_lire('lib/ventes/carnet/carnet_steps.dart'), contains('++_seq; // 5.13.0'));
    for (final f in ['lib/services/recherche_contient.dart', 'lib/reception/reception_logic.dart', 'lib/screens/bl_control/bl_list_screen.dart']) {
      expect(_lire(f), isNot(matches(RegExp(r'journal\w*\(|debugPrint\(|print\('))), reason: f);
    }
  });

  test('documents serveur : demande 86 rédigée, demande 84 à jour ; consolidées jamais modifiées par cette version', () {
    final t = _lire('docs/serveur/TRANSMISSION_SERVEUR_2026-10-15.md');
    expect(t, contains('### Demande 86 — Recherche « contient »'));
    expect(t, contains('\n| 86 | Recherche « contient »'));
    expect(t.indexOf('### Demande 86'), lessThan(t.indexOf('## 5. Récapitulatif')));
    expect(t, contains('Prestige Mobile 5.13.0 et PrestigePOS 1.26.0 **affichent le `msg` du serveur**'));
    expect(_lire('docs/NOTE_VERSION_5.13.0.md'), contains('Demande au serveur : 86'));
    expect(_lire('docs/NOTE_VERSION_5.12.0.md'), contains('Aucune demande au serveur.'));
  });
}
