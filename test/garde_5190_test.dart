// NON-RÉGRESSION (garde-fous) — Prestige Mobile V3 5.19.0 : Pointage BL, pastilles, écarts qui se compensent,
// explication des écarts, « Rapport » en haut :
//  - version 5.19.0+73 et note ; Prestige Pointage inchangée (1.5.3+13), sans pointage BL ; demandes TestFlight non
//    modifiées ; aucune nouvelle dépendance ; anciennes notes intactes ;
//  - écran : pastilles sous la quantité, suggestion, « Expliquer l'écart » conditionné au droit et au verrou de la
//    5.17.0, « Rapport » dans la barre du haut et plus de bouton en bas ;
//  - PDF : sections après les écarts / à la fin, noir et gris ;
//  - stockage chiffré (flutter_secure_storage), effacement au changement de serveur, capacité de la demande 89 ;
//  - demande 89 dans la transmission (avant le récapitulatif, ligne | 89 |), consolidé non modifié ;
//  - sécurité : rien de journalisé dans le nouveau code.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _lire(String p) => File(p).readAsStringSync();

final _journalisation = RegExp(r'journal\w*\(|debugPrint\(|print\(|\blog\(|JournalTerminal');

void main() {
  test('version 5.19.0+73 puis 5.20.0+74 puis 5.21.0+75 puis 5.22.0+76 puis 5.23.0+77 puis 5.24.0+78 puis 5.25.0+79 puis 5.26.0+80 puis 5.27.0+81 puis 5.28.0+82 (pubspec.yaml) ; note ; Prestige Pointage 1.5.3+13 ; demandes TestFlight inchangées', () {
    expect(RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1), '5.28.0+82');
    expect(_lire('docs/NOTE_VERSION_5.19.0.md'), startsWith('# Prestige Mobile V3 5.19.0+73'));
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('**5.19.0+73**'));
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('Avant : **5.18.0+72**'));
    final p = _lire('android/app/prestigepointage-version.properties');
    expect(RegExp(r'^nomVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '1.5.3');
    expect(RegExp(r'^codeVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '13');
    expect(_lire('ios/DEMANDE_TESTFLIGHT_MOBILE').split('\n').first.trim(), '5.8.1+61');
  });

  test('Prestige Pointage n\'ouvre pas le pointage BL (pas de nouvelle version pour elle)', () {
    for (final f in [File('lib/main_pointage.dart'), ...Directory('lib/prestigepointage').listSync(recursive: true).whereType<File>()]) {
      if (!f.path.endsWith('.dart')) continue;
      expect(f.readAsStringSync(), isNot(matches(RegExp(r'BlDetailScreen|explications_ecarts|ecarts_compenses'))), reason: f.path);
    }
  });

  test('écran : pastilles, suggestion, explication sous conditions, « Rapport » en haut seulement', () {
    final e = _lire('lib/screens/bl_control/bl_detail_screen.dart');
    expect(e, contains('BadgesMouvements(id: item.id, m: m)'));
    expect(e, isNot(contains('IndicateursMouvements(')), reason: 'plus de « -5 » / « +3 » à côté de la saisie');
    expect(e, contains('paire: paires[item.id], peutExpliquer: canEdit && !_saisieBloquee'));
    expect(e, contains('final paires = pairesParLigne(provider.pairesEcarts(_settings.blStockComparisonMode));'));
    expect(e, contains("key: const Key('bl_rapport')"));
    expect(e, contains('_boutonRapport(col, itemsToDisplay, filterName),'));
    expect(e, isNot(contains('bottomNavigationBar:')), reason: 'bouton du bas retiré : une seule action « Rapport »');
    expect(RegExp(r'BlReportScreen\(').allMatches(e), hasLength(1));
    // Aucune correction automatique : la suggestion ne fait que défiler.
    final aller = e.substring(e.indexOf('Future<void> _allerA(String id) async {'), e.indexOf('String _auteur()'));
    expect(aller, isNot(contains('updateCheckedQuantity')));
    // Contrôle réserve : affichage de la 5.10.0 gardé.
    expect(_lire('lib/reserve/reserve_pointage_screen.dart'), contains('IndicateursMouvements(id: id,'));
  });

  test('PDF : paires après les écarts, remarques à la fin, colonne Motif conditionnelle ; noir et gris', () {
    final s = _lire('lib/services/pdf_service.dart');
    expect(s, contains('apresEcarts: [if (paires.isNotEmpty) sectionPairesBl(paires)],'));
    expect(s, contains('if (partie == PartieRapport.ecarts) widgets.addAll(apresEcarts);'));
    expect(s, contains('if (remarques.isNotEmpty) content.add(sectionRemarquesBl(remarques, noms));'));
    expect(s, contains('final avecMotif = toutes.any((l) => motif(l) != null);'));
    expect(s, isNot(matches(RegExp(r'PdfColors\.(red|green|blue|orange|amber|teal)'))));
    expect(s, isNot(contains('couleurVendu')));
    final reception = s.substring(s.indexOf('2. RAPPORT DE CONTRÔLE DE RÉCEPTION'));
    expect(reception, isNot(contains('Motif')));
  });

  test('stockage : chiffré, clé hachée, 60 jours, changement de serveur ; demande 89 branchée', () {
    final x = _lire('lib/reception/explications_ecarts.dart');
    // 5.27.0 : mêmes options, désormais dans la constante stockageParDefaut (partagée avec le coffre des quantités).
    expect(x, contains('static const FlutterSecureStorage stockageParDefaut = FlutterSecureStorage(aOptions: AndroidOptions(encryptedSharedPreferences: true));'));
    expect(x, contains('const Duration dureeConservationExplications = Duration(days: 60);'));
    expect(x, contains('const int longueurMaxCommentaireEcart = 200;')); // 5.20.0 : 120 → 200
    expect(x, contains("'X-Client-Ref': clientRef"));
    expect(x, isNot(contains('package:shared_preferences')), reason: 'jamais en clair');
    expect(_lire('lib/providers/settings_provider.dart'), contains('ExplicationsEcarts.instance.toutEffacer()'));
    expect(_lire('lib/main.dart'), contains('activerExplicationsEcarts();'));
    // 5.23.0 : capacité `explicationsEcartsV2` seulement (contrat définitif du serveur, 23/12).
    expect(_lire('lib/reception/controle_bl_serveur.dart'), contains("explications: j['explicationsEcartsV2'] == true"));
  });

  test('demande 89 : section avant le récapitulatif, ligne | 89 |, points de la session serveur', () {
    final t = _lire('docs/serveur/TRANSMISSION_SERVEUR_2026-10-15.md');
    final d = t.indexOf('### Demande 89 — Pointage BL : explication des écarts');
    expect(d, greaterThan(t.indexOf('### Demande 88')));
    expect(d, lessThan(t.indexOf('## 5. Récapitulatif')));
    expect(t, contains('\n| 89 | Pointage BL : explication des écarts'));
    final section = t.substring(d, t.indexOf('## 5. Récapitulatif'));
    // 5.20.0 (réponse du serveur du 22/12) : « figée à la clôture / 409 BL_CLOS » remplacé par « modifiable et effaçable
    // après entrée en stock » ; 409 BL_OCCUPE et `appareil` ajoutés.
    for (final m in ['GET    v1/reception/{blId}/explications', 'X-Client-Ref', 'BL_OCCUPE', 'explicationsEcarts', '200 caractères',
        'v1/reception/anomalies', 'Qui écrit, qui relit', 'modifiable et effaçable après entrée en stock', 'Où côté web', 'après la fusion des demandes 86 à 88']) {
      expect(section, contains(m), reason: m);
    }
    expect(section, isNot(contains('Reprendre')));
    expect(section, isNot(contains('88.5')));
  });

  test('sécurité : rien de journalisé dans le nouveau code', () {
    for (final f in [
      'lib/reception/explications_ecarts.dart',
      'lib/reception/ecarts_compenses.dart',
      'lib/screens/bl_control/explication_ecart_dialog.dart',
    ]) {
      expect(_lire(f), isNot(matches(_journalisation)), reason: f);
    }
    final p = _lire('lib/providers/bl_control_provider.dart');
    final x = p.substring(p.indexOf('final Map<String, ExplicationEcart> _explications'), p.indexOf('bool get isLoading'));
    expect(x, isNot(matches(_journalisation)));
  });

  test('aucune nouvelle dépendance ; anciennes notes intactes', () {
    final deps = RegExp(r'^dependencies:\n([\s\S]*?)^dev_dependencies:', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1)!;
    final noms = RegExp(r'^  ([a-z_0-9]+):', multiLine: true).allMatches(deps).map((m) => m.group(1)).toList();
    final pos = File('lib/main_pos.dart').existsSync();
    expect(noms, hasLength(pos ? 33 : 32), reason: 'mêmes dépendances qu\'en 5.18.0 : $noms');
    expect(_lire('docs/NOTE_VERSION_5.18.0.md'), startsWith('# Prestige Mobile V3 5.18.0+72'));
    expect(_lire('docs/NOTE_VERSION_5.17.0.md'), startsWith('# Prestige Mobile V3 5.17.0+71'));
  });
}
