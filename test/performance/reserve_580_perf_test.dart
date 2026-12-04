// PERFORMANCE — 5.8.0 (Réserve) : contrôle PAR POINTAGE d'une grosse suggestion (200 produits) : ouverture < 3 000 ms
// avec UNE lecture de GET {id}/pointage ; une saisie (écart, compteur recalculés) < 250 ms ; validation : UN envoi et
// une relecture du rapport. Données fictives.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/droits/droits_modules.dart';
import 'package:prestige_vente_app/reserve/reserve_controle_screen.dart';
import 'package:prestige_vente_app/reserve/reserve_models.dart';
import 'package:prestige_vente_app/reserve/reserve_pointage_screen.dart';

import '../outils/performance.dart';
import '../outils/reserve_560_fictive.dart';
import '../outils/reserve_580_fictive.dart';

void main() {
  setUp(() => DroitsModules.instance.fixer(reserveDedie: true, reserveSuggestions: true));
  tearDown(DroitsModules.instance.oublier);

  testWidgets('200 produits : ouverture, saisie, validation', (t) async {
    t.view.physicalSize = const Size(720, 1280);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final sim = SimulationPointage();
    sim.suggestions['S-GROS'] = SuggestionSimulee('S-GROS', 'SR-RAY-261203-120000', 'RAYON', [
      for (var i = 0; i < 200; i++) LigneSimulee('G$i', 'F$i', '${3400930100000 + i}', 'PRODUIT FICTIF $i', deplacee: 1 + i % 5),
    ]);
    for (var i = 0; i < 200; i++) {
      sim.rayon['F$i'] = i % 7;
    }
    final api = ApiPointageFictive(sim);
    final sw = Stopwatch()..start();
    await t.pumpWidget(MaterialApp(
        home: ReserveControleDetailScreen(api: api, entete: EnteteSuggestion.fromJson(enteteFictif(id: 'S-GROS', ref: 'SR-RAY-261203-120000')))));
    await t.pumpAndSettle();
    sw.stop();
    mesurer('5.8.0 : ouverture du pointage (200 produits)', sw.elapsedMilliseconds, seuil: 3000, unite: 'ms');
    expect(sw.elapsedMilliseconds, lessThan(3000));
    expect(api.lectures, ['S-GROS'], reason: 'une seule lecture');
    expect(find.text('Valider (200 à saisir)'), findsOneWidget);

    final vue = t.state<PointageControleVueState>(find.byType(PointageControleVue));
    for (var i = 1; i < 200; i++) {
      vue.saisir('G$i', '${i % 7}');
    }
    await t.pump();
    expect(find.byKey(const ValueKey('pointage-carte-G199')), findsNothing, reason: 'carte lointaine pas construite');
    final saisie = Stopwatch()..start();
    await t.enterText(find.byKey(const ValueKey('pointage-reel-G0')), '3');
    await t.pump();
    saisie.stop();
    mesurer('5.8.0 : une saisie du réel (200 produits)', saisie.elapsedMilliseconds, seuil: 250, unite: 'ms');
    expect(saisie.elapsedMilliseconds, lessThan(250));
    expect(find.text('Pointés 200 / 200 · écarts 1'), findsOneWidget);
    // Aller au dernier produit par son CIP : carte construite et ouverte.
    // Mesure : jusqu'à ce que la carte soit construite et son champ sélectionné. Le saut construit les cartes intermédiaires
    // (hauteurs variables) : même ordre de grandeur que l'ouverture, même seuil.
    final aller = Stopwatch()..start();
    vue.allerAuCode('${3400930100000 + 199}');
    final champ = find.byKey(const ValueKey('pointage-reel-G199'), skipOffstage: false);
    var images = 0;
    while (images < 20 && (champ.evaluate().isEmpty || !t.widget<TextField>(champ).focusNode!.hasFocus)) {
      await t.pump(const Duration(milliseconds: 16));
      images++;
    }
    aller.stop();
    expect(t.widget<TextField>(champ).focusNode!.hasFocus, isTrue);
    mesurer('5.8.0 : aller au 200e produit par son CIP', aller.elapsedMilliseconds, seuil: 3000, unite: 'ms', detail: '$images images');
    expect(aller.elapsedMilliseconds, lessThan(3000));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('pointage-valider')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('pointage-valider')));
    await t.pumpAndSettle();
    expect(api.envois, hasLength(1));
    expect((api.envois.single.corps['lignes'] as List), hasLength(200));
    expect(api.lectures, hasLength(2), reason: 'rapport relu une fois');
    mesurer('5.8.0 : validation du pointage — requêtes', api.envois.length + api.lectures.length - 1, seuil: 2, unite: 'requêtes');
    expect(find.text('200 produits : 199 conformes, 1 en écart, total +3'), findsOneWidget);
  });
}
