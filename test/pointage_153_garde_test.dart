// NON-RÉGRESSION (garde-fous) — Prestige Pointage 1.5.3 (Prestige Mobile V3 inchangée, 5.9.0+62) :
//  - versions 1.5.3+13 / 5.9.0+62 ; note de version ;
//  - icône iOS AppIconPointage : PNG 1024 × 1024 RGB SANS canal alpha (l'App Store refuse la transparence), opaque,
//    fond blanc plein cadre, boule vert sarcelle au centre ;
//  - icônes Android de la saveur `pointage` : toutes les densités, tailles exactes, coins transparents, boule
//    sarcelle et pastille ambre ; avant-plan adaptatif dans le cercle de sécurité (66 dp sur 108 dp) ; fond blanc ;
//  - icône de Prestige Mobile V3 inchangée (aucune icône adaptative dans main/res) ;
//  - workflows TestFlight : groupe (Run workflow > ligne « groupe: » de la demande > TESTFLIGHT_GROUP), ajout au
//    groupe puis soumission à la vérification bêta pour un groupe externe, messages clairs, aucun secret affiché,
//    paquets Python épinglés ; demande Mobile non modifiée.
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

String _lire(String p) => File(p).readAsStringSync();

const _res = 'android/app/src/pointage/res';
const _densites = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192};

bool _sarcelle(img.Pixel p) => p.a > 200 && p.g > p.r + 60 && p.g >= p.b - 10 && p.b > p.r + 40;
bool _ambre(img.Pixel p) => p.a > 200 && p.r > 200 && p.g > 100 && p.g < 200 && p.b < 80;

