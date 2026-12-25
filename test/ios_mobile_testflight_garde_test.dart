// NON-RÉGRESSION (garde-fous) — Prestige Mobile V3 sur iPhone (TestFlight), 5.8.1+61 (aucun changement de lib/) ;
// 5.9.0+62 : la demande ios/DEMANDE_TESTFLIGHT_MOBILE n'est pas modifiée (fiche App Store pas encore créée) : sa 1re
// ligne reste la dernière version demandée (5.8.1+61), jamais plus récente que pubspec.yaml ; l'égalité avec
// pubspec.yaml est vérifiée par le workflow au moment d'une demande (fichier modifié par le push) :
//  - identité iOS de la saveur `mobile` (ios/Flutter/Mobile.xcconfig) : bundle com.dici.prestigemobile.v3 (= Android),
//    nom du lanceur Android, icône AppIconMobile 1024 × 1024 SANS transparence, textes des autorisations remplis ;
//  - workflow .github/workflows/testflight-mobile.yml : saveur mobile / lib/main.dart / schéma mobile / Release-mobile,
//    version lue dans pubspec.yaml, demande ios/DEMANDE_TESTFLIGHT_MOBILE, archive SANS signature puis export signé par
//    Apple, asc épinglé avec empreinte, clé .p8 en fichier 600 supprimée même en échec, aucun secret en clair ;
//  - Prestige Pointage (Pointage.xcconfig, testflight-pointage.yml) inchangée.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

String _lire(String p) => File(p).readAsStringSync();

String _valeur(String xcconfig, String cle) =>
    RegExp('^$cle = (.+)\$', multiLine: true).firstMatch(xcconfig)!.group(1)!.trim();

