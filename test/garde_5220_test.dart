// NON-RÉGRESSION (garde-fous) — Prestige Mobile V3 5.22.0 : intégration des demandes serveur 86, 87 et 88.
//  - version 5.22.0+76 et note ; Prestige Pointage inchangée (1.5.3+13) ; demandes TestFlight non modifiées ; anciennes
//    notes intactes ; demande 89 NON intégrée (aucun nom de champ figé) ;
//  - 88 : réservation SEULEMENT si `reservationBl` est annoncé ; DELETE sans corps (appareil en paramètre d'URL) ;
//    `appareil` dans le corps des quantités pointées seulement avec l'annonce (sinon l'appel d'avant, inchangé) ; pas
//    de « Reprendre » ; libération par le détenteur seulement ;
//  - 87 : mode compatible de la messagerie inchangé (aucun appel à `a-signaler`, aucune lecture de `version` nouvelle) ;
//  - sécurité : rien de journalisé dans le nouveau code (ni nom, ni appareil, ni texte de message) ;
//  - test E2 de la messagerie indépendant de l'heure (horloge injectée).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _lire(String p) => File(p).readAsStringSync();

final _journalisation = RegExp(r'journal\w*\(|debugPrint\(|print\(|\blog\(|JournalTerminal\.instance\.(ajouter|noter)');

String _section(String s, String debut, String fin) => s.substring(s.indexOf(debut), s.indexOf(fin, s.indexOf(debut)));

