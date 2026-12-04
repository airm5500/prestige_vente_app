// ERGONOMIE — 5.8.0 (Réserve) : écran de pointage et rapport du contrôle sur 320 dp et 360 dp (texte ×1,0 et ×1,3),
// Sunmi V2s (360 × 640), Sunmi V3 et tablette : aucun débordement, champ « Réel compté » grand (≥ 48 dp de haut, chiffres
// ≥ 24 sp), textes ≥ 12 sp, bouton ≥ 48 dp, barre du bas TOUJOURS visible, même clavier ouvert (au-dessus du clavier).
// Données fictives.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/droits/droits_modules.dart';
import 'package:prestige_vente_app/reserve/reserve_controle_screen.dart';
import 'package:prestige_vente_app/reserve/reserve_models.dart';

import 'outils/reserve_560_fictive.dart';
import 'outils/reserve_580_fictive.dart';

void main() {
  setUp(() => DroitsModules.instance.fixer(reserveDedie: true, reserveSuggestions: true));
  tearDown(DroitsModules.instance.oublier);

  for (final (nom, dp, texte) in [
    ('320 dp ×1,3', const Size(320, 568), 1.3),
    ('Sunmi V2s ×1,0', const Size(360, 640), 1.0),
    ('Sunmi V2s ×1,3', const Size(360, 640), 1.3),
    ('Sunmi V3', const Size(411, 731), 1.0),
    ('tablette', const Size(1280, 800), 1.0),
  ]) {
    Future<void> taille(WidgetTester t) async {
      t.view.physicalSize = dp * 2;
      t.view.devicePixelRatio = 2;
      t.platformDispatcher.textScaleFactorTestValue = texte;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    }

    testWidgets('$nom : pointage lisible, barre du bas visible clavier ouvert', (t) async {
      await taille(t);
      final api = ApiPointageFictive();
      await t.pumpWidget(MaterialApp(
          home: ReserveControleDetailScreen(
              api: api, entete: EnteteSuggestion.fromJson(enteteFictif(id: 'S-PT-1', ref: 'SR-RAY-261203-090000-REFERENCE-LONGUE')))));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      final champ = find.byKey(const ValueKey('pointage-reel-D1'));
      expect(t.getSize(champ).height, greaterThanOrEqualTo(48));
      expect(t.widget<TextField>(champ).style!.fontSize, greaterThanOrEqualTo(24));
      expect(t.getSize(find.byKey(const ValueKey('pointage-valider'))).height, greaterThanOrEqualTo(48));
      for (final e in find.descendant(of: find.byKey(const ValueKey('pointage-liste')), matching: find.byType(Text)).evaluate()) {
        final s = (e.widget as Text).style?.fontSize;
        if (s != null) expect(s, greaterThanOrEqualTo(12), reason: (e.widget as Text).data);
      }
      // Clavier ouvert (300 dp) : la barre reste au-dessus.
      t.view.viewInsets = const FakeViewPadding(bottom: 300 * 2);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      final barre = t.getRect(find.byKey(const ValueKey('pointage-barre')));
      expect(barre.bottom, lessThanOrEqualTo(dp.height - 300 + 0.5));
      expect(find.byKey(const ValueKey('pointage-compteur')).hitTestable(), findsOneWidget);
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      // Saisies, confirmation dans le bouton (texte long) : pas de débordement.
      for (final (id, v) in const [('D1', '999999'), ('D2', '0'), ('D3', '123456')]) {
        await t.ensureVisible(find.byKey(ValueKey('pointage-reel-$id'), skipOffstage: false));
        await t.pumpAndSettle();
        await t.enterText(find.byKey(ValueKey('pointage-reel-$id')), v);
        await t.pump();
      }
      await t.tap(find.byKey(const ValueKey('pointage-valider')));
      await t.pump();
      expect(t.takeException(), isNull);
      await t.pump(const Duration(seconds: 5));
    });

    testWidgets('$nom : rapport sans débordement', (t) async {
      await taille(t);
      final api = ApiPointageFictive();
      api.sim.controler('S-PT-1', {
        'observation': 'Observation fictive assez longue pour passer sur plusieurs lignes dans le rapport du contrôle',
        'lignes': [
          for (final (id, v) in const [('D1', 999999), ('D2', 0), ('D3', 4)]) {'lg_SUGGESTION_RESERVE_DETAIL_ID': id, 'int_STOCK_REEL': v}
        ]
      });
      await t.pumpWidget(MaterialApp(home: ReserveControleDetailScreen(api: api, entete: EnteteSuggestion.fromJson(enteteFictif(id: 'S-PT-1')))));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.text('Le stock n\'a pas été ajusté.'), findsOneWidget);
    });
  }
}
