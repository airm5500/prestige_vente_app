// NON-RÉGRESSION (garde-fous) — Prestige Mobile V3 5.28.0 : prix de référence à la caisse, réponse du serveur du
// 25/12/2026 (corrections serveur 1, 3 et 5 proposées, pas encore livrées).
//  - version 5.28.0+82 et note (section « Réponse du serveur du 25/12/2026 ») ; Prestige Pointage inchangée (1.5.3+13) ;
//    demandes TestFlight non modifiées ; anciennes notes intactes ;
//  - textes exacts ; « plafonné » absent des écrans de la répartition (les plafonds de taux à 100 % du ticket et du pied
//    de vente ne sont pas touchés) ;
//  - le téléphone ne calcule aucune part ; aucun journal, aucun cache durable ; aucune route nouvelle ;
//  - fonction confinée à la vente assurance (comptant, crédit, carnet, borne, Prestige Pointage n'en ont rien).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/models/reference_tp.dart';
import 'package:prestige_vente_app/ventes/assurance/assurance_controller.dart';
import 'package:prestige_vente_app/ventes/assurance/prix_reference.dart';

String _lire(String p) => File(p).readAsStringSync();

final _journalisation = RegExp(r'journal\w*\(|debugPrint\(|print\(|\blog\(|JournalTerminal');

String _section(String s, String debut, String fin) => s.substring(s.indexOf(debut), s.indexOf(fin, s.indexOf(debut)));

