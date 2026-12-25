// NON-RÉGRESSION (garde-fous) — Prestige Mobile V3 5.20.0 : prix et taux de référence en vente assurance.
//  - version 5.20.0+74 et note ; Prestige Pointage inchangée (1.5.3+13) ; demandes TestFlight non modifiées ;
//  - fonction confinée à la vente assurance : comptant, carnet, borne et Prestige Pointage n'en ont rien ;
//  - routes du serveur telles qu'écrites (app-params, prix-reference/vente/…/ligne/…, /premier, /parts) ;
//  - aucun journal, aucun cache, aucune file d'attente dans le code de la fonction ; aucune part calculée ;
//  - commentaire « Expliquer l'écart » à 200 caractères (demande 89 alignée).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _lire(String p) => File(p).readAsStringSync();

final _journalisation = RegExp(r'journal\w*\(|debugPrint\(|print\(|\blog\(|JournalTerminal');

void main() {
  test('version 5.20.0+74 puis 5.21.0+75 puis 5.22.0+76 puis 5.23.0+77 puis 5.24.0+78 puis 5.25.0+79 puis 5.26.0+80 puis 5.27.0+81 puis 5.28.0+82 (pubspec.yaml) ; note ; Prestige Pointage 1.5.3+13 ; demandes TestFlight inchangées', () {
    expect(RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1), '5.28.0+82');
    final note = _lire('docs/NOTE_VERSION_5.20.0.md');
    expect(note, startsWith('# Prestige Mobile V3 5.20.0+74'));
    expect(note, contains('200 caractères'));
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('**5.20.0+74**'));
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('Avant : **5.19.0+73**'));
    final p = _lire('android/app/prestigepointage-version.properties');
    expect(RegExp(r'^nomVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '1.5.3');
    expect(RegExp(r'^codeVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '13');
    expect(_lire('ios/DEMANDE_TESTFLIGHT_MOBILE').split('\n').first.trim(), '5.8.1+61');
  });

  test('fonction confinée à la vente assurance (comptant, carnet, borne, Prestige Pointage : rien)', () {
    const motif = r'prix_reference|prise_en_charge_panel|LigneSupplement|sousLigne|referencesTp';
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
    // Panier commun : sans les deux nouveaux champs, exactement le panier d'avant.
    final cart = _lire('lib/ventes/prevente/vente_cart.dart');
    expect(cart, contains('if (sousLigne case final t?) _SousLigne(t),'));
    expect(cart, contains('supplement: c.supplement?.call(item)'));
    final etape = _lire('lib/ventes/assurance/assurance_step_produits.dart');
    expect(etape, contains('sousLigne: c.prixReferenceActif ? c.resumePriseEnCharge : null,'));
    expect(etape, contains('supplement: c.prixReferenceActif ? (item) => _priseEnCharge(c, item) : null,'));
  });

  test('routes du serveur telles qu\'écrites ; remiseId null comme net/assurance', () {
    final g = _lire('lib/ventes/core/vente_gateway.dart');
    expect(g, contains("'/app-params/value/\$cle'"));
    expect(g, contains("'/prix-reference/vente/\${Uri.encodeComponent(venteId)}/ligne/\${Uri.encodeComponent(detailId)}'"));
    expect(g, contains("/ligne/\${Uri.encodeComponent(detailId)}/premier'"));
    expect(g, contains("/ligne/\${Uri.encodeComponent(detailId)}/parts'"));
    final r = _lire('lib/ventes/assurance/prix_reference.dart');
    expect(r, contains("'remiseId': null,"));
    for (final c in ['KEY_PRIX_REF_CAISSE', 'KEY_PRISE_EN_CHARGE_TOTALE', 'KEY_PRIX_REF_BASE_PAR_TP']) {
      expect(r, contains("'$c'"));
    }
  });

  test('aucun journal, aucun cache, aucune file d\'attente dans le code de la fonction', () {
    for (final f in [
      'lib/api/models/reference_tp.dart',
      'lib/ventes/assurance/prix_reference.dart',
      'lib/ventes/assurance/prise_en_charge_panel.dart',
    ]) {
      final s = _lire(f);
      expect(s, isNot(matches(_journalisation)), reason: f);
      expect(s, isNot(matches(RegExp(r'SharedPreferences|FlutterSecureStorage|PendingSaleStore|HorsLigne\.instance\.ventes'))), reason: f);
    }
    final c = _lire('lib/ventes/assurance/assurance_controller.dart');
    final section = c.substring(c.indexOf('// 5.20.0 — prix et taux de référence'), c.indexOf('// Fin de vente'));
    expect(section, isNot(matches(_journalisation)));
    expect(section, isNot(contains('SharedPreferences')));
  });

  test('commentaire « Expliquer l\'écart » : 200 caractères partout (code, demande 89)', () {
    expect(_lire('lib/reception/explications_ecarts.dart'), contains('const int longueurMaxCommentaireEcart = 200;'));
    final t = _lire('docs/serveur/TRANSMISSION_SERVEUR_2026-10-15.md');
    final d = t.indexOf('### Demande 89 — Pointage BL');
    // 5.23.0 : la demande 90 (réservation, « 120 s ») suit la 89 : section 89 bornée par elle.
    final section = t.substring(d, t.contains('### Demande 90') ? t.indexOf('### Demande 90') : t.indexOf('## 5. Récapitulatif'));
    expect(section, isNot(contains('120')));
    expect(section, contains('**200 caractères au plus**'));
    expect(t, contains('`commentaire` ≤ 200,'));
  });

  test('demande 89 (réponse du serveur du 22/12) : appareil, DELETE sans corps, 409 BL_OCCUPE, modifiable après stock', () {
    final x = _lire('lib/reception/explications_ecarts.dart');
    expect(x, contains("if (appareil != null && appareil.isNotEmpty) 'appareil': appareil,"));
    expect(x, contains("queryParameters: {if (appareil != null && appareil.isNotEmpty) 'appareil': appareil},"));
    final del = x.substring(x.indexOf('_dio().delete<dynamic>('), x.indexOf('options: _options(clientRef)));', x.indexOf('_dio().delete<dynamic>(')));
    expect(del, isNot(contains('data:')), reason: 'DELETE sans corps');
    expect(x, contains('identifiantAppareilPresence'));
    expect(x, contains("if (code == 'BL_OCCUPE') return IssueExplication.blOccupe;"));
    expect(x, isNot(contains('effacée quand le BL est clos')));
    final t = _lire('docs/serveur/TRANSMISSION_SERVEUR_2026-10-15.md');
    final section = t.substring(t.indexOf('### Demande 89 — Pointage BL'), t.indexOf('## 5. Récapitulatif'));
    for (final m in ['modifiable et effaçable après entrée en stock (décision serveur du 22/12)', 'GET v1/commande/list-bons', 'BL_OCCUPE', '?appareil=…', 'commentaire, appareil}']) {
      expect(section, contains(m), reason: m);
    }
    for (final m in ['figée à la clôture', 'pointageClos', 'BL_CLOS', 'GET v1/commande/bon/list']) {
      expect(section, isNot(contains(m)), reason: m);
    }
  });
}
