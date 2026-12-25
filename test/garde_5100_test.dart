// NON-RÉGRESSION (garde-fous) — Prestige Mobile V3 5.10.0 (retours du pharmacien du 15/12/2026) :
//  - version 5.10.0+63 et note de version ; Prestige Pointage inchangée (1.5.3+13) ; demandes TestFlight non modifiées ;
//  - pointage BL : quantités vendue / entrée à côté de la quantité comptée, relues à l'ouverture et pour la ligne
//    traitée, seulement avec la capacité `mouvementsPointageBl` ; le paramètre « Comparaison » (théorique / machine)
//    est transmis et le stock de référence de l'écart n'a pas changé ;
//  - contrôle réserve : indicateurs seulement si l'entête du pointage annonce `mouvements` ; écart inchangé ;
//  - ticket de prévente assurance / carnet : gabarit local (total brut, part assurance, part client) tant que le
//    serveur n'annonce pas `ticketPreventeTotal` ; prévente comptant inchangée ;
//  - aucune donnée de client ou de patient journalisée par le nouveau code ; demande 81 dans la transmission.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _lire(String p) => File(p).readAsStringSync();

void main() {
  test('version 5.10.0+63 puis 5.11.0+64 puis 5.12.0+65 puis 5.13.0+66 puis 5.14.0+67 puis 5.15.0+68 puis 5.15.1+69 puis 5.16.0+70 puis 5.17.0+71 puis 5.18.0+72 puis 5.19.0+73 puis 5.20.0+74 puis 5.21.0+75 puis 5.22.0+76 puis 5.23.0+77 puis 5.24.0+78 puis 5.25.0+79 puis 5.26.0+80 puis 5.27.0+81 puis 5.28.0+82 (pubspec.yaml) ; note ; Prestige Pointage 1.5.3+13 ; demandes TestFlight inchangées', () {
    expect(RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1), '5.28.0+82');
    expect(File('docs/NOTE_VERSION_5.10.0.md').existsSync(), isTrue);
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('**5.10.0+63**'));
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('Avant : **5.9.0+62**'));
    final p = _lire('android/app/prestigepointage-version.properties');
    expect(RegExp(r'^nomVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '1.5.3');
    expect(RegExp(r'^codeVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '13');
    expect(_lire('ios/DEMANDE_TESTFLIGHT_MOBILE').split('\n').first.trim(), '5.8.1+61');
  });

  test('pointage BL : indicateurs à côté de la quantité, relus à l\'ouverture et pour la ligne traitée, capacité requise', () {
    final e = _lire('lib/screens/bl_control/bl_detail_screen.dart');
    // 5.19.0 : pastilles « Vendu n » / « Entré n » sous la quantité (même capacité, mêmes valeurs).
    expect(e, contains('final m = ControleBlServeur.instance.mouvementsPointage ? provider.mouvement(item.id) : null;'));
    expect(e, contains('BadgesMouvements(id: item.id, m: m)'));
    expect(e, contains('_provider.chargerMouvements(comparaison: _settings.blStockComparisonMode);'));
    expect(e, contains('_provider.chargerMouvements(comparaison: _settings.blStockComparisonMode, detailId: item.id);'));
    expect(RegExp(r'if \(ok\) _ligneTraitee\(item\);').allMatches(e), hasLength(2), reason: 'saisie dans la ligne et saisie rapide après un scan');
    // Stock de référence de l'écart et de la confirmation : inchangé.
    expect(e, contains("_settings.blStockComparisonMode == 'machine' ? item.stockFinal : item.stockFinalTheorique;"));
    final p = _lire('lib/providers/bl_control_provider.dart');
    expect(p, contains('HorsLigne.instance.offline || !ControleBlServeur.instance.mouvementsPointage) return false;'), reason: '5.18.0 : chargerMouvements renvoie false (rien lu)');
    final a = _lire('lib/api/api_service.dart');
    expect(a, contains("'/commande/bon/\${Uri.encodeComponent(blId)}/mouvements'"));
    expect(a, contains('ControleBlServeur.instance.mouvementsAbsents();'));
    expect(a, contains('extra: {IntercepteurSession.cleRejouee: true}));\n      final s = r.statusCode ?? 0;\n      if (s == 404 || s == 405 || s == 501) {'));
    final c = _lire('lib/reception/controle_bl_serveur.dart');
    expect(c, contains("mouvements: j['mouvementsPointageBl'] == true"));
    final m = _lire('lib/reception/mouvements_pointage.dart');
    expect(m, contains("String referenceMouvements(String comparaison) => comparaison == 'machine' ? 'MACHINE' : 'THEORIQUE';"));
    expect(m, contains("if (reference == 'MACHINE' && lignesLuesLe != null) 'depuis': heureIso(lignesLuesLe),"));
  });

  test('contrôle réserve : seulement si l\'entête annonce la route ; écart inchangé', () {
    final c = _lire('lib/reserve/reserve_controle_screen.dart');
    expect(c, contains('chargerMouvements: p.mouvements ? _chargeurMouvements(p) : null,'));
    final v = _lire('lib/reserve/reserve_pointage_screen.dart');
    expect(v, contains('final ecart = valeur == null ? null : valeur - (l.theorique ?? 0);'));
    expect(v, contains('IndicateursMouvements(id: id, m: widget.chargerMouvements == null ? null : _mouvements[id], taille: 16),'));
    expect(_lire('lib/reserve/reserve_pointage.dart'), contains("mouvements: booleen(e['mouvements']),"));
  });

  test('ticket de prévente assurance : gabarit local (total) sans la capacité ; comptant inchangé', () {
    final r = _lire('lib/services/receipt_service.dart');
    expect(r, contains('ImpressionTicket.preventeTiersPayantParServeur(context) &&\n          await ImpressionTicket.parServeur(context, type: TypeTicketServeur.prevente'));
    expect(r, contains("'Total Brut: \${Constants.formatNumber(saleSummary.montant)}'"));
    expect(RegExp(r'preventeTiersPayantParServeur').allMatches(r), hasLength(1), reason: 'prévente comptant : image du serveur comme avant');
    expect(_lire('lib/services/ticket_serveur.dart'), contains("corps is Map && corps['ticketPreventeTotal'] == true"));
    expect(_lire('lib/horsligne/routes_app_vente.dart'), contains('TicketServeur.noterCapacites(serveur, a.body);'));
  });

  test('aucune journalisation dans le nouveau code ; demande 81 dans la transmission', () {
    for (final f in ['lib/reception/mouvements_pointage.dart']) {
      expect(_lire(f), isNot(matches(RegExp(r'journal\w*\(|debugPrint\(|print\('))), reason: f);
    }
    final a = _lire('lib/api/api_service.dart');
    final debut = a.indexOf('Future<Map<String, MouvementsLigne>?> getMouvementsPointageBl(');
    final bloc = a.substring(debut, a.indexOf('Future<bool> postBonItemCheckedQuantity(', debut));
    expect(bloc, isNot(contains('journal')));
    final t = _lire('docs/serveur/TRANSMISSION_SERVEUR_2026-10-15.md');
    expect(t, contains('### Demande 81 — Pointage BL et contrôle réserve : quantités vendue et entrée par ligne'));
    expect(t, contains('| 81 |'));
  });
}
