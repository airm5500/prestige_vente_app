// NON-RÉGRESSION (garde-fous) — Prestige Mobile V3 5.25.0 : une écriture saisie par un utilisateur ne part jamais sous la
// session d'un autre utilisateur ; rien n'est perdu.
//  - version 5.25.0+79 et note ; Prestige Pointage inchangée (1.5.3+13) ; demandes TestFlight non modifiées ; anciennes
//    notes intactes ;
//  - auteur local vérifié avant tout envoi en attente (quantités, explications) et à l'envoi de la requête (zone de
//    l'auteur, refus sans réseau) ; pas de rejeu par l'intercepteur de session sous un autre utilisateur ;
//  - textes affichés (jamais de nom) ; confirmation avant l'envoi d'une explication sans auteur ;
//  - sécurité : l'identifiant de l'auteur n'est ajouté à aucune requête et n'est jamais journalisé ;
//  - hors périmètre : file hors ligne du stock et EtatLocalVente non touchées.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _lire(String p) => File(p).readAsStringSync();

final _journalisation = RegExp(r'journal\w*\(|debugPrint\(|print\(|\blog\(|JournalTerminal\.instance\.(ajouter|noter)');

String _section(String s, String debut, String fin) => s.substring(s.indexOf(debut), s.indexOf(fin, s.indexOf(debut)));