void main() {
  test('versions : Prestige Pointage 1.5.3+13 ; Prestige Mobile V3 5.9.0+62 inchangée puis 5.10.0+63 puis 5.11.0+64 puis 5.12.0+65 puis 5.13.0+66 puis 5.14.0+67 puis 5.15.0+68 puis 5.15.1+69 puis 5.16.0+70 puis 5.17.0+71 puis 5.18.0+72 puis 5.19.0+73 puis 5.20.0+74 puis 5.21.0+75 puis 5.22.0+76 puis 5.23.0+77 puis 5.24.0+78 puis 5.25.0+79 puis 5.26.0+80 puis 5.27.0+81 puis 5.28.0+82 ; note de version', () {
    final p = _lire('android/app/prestigepointage-version.properties');
    expect(RegExp(r'^nomVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '1.5.3');
    expect(RegExp(r'^codeVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '13');
    expect(RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1), '5.28.0+82');
    final note = _lire('docs/prestigepointage/NOTE_VERSION_1.5.3.md');
    expect(note, contains('1.5.3+13'));
    expect(note, contains('vérification bêta'));
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('**1.5.3+13**'));
    expect(_lire('ios/DEMANDE_TESTFLIGHT_MOBILE').split('\n').first.trim(), '5.8.1+61', reason: 'demande Mobile non modifiée');
  });

  test('demande TestFlight : 1.5.3+13 en 1re ligne, groupe externe DICI, historique gardé', () {
    final demande = _lire('ios/DEMANDE_TESTFLIGHT_POINTAGE').split('\n');
    expect(demande.first.trim(), '1.5.3+13', reason: 'le workflow compare la 1re ligne à la version');
    expect(demande[1].trim(), 'groupe: DICI', reason: 'ajout au groupe externe et soumission à la vérification bêta');
    expect(RegExp(r'^groupe:\s*(.*)$', multiLine: true, caseSensitive: false).allMatches(demande.join('\n')), hasLength(1));
    final historique = demande.skip(2).join('\n');
    expect(historique, contains('# 2026-12-07 : 1.5.3+13'));
    expect(historique, contains('# 1.5.2+12'));
    expect(historique, contains('# 2026-12-05 : 1.5.2+12'));
    expect(historique, contains('# 1.5.1+11'));
  });

  test('icône iOS AppIconPointage : PNG 1024 × 1024 RGB sans alpha, opaque, fond blanc, boule sarcelle', () {
    const dossier = 'ios/Runner/Assets.xcassets/AppIconPointage.appiconset';
    expect(_lire('$dossier/Contents.json'), contains('"filename" : "Icon-Pointage-1024.png"'));
    expect(_lire('$dossier/Contents.json'), contains('"size" : "1024x1024"'));
    final png = File('$dossier/Icon-Pointage-1024.png').readAsBytesSync();
    expect(png.sublist(0, 8), [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
    final ihdr = ByteData.sublistView(Uint8List.fromList(png), 16, 26);
    expect(ihdr.getUint32(0), 1024, reason: 'largeur');
    expect(ihdr.getUint32(4), 1024, reason: 'hauteur');
    expect(ihdr.getUint8(8), 8, reason: '8 bits par canal');
    expect(ihdr.getUint8(9), 2, reason: 'type de couleur 2 = RGB sans alpha (l\'App Store refuse la transparence)');
    // Aucun bloc tRNS (transparence d'un PNG RGB).
    expect(String.fromCharCodes(png).contains('tRNS'), isFalse);
    final i = img.decodePng(png)!;
    expect(i.numChannels, 3);
    for (final (x, y) in [(0, 0), (1023, 0), (0, 1023), (1023, 1023), (512, 4)]) {
      final c = i.getPixel(x, y);
      expect([c.r, c.g, c.b], [255, 255, 255], reason: 'fond blanc plein cadre ($x, $y)');
    }
    expect(_sarcelle(i.getPixel(330, 700)), isTrue, reason: 'boule vert sarcelle');
    var ambre = 0;
    for (var y = 100; y < 300; y += 4) {
      for (var x = 700; x < 920; x += 4) {
        if (_ambre(i.getPixel(x, y))) ambre++;
      }
    }
    expect(ambre, greaterThan(100), reason: 'pastille ambre en haut à droite');
  });

  for (final e in _densites.entries) {
    test('Android ${e.key} : launcher_icon et launcher_icon_round ${e.value} px transparents, boule sarcelle, pastille ambre', () {
      for (final nom in ['launcher_icon.png', 'launcher_icon_round.png']) {
        final i = img.decodePng(File('$_res/mipmap-${e.key}/$nom').readAsBytesSync())!;
        final px = e.value;
        expect([i.width, i.height], [px, px], reason: nom);
        expect(i.numChannels, 4, reason: '$nom : fond transparent');
        expect(i.getPixel(0, px - 1).a, 0, reason: '$nom : coin bas gauche transparent');
        expect(i.getPixel(px - 1, px - 1).a, 0, reason: '$nom : coin bas droit transparent');
        var sarcelle = 0, ambre = 0;
        for (var y = 0; y < px; y++) {
          for (var x = 0; x < px; x++) {
            final p = i.getPixel(x, y);
            if (_sarcelle(p)) sarcelle++;
            if (_ambre(p) && x > px / 2 && y < px / 2) ambre++;
          }
        }
        expect(sarcelle, greaterThan(px * px * 0.25), reason: '$nom : boule vert sarcelle');
        expect(ambre, greaterThan(px * px * 0.015), reason: '$nom : pastille ambre en haut à droite');
        final c = i.getPixel(px * 270 ~/ 512, px * 120 ~/ 512);
        expect(c.r > 230 && c.g > 230 && c.b > 230, isTrue, reason: '$nom : cadran blanc de l\'horloge (haut)');
      }
    });

    test('Android ${e.key} : avant-plan adaptatif ${e.value * 108 ~/ 48} px, dessin dans le cercle de sécurité (66 dp)', () {
      final t = e.value * 108 ~/ 48;
      final i = img.decodePng(File('$_res/mipmap-${e.key}/launcher_icon_foreground.png').readAsBytesSync())!;
      expect([i.width, i.height], [t, t]);
      expect(i.numChannels, 4);
      final rayon = 33 / 108 * t + 1.5; // cercle de sécurité, tolérance d'un pixel de lissage
      var hors = 0, dedans = 0;
      for (var y = 0; y < t; y++) {
        for (var x = 0; x < t; x++) {
          if (i.getPixel(x, y).a <= 8) continue;
          dedans++;
          if (math.sqrt(math.pow(x + 0.5 - t / 2, 2) + math.pow(y + 0.5 - t / 2, 2)) > rayon) hors++;
        }
      }
      expect(hors, 0, reason: 'rien hors du cercle de sécurité');
      expect(dedans, greaterThan(t * t * 0.15), reason: 'dessin présent');
    });
  }

  test('icône adaptative : XML fond + avant-plan, fond blanc ; manifeste ; Prestige Mobile V3 inchangée', () {
    for (final x in ['launcher_icon.xml', 'launcher_icon_round.xml']) {
      final s = _lire('$_res/mipmap-anydpi-v26/$x');
      expect(s, contains('<background android:drawable="@color/launcher_icon_background" />'));
      expect(s, contains('<foreground android:drawable="@mipmap/launcher_icon_foreground" />'));
    }
    expect(_lire('$_res/values/couleurs_prestigepointage.xml'), contains('<color name="launcher_icon_background">#FFFFFF</color>'));
    final m = _lire('android/app/src/pointage/AndroidManifest.xml');
    expect(m, contains('android:icon="@mipmap/launcher_icon"'));
    expect(m, contains('android:roundIcon="@mipmap/launcher_icon_round"'));
    // Prestige Mobile V3 : toujours sans icône adaptative (5.0.1), icône V3 inchangée.
    expect(Directory('android/app/src/main/res/mipmap-anydpi-v26').existsSync(), isFalse);
    expect(_lire('ios/Flutter/Mobile.xcconfig'), contains('PRESTIGE_APPICON = AppIconMobile'));
    // Générateur Pillow, icône 512 pour la documentation (non embarquée dans l'application).
    expect(File('tool/icone_prestigepointage.py').existsSync(), isTrue);
    expect(File('tool/icone_prestigepointage.dart').existsSync(), isFalse, reason: 'ancien générateur (icône plate) retiré');
    final doc = img.decodePng(File('assets/icon/icon_pointage.png').readAsBytesSync())!;
    expect([doc.width, doc.height, doc.numChannels], [512, 512, 4]);
    expect(_lire('pubspec.yaml'), isNot(contains('icon_pointage.png')), reason: 'non embarquée');
  });

  for (final nom in ['pointage', 'mobile']) {
    test('workflow testflight-$nom : groupe par priorité, ajout puis vérification bêta, aucun secret affiché', () {
      final w = _lire('.github/workflows/testflight-$nom.yml');
      expect(w, isNot(contains('if: inputs.groupe != \'\' || vars.TESTFLIGHT_GROUP != \'\'')),
          reason: 'l\'étape tourne toujours (notice sans groupe)');
      final debut = w.indexOf('      - name: Groupe de testeurs et vérification bêta (lien public)');
      final fin = w.indexOf('      - name: Nettoyage de la clé API');
      expect(debut, greaterThan(w.indexOf('      - name: Envoi vers TestFlight')), reason: 'après l\'envoi (--wait)');
      expect(fin, greaterThan(debut));
      final e = w.substring(debut, fin);
      expect(e, contains('GROUPE_SAISI: \${{ inputs.groupe }}'));
      expect(e, contains('GROUPE_VARIABLE: \${{ vars.TESTFLIGHT_GROUP }}'));
      expect(e, contains("'PyJWT==2.10.1' 'cryptography==46.0.3'"), reason: 'paquets épinglés');
      expect(e, contains('.github/scripts/testflight_groupe.py'));
      expect(e, isNot(contains(r'$GROUPE')), reason: 'nom du groupe jamais interpolé dans le script shell');
      expect(e, isNot(contains('secrets.')), reason: 'clé lue depuis le fichier 600, jamais en variable');
      expect(w, contains("      - '.github/scripts/testflight_groupe.py'"), reason: 'déclencheur');
      expect(w, isNot(contains('pyjwt cryptography')), reason: 'contre-vérification : paquets épinglés aussi');
      expect(w, contains('FICHIER_DEMANDE: ios/DEMANDE_TESTFLIGHT_${nom.toUpperCase()}'));
    });
  }

  test('script testflight_groupe.py : priorité, validation du nom, API Apple, messages, aucun secret affiché', () {
    final s = _lire('.github/scripts/testflight_groupe.py');
    // Priorité : Run workflow > ligne « groupe: » du fichier de demande > variable TESTFLIGHT_GROUP.
    final saisi = s.indexOf("os.environ.get('GROUPE_SAISI'");
    final fichier = s.indexOf(r"re.match(r'^\s*groupe\s*:(.*)$'");
    final variable = s.indexOf("os.environ.get('GROUPE_VARIABLE'");
    expect(saisi, greaterThan(0));
    expect(fichier, greaterThan(saisi));
    expect(variable, greaterThan(fichier));
    expect(s, contains(r"NOM_GROUPE = re.compile(r'(?:[^\W_]|[ -]){1,64}')"));
    expect(s, contains("API = 'https://api.appstoreconnect.apple.com/v1'"));
    expect(s, contains("algorithm='ES256'"));
    expect(s, contains("'/betaGroups/%s/relationships/builds'"));
    expect(s, contains("'/betaAppReviewSubmissions'"));
    expect(s, contains("'/builds/%s/betaAppReviewSubmission'"));
    expect(s, contains('isInternalGroup'));
    // Même nom pour un groupe interne et un groupe externe (« DICI », run 47911919151 : ajout refusé, HTTP 422
    // « Cannot add internal group to a build ») : le groupe EXTERNE est choisi ; groupe interne seul : notice.
    expect(s, contains("externes = [x for x in g if not x['attributes'].get('isInternalGroup')]"));
    expect(s, contains('groupe = (externes or g)[0]'));
    expect(s, contains("elif interne and e.code == 422 and 'internal' in e.texte().lower():"));
    for (final m in [
      'Groupe introuvable',
      'Informations de test manquantes',
      'déjà soumis',
      'testeurs internes seulement',
      'définissez la variable de dépôt TESTFLIGHT_GROUP (nom exact du groupe externe)',
      'description bêta',
      'e-mail de commentaires',
      'compte de démonstration',
    ]) {
      expect(s, contains(m), reason: m);
    }
    // Ni la clé ni le jeton ne sont affichés.
    expect(RegExp(r'print\([^)]*(jeton|cle)\b').hasMatch(s), isFalse);
    expect(RegExp(r'(print|annotation|resume)\([^\n]*demoAccountPassword').hasMatch(s), isFalse,
        reason: 'mot de passe de démonstration jamais affiché');
  });

  test('documentation : section « Testeurs externes et lien public » (Pointage et Mobile)', () {
    for (final p in ['docs/prestigepointage/IOS_TESTFLIGHT.md', 'docs/IOS_TESTFLIGHT_MOBILE.md']) {
      final d = _lire(p);
      expect(d, contains('### Testeurs externes et lien public'), reason: p);
      expect(d, contains('TESTFLIGHT_GROUP'), reason: p);
      expect(d, contains('`groupe: <nom>`'), reason: p);
      expect(d, contains('Informations de test'), reason: p);
    }
  });
}
