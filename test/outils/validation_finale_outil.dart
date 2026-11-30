// 5.7.0 — vue de validation finale de l'encaissement (lib/ventes/common/validation_finale.dart) : après l'appui sur le
// bouton de la page d'encaissement, la vue s'ouvre ; les parcours de vente des tests la valident (« Valider la vente »)
// comme le fait le pharmacien. Sans vue à l'écran (agrégateur B3, prévente déjà payée, « Réessayer »), rien n'est fait.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final Finder vueFinaleValider = find.byKey(const ValueKey('validation-finale-valider'));
final Finder vueFinaleRetour = find.byKey(const ValueKey('validation-finale-retour'));

/// Attend la vue de validation finale (quelques images) et touche « Valider la vente » ; false : pas de vue.
Future<bool> validerVueFinale(WidgetTester t) async {
  for (var i = 0; i < 6 && vueFinaleValider.evaluate().isEmpty; i++) {
    await t.pump(const Duration(milliseconds: 16));
  }
  if (vueFinaleValider.evaluate().isEmpty) return false;
  await t.tap(vueFinaleValider);
  await t.pump();
  return true;
}
