// PrestigePOS 1.33.0 — prix et taux de référence en vente assurance de Prestige Mobile V3 5.20.0 (code partagé) :
// action « Prise en charge » et panneau de la vente assurance, routes v1/prix-reference, réglages KEY_PRIX_REF_*.
// PrestigePOS n'a pas de caisse (borne libre-service et son administration seulement) : aucun de ses écrans n'ouvre la
// vente assurance, la fonction n'y est jamais ouverte et aucune de ces requêtes n'est faite. La borne garde son panier
// d'avant (aucune petite ligne, aucune action de plus).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('PrestigePOS : vente assurance, panneau « Prise en charge » et routes v1/prix-reference jamais ouverts', () {
    final pos = [
      File('lib/main_pos.dart'),
      ...Directory('lib/prestigepos').listSync(recursive: true).whereType<File>(),
      ...Directory('lib/borne').listSync(recursive: true).whereType<File>(),
    ].where((f) => f.path.endsWith('.dart'));
    expect(pos, isNotEmpty);
    for (final f in pos) {
      expect(
          f.readAsStringSync(),
          isNot(matches(RegExp(
              r'VenteAssuranceScreen|AssuranceController|prise_en_charge_panel|prix_reference|PrixReferenceGateway|LigneSupplement|prix-reference|KEY_PRIX_REF'))),
          reason: f.path);
    }
  });

  test('code partagé de Prestige Mobile 5.20.0 présent (fusion), confiné à la vente assurance', () {
    expect(File('lib/ventes/assurance/prise_en_charge_panel.dart').existsSync(), isTrue);
    expect(File('lib/ventes/assurance/assurance_step_produits.dart').readAsStringSync(),
        contains('sousLigne: c.prixReferenceActif ? c.resumePriseEnCharge : null,'));
    // Panier commun (borne exclue, elle a son propre panier) : sans les nouveaux champs, panier d'avant.
    expect(File('lib/ventes/prevente/vente_cart.dart').readAsStringSync(), contains('if (sousLigne case final t?) _SousLigne(t),'));
  });
}