void main() {
  test('version 5.28.0+82 (pubspec.yaml) ; note ; Prestige Pointage 1.5.3+13 ; demandes TestFlight inchangées', () {
    expect(RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1), '5.28.0+82');
    final note = _lire('docs/NOTE_VERSION_5.28.0.md');
    expect(note, startsWith('# Prestige Mobile V3 5.28.0+82'));
    for (final m in [
      '## Réponse du serveur du 25/12/2026',
      'proposées, pas encore livrées',
      'passe déjà en premier sur cette ligne.',
      'Les montants seront affichés une fois le prix enregistré.',
      'Répartition enregistrée',
      '· avant son plafond',
      'Prise en charge enregistrée, mais le net à payer n\'a pas été recalculé.',
      'KEY_PRIX_REF_BASE_PAR_TP',
    ]) {
      expect(note, contains(m), reason: m);
    }
    for (final n in ['1', '2', '3', '4', '5', '6', '7']) {
      expect(note, contains('\n$n. **'), reason: 'point $n de la réponse du serveur');
    }
    expect(_lire('docs/NOTE_VERSION_5.27.0.md'), startsWith('# Prestige Mobile V3 5.27.0+81'), reason: 'ancienne note intacte');
    expect(_lire('docs/NOTE_VERSION_5.21.0.md'), contains('· plafonné'), reason: 'ancienne note intacte');
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('**5.28.0+82**'));
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('Avant : **5.27.0+81**'));
    final p = _lire('android/app/prestigepointage-version.properties');
    expect(RegExp(r'^nomVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '1.5.3');
    expect(RegExp(r'^codeVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '13');
    expect(_lire('ios/DEMANDE_TESTFLIGHT_MOBILE').split('\n').first.trim(), '5.8.1+61');
  });

  test('textes exacts', () {
    const a = ReferenceTp(detailId: 'L1', tpId: 'TP-A', compteTpId: 'CPT-A', libelle: 'ASSUREUR A', valeur: 1000, taux: 100, defaut: false, premier: true);
    expect(dejaEnPremier(a), 'ASSUREUR A passe déjà en premier sur cette ligne.');
    expect(montantsApresEnregistrement, 'Les montants seront affichés une fois le prix enregistré.');
    expect(AssuranceController.netNonRecu,
        'Prise en charge enregistrée, mais le net à payer n\'a pas été recalculé. Encaissement impossible tant qu\'il n\'est pas à jour : touchez « Réessayer ».');
  });

  test('« plafonné » absent des écrans de la répartition ; plafonds de taux à 100 % non touchés', () {
    for (final f in ['lib/ventes/prevente/vente_cart.dart', 'lib/ventes/assurance/prise_en_charge_panel.dart', 'lib/ventes/assurance/prix_reference.dart']) {
      final s = _lire(f);
      expect(s, isNot(contains("'plafonné")), reason: f);
      expect(s, isNot(contains(' · plafonné\'')), reason: f);
    }
    expect(RegExp(r"text: ' · avant son plafond'").allMatches(_lire('lib/ventes/prevente/vente_cart.dart')), hasLength(1));
    expect(RegExp(r"text: ' · avant son plafond'").allMatches(_lire('lib/ventes/assurance/prise_en_charge_panel.dart')), hasLength(1));
    expect(_lire('lib/ventes/assurance/prix_reference.dart'), contains("final plafond = p.plafonne ? ' avant son plafond' : '';"));
  });

  test('aucune part calculée, aucun journal, aucun cache durable dans le code 5.28', () {
    final c = _lire('lib/ventes/assurance/assurance_controller.dart');
    final section = _section(c, '// 5.20.0 — prix et taux de référence', '// Fin de vente');
    expect(section, isNot(matches(_journalisation)));
    expect(section, isNot(matches(RegExp(r'SharedPreferences|FlutterSecureStorage|PendingSaleStore'))));
    final calcul = RegExp(r'(\.part|\.demande|\.avant)\s*[-+*/%]|\.fold\(|\.reduce\(');
    expect(section, isNot(matches(calcul)));
    final p = _lire('lib/ventes/assurance/prise_en_charge_panel.dart');
    expect(p, isNot(matches(_journalisation)));
    expect(p, isNot(matches(calcul)));
    final garde = _section(c, 'Future<void> _remember() async {', '\n  }\n');
    expect(garde, isNot(contains('parts')));
    final g = _lire('lib/ventes/core/vente_gateway.dart');
    final apercu = _section(g, 'Future<ApercuPremier?> apercuPremier({', '\n  }\n');
    expect(apercu, isNot(matches(_journalisation)));
    expect(apercu, contains('_dio.post<dynamic>('));
    expect(apercu, isNot(matches(RegExp(r'_dio\.(put|delete|get)'))));
    expect(apercu, contains("'/prix-reference/vente/\${Uri.encodeComponent(venteId)}/ligne/\${Uri.encodeComponent(detailId)}/parts'"));
  });

  test('aucune route nouvelle : les chemins prix-reference sont ceux de la 5.21', () {
    final g = _lire('lib/ventes/core/vente_gateway.dart');
    final chemins = RegExp(r"'/prix-reference/[^']*'").allMatches(g).map((m) => m.group(0)).toSet();
    expect(chemins, {
      "'/prix-reference/vente/\${Uri.encodeComponent(venteId)}/ligne/\${Uri.encodeComponent(detailId)}'",
      "'/prix-reference/vente/\${Uri.encodeComponent(venteId)}/ligne/\${Uri.encodeComponent(detailId)}/premier'",
      "'/prix-reference/vente/\${Uri.encodeComponent(venteId)}/ligne/\${Uri.encodeComponent(detailId)}/parts'",
    });
  });

  test('fonction confinée à la vente assurance', () {
    const motif = r'apercuPremier|apercuDuPlan|netNonRecu|montantsApresEnregistrement|dejaEnPremier|ApercuPremier';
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
    // Le blocage du point 5 ne vit que dans la saisie de prise en charge (finishBlockedReason inchangé).
    final c = _lire('lib/ventes/assurance/assurance_controller.dart');
    expect(RegExp(r'netNonRecu').allMatches(c), hasLength(2), reason: 'déclaration + un seul usage');
    expect(_section(c, 'String? get finishBlockedReason {', '\n  }\n'), isNot(contains('netNonRecu')));
  });
}
