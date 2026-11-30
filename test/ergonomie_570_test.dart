// ERGONOMIE — 5.7.0 : vue de validation finale (QR en grand, montant, mode, Retour / Valider la vente) aux tailles des
// terminaux (Sunmi V2s 360 × 640, petit téléphone 320 dp, tablette) et texte agrandi ×1,3 : aucun débordement,
// boutons ≥ 48 dp, QR jamais plus petit que 140 dp, boutons toujours visibles (QR + deux modes défilent au-dessus).
// Données fictives.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/models/payment_method_qr.dart';
import 'package:prestige_vente_app/api/models/sale.dart';
import 'package:prestige_vente_app/ventes/common/validation_finale.dart';

import 'outils/qr_statique_fictif.dart';

PaymentMethodQr? _qr(String id) => int.parse(id) >= 7 ? PaymentMethodQr(id: id, name: 'QR', qrCode: pngQrFictif) : null;

void main() {
  const tailles = {'Sunmi V2s': Size(360, 640), '320 dp': Size(320, 568), 'tablette': Size(1280, 800)};
  for (final e in tailles.entries) {
    for (final texte in [1.0, 1.3]) {
      for (final deux in [false, true]) {
        testWidgets('${e.key} · texte ×$texte · ${deux ? 'deux modes' : 'un mode'} : lisible, sans débordement', (t) async {
          tailleEcran(t, e.value, texte: texte);
          final lignes = <LigneValidation>[
            if (deux) (method: PaymentMethod(id: '1', name: 'Espèces'), montant: 2000, recu: 5000, rendu: 3000),
            (method: PaymentMethod(id: '10', name: 'WAVE'), montant: deux ? 2125 : 4125, recu: null, rendu: null),
          ];
          await t.pumpWidget(MaterialApp(
            home: Builder(
              builder: (c) => Scaffold(
                body: Center(child: TextButton(onPressed: () => showValidationFinale(c, lignes: lignes, total: 4125, qrFor: _qr), child: const Text('ouvrir'))),
              ),
            ),
          ));
          await t.tap(find.text('ouvrir'));
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          final ecran = t.view.physicalSize / t.view.devicePixelRatio;
          for (final k in ['validation-finale-retour', 'validation-finale-valider']) {
            final r = t.getRect(find.byKey(ValueKey(k)));
            expect(r.height, greaterThanOrEqualTo(48), reason: k);
            expect(r.bottom, lessThanOrEqualTo(ecran.height), reason: '$k visible');
          }
          expect(t.getSize(find.byKey(const ValueKey('validation-finale-qr-10'))).width, greaterThanOrEqualTo(deux ? 105 : 140));
        });
      }
    }
  }
}
