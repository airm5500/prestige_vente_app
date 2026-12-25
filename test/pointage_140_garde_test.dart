// NON-RÉGRESSION (garde-fous) — Prestige Pointage 1.4.0 (avec Prestige Mobile V3 5.7.1) :
//  - version 1.4.0+6 ; Prestige Mobile 5.7.1+59 (seul son code partagé change : canal natif « prestige/ecran », inactif
//    tant que Prestige Pointage ne l'appelle pas ; motif facultatif de MobileApi.pointer) ;
//  - aucune nouvelle permission (ACCESS_NETWORK_STATE déjà déclarée ; la saveur `pointage` retire toujours la position) ;
//  - badge : écran protégé (FLAG_SECURE) dans le pont natif ; le code n'est ni écrit (préférences, stockage sécurisé,
//    fichier), ni journalisé (print, debugPrint, journal du terminal) ; toString masqué ;
//  - mot de passe : stockage sécurisé seulement ; rien écrit dans le journal dans lib/prestigepointage/employe ;
//  - adresse par défaut identique à celle de Prestige Mobile ; refus 423 toujours gardé en attente (1.2.0) ;
//  - demande 77 transmise (section et tableau § 5) ; DEMANDES_SERVEUR_CONSOLIDEES.md non modifié par cette version.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _lire(String p) => File(p).readAsStringSync();
const _kt = 'android/app/src/main/kotlin/com/dici/prestige_vente_app';

