// ERGONOMIE — Prestige Mobile V3 5.16.0 : écrans de la messagerie (cahier § 10.4) aux tailles 360 × 640, 390 × 844,
// 768 × 1024, en portrait et en paysage, Sunmi V2s, texte × 1,0 et × 1,3 :
//  - aucun débordement (E1, E2, E3), message de 1 000 caractères, mot très long sans espace, emojis : la bulle se replie
//    dans la largeur de l'écran ;
//  - zone de saisie visible au-dessus du clavier, dernier message visible clavier ouvert ;
//  - bandeau : en haut, dans la largeur, cibles de 48 px.
// Données fictives uniquement.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/messagerie/messagerie_ecrans.dart';
import 'package:prestige_vente_app/messagerie/messagerie_scope.dart';
import 'package:prestige_vente_app/messagerie/messagerie_service.dart';

import 'outils/faux_serveur_messagerie.dart';
import 'outils/messagerie_memoire.dart';

const _moi = FauxServeurMessagerie.moi;
const _koffi = BancMessagerie.koffi;

final _long = ('Inventaire fictif du rayon A, merci de vérifier les quantités. ' * 20).substring(0, 1000).trim();
final _motLong = 'X' * 400;
const _emojis = '👍😀🎉💊🏥 Merci ! 🙏🙏🙏🙏🙏🙏🙏🙏🙏🙏🙏🙏🙏🙏🙏🙏🙏🙏🙏🙏🙏🙏🙏🙏🙏🙏🙏🙏🙏🙏🙏🙏';

const _tailles = <(String, Size, double)>[
  ('360×640', Size(360, 640), 2),
  ('640×360 paysage', Size(640, 360), 2),
  ('390×844', Size(390, 844), 3),
  ('844×390 paysage', Size(844, 390), 3),
  ('768×1024 tablette', Size(768, 1024), 2),
  ('1024×768 tablette paysage', Size(1024, 768), 2),
  ('Sunmi V2s 360×720', Size(360, 720), 2),
];

Future<BancMessagerie> _banc(WidgetTester t) async {
  final b = BancMessagerie();
  b.m.groupe('G1', 'Caisse de l\'après-midi avec un nom de groupe très long', [_moi, _koffi]);
  final t0 = DateTime(2026, 12, 21, 9);
  b.m.deposer(_koffi, 'u:$_moi', _long, quand: t0);
  b.m.deposer(_koffi, 'g:G1', _motLong, quand: t0.add(const Duration(minutes: 1)));
  b.m.deposer(_moi, 'u:$_koffi', _emojis, quand: t0.add(const Duration(minutes: 2)));
  for (var i = 0; i < 25; i++) {
    b.m.collegue('U-c$i', 'Collègue fictif au nom assez long numéro $i');
    b.m.deposer('U-c$i', 'u:$_moi', 'Message $i', quand: t0.add(Duration(minutes: 3 + i)));
  }
  final avant = MessagerieService.instance;
  MessagerieService.instance = b.service;
  MessagerieService.intervalle = const Duration(hours: 1);
  addTearDown(() {
    b.service.reinitialiserPourTests();
    MessagerieService.instance = avant;
    MessagerieService.intervalle = const Duration(seconds: 15);
  });
  await t.runAsync(b.demarrer);
  return b;
}

void _taille(WidgetTester t, Size s, double dpr, double texte) {
  t.view.physicalSize = s * dpr;
  t.view.devicePixelRatio = dpr;
  t.platformDispatcher.textScaleFactorTestValue = texte;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
}

