// ERGONOMIE — 5.6.0 (Réserve) : emplacements rayon / réserve et écrans du contrôle sur 320 dp et 360 dp (texte ×1,0 et
// ×1,3), Sunmi V3 et tablette : aucun débordement (codes longs passés à la ligne), textes ≥ 12 sp, boutons ≥ 48 dp.
// Données fictives.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/droits/droits_modules.dart';
import 'package:prestige_vente_app/reserve/reserve_controle_screen.dart';
import 'package:prestige_vente_app/reserve/reserve_models.dart';
import 'package:prestige_vente_app/reserve/reserve_widgets.dart';

import 'outils/reserve_560_fictive.dart';

void main() {
  setUp(() => DroitsModules.instance.fixer(reserveDedie: true, reserveSuggestions: true));
  tearDown(DroitsModules.instance.oublier);

  for (final (nom, dp, texte) in [
    ('320 dp ×1,3', const Size(320, 568), 1.3),
    ('360 dp ×1,0', const Size(360, 720), 1.0),
    ('360 dp ×1,3', const Size(360, 720), 1.3),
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

    testWidgets('$nom : emplacements longs passés à la ligne, lisibles', (t) async {
      await taille(t);
      await t.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              for (final s in SensReserve.values)
                EmplacementsLigne(rayon: 'RAYON PARAPHARMACIE ALLÉE 12 ÉTAGÈRE B', reserve: 'RÉSERVE ARRIÈRE-BOUTIQUE CASIER R-03-12', sens: s),
              const EmplacementsLigne(rayon: 'A12', reserve: '', sens: SensReserve.versRayon),
            ]),
          ),
        ),
      ));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      for (final e in find.byKey(const ValueKey('reserve-empl-reserve')).evaluate()) {
        expect(t.getRect(find.byWidget(e.widget)).right, lessThanOrEqualTo(dp.width));
      }
      for (final txt in find.descendant(of: find.byType(EmplacementsLigne), matching: find.byType(Text)).evaluate()) {
        expect((txt.widget as Text).style!.fontSize!, greaterThanOrEqualTo(12));
      }
      expect(find.text('Réserve : non renseigné'), findsOneWidget);
    });

    testWidgets('$nom : liste et détail du contrôle sans débordement, bouton ≥ 48 dp', (t) async {
      await taille(t);
      final api = ApiControleFictive();
      await t.pumpWidget(MaterialApp(home: ReserveControleScreen(api: api)));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.ensureVisible(find.byKey(const ValueKey('controle-carte-S-CTL-1')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('controle-carte-S-CTL-1')));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(t.getSize(find.byKey(const ValueKey('controle-confirmer'))).height, greaterThanOrEqualTo(48));
      await t.tap(find.byKey(const ValueKey('controle-confirmer')));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.byKey(const ValueKey('controle-observation')), findsOneWidget);
    });
  }
}
