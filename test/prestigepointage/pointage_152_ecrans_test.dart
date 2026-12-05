// ÉCRANS — Prestige Pointage 1.5.2 : mention « Badge pas encore imprimé » sous le code (demande 79 : `imprime: null`).
//  - badge jamais imprimé : mention (icône info, orange foncé) SOUS le code ;
//  - badge imprimé (QR / Code 128) ou serveur plus ancien : aucune mention, écran identique ;
//  - la mention, SOUS le code, ne le déplace jamais (polices réelles Roboto, texte ×1,3, numéro, avec et sans rappel
//    du code PIN) : code entier sur Sunmi V2s (360 × 720 dp) et sur un téléphone 360 dp (360 × 800) ; jamais plus bas
//    que sans la mention, aussi sur un petit 360 × 640 ;
//  - elle disparaît avec le badge : après 60 s, en arrière-plan, « Masquer maintenant ».
// Données fictives (QR fictif).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/prestigepointage/employe/badge_employe_screen.dart';
import 'package:prestige_vente_app/prestigepointage/employe/session_employe.dart';
import 'package:prestige_vente_app/prestigepointage/employe/telephone_employe.dart';

import '../outils/captures_store_v3_test.dart' show chargerPolicesReelles;

const _code = 'PRESTIGE-BADGE|1|000123|demo|xxxx';
const _mention = 'Badge pas encore imprimé : la carte n\'a pas encore été imprimée par l\'administrateur. Ce code est valable dès maintenant.';

class _Session extends SessionEmploye {
  _Session(this.issue) : super(baseUrl: () => 'http://192.168.1.50:8080/prestige/api/v1');
  final IssueBadge issue;
  int demandes = 0;
  @override
  Future<IssueBadge> monBadge({bool deuxieme = false}) async {
    demandes++;
    return issue;
  }
}

IssueBadge _badge({bool pasImprime = true, String symbologie = 'QR', bool pin = true}) => IssueBadge(
    IssueBadgeType.affiche,
    '',
    BadgeAffiche(symbologie == 'QR' ? _code : '000123', const Duration(seconds: 60), symbologie,
        numero: '000123', pinDemande: pin, pasEncoreImprime: pasImprime));

final _mentionF = find.byKey(const Key('pe_badge_pas_imprime'));