void main() {
  final version = RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1)!;

  test('identité iOS de Prestige Mobile V3 (Mobile.xcconfig) : bundle, nom, icône, autorisations', () {
    final x = _lire('ios/Flutter/Mobile.xcconfig');
    expect(_valeur(x, 'PRESTIGE_BUNDLE_ID'), 'com.dici.prestigemobile.v3');
    final gradle = _lire('android/app/build.gradle.kts');
    expect(gradle, contains('applicationId = "com.dici.prestigemobile.v3"'), reason: 'même identifiant qu\'Android');
    expect(_valeur(x, 'PRESTIGE_DISPLAY_NAME'), 'Prestige Mobile V3');
    expect(_lire('android/app/src/main/AndroidManifest.xml'), contains('android:label="Prestige Mobile V3"'));
    expect(_valeur(x, 'PRESTIGE_APPICON'), 'AppIconMobile');
    expect(x, isNot(contains('com.example')));
    for (final cle in [
      'PRESTIGE_TEXTE_RESEAU_LOCAL',
      'PRESTIGE_TEXTE_CAMERA',
      'PRESTIGE_TEXTE_PHOTOS',
      'PRESTIGE_TEXTE_POSITION',
      'PRESTIGE_TEXTE_MEDIAS',
    ]) {
      final v = _valeur(x, cle);
      expect(v, anyOf(contains('Prestige Mobile'), contains('officine'), contains('appareil photo')), reason: cle);
      expect(v, isNot(contains('//')), reason: '« // » serait lu comme un commentaire ($cle)');
      expect(v, isNot(contains('Pointage ne')), reason: cle);
    }
    // Configurations sans saveur (schéma Runner) : même identité (Prestige Mobile V3).
    for (final c in ['Debug', 'Release', 'Profile', 'Debug-mobile', 'Release-mobile', 'Profile-mobile']) {
      expect(_lire('ios/Flutter/$c.xcconfig'), contains('#include "Mobile.xcconfig"'), reason: c);
    }
    // Prestige Pointage inchangée.
    final p = _lire('ios/Flutter/Pointage.xcconfig');
    expect(_valeur(p, 'PRESTIGE_BUNDLE_ID'), 'com.dici.prestigepointage');
    expect(_valeur(p, 'PRESTIGE_APPICON'), 'AppIconPointage');
  });

  test('icône AppIconMobile : PNG 1024 × 1024 sans canal alpha, déclarée dans Contents.json', () {
    const dossier = 'ios/Runner/Assets.xcassets/AppIconMobile.appiconset';
    final contenu = _lire('$dossier/Contents.json');
    expect(contenu, contains('"filename" : "Icon-Mobile-1024.png"'));
    expect(contenu, contains('"size" : "1024x1024"'));
    final png = File('$dossier/Icon-Mobile-1024.png').readAsBytesSync();
    expect(png.sublist(0, 8), [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
    final ihdr = ByteData.sublistView(Uint8List.fromList(png), 16, 26);
    expect(ihdr.getUint32(0), 1024, reason: 'largeur');
    expect(ihdr.getUint32(4), 1024, reason: 'hauteur');
    expect(ihdr.getUint8(9), 2, reason: 'type de couleur 2 = RGB sans alpha (l\'App Store refuse la transparence)');
  });

  test('workflow TestFlight de Prestige Mobile V3 : saveur, point d\'entrée, schéma, version, demande', () {
    final w = _lire('.github/workflows/testflight-mobile.yml');
    expect(File('lib/main.dart').existsSync(), isTrue);
    expect(w, contains("      - 'ios/**'\n      - 'lib/**'\n      - 'pubspec.yaml'\n      - '.github/workflows/testflight-mobile.yml'"));
    expect(w, contains("      - 'pres-/tender-thompson-ang0ls'"));
    expect(w, contains('  workflow_dispatch:'));
    expect(w, contains('group: testflight-mobile-\${{ github.ref }}'));
    expect(w, contains('FICHIER_VERSION: pubspec.yaml'));
    expect(w, contains('FICHIER_DEMANDE: ios/DEMANDE_TESTFLIGHT_MOBILE'));
    expect(RegExp(RegExp.escape("sed -n 's/^version: *//p' \"\$FICHIER_VERSION\"")).allMatches(w), hasLength(3),
        reason: 'version lue dans pubspec.yaml (verifier, compilation-ios, testflight)');
    expect(w, contains(r'numero="${code}.${GITHUB_RUN_NUMBER}"'));
    expect(RegExp(r'--flavor mobile -t lib/main\.dart').allMatches(w), hasLength(2));
    expect(w, isNot(contains('main_pointage')));
    expect(w, isNot(contains('flavor pointage')));
    expect(w, contains('ios/Flutter/Mobile.xcconfig'));
    expect(w, isNot(contains('Pointage.xcconfig')));
    expect(w, contains('IOS_BUNDLE_ID_MOBILE: \${{ vars.IOS_BUNDLE_ID_MOBILE }}'));
    expect(w, contains('-scheme mobile -configuration Release-mobile'));
    expect(w, contains('[ "\$(lire CFBundleDisplayName)" = "Prestige Mobile V3" ]'));
    expect(RegExp(r'^    runs-on: macos-26$', multiLine: true).allMatches(w), hasLength(2));
    expect(RegExp(r"stables '2\[7-9\]\|\[3-9\]\[0-9\]'").allMatches(w), hasLength(2));
    // compilation-ios : sans secret ni signature.
    final c = w.substring(w.indexOf('  compilation-ios:'), w.indexOf('  testflight:'));
    expect(c, isNot(contains('secrets.')));
    expect(c, contains('flutter build ios --release --no-codesign --flavor mobile'));
    // Demande : 1re ligne = une version déjà livrée (X.Y.Z+N, N au plus celui de pubspec.yaml) ; le workflow exige
    // l'égalité avec pubspec.yaml quand la demande est modifiée (envoi), jamais sinon (compilation de contrôle).
    final d = File('ios/DEMANDE_TESTFLIGHT_MOBILE');
    if (d.existsSync()) {
      final m = RegExp(r'^\d+\.\d+\.\d+\+(\d+)$').firstMatch(d.readAsLinesSync().first.trim());
      expect(m, isNotNull);
      expect(int.parse(m!.group(1)!), lessThanOrEqualTo(int.parse(version.split('+').last)));
    }
    expect(w, contains('if ! printf \'%s\\n\' "\$modifies" | grep -qx "\$FICHIER_DEMANDE"; then'));
  });

  test('workflow TestFlight de Prestige Mobile V3 : archive sans signature, export signé par Apple, secrets protégés', () {
    final w = _lire('.github/workflows/testflight-mobile.yml');
    final a = w.substring(w.indexOf('      - name: Archive'), w.indexOf('      - name: Export de l\'IPA'));
    expect(a, contains('CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=""'));
    expect(a, isNot(contains('-allowProvisioningUpdates')));
    final e = w.substring(w.indexOf('      - name: Export de l\'IPA'), w.indexOf('      - name: Envoi vers TestFlight'));
    expect(e, contains('-allowProvisioningUpdates'));
    expect(e, contains('plutil -insert signingStyle -string automatic'));
    expect(e, contains('maximum number of certificates'));
    // asc épinglé, empreinte vérifiée.
    expect(w, contains("ASC_VERSION: '5.14.3'"));
    expect(w, contains('shasum -a 256 -c -'));
    // Clé .p8 : fichier temporaire 600, supprimée même en échec.
    expect(w, contains('umask 077'));
    expect(w, contains('      - name: Nettoyage de la clé API\n        if: always()'));
    // Aucun secret en clair : seulement des références ${{ secrets.X }}, jamais affichées.
    expect(w, isNot(contains('BEGIN PRIVATE KEY-----\n')));
    expect(w, isNot(contains(RegExp(r'echo "\$PRIVATE_KEY"'))));
    expect(w, isNot(contains(RegExp(r'\b[A-Z0-9]{10}\.p8\b'))));
    for (final m in RegExp(r'secrets\.([A-Z_]+)').allMatches(w)) {
      expect({'APP_STORE_CONNECT_KEY_ID', 'APP_STORE_CONNECT_ISSUER_ID', 'APP_STORE_CONNECT_PRIVATE_KEY', 'APPLE_TEAM_ID'},
          contains(m.group(1)));
    }
    expect(w, contains('permissions:\n  contents: read'));
  });

  test('version : Prestige Mobile V3 5.8.1+61 (changement iOS / CI seulement) puis 5.9.0+62 puis 5.10.0+63 puis 5.11.0+64 puis 5.12.0+65 puis 5.13.0+66 puis 5.14.0+67 puis 5.15.0+68 puis 5.15.1+69 puis 5.16.0+70 puis 5.17.0+71 puis 5.18.0+72 puis 5.19.0+73 puis 5.20.0+74 puis 5.21.0+75 puis 5.22.0+76 puis 5.23.0+77 puis 5.24.0+78 puis 5.25.0+79 puis 5.26.0+80 puis 5.27.0+81 puis 5.28.0+82 ; documentation', () {
    expect(version, '5.28.0+82');
    expect(_lire('ios/DEMANDE_TESTFLIGHT_MOBILE').split('\n').first.trim(), '5.8.1+61', reason: 'demande non modifiée en 5.9.0');
    expect(File('docs/IOS_TESTFLIGHT_MOBILE.md').existsSync(), isTrue);
    expect(_lire('docs/IOS_TESTFLIGHT_MOBILE.md'), contains('com.dici.prestigemobile.v3'));
    expect(_lire('docs/NOTE_VERSION_5.8.1.md'), contains('iPhone'));
    // Prestige Pointage : demande et workflow inchangés.
    expect(_lire('ios/DEMANDE_TESTFLIGHT_POINTAGE').split('\n').first.trim(), anyOf('1.5.2+12', '1.5.3+13'), reason: '1.5.3 : demande d\'envoi dans un commit séparé');
    expect(_lire('.github/workflows/testflight-pointage.yml'), contains('-scheme pointage -configuration Release-pointage'));
  });
}
