// ERGONOMIE — 5.6.0 : QR statique du mobile money choisi, sur 320 / 360 dp (texte ×1,0 et ×1,3), Sunmi V3 et tablette
// paysage (résumé à côté) : QR entièrement visible au-dessus de « VALIDER », aucun débordement, libellés lisibles
// (≥ 12 sp), consigne sous le QR. Données fictives.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/models/payment_method_qr.dart';
import 'package:prestige_vente_app/ventes/core/vente_result.dart';
import 'package:prestige_vente_app/ventes/prevente/encaissement_page.dart';
import 'package:prestige_vente_app/ventes/prevente/vente_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'outils/qr_statique_fictif.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({...prefsModesFictifs});
    QrStatiquesSession.oublier();
  });

  for (final (nom, taille, texte) in [
    ('320 × 568 dp', const Size(320, 568), 1.0),
    ('360 × 640 dp, texte ×1,3', const Size(360, 640), 1.3),
    ('Sunmi V3 411 × 731 dp', const Size(411, 731), 1.0),
    ('tablette paysage 1280 × 800 dp', const Size(1280, 800), 1.0),
  ]) {
    testWidgets('$nom : QR visible, aucun débordement, consigne lisible', (t) async {
      tailleEcran(t, taille, texte: texte);
      final c = VenteController(gateway: GatewayQrFictive());
      await ouvrirEncaissement(
          t,
          () => pageEncaissementFictive(
                actions: EncaissementActions(
                  paymentMethods: c.paymentMethods,
                  loadQrMethods: c.loadQrMethods,
                  qrFor: c.qrFor,
                  encaisser: (m, r, rr) async => const VenteOk((dejaCloturee: false)),
                ),
              ));
      final tuile = find.byKey(const ValueKey('mode-9'));
      await t.ensureVisible(tuile);
      await t.pumpAndSettle();
      await t.tap(tuile);
      await t.pumpAndSettle();
      final qr = find.byKey(const ValueKey('encaissement-qr'));
      expect(entierementVisible(t, qr), isTrue);
      expect(t.getSize(qr).shortestSide, greaterThanOrEqualTo(120), reason: 'QR assez grand pour être scanné');
      final consigne = find.text('Faites scanner ce QR au client');
      expect(entierementVisible(t, consigne), isTrue);
      expect(t.widget<Text>(consigne).style?.fontSize ?? 14, greaterThanOrEqualTo(12));
      expect(t.takeException(), isNull);
    });
  }
}
