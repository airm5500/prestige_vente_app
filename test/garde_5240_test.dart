// NON-RÉGRESSION (garde-fous) — Prestige Mobile V3 5.24.0 : libération du BL sous la bonne session au changement
// d'utilisateur (demande 90 : le serveur libère la réservation de l'utilisateur connecté).
//  - version 5.24.0+78 et note (section « Demande 90 : réponse du serveur ») ; Prestige Pointage inchangée (1.5.3+13) ;
//    demandes TestFlight non modifiées ; anciennes notes intactes ;
//  - délai nommé de 2,5 s ; libération AVANT POST v1/user/logout et POST v1/user/auth ; aucun DELETE quand la session est
//    déjà fermée (expiration, 409 sessionChangee) ; garde-fou d'utilisateur dans toute libération ;
//  - requête de libération inchangée (une seule, sans corps, sans reconnexion) ;
//  - sécurité : rien de journalisé ; l'utilisateur de la session n'est ajouté à aucune requête de présence.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _lire(String p) => File(p).readAsStringSync();

final _journalisation = RegExp(r'journal\w*\(|debugPrint\(|print\(|\blog\(|JournalTerminal\.instance\.(ajouter|noter)');

String _section(String s, String debut, String fin) => s.substring(s.indexOf(debut), s.indexOf(fin, s.indexOf(debut)));

void main() {
  test('version 5.24.0+78 puis 5.25.0+79 puis 5.26.0+80 puis 5.27.0+81 puis 5.28.0+82 (pubspec.yaml) ; note ; Prestige Pointage 1.5.3+13 ; demandes TestFlight inchangées', () {
    expect(RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1), '5.28.0+82');
    final note = _lire('docs/NOTE_VERSION_5.24.0.md');
    expect(note, startsWith('# Prestige Mobile V3 5.24.0+78'));
    for (final m in ['## Demande 90 : réponse du serveur', 'delaiLiberationChangementSession', '2,5 s', 'sessionChangee', '**rien\n   n\'est renvoyé**',
      'Serveur sans réservation', 'version du serveur qui applique la demande 90']) {
      expect(note, contains(m), reason: m);
    }
    expect(_lire('docs/NOTE_VERSION_5.23.0.md'), startsWith('# Prestige Mobile V3 5.23.0+77'), reason: 'ancienne note intacte');
    expect(_lire('docs/NOTE_VERSION_5.22.0.md'), startsWith('# Prestige Mobile V3 5.22.0+76'), reason: 'ancienne note intacte');
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('**5.24.0+78**'));
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('Avant : **5.23.0+77**'));
    final p = _lire('android/app/prestigepointage-version.properties');
    expect(RegExp(r'^nomVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '1.5.3');
    expect(RegExp(r'^codeVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '13');
    expect(_lire('ios/DEMANDE_TESTFLIGHT_MOBILE').split('\n').first.trim(), '5.8.1+61');
  });

  test('délai nommé de 2,5 s ; minuteur arrêté et garde fermée avant toute attente ; aucun renvoi', () {
    final p = _lire('lib/reception/presence_bl.dart');
    expect(p, contains('const Duration delaiLiberationChangementSession = Duration(milliseconds: 2500);'));
    final fermer = _section(p, 'Future<void> _fermerPourSession(', '  @override\n  void dispose()');
    final avantAttente = fermer.substring(0, fermer.indexOf('await '));
    for (final m in ['_fermeeParSession = true;', '_ferme = true;', '_arreter();']) {
      expect(avantAttente, contains(m), reason: m);
    }
    expect(RegExp(r'libererSousDelai\(').allMatches(fermer), hasLength(1), reason: 'un seul envoi, jamais renvoyé');
    expect(fermer, contains('_utilisateur() != _utilisateurReservation'), reason: 'garde-fou revérifié juste avant l\'envoi');
    expect(p, contains('bool get _liberationPermise => !_fermeeParSession && !_sessionAbsente && _utilisateur() == _utilisateurReservation;'));
    final liberer = _section(p, '  void _liberer(String app) {', '\n  }\n');
    expect(liberer, contains('if (!_liberationPermise) {'));
    // Requête inchangée : un seul DELETE, sans corps, sans reconnexion, annulable au-delà du délai.
    expect(RegExp(r'\.delete<').allMatches(p), hasLength(1));
    expect(RegExp(r'cleRejouee').allMatches(p), hasLength(1));
    expect(p, contains('cancelToken: _annulation,'));
  });

  test('AuthProvider : libération avant POST v1/user/logout et POST v1/user/auth ; aucune après une session perdue', () {
    final a = _lire('lib/providers/auth_provider.dart');
    final deconnexion = _section(a, 'Future<void> _deconnecter() async {', 'await DioClient.cookieJar.deleteAll();');
    expect(deconnexion.indexOf('await _libererBlAvantFermeture();'), greaterThan(0));
    expect(deconnexion.indexOf('await _libererBlAvantFermeture();'), lessThan(deconnexion.indexOf('await _apiService.logout();')));
    final connexion = _section(a, 'Future<bool> login(String login, String password) async {', 'Future<bool> tryAutoLogin()');
    expect(connexion.indexOf('await _libererBlAvantFermeture();'), lessThan(connexion.indexOf('await _apiService.login(')));
    expect(connexion.indexOf('await d.timeout(delaiAttenteDeconnexion);'), lessThan(connexion.indexOf('await _apiService.login(')));
    expect(a, contains('GardePresenceBl.libererAvantFermetureSession(sessionActive: _status == AuthStatus.Authenticated)'));
    final expiree = _section(a, 'void sessionExpiree() {', 'UtilisateurSession.id = null;');
    expect(expiree, contains('GardePresenceBl.fermerSansLiberer();'));
    final changee = _section(a, 'Future<void> relireSessionChangee() async {', 'UtilisateurSession.id = null;');
    expect(changee, contains('GardePresenceBl.fermerSansLiberer();'));
    // La reconnexion silencieuse (même compte, écrans gardés) ne ferme rien.
    final silencieuse = _section(a, 'Future<bool> reconnexionSilencieuse() async {', 'void sessionExpiree() {');
    expect(silencieuse, isNot(contains('GardePresenceBl')));
  });

  test('sécurité : rien de journalisé ; l\'utilisateur de la session n\'est ajouté à aucune requête de présence', () {
    final p = _lire('lib/reception/presence_bl.dart');
    expect(p, isNot(matches(_journalisation)));
    expect(p, isNot(contains("'utilisateur':")));
    expect(RegExp(r'UtilisateurSession\.id').allMatches(p), hasLength(2));
    final a = _section(_lire('lib/providers/auth_provider.dart'), 'Future<void> _libererBlAvantFermeture() async {', 'Future<bool> login(');
    expect(a, isNot(matches(_journalisation)));
  });

  test('CI et catégories : nouveaux fichiers listés', () {
    final ci = _lire('.github/workflows/build-apk.yml');
    final cat = _lire('test/categories.json');
    for (final (f, c) in [
      ('test/liberation_bl_5240_test.dart', 'unitaires'),
      ('test/liberation_bl_5240_integration_test.dart', 'integration'),
      ('test/garde_5240_test.dart', 'non_regression'),
    ]) {
      expect(ci, contains(' $f'), reason: f);
      expect(cat, contains('"$f": "$c"'), reason: f);
    }
    expect(_lire('test/README.md'), contains('| 5.24.0 : **libération du BL sous la bonne session'));
  });
}