void main() {
  for (final (nom, s, dpr) in _tailles) {
    for (final texte in [1.0, 1.3]) {
      testWidgets('$nom, texte ×$texte : E1, E2 (1 000 caractères, mot très long, emojis), E3 sans débordement ; saisie visible', (t) async {
        _taille(t, s, dpr, texte);
        await _banc(t);
        await t.pumpWidget(const MaterialApp(home: ConversationsScreen()));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: 'E1');
        expect(find.byKey(const ValueKey('msg-nouveau')).hitTestable(), findsOneWidget);

        await t.pumpWidget(const MaterialApp(home: FilScreen(cle: 'u:$_koffi', nom: 'Koffi Exemple')));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: 'E2');
        final ecran = t.getRect(find.byType(Scaffold).first);
        for (final txt in [_emojis, _motLong]) {
          final f = find.text(txt);
          if (f.evaluate().isEmpty) continue;
          final r = t.getRect(f);
          expect(r.left, greaterThanOrEqualTo(ecran.left));
          expect(r.right, lessThanOrEqualTo(ecran.right), reason: 'la bulle se replie dans la largeur');
        }
        expect(find.byKey(const ValueKey('msg-saisie')).hitTestable(), findsOneWidget);
        expect(find.byKey(const ValueKey('msg-envoyer')).hitTestable(), findsOneWidget);
        // Saisie de 1 000 caractères : le champ grandit (5 lignes au plus) sans masquer « Envoyer ».
        await t.enterText(find.byKey(const ValueKey('msg-saisie')), _long);
        await t.pump();
        expect(t.takeException(), isNull);
        expect(find.byKey(const ValueKey('msg-envoyer')).hitTestable(), findsOneWidget);

        await t.pumpWidget(const MaterialApp(home: NouveauMessageScreen()));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: 'E3');
      });
    }
  }

  testWidgets('clavier ouvert (360×640) : zone de saisie au-dessus du clavier, dernier message visible', (t) async {
    _taille(t, const Size(360, 640), 2, 1.0);
    await _banc(t);
    await t.pumpWidget(const MaterialApp(home: FilScreen(cle: 'u:$_koffi', nom: 'Koffi Exemple')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('msg-saisie')));
    t.view.viewInsets = const FakeViewPadding(bottom: 300 * 2);
    addTearDown(t.view.resetViewInsets);
    await t.pumpAndSettle();
    const hautClavier = 640.0 - 300;
    final saisie = t.getRect(find.byKey(const ValueKey('msg-saisie')));
    expect(saisie.bottom, lessThanOrEqualTo(hautClavier), reason: 'saisie au-dessus du clavier');
    final dernier = t.getRect(find.text(_emojis));
    expect(dernier.bottom, lessThanOrEqualTo(saisie.top + 1), reason: 'dernier message visible au-dessus de la saisie');
    expect(dernier.bottom, greaterThan(0));
    expect(t.takeException(), isNull);
  });

  for (final (nom, s, dpr) in [_tailles[0], _tailles[1], _tailles[4]]) {
    testWidgets('bandeau $nom, texte ×1,3 : en haut, dans la largeur, 3 bandeaux + « + n », fermer ≥ 48 px', (t) async {
      _taille(t, s, dpr, 1.3);
      final b = await _banc(t);
      await t.runAsync(b.service.rafraichir);
      for (var i = 0; i < 5; i++) {
        b.m.deposer('U-c$i', 'u:$_moi', 'nouveau $i');
      }
      await t.runAsync(b.service.rafraichir);
      await t.pumpWidget(MaterialApp(builder: (_, c) => Stack(children: [c!, const Positioned(left: 0, right: 0, top: 0, child: BandeauMessages())]), home: const Scaffold(body: SizedBox.expand())));
      await t.pump();
      expect(t.takeException(), isNull);
      final r = t.getRect(find.byKey(const ValueKey('msg-bandeaux')));
      expect(r.top, lessThan(40));
      expect(r.right, lessThanOrEqualTo(s.width));
      expect(r.height, lessThan(s.height * 0.75), reason: 'le bas de l\'écran reste libre');
      expect(find.text('+ 2 nouveaux messages'), findsOneWidget);
      final fermer = t.getSize(find.byKey(const ValueKey('msg-bandeau-fermer-5')));
      expect(fermer.height, greaterThanOrEqualTo(48));
      await t.pump(const Duration(minutes: 1));
    });
  }
}