void main() {
  // 1.4.1 : version suivante (1.4.1+7, pointage_141_garde) ; 1.4.2 (1.4.2+8, pointage_142_garde) ; Prestige Mobile
  // inchangée.
  test('versions : Prestige Pointage 1.4.0+6 puis 1.4.1+7 puis 1.4.2+8 puis 1.4.3+9 puis 1.5.0+10 puis 1.5.1+11 puis 1.5.2+12 puis 1.5.3+13, Prestige Mobile V3 5.7.1+59 puis 5.8.0+60 puis 5.8.1+61 puis 5.9.0+62 puis 5.10.0+63 puis 5.11.0+64 puis 5.12.0+65 puis 5.13.0+66 puis 5.14.0+67 puis 5.15.0+68 puis 5.15.1+69 puis 5.16.0+70 puis 5.17.0+71 puis 5.18.0+72 puis 5.19.0+73 puis 5.20.0+74 puis 5.21.0+75 puis 5.22.0+76 puis 5.23.0+77 puis 5.24.0+78 puis 5.25.0+79 puis 5.26.0+80 puis 5.27.0+81 puis 5.28.0+82', () {
    final p = _lire('android/app/prestigepointage-version.properties');
    expect(RegExp(r'^nomVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '1.5.3');
    expect(RegExp(r'^codeVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '13');
    expect(RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1), '5.28.0+82');
  });

  test('pont natif « prestige/ecran » : FLAG_SECURE posé et retiré, luminosité, type de réseau ; enregistré par MainActivity', () {
    final k = _lire('$_kt/EcranBridge.kt');
    expect(k, contains('const val CHANNEL = "prestige/ecran"'));
    expect(k, contains('addFlags(WindowManager.LayoutParams.FLAG_SECURE)'));
    expect(k, contains('clearFlags(WindowManager.LayoutParams.FLAG_SECURE)'));
    expect(k, contains('BRIGHTNESS_OVERRIDE_NONE'));
    expect(k, contains('NetworkCapabilities.TRANSPORT_WIFI'));
    expect(k, isNot(contains(RegExp(r'Log\.[dewiv]\('))), reason: 'rien journalisé');
    expect(_lire('$_kt/MainActivity.kt'), contains('EcranBridge(this, flutterEngine.dartExecutor.binaryMessenger)'));
    final d = _lire('lib/prestigepointage/employe/telephone_employe.dart');
    expect(d, contains("MethodChannel('prestige/ecran')"));
    // Prestige Mobile n'appelle jamais ce canal.
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final p = f.path.replaceAll('\\', '/');
      if (p.startsWith('lib/prestigepointage/')) continue;
      expect(f.readAsStringSync(), isNot(contains('prestige/ecran')), reason: p);
      expect(f.readAsStringSync(), isNot(contains('telephone_employe.dart')), reason: p);
    }
  });

  test('aucune nouvelle permission : ACCESS_NETWORK_STATE déjà là ; saveur pointage sans position', () {
    final m = _lire('android/app/src/main/AndroidManifest.xml');
    final perms = RegExp(r'uses-permission android:name="([^"]+)"').allMatches(m).map((x) => x.group(1)).toSet();
    expect(
        perms,
        {
          'android.permission.INTERNET',
          'android.permission.ACCESS_NETWORK_STATE',
          'android.permission.CAMERA',
          'android.permission.USE_BIOMETRIC',
          'android.permission.NFC',
          'android.permission.ACCESS_FINE_LOCATION',
          'android.permission.ACCESS_COARSE_LOCATION',
        },
        reason: 'permissions de 5.7.0, inchangées');
    expect(perms, isNot(contains('android.permission.WRITE_SETTINGS')), reason: 'luminosité de la fenêtre seulement');
    final p = _lire('android/app/src/pointage/AndroidManifest.xml');
    expect(RegExp(r'<uses-permission android:name="[^"]+"\s*/>').hasMatch(p), isFalse, reason: 'la saveur n\'ajoute aucune permission');
    expect(p, contains('ACCESS_FINE_LOCATION" tools:node="remove"'));
  });

  test('badge : jamais écrit ni journalisé (sources)', () {
    final ecran = _lire('lib/prestigepointage/employe/badge_employe_screen.dart');
    for (final interdit in ['shared_preferences', 'flutter_secure_storage', 'journal_terminal', 'dart:io', 'Clipboard', 'debugPrint', 'print(']) {
      expect(ecran, isNot(contains(interdit)), reason: 'écran du badge : $interdit');
    }
    expect(ecran, contains('EcranTelephone.proteger(true)'));
    expect(ecran, contains('EcranTelephone.proteger(false)'));
    expect(ecran, contains('didChangeAppLifecycleState'), reason: 'masqué en arrière-plan');
    final s = _lire('lib/prestigepointage/employe/session_employe.dart');
    final badge = s.substring(s.indexOf('Future<IssueBadge> monBadge'), s.indexOf('static String _hm(DateTime t)'));
    for (final interdit in ['SharedPreferences', 'coffre.', '_garder', 'JournalTerminal', 'debugPrint']) {
      expect(badge, isNot(contains(interdit)), reason: 'monBadge : $interdit');
    }
    expect(s, contains("String toString() => 'BadgeAffiche(***)'"));
  });

  test('téléphone de l\'employé : rien écrit dans le journal ; mot de passe dans le stockage sécurisé seulement', () {
    for (final f in Directory('lib/prestigepointage').listSync(recursive: true).whereType<File>()) {
      expect(f.readAsStringSync(), isNot(contains(RegExp(r'\b(debugPrint|print)\('))), reason: f.path);
    }
    final s = _lire('lib/prestigepointage/employe/session_employe.dart');
    expect(s, contains('FlutterSecureStorage(aOptions: AndroidOptions(encryptedSharedPreferences: true))'));
    expect(RegExp(r"setString\([^)]*motDePasse").hasMatch(s), isFalse, reason: 'jamais en clair dans les préférences');
  });

  test('adresse par défaut identique à Prestige Mobile ; 423 toujours gardé en attente ; demande 76 inchangée', () {
    expect(_lire('lib/providers/settings_provider.dart'), contains("prefs.getString(_localIpKey) ?? '192.168.1.50'"));
    expect(_lire('lib/providers/settings_provider.dart'), contains("prefs.getString(_portKey) ?? '8080'"));
    final c = _lire('lib/prestigepointage/employe/connexion_employe_screen.dart');
    expect(c, contains("const adresseParDefaut = '192.168.1.50';"));
    expect(c, contains("const portParDefaut = '8080';"));
    final s = _lire('lib/prestigepointage/employe/session_employe.dart');
    expect(s, contains('HorlogeServeur.instance.bloquee || m == messageHorlogeParDefaut'));
    expect(_lire('lib/prestigepointage/employe/pointage_employe_screen.dart'), contains("'MES POINTAGES DU JOUR'"));
  });

  test('demande 77 transmise (section + tableau § 5) ; fichier consolidé non touché par cette version', () {
    final t = _lire('docs/serveur/TRANSMISSION_SERVEUR_2026-10-15.md');
    expect(t, contains('### Demande 77'));
    expect(t, contains('GET v1/rh/moi/badge'));
    expect(_lire('lib/prestigepointage/employe/session_employe.dart'), contains("static const routeMonBadge = '/rh/moi/badge';"));
    expect(RegExp(r'^\| 77 \|', multiLine: true).hasMatch(t), isTrue);
    expect(_lire('docs/serveur/DEMANDES_SERVEUR_CONSOLIDEES.md'), isNot(contains('Demande 77')));
  });
}