void main() {
  test('version 5.25.0+79 puis 5.26.0+80 puis 5.27.0+81 puis 5.28.0+82 (pubspec.yaml) ; note ; Prestige Pointage 1.5.3+13 ; demandes TestFlight inchangées', () {
    expect(RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1), '5.28.0+82');
    final note = _lire('docs/NOTE_VERSION_5.25.0.md');
    expect(note, startsWith('# Prestige Mobile V3 5.25.0+79'));
    for (final m in [
      'Saisie par un autre utilisateur : non envoyée',
      'Auteur inconnu : non envoyée',
      'Envoyer sous votre nom ?',
      'IntercepteurSession',
      'lib/horsligne/stock/',
      'EtatLocalVente',
    ]) {
      expect(note, contains(m), reason: m);
    }
    expect(_lire('docs/NOTE_VERSION_5.24.0.md'), startsWith('# Prestige Mobile V3 5.24.0+78'), reason: 'ancienne note intacte');
    expect(_lire('docs/NOTE_VERSION_5.23.0.md'), startsWith('# Prestige Mobile V3 5.23.0+77'), reason: 'ancienne note intacte');
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('**5.25.0+79**'));
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('Avant : **5.24.0+78**'));
    final p = _lire('android/app/prestigepointage-version.properties');
    expect(RegExp(r'^nomVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '1.5.3');
    expect(RegExp(r'^codeVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '13');
    expect(_lire('ios/DEMANDE_TESTFLIGHT_MOBILE').split('\n').first.trim(), '5.8.1+61');
  });

  test('quantités : auteur vérifié avant l\'envoi et à la requête ; « Réessayer » seulement celles de l\'utilisateur connecté', () {
    final q = _lire('lib/providers/quantity_sync.dart');
    final envoi = _section(q, 'Future<bool> _send(', 'Future<int> retryUnsynced(');
    // 5.27.0 : même vérification, après la fin d'une éventuelle relecture du compte (relue).
    expect(envoi.indexOf('if (!relue || auteur != utilisateurConnecte()) {'), greaterThan(0));
    expect(envoi.indexOf('if (!relue || auteur != utilisateurConnecte()) {'), lessThan(envoi.indexOf('await UtilisateurSession.sousAuteur(auteur, post)')));
    final reessai = _section(q, 'Future<int> retryUnsynced(', 'void clearUnsynced()');
    expect(reessai, contains('_auteurs[e.key] != moi) continue;'));
    expect(q, isNot(matches(_journalisation)));
    final ecran = _lire('lib/screens/bl_control/bl_detail_screen.dart');
    expect(ecran, contains('_auteurEcran = UtilisateurSession.id;'));
    expect(ecran, contains('Future.microtask(() => provider.updateCheckedQuantity(item.id, quantity, auteur: auteur));'));
    expect(RegExp(r'updateCheckedQuantity\(item\.id, \w+, auteur: _auteurEcran\)').allMatches(ecran), hasLength(2));
  });

  test('requête d\'une écriture en attente refusée sans réseau si l\'utilisateur connecté n\'est pas l\'auteur', () {
    final u = _lire('lib/api/utilisateur_session.dart');
    // 5.27.0 : onRequest devient asynchrone (attente de la fin d'une relecture du compte) ; même vérification.
    final req = _section(u, '  Future<void> onRequest(RequestOptions options, RequestInterceptorHandler handler) async {', '  @override\n  void onResponse(');
    expect(req.indexOf('if (attendu != null && attendu.id != id) {'), lessThan(req.indexOf('options.headers[UtilisateurSession.entete] = id;')));
    expect(req, contains('handler.reject(DioException(requestOptions: options, type: DioExceptionType.cancel, error: const AutreUtilisateur()))'));
    expect(u, isNot(matches(_journalisation)));
  });

  test('IntercepteurSession : pas de rejeu sous un autre utilisateur, sans retour à la connexion', () {
    final s = _lire('lib/api/session_expiree.dart');
    final rejeu = _section(s, 'Future<Response<dynamic>?> _rejouer(RequestOptions o) async {', '\n  }\n');
    final garde = rejeu.indexOf('if (o.extra[UtilisateurSession.cleOrigine] != _utilisateur()) {');
    expect(garde, greaterThan(0));
    expect(garde, lessThan(rejeu.indexOf('dio.fetch')));
    expect(_section(rejeu, 'if (o.extra[UtilisateurSession.cleOrigine]', 'final headers'), isNot(contains('deconnecter')));
    expect(s, contains('options.extra.putIfAbsent(UtilisateurSession.cleOrigine, () => _utilisateur());'));
  });

  test('explications : auteur local, aucun envoi automatique d\'une entrée d\'un autre ou sans auteur, confirmation', () {
    final x = _lire('lib/reception/explications_ecarts.dart');
    expect(_section(x, 'Future<int> envoyerEnAttente(', 'Future<bool> adopter('), contains('if (blocage(l) != BlocageExplication.aucun) continue;'));
    expect(_section(x, 'Future<bool> _reprendre(', 'Future<ResultatExplication> enregistrer('), contains('blocage(l) == BlocageExplication.aucun'));
    expect(x, contains("autreUtilisateur => 'Saisie par un autre utilisateur : non envoyée',"));
    expect(x, contains("auteurInconnu => 'Auteur inconnu : non envoyée',"));
    // Corps des requêtes inchangés : l'auteur local n'y est jamais.
    final api = _section(x, 'class DioExplicationsEcartsApi', '// Service : serveur (demande 89) ou terminal');
    expect(api, isNot(contains('saisiPar')));
    expect(_section(x, '  String toString() =>', '}\n'), isNot(contains('saisiPar')));
    final ecran = _lire('lib/screens/bl_control/bl_detail_screen.dart');
    final envoi = _section(ecran, 'Future<void> _envoyerSansAuteur(', 'Widget _motif(');
    expect(envoi, contains("const Text('Envoyer sous votre nom ?')"));
    expect(envoi.indexOf('if (ok != true || !mounted) return;'), lessThan(envoi.indexOf('envoyerExplicationSansAuteur')));
  });

  test('sécurité et périmètre : aucun identifiant ajouté aux requêtes, file du stock et EtatLocalVente non touchées', () {
    expect(_lire('lib/api/api_service.dart'), isNot(contains('saisiPar')));
    expect(_lire('lib/api/api_service.dart'), isNot(contains('sousAuteur')));
    for (final f in Directory('lib/horsligne/stock').listSync().whereType<File>()) {
      final t = f.readAsStringSync();
      expect(t, isNot(contains('sousAuteur')), reason: f.path);
      expect(t, isNot(contains('saisiPar')), reason: f.path);
    }
    expect(_lire('lib/providers/auth_provider.dart'), isNot(contains('sousAuteur')));
  });

  test('CI et catégories : nouveaux fichiers listés', () {
    final ci = _lire('.github/workflows/build-apk.yml');
    final cat = _lire('test/categories.json');
    for (final (f, c) in [
      ('test/ecritures_auteur_5250_integration_test.dart', 'integration'),
      ('test/ecritures_auteur_5250_ecrans_test.dart', 'ecrans'),
      ('test/garde_5250_test.dart', 'non_regression'),
    ]) {
      expect(ci, contains(' $f'), reason: f);
      expect(cat, contains('"$f": "$c"'), reason: f);
    }
    expect(_lire('test/README.md'), contains('| 5.25.0 : **une écriture saisie par un utilisateur ne part jamais sous la session d\'un autre'));
  });
}
