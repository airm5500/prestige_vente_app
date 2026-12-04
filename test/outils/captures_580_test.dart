// Captures RÉELLES (polices Roboto) de Prestige Mobile V3 5.8.0, données FICTIVES : contrôle d'une suggestion de réserve
// PAR POINTAGE (écran de pointage à l'ouverture, saisies avec écarts colorés, confirmation dans le bouton, rapport,
// contrôle d'avant le 03/12) ; Sunmi V2s et téléphone 360 dp. Outil hors CI :
//   CAPTURES=/dossier flutter test test/outils/captures_580_test.dart --update-goldens
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/droits/droits_modules.dart';
import 'package:prestige_vente_app/reserve/reserve_controle_screen.dart';
import 'package:prestige_vente_app/reserve/reserve_models.dart';

import 'captures_store_v3_test.dart' show chargerPolicesReelles, capturerFidele;
import 'reserve_560_fictive.dart';
import 'reserve_580_fictive.dart';

final _base = Platform.environment['CAPTURES'] ?? '/tmp/captures_580';
final _actif = Platform.environment['CAPTURES'] != null;

Future<void> _capture(WidgetTester t, String nom) => capturerFidele(t, find.byType(MaterialApp).first, Uri.file('$_base/$nom.png'));

void _taille(WidgetTester t, Size dp, EdgeInsets systeme) {
  const dpr = 2.0;
  t.view.physicalSize = dp * dpr;
  t.view.devicePixelRatio = dpr;
  t.view.padding = FakeViewPadding(top: systeme.top * dpr, bottom: systeme.bottom * dpr);
  t.view.viewPadding = FakeViewPadding(top: systeme.top * dpr, bottom: systeme.bottom * dpr);
  addTearDown(t.view.reset);
}

EnteteSuggestion _entete(ApiPointageFictive api, String id) {
  final s = api.sim.suggestions[id]!;
  return EnteteSuggestion.fromJson(enteteFictif(id: id, ref: s.ref, cat: s.categorie, controlee: s.date != null, observation: s.observation ?? ''));
}

void main() {
  setUpAll(() async {
    if (_actif) await chargerPolicesReelles();
  });
  setUp(() => DroitsModules.instance.fixer(reserveDedie: true, reserveSuggestions: true));

  final tailles = [
    (const Size(360, 720), 'sunmi_v2s', const EdgeInsets.only(top: 24, bottom: 48)),
    (const Size(360, 640), 'telephone_360', const EdgeInsets.only(top: 24, bottom: 48)),
  ];

  for (final (dp, nom, sys) in tailles) {
    testWidgets('Prestige Mobile 5.8.0 — contrôle par pointage — $nom', (t) async {
      _taille(t, dp, sys);
      final api = ApiPointageFictive();
      await t.pumpWidget(MaterialApp(home: ReserveControleDetailScreen(api: api, entete: _entete(api, 'S-PT-1'))));
      await t.pumpAndSettle();
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
      await _capture(t, '1_pointage_ouverture_reserve_vers_rayon_$nom');
      for (final (id, v) in const [('D1', '9'), ('D2', '3')]) {
        await t.ensureVisible(find.byKey(ValueKey('pointage-reel-$id'), skipOffstage: false));
        await t.pumpAndSettle();
        await t.enterText(find.byKey(ValueKey('pointage-reel-$id')), v);
        await t.pumpAndSettle();
      }
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
      await _capture(t, '2_pointage_ecarts_valider_2_a_saisir_$nom');
      await t.ensureVisible(find.byKey(const ValueKey('pointage-reel-D3'), skipOffstage: false));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const ValueKey('pointage-reel-D3')), '1');
      await t.pumpAndSettle();
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('pointage-valider')));
      await t.pump();
      await _capture(t, '3_pointage_confirmation_dans_le_bouton_$nom');
      await t.tap(find.byKey(const ValueKey('pointage-valider')));
      await t.pumpAndSettle();
      await _capture(t, '4_rapport_controle_$nom');
      await t.pump(const Duration(seconds: 7));
      await t.pumpAndSettle();

      final b = ApiPointageFictive();
      await t.pumpWidget(MaterialApp(home: ReserveControleDetailScreen(key: const ValueKey('b'), api: b, entete: _entete(b, 'S-PT-2'))));
      await t.pumpAndSettle();
      await t.ensureVisible(find.byKey(const ValueKey('pointage-reel-E1'), skipOffstage: false));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const ValueKey('pointage-reel-E1')), '20');
      await t.pumpAndSettle();
      await t.ensureVisible(find.byKey(const ValueKey('pointage-ajouter-observation'), skipOffstage: false));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('pointage-ajouter-observation')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const ValueKey('pointage-observation')), 'Rayon rangé, rien à signaler');
      await t.pumpAndSettle();
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
      await _capture(t, '5_pointage_rayon_vers_reserve_observation_$nom');

      final c = ApiPointageFictive();
      await t.pumpWidget(MaterialApp(home: ReserveControleDetailScreen(key: const ValueKey('c'), api: c, entete: _entete(c, 'S-PT-3'))));
      await t.pumpAndSettle();
      await _capture(t, '6_rapport_ancien_sans_pointage_$nom');
    }, skip: !_actif);
  }
}