void main() {
  setUpAll(chargerPolicesReelles);
  setUp(() => EcranTelephone.envoyer = (m, a) async {});
  tearDown(EcranTelephone.reinitialiser);

  Future<void> ouvrir(WidgetTester t, IssueBadge i, {Size dp = const Size(360, 720), double texte = 1.0}) async {
    t.view.physicalSize = dp * 2;
    t.view.devicePixelRatio = 2;
    t.view.padding = const FakeViewPadding(top: 48, bottom: 96);
    t.view.viewPadding = const FakeViewPadding(top: 48, bottom: 96);
    t.platformDispatcher.textScaleFactorTestValue = texte;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpWidget(MaterialApp(home: EcranBadgeEmploye(key: UniqueKey(), session: _Session(i))));
    await t.pump();
    await t.pump();
  }

  testWidgets('badge jamais imprimé : mention exacte, icône info, orange foncé, SOUS le code', (t) async {
    await ouvrir(t, _badge());
    expect(find.text(_mention), findsOneWidget);
    expect(mentionPasEncoreImprime, _mention);
    expect(find.descendant(of: _mentionF, matching: find.byIcon(Icons.info_outline)), findsOneWidget);
    final texte = t.widget<Text>(find.text(_mention));
    expect(texte.style!.color, const Color(0xFF9A3412));
    expect(texte.style!.fontSize, greaterThanOrEqualTo(13), reason: 'discrète mais lisible');
    expect(t.getRect(_mentionF).top, greaterThanOrEqualTo(t.getRect(find.byKey(const Key('pe_badge_code'))).bottom));
    expect(t.getRect(_mentionF).bottom, lessThan(t.getRect(find.byKey(const Key('pe_badge_reste'))).top), reason: 'avant le décompte');
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  for (final (nom, issue) in [
    ('badge imprimé en QR (ou serveur plus ancien)', _badge(pasImprime: false)),
    ('badge imprimé en code-barres', _badge(pasImprime: false, symbologie: 'CODE128')),
  ]) {
    testWidgets('$nom : aucune mention', (t) async {
      await ouvrir(t, issue);
      expect(find.byKey(const Key('pe_badge_code')), findsOneWidget);
      expect(_mentionF, findsNothing);
      expect(find.textContaining('pas encore imprimé'), findsNothing);
      await t.pumpWidget(const SizedBox());
    });
  }

  testWidgets('mention sans effet sur le format : Code 128 si le serveur le demande', (t) async {
    await ouvrir(t, _badge(symbologie: 'CODE128'));
    expect(find.text(_mention), findsOneWidget);
    expect(find.byKey(const Key('pe_badge_code')), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  // Polices réelles (Roboto, comme sur le terminal) pour mesurer la hauteur vraie des textes. Barres du système :
  // 24 dp en haut, 48 dp en bas.
  Rect codeDe(WidgetTester t) => t.getRect(find.byKey(const Key('pe_badge_code')));

  for (final (nom, dp, entier) in [
    ('Sunmi V2s', const Size(360, 720), true),
    ('téléphone 360 dp (360 × 800)', const Size(360, 800), true),
    // 360 × 640 (petit écran ancien) : à ×1,3 le bas du QR passait déjà sous la barre du système AVANT 1.5.2 (taille du
    // code inchangée) ; la mention, en dessous, ne le déplace pas.
    ('téléphone 360 dp (360 × 640)', const Size(360, 640), false),
  ]) {
    for (final symbologie in ['QR', 'CODE128']) {
      for (final pin in [false, true]) {
        testWidgets('$nom, texte ×1,3, $symbologie${pin ? ', rappel du PIN' : ''} : mention sous le code, code jamais descendu',
            (t) async {
          await ouvrir(t, _badge(symbologie: symbologie, pin: pin), dp: dp, texte: 1.3);
          expect(t.takeException(), isNull, reason: 'aucun débordement');
          final avec = codeDe(t);
          final m = t.getRect(_mentionF);
          expect(m.top, greaterThanOrEqualTo(avec.bottom), reason: 'mention sous le code');
          expect(m.left, greaterThanOrEqualTo(0));
          expect(m.right, lessThanOrEqualTo(dp.width));
          expect(avec.top, greaterThanOrEqualTo(24 + 56), reason: 'sous la barre de titre : $avec');
          expect(avec.left, greaterThanOrEqualTo(0));
          expect(avec.right, lessThanOrEqualTo(dp.width));
          if (entier) expect(avec.bottom, lessThanOrEqualTo(dp.height - 48), reason: 'code entier dans l\'écran : $avec');
          await t.pumpWidget(const SizedBox());
          await ouvrir(t, _badge(symbologie: symbologie, pin: pin, pasImprime: false), dp: dp, texte: 1.3);
          // Écran assez haut : tout est centré, la mention fait REMONTER le code ; sinon il reste en place.
          expect(avec.top, lessThanOrEqualTo(codeDe(t).top), reason: 'la mention ne descend jamais le code : $avec / ${codeDe(t)}');
          await t.pumpWidget(const SizedBox());
        });
      }
    }
  }

  testWidgets('disparaît avec le badge après 60 s', (t) async {
    await ouvrir(t, _badge());
    expect(_mentionF, findsOneWidget);
    await t.pump(const Duration(seconds: 59));
    expect(_mentionF, findsOneWidget);
    await t.pump(const Duration(seconds: 1));
    await t.pump();
    expect(find.byKey(const Key('pe_badge_code')), findsNothing);
    expect(_mentionF, findsNothing);
    expect(find.text('Badge masqué. Affichez-le de nouveau pour vous connecter.'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('disparaît avec le badge en arrière-plan', (t) async {
    await ouvrir(t, _badge());
    expect(_mentionF, findsOneWidget);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await t.pump();
    expect(find.byKey(const Key('pe_badge_code')), findsNothing);
    expect(_mentionF, findsNothing);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump();
    expect(_mentionF, findsNothing, reason: 'aucune relecture automatique');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('disparaît avec « Masquer maintenant » ; revient avec « Afficher de nouveau »', (t) async {
    await ouvrir(t, _badge());
    await t.ensureVisible(find.byKey(const Key('pe_badge_masquer')));
    await t.tap(find.byKey(const Key('pe_badge_masquer')));
    await t.pump();
    expect(_mentionF, findsNothing);
    await t.tap(find.byKey(const Key('pe_badge_nouveau')));
    await t.pump();
    await t.pump();
    expect(_mentionF, findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
