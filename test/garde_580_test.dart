// NON-RÉGRESSION (garde-fous) — Prestige Mobile V3 5.8.0 (plan du serveur du 03/12 : contrôle d'une suggestion de
// réserve par pointage ; code partagé avec Prestige Pointage 1.5.0) :
//  - version 5.8.0+60 et note de version ;
//  - pointage : relu (GET {id}/pointage) à chaque ouverture ; stocks réels envoyés en NOMBRES, jamais le théorique ;
//    serveur sans la route : l'ancien contrôle par observation est gardé (aucune route supprimée) ; confirmation dans
//    le bouton, jamais de fenêtre ; aucun texte saisi ni stock journalisé ; droits inchangés ;
//  - code partagé : X-Appareil / X-Appareil-Nom ajoutés seulement aux appels v1/rh/moi* ;
//  - transmission : les deux notices du 03/12 notées, branches et commits du serveur ; fichier consolidé non touché.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _lire(String p) => File(p).readAsStringSync();

void main() {
  test('version 5.8.0+60 puis 5.8.1+61 puis 5.9.0+62 puis 5.10.0+63 puis 5.11.0+64 puis 5.12.0+65 puis 5.13.0+66 puis 5.14.0+67 puis 5.15.0+68 puis 5.15.1+69 puis 5.16.0+70 puis 5.17.0+71 puis 5.18.0+72 puis 5.19.0+73 puis 5.20.0+74 puis 5.21.0+75 puis 5.22.0+76 puis 5.23.0+77 puis 5.24.0+78 puis 5.25.0+79 puis 5.26.0+80 puis 5.27.0+81 puis 5.28.0+82 (pubspec.yaml) ; notes de version', () {
    expect(RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1), '5.28.0+82');
    expect(File('docs/NOTE_VERSION_5.8.0.md').existsSync(), isTrue);
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('**5.8.0+60**'));
  });

  test('pointage : relu à l\'ouverture, nombres envoyés, ancien contrôle gardé (404), aucune fenêtre', () {
    final api = _lire('lib/reserve/reserve_api.dart');
    expect(api, contains("'/suggestion-reserve/\${Uri.encodeComponent(id)}/pointage'"));
    expect(api, contains("'/suggestion-reserve/\${Uri.encodeComponent(id)}/controler', {'observation':"), reason: 'ancien contrôle');
    final regles = _lire('lib/reserve/reserve_pointage.dart');
    expect(regles, contains("{'lg_SUGGESTION_RESERVE_DETAIL_ID': e.key, 'int_STOCK_REEL': e.value}"));
    expect(regles, isNot(contains("'int_STOCK_THEORIQUE': ")), reason: 'le théorique n\'est jamais envoyé');
    final ecran = _lire('lib/reserve/reserve_controle_screen.dart');
    final charger = ecran.substring(ecran.indexOf('Future<void> _charger() async {', ecran.indexOf('class _ReserveControleDetailScreenState')));
    expect(charger.indexOf('widget.api.pointage('), lessThan(charger.indexOf('widget.api.detail(')), reason: 'pointage relu d\'abord');
    expect(ecran, contains('if (routePointageAbsente(e)) {'));
    final vue = _lire('lib/reserve/reserve_pointage_screen.dart');
    expect(vue, isNot(contains('showDialog')), reason: 'confirmation dans le bouton');
    expect(vue, contains('dureeConfirmationPointage = Duration(seconds: 5)'));
    for (final f in ['lib/reserve/reserve_pointage.dart', 'lib/reserve/reserve_pointage_screen.dart']) {
      expect(_lire(f), isNot(contains(RegExp(r'\b(debugPrint|print|journalErreur)\('))), reason: f);
    }
  });

  test('code partagé : en-têtes de l\'appareil seulement sur v1/rh/moi* (voie de la session)', () {
    final m = _lire('lib/rh/mobile_api.dart');
    expect(RegExp(r'entetes: entetesAppareil\(\)').allMatches(m), hasLength(3), reason: 'sonde, appels de la session, envoi brut');
    expect(m.indexOf('entetesAppareil()'), greaterThan(m.indexOf('class MobileApi')));
    final d = _lire('lib/rh/rh_api.dart');
    expect(RegExp(r'\.\.\.\?entetes').allMatches(d), hasLength(1), reason: 'requete() seulement');
    expect(_lire('lib/serveur/client_prestige.dart'), isNot(contains('X-Appareil')));
  });

  test('transmission : notices du 03/12 reçues (branches et commits) ; fichier consolidé non touché', () {
    final t = _lire('docs/serveur/TRANSMISSION_SERVEUR_2026-10-15.md');
    for (final x in ['plan/03122026', 'b8898d03', 'ecdcbfd1', 'PRES-/plan0312-lot-f-facture-ca-500136', 'da381098', '71ec48c0', 'V8.2.1']) {
      expect(t, contains(x));
    }
    expect(_lire('docs/serveur/DEMANDES_SERVEUR_CONSOLIDEES.md'), isNot(contains('b8898d03')));
  });
}
