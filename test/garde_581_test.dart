// NON-RÉGRESSION (garde-fous) — Prestige Mobile V3 5.8.1 (écran de vente sur un téléphone en paysage) :
//  - version 5.8.1+61 (puis 5.9.0+62) et note de version ; Prestige Pointage inchangée (1.5.2+12) ;
//  - vente : en paysage (hors tablette côte à côte) les zones au-dessus du panier défilent (NestedScrollView), le pied
//    tient sur une ligne ; en portrait, la colonne d'avant est gardée telle quelle (zones puis panier étendu) ;
//  - outil des captures des boutiques : l'écran de vente est capturé, plus aucun débordement toléré.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _lire(String p) => File(p).readAsStringSync();

void main() {
  test('version 5.8.1+61 puis 5.9.0+62 puis 5.10.0+63 puis 5.11.0+64 puis 5.12.0+65 puis 5.13.0+66 puis 5.14.0+67 puis 5.15.0+68 puis 5.15.1+69 puis 5.16.0+70 puis 5.17.0+71 puis 5.18.0+72 puis 5.19.0+73 puis 5.20.0+74 puis 5.21.0+75 puis 5.22.0+76 puis 5.23.0+77 puis 5.24.0+78 puis 5.25.0+79 puis 5.26.0+80 puis 5.27.0+81 puis 5.28.0+82 (pubspec.yaml) ; notes de version ; Prestige Pointage 1.5.2+12 inchangée (puis 1.5.3+13 : icône)', () {
    expect(RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1), '5.28.0+82');
    expect(File('docs/NOTE_VERSION_5.8.1.md').existsSync(), isTrue);
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('**5.8.1+61**'));
    final p = _lire('android/app/prestigepointage-version.properties');
    expect(RegExp(r'^nomVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '1.5.3');
    expect(RegExp(r'^codeVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '13');
    expect(_lire('ios/DEMANDE_TESTFLIGHT_POINTAGE').split('\n').first.trim(), anyOf('1.5.2+12', '1.5.3+13'), reason: '1.5.3 : demande d\'envoi dans un commit séparé');
  });

  test('vente : zones qui défilent en paysage seulement, colonne d\'avant en portrait', () {
    final layout = _lire('lib/ventes/common/vente_layout.dart');
    expect(layout, contains('return s.width > s.height && !venteSplit(context);'));
    final v = _lire('lib/ventes/prevente/vente_screen.dart');
    expect(v, contains('final paysage = !split && venteTelephonePaysage(context);'));
    expect(v, contains("key: const ValueKey('vente-defilement-paysage'),"));
    expect(v, contains('headerSliverBuilder: (_, __) => [SliverToBoxAdapter(child: Column(mainAxisSize: MainAxisSize.min, children: zones))],'));
    expect(v, contains(': Column(children: [...zones, Expanded(child: panier)]);'), reason: 'portrait : colonne d\'avant');
    expect(v, contains('steps: paysage ? null : StepsBar('));
    // Remise toujours dans les zones (atteignable), Prévente / Encaisser toujours dans le pied fixe.
    final zones = v.substring(v.indexOf('final zones = <Widget>['), v.indexOf('final panier = VenteCart('));
    expect(zones, contains('RemiseVenteZone(hote: c, enabled: !_paying)'));
    final pied = v.substring(v.indexOf('  Widget _footer(VenteController c) {'));
    expect(pied, contains("key: const ValueKey('vente-encaisser'),"));
    expect(pied, contains("key: const ValueKey('vente-enregistrer-prevente'),"));
  });

  test('captures des boutiques : écran de vente capturé, aucun débordement toléré', () {
    final c = _lire('test/outils/captures_boutique_test.dart');
    expect(c, contains("'2_vente'"));
    expect(c, isNot(contains("contains('overflowed')")));
    expect(File('test/vente_paysage_581_ergonomie_test.dart').existsSync(), isTrue);
  });
}
