// PERFORMANCE — 5.6.0 : QR statiques des modes. Lecture de 200 modes avec une image de 60 Ko chacun (octets signés
// d'org.json) < 1 500 ms ; 20 000 recherches du QR du mode choisi < 300 ms ; une seule lecture de
// GET v1/modereglement/all par vente (aucune requête de plus qu'en 5.5.0). Données fictives.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/models/payment_method_qr.dart';
import 'package:prestige_vente_app/ventes/prevente/vente_controller.dart';

import '../outils/qr_statique_fictif.dart';

void main() {
  test('lecture de 200 modes avec image de 60 Ko', () {
    final image = octetsSignes(Uint8List.fromList(List<int>.generate(60000, (i) => (i * 31) & 0xFF)));
    final data = [for (var i = 0; i < 200; i++) modeReglementJson('$i', 'MODE $i', qr: image)];
    final sw = Stopwatch()..start();
    final l = [for (final j in data) PaymentMethodQr.fromJson(j)];
    sw.stop();
    expect(l.every((m) => m.qrCode!.length == 60000), isTrue);
    expect(sw.elapsedMilliseconds, lessThan(1500), reason: '${sw.elapsedMilliseconds} ms');
  });

  test('20 000 recherches du QR du mode choisi', () {
    final l = [for (var i = 0; i < 40; i++) PaymentMethodQr(id: '$i', name: 'M$i', qrCode: i.isEven ? pngQrFictif : null, modeId: 'MR-$i')];
    final sw = Stopwatch()..start();
    var trouves = 0;
    for (var i = 0; i < 20000; i++) {
      if (qrStatiquePour('${i % 45}', [l, const []])?.qrCode != null) trouves++;
    }
    sw.stop();
    expect(trouves, greaterThan(0));
    expect(sw.elapsedMilliseconds, lessThan(300), reason: '${sw.elapsedMilliseconds} ms');
  });

  test('une seule lecture de GET v1/modereglement/all par vente', () async {
    final gw = GatewayQrFictive();
    final c = VenteController(gateway: gw);
    await c.loadQrMethods(); // ouverture de la vente
    await c.loadQrMethods(); // encaissement
    for (var i = 0; i < 50; i++) {
      c.qrFor('10');
    }
    expect(gw.lecturesQr, 1);
  });
}
