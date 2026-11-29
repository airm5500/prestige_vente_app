// UNITAIRES — 5.6.0 : QR statique des modes de règlement (retour du pharmacien du 29/11). Lecture tolérante de
// GET v1/modereglement/all (octets signés d'org.json, base64, data URI, vide, illisible), correspondance du mode
// d'encaissement (type de règlement, puis id du mode ; celui qui a une image d'abord), copie de la session lue à la
// connexion (anciens écrans) quand la lecture de l'écran de vente échoue, pour la Pré-vente / Vente et l'Assurance
// (Carnet : aucune part client à encaisser). Données fictives.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/models/payment_method_qr.dart';
import 'package:prestige_vente_app/ventes/assurance/assurance_controller.dart';
import 'package:prestige_vente_app/ventes/core/vente_result.dart';
import 'package:prestige_vente_app/ventes/prevente/vente_controller.dart';

import 'outils/qr_statique_fictif.dart';

void main() {
  setUp(QrStatiquesSession.oublier);

  group('lecture de GET v1/modereglement/all', () {
    test('octets SIGNÉS d\'org.json ramenés à 0..255 (en-tête PNG intact)', () {
      final m = PaymentMethodQr.fromJson(modeReglementJson('10', 'WAVE', qr: octetsSignes(pngQrFictif)));
      expect(m.id, '10', reason: 'id = typeReglementId (celui de /common/reglement)');
      expect(m.modeId, 'MR-10');
      expect(m.qrCode, pngQrFictif);
      expect(m.qrCode!.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
    });

    test('base64 et data URI acceptés ; vide, null, illisible → pas de QR (jamais d\'exception)', () {
      final b64 = base64.encode(pngQrFictif);
      expect(PaymentMethodQr.fromJson(modeReglementJson('7', 'ORANGE', qr: b64)).qrCode, pngQrFictif);
      expect(PaymentMethodQr.fromJson(modeReglementJson('7', 'ORANGE', qr: 'data:image/png;base64,$b64')).qrCode, pngQrFictif);
      for (final v in <Object?>[null, '', <int>[], 'pas du base64 !', [1, 'x'], 42, {'a': 1}]) {
        expect(PaymentMethodQr.fromJson(modeReglementJson('7', 'ORANGE', qr: v)).qrCode, isNull, reason: '$v');
      }
      expect(PaymentMethodQr.fromJson(modeReglementJson('7', 'ORANGE')).qrCode, isNull, reason: 'champ absent');
    });

    test('identifiants : type, sinon id du mode ; valeurs non textuelles tolérées', () {
      expect(PaymentMethodQr.fromJson({'id': 'MR-5', 'name': 'X'}).id, 'MR-5');
      expect(PaymentMethodQr.fromJson({'id': 5, 'typeReglementId': 10, 'name': null}).id, '10');
      expect(PaymentMethodQr.fromJson({'id': 5, 'typeReglementId': 10, 'name': null}).modeId, '5');
      expect(PaymentMethodQr.fromJson({'typeReglementId': '', 'id': 'MR-9'}).id, 'MR-9');
    });
  });

  group('QR du mode choisi', () {
    final wave = PaymentMethodQr(id: '10', name: 'WAVE', qrCode: pngQrFictif, modeId: 'MR-10');

    test('par type de règlement, puis par id du mode', () {
      expect(qrStatiquePour('10', [
        [wave]
      ]), same(wave));
      expect(qrStatiquePour('MR-10', [
        [wave]
      ]), same(wave), reason: 'id du mode (repli)');
      expect(qrStatiquePour('7', [
        [wave]
      ]), isNull);
      expect(qrStatiquePour('', [
        [wave]
      ]), isNull);
    });

    test('NON-RÉGRESSION : deux modes du même type, le premier sans image → celui qui a le QR', () {
      final sans = PaymentMethodQr(id: '10', name: 'WAVE', modeId: 'MR-A');
      expect(qrStatiquePour('10', [
        [sans, wave]
      ])!.qrCode, pngQrFictif);
      expect(qrStatiquePour('10', [
        [sans]
      ]), same(sans), reason: 'aucun QR : le mode reste trouvé (consigne « Encaissez… »)');
    });

    test('copie de la session lue à la connexion : utilisée quand la liste de l\'écran n\'a pas le QR', () {
      expect(qrStatiquePour('10', [
        const [],
        [wave]
      ]), same(wave));
      QrStatiquesSession.retenir([wave]);
      QrStatiquesSession.retenir(const []);
      expect(QrStatiquesSession.liste.single, same(wave), reason: 'une liste vide ne remplace jamais une liste connue');
    });
  });

  group('contrôleurs des ventes (Pré-vente / Vente, Assurance)', () {
    final wave = PaymentMethodQr(id: '10', name: 'WAVE', qrCode: pngQrFictif, modeId: 'MR-10');

    test('NON-RÉGRESSION : lecture de l\'écran en échec → QR de la session (comme les anciens écrans)', () async {
      QrStatiquesSession.retenir([wave]); // lu à la connexion (SaleProvider)
      for (final echec in <VenteResult<List<PaymentMethodQr>>>[
        const VenteFailed('Serveur injoignable (charger les QR de paiement)'),
        const VenteRefused('Droit manquant', code: VenteRefused.codeInterdit),
      ]) {
        final gw = GatewayQrFictive()..qr = () => echec;
        final v = VenteController(gateway: gw), a = AssuranceController(gateway: gw);
        await v.loadQrMethods();
        await a.loadQrMethods();
        expect(v.qrFor('10')?.qrCode, pngQrFictif);
        expect(a.qrFor('10')?.qrCode, pngQrFictif);
        expect(v.qrFor('1'), isNull, reason: 'espèces : aucun QR');
      }
    });

    test('lecture réussie : liste de l\'écran, gardée pour la session ; relue tant qu\'elle est vide', () async {
      final gw = GatewayQrFictive();
      final v = VenteController(gateway: gw);
      await v.loadQrMethods();
      await v.loadQrMethods();
      expect(gw.lecturesQr, 1, reason: 'une seule lecture par vente, comme avant');
      expect(v.qrFor('7')?.qrCode, pngQrFictif);
      expect(QrStatiquesSession.liste, isNotEmpty);
      final vide = GatewayQrFictive()..qr = () => const VenteOk([]);
      final w = VenteController(gateway: vide);
      await w.loadQrMethods();
      await w.loadQrMethods();
      expect(vide.lecturesQr, 2, reason: 'liste vide : relue à l\'encaissement (comme avant)');
      expect(w.qrFor('7')?.qrCode, pngQrFictif, reason: 'session');
    });
  });
}