void main() {
  test('version 5.22.0+76 puis 5.23.0+77 puis 5.24.0+78 puis 5.25.0+79 puis 5.26.0+80 puis 5.27.0+81 puis 5.28.0+82 (pubspec.yaml) ; note ; Prestige Pointage 1.5.3+13 ; demandes TestFlight inchangées', () {
    expect(RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1), '5.28.0+82');
    final note = _lire('docs/NOTE_VERSION_5.22.0.md');
    expect(note, startsWith('# Prestige Mobile V3 5.22.0+76'));
    for (final m in ['reservationBl', 'Demande 86', 'Demande 87', 'Demande 88', 'Demande 89', '2da87acef', 'messagerie_5160_ecrans_test', '00:10', '23:55']) {
      expect(note, contains(m), reason: m);
    }
    expect(_lire('docs/NOTE_VERSION_5.21.0.md'), startsWith('# Prestige Mobile V3 5.21.0+75'), reason: 'ancienne note intacte');
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('**5.22.0+76**'));
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('Avant : **5.21.0+75**'));
    final p = _lire('android/app/prestigepointage-version.properties');
    expect(RegExp(r'^nomVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '1.5.3');
    expect(RegExp(r'^codeVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '13');
    expect(_lire('ios/DEMANDE_TESTFLIGHT_MOBILE').split('\n').first.trim(), '5.8.1+61');
  });

  test('88 : réservation seulement avec l\'annonce ; DELETE sans corps ; appareil des quantités seulement avec l\'annonce ; pas de « Reprendre »', () {
    final c = _lire('lib/reception/controle_bl_serveur.dart');
    expect(c, contains("reservation: j['reservationBl'] == true"));
    expect(c, contains("_appliquer(false, '', mouvements: false, explications: false, reservation: false);"), reason: '404 / 405 / 501 : capacité retirée');
    final p = _lire('lib/reception/presence_bl.dart');
    expect(p, contains('static bool Function() reservation = () => ControleBlServeur.instance.reservationBl;'));
    expect(p, contains('bool get modeReservation => _reservation() && !_reservationAbsente;'));
    expect(p, contains('if (modeReservation) {'));
    final liberer = _section(p, 'Future<bool> liberer(String blId, {required String appareil}) async {', '\n  }\n');
    expect(liberer, contains("queryParameters: {'appareil': appareil}"));
    expect(liberer, isNot(contains('data:')), reason: 'Payara refuse en 400 tout DELETE qui porte un corps');
    expect(RegExp(r'_liberer\(app\)').allMatches(p), hasLength(2), reason: 'détenteur qui quitte, réservation accordée après le départ');
    expect(p, contains('if (_detenteur && app != null) _liberer(app);'));
    expect(p, contains("if (r.issue == IssuePresence.ok) _liberer(app);"));
    expect(p, contains('if (api == null || !reservation()) return null;'), reason: 'appareil d\'écriture : seulement avec l\'annonce');
    final prov = _lire('lib/providers/bl_control_provider.dart');
    expect(prov, contains('if (appareil == null) return _apiService.postBonItemCheckedQuantity(detailId: detailId, quantity: quantity);'));
    final a = _lire('lib/api/api_service.dart');
    expect(a, contains('Future<bool> postBonItemCheckedQuantity({ required String detailId, required int quantity, }) async { try { final response = await _dio.post( \'/commande/bon/items/checked-quantities\', data: { "id": detailId, "checked": true, "checkedQuantity": quantity}, );'),
        reason: 'appel d\'avant inchangé (serveur sans l\'annonce)');
    for (final f in ['lib/reception/presence_bl.dart', 'lib/screens/bl_control/bl_detail_screen.dart']) {
      // Aucune route ni aucun libellé « Reprendre » (88.5 non retenue) ; les commentaires peuvent le citer.
      final code = _lire(f).split('\n').where((l) => !l.trimLeft().startsWith('//')).join('\n');
      expect(code, isNot(contains('reprendre')), reason: '$f : 88.5 non retenue');
      expect(code, isNot(contains('Reprendre')), reason: f);
    }
    final ecran = _lire('lib/screens/bl_control/bl_detail_screen.dart');
    expect(ecran, contains('final capacites = ControleBlServeur.instance.relire();'));
    expect(ecran, contains('if (g.occupantSurCeTerminal) ...['));
  });

  test('87 : mode compatible inchangé ; champs lus seulement s\'ils sont présents', () {
    final m = _lire('lib/messagerie/messagerie_modeles.dart');
    expect(m, contains("personnes: j['destinataires'] is num ? (j['destinataires'] as num).toInt() : null,"));
    expect(m, contains("extrait: j['extrait'] is String && (j['extrait'] as String).isNotEmpty ? j['extrait'] as String : null,"));
    expect(m, contains("if (p == 0) return 'aucun destinataire';"));
    final s = _lire('lib/messagerie/messagerie_service.dart');
    expect(s, isNot(contains('reservationBl')));
  });

  test('86 : aucun changement d\'appel (le serveur change seul la comparaison)', () {
    final s = _lire('lib/services/search_mode.dart');
    expect(s, contains("return words.isEmpty ? '' : '%\${words.join('%')}';"));
    expect(s, contains("return {'query': envoye, 'mode': 'contient'};"));
  });

  test('89 non intégrée en 5.22 (intégrée en 5.23.0, garde_5230) : la réservation n\'en dépend pas', () {
    // 5.23.0 : `explicationsEcartsV2` est lu par controle_bl_serveur.dart et explications_ecarts.dart (contrat définitif du
    // 23/12) ; la réservation du BL (demande 88) reste indépendante de la demande 89.
    expect(_lire('lib/reception/presence_bl.dart'), isNot(contains('explicationsEcartsV2')));
  });

  test('sécurité : rien de journalisé dans le nouveau code (ni nom, ni appareil, ni texte de message)', () {
    final p = _lire('lib/reception/presence_bl.dart');
    expect(p, isNot(matches(_journalisation)));
    final a = _lire('lib/api/api_service.dart');
    final bloc = _section(a, 'Future<ReponseReservation?> postBonItemCheckedQuantityReserve(', 'Future<List<Rayon>> getRayons()');
    expect(RegExp(r'journal\w*\(').allMatches(bloc).map((m) => bloc.substring(m.start, bloc.indexOf(';', m.start))).toList(),
        ["journalErreur('Error posting BL checked quantity', e)"], reason: 'type et statut seulement, jamais le corps');
    final prov = _section(_lire('lib/providers/bl_control_provider.dart'), 'ReponseReservation? _refusOccupe;', 'Future<int> retryUnsyncedQuantities()');
    expect(prov, isNot(matches(_journalisation)));
    final modeles = _lire('lib/messagerie/messagerie_modeles.dart');
    expect(modeles, isNot(matches(_journalisation)));
  });

  test('test E2 de la messagerie indépendant de l\'heure : horloge injectée', () {
    final t = _lire('test/messagerie_5160_ecrans_test.dart');
    expect(t, contains('horlogeMessagerie = () => _midi;'));
    expect(t, isNot(contains('DateTime.now().subtract(const Duration(minutes: 30))')));
    expect(_lire('lib/messagerie/messagerie_modeles.dart'), contains('final n = maintenant ?? horlogeMessagerie();'));
  });

  test('aucune nouvelle dépendance', () {
    final deps = RegExp(r'^dependencies:\n([\s\S]*?)^dev_dependencies:', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1)!;
    final noms = RegExp(r'^  ([a-z_0-9]+):', multiLine: true).allMatches(deps).map((m) => m.group(1)).toList();
    final pos = File('lib/main_pos.dart').existsSync();
    expect(noms, hasLength(pos ? 33 : 32), reason: '$noms');
  });
}
