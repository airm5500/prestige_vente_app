// 5.21.0 — répartition entre assurances (prix de référence, § 7 livré par le serveur) : contrôleur de la vente
// assurance avec le serveur FICTIF. Le faux serveur fabrique les montants ; le téléphone garde en mémoire et affiche
// ceux qu'il reçoit, sans aucun calcul, tant que rien n'a bougé sur la vente.
//
// Non-régression d'abord : serveur sans `parts`, `parts` vide, fonction inactive → rien de plus qu'en 5.20.0.
// Données fictives seulement.
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:prestige_vente_app/utils/constants.dart';
import 'package:prestige_vente_app/ventes/assurance/assurance_controller.dart';
import 'package:prestige_vente_app/ventes/assurance/prix_reference.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'outils/prix_reference_fictif.dart';

Future<AssuranceController> _vente(GatewayPrixReferenceFictive gw, {List<TpFictif> tps = const [tpA, tpB], int qte = 1}) async {
  gw.tpsClient = tps;
  final c = AssuranceController(gateway: gw, userId: 'U-FICT');
  await c.selectClient(clientFictif(tps));
  expect(c.validateCouverture({for (final (i, t) in tps.indexed) t.compteTp: 'BON-FICT-${i + 1}'}), isNull);
  await c.idle();
  expect((await c.addProduct(produitMille, qte)).isOk, isTrue);
  await c.idle();
  await c.reglagesPrixReferenceLus();
  return c;
}

String _l1(AssuranceController c) => c.items.first.lgPREENREGISTREMENTDETAILID;

List<(String, int, int, bool)> _rep(AssuranceController c) =>
    [for (final l in c.repartitionDe(c.items.first)) (l.tpId, l.demande, l.part, l.plafonne)];

Future<void> _bA80(AssuranceController c) async {
  final b = c.referencesDe(c.items.first)[1];
  final r = await c.enregistrerPriseEnCharge(_l1(c), [EtapeReference.saisie(b, valeur: 1000, taux: 80)], avecNom: true);
  expect(r.succes, isTrue);
}

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('non-régression (en premier)', () {
    test('serveur sans `parts` (officine non mise à jour) : aucune répartition, même résultat qu\'en 5.20.0', () async {
      final gw = GatewayPrixReferenceFictive();
      final c = await _vente(gw);
      await _bA80(c);
      expect(c.repartitionDe(c.items.first), isEmpty);
      expect(gw.appels.where((a) => a.startsWith('POST parts')), isEmpty, reason: 'aucun appel de plus après une saisie');
    });

    test('`parts` vide : aucune répartition, aucun message de plus', () async {
      final gw = GatewayPrixReferenceFictive()
        ..avecParts = true
        ..partsVides = true;
      final c = await _vente(gw);
      final b = c.referencesDe(c.items.first)[1];
      final r = await c.enregistrerPriseEnCharge(_l1(c), [EtapeReference.saisie(b, valeur: 1000, taux: 80)], avecNom: true);
      expect((r.succes, r.message), (true, null));
      expect(c.repartitionDe(c.items.first), isEmpty);
    });

    test('fonction inactive : jamais de répartition, aucun appel', () async {
      final gw = GatewayPrixReferenceFictive()
        ..avecParts = true
        ..parametres[ClesPrixReference.caisse] = '0';
      final c = await _vente(gw);
      expect(c.repartitionDe(c.items.first), isEmpty);
      expect(gw.appels.where((a) => a.startsWith('POST parts') || a.startsWith('PUT ')), isEmpty);
    });

    test('répartition rendue puis fonction coupée (403 sur l\'écriture suivante) : plus rien', () async {
      final gw = GatewayPrixReferenceFictive()..avecParts = true;
      final c = await _vente(gw);
      await _bA80(c);
      expect(_rep(c), isNotEmpty);
      gw.interditProchain = true;
      final a = c.referencesDe(c.items.first)[0];
      await c.enregistrerPriseEnCharge(_l1(c), [EtapeReference.saisie(a, valeur: 900, taux: 80)]);
      expect(c.prixReferenceActif, isFalse);
      expect(c.repartitionDe(c.items.first), isEmpty);
    });
  });

  group('répartition après un enregistrement (PUT)', () {
    test('B à 80 % quand A a 80 % : par assurance, demandé et pris en charge, tels que rendus', () async {
      final gw = GatewayPrixReferenceFictive()..avecParts = true;
      final c = await _vente(gw);
      await _bA80(c);
      expect(_rep(c), [('TP-A', 800, 800, false), ('TP-B', 800, 200, false)]);
      final l = c.repartitionDe(c.items.first);
      expect(l.map((x) => x.nom), ['ASSUREUR A', 'MUTUELLE B']);
      expect(l[1].montants, '800 demandé, 200 pris en charge');
    });

    test('quantité 3 : montants du serveur (aucun calcul sur le téléphone)', () async {
      final gw = GatewayPrixReferenceFictive()..avecParts = true;
      final c = await _vente(gw, qte: 3);
      await _bA80(c);
      expect(_rep(c), [('TP-A', 2400, 2400, false), ('TP-B', 2400, 600, false)]);
      expect(c.repartitionDe(c.items.first)[1].montants, '${Constants.formatNumber(2400)} demandé, 600 pris en charge');
    });

    test('`plafonne` : mention gardée pour l\'assurance concernée seulement', () async {
      final gw = GatewayPrixReferenceFictive()
        ..avecParts = true
        ..plafonnes.add('TP-B');
      final c = await _vente(gw);
      await _bA80(c);
      expect(_rep(c).map((x) => x.$4), [false, true]);
    });

    test('une seule assurance : une seule ligne', () async {
      final gw = GatewayPrixReferenceFictive()..avecParts = true;
      final c = await _vente(gw, tps: const [tpA]);
      final a = c.referencesDe(c.items.first).single;
      expect((await c.enregistrerPriseEnCharge(_l1(c), [EtapeReference.saisie(a, valeur: 600, taux: 80)])).succes, isTrue);
      expect(_rep(c), [('TP-A', 480, 480, false)]);
    });

    test('deux saisies l\'une après l\'autre : la répartition de la DERNIÈRE réponse', () async {
      final gw = GatewayPrixReferenceFictive()..avecParts = true;
      final c = await _vente(gw);
      final refs = c.referencesDe(c.items.first);
      final plan = planReference(refs, {'TP-A': (valeur: '600', taux: '80'), 'TP-B': (valeur: '600', taux: '80')}, prixVente: 1000, priseEnChargeTotale: true);
      expect((await c.enregistrerPriseEnCharge(_l1(c), plan.etapes, avecNom: true)).succes, isTrue);
      expect(_rep(c), [('TP-A', 480, 480, false), ('TP-B', 480, 480, false)]);
    });

    // 5.28.0 (réponse du serveur du 25/12/2026, point 3) : …/premier ne rend toujours pas `parts`, mais un POST …/parts
    // (lecture seule) suit le passage ; son `avant` est la répartition enregistrée (avant 5.28 : aucune répartition).
    test('prix puis « premier » : …/premier ne rend pas `parts` → répartition relue par POST …/parts (jamais celle d\'avant)', () async {
      final gw = GatewayPrixReferenceFictive()..avecParts = true;
      final c = await _vente(gw);
      final plan = planReference(c.referencesDe(c.items.first), {'TP-A': (valeur: '1000', taux: '80'), 'TP-B': (valeur: '900', taux: '100')},
          prixVente: 1000, priseEnChargeTotale: true);
      expect(plan.etapes.map((e) => e.premier), [false, true]);
      expect((await c.enregistrerPriseEnCharge(_l1(c), plan.etapes)).succes, isTrue);
      expect(gw.appels.where((a) => a.startsWith('POST parts')), ['POST parts L1 TP-B 900']);
      expect(_rep(c), [('TP-A', 800, 100, false), ('TP-B', 900, 900, false)]);
    });

    test('refus du serveur après une saisie réussie : la répartition de la saisie réussie reste juste', () async {
      final gw = GatewayPrixReferenceFictive()..avecParts = true;
      final c = await _vente(gw);
      final refs = c.referencesDe(c.items.first);
      final r = await c.enregistrerPriseEnCharge(
          _l1(c), [EtapeReference.saisie(refs[1], valeur: 1000, taux: 80), EtapeReference.saisie(refs[0], valeur: 1000, taux: 3)], avecNom: true);
      expect(r.succes, isFalse);
      expect(_rep(c), [('TP-A', 800, 800, false), ('TP-B', 800, 200, false)]);
    });

    test('réponse perdue : aucune répartition (rien d\'inventé), puis relecture', () async {
      final gw = GatewayPrixReferenceFictive()..avecParts = true;
      final c = await _vente(gw);
      await _bA80(c);
      expect(_rep(c), isNotEmpty);
      gw.perdreProchaine = true;
      final a = c.referencesDe(c.items.first)[0];
      await c.enregistrerPriseEnCharge(_l1(c), [EtapeReference.saisie(a, valeur: 900, taux: 80)]);
      expect(c.repartitionDe(c.items.first), isEmpty);
    });

    test('`msgNet` : saisie enregistrée, répartition affichée, net par le chemin habituel', () async {
      final gw = GatewayPrixReferenceFictive()
        ..avecParts = true
        ..msgNetProchain = 'Net non calculé : bon manquant (fictif).';
      final c = await _vente(gw);
      await _bA80(c);
      expect(_rep(c), [('TP-A', 800, 800, false), ('TP-B', 800, 200, false)]);
    });
  });

  group('la répartition disparaît dès que la vente bouge (jamais recalculée)', () {
    test('quantité changée', () async {
      final gw = GatewayPrixReferenceFictive()..avecParts = true;
      final c = await _vente(gw);
      await _bA80(c);
      expect((await c.updateLine(c.items.first, 2, 1000)).isOk, isTrue);
      await c.idle();
      expect(c.repartitionDe(c.items.first), isEmpty);
    });

    test('autre produit ajouté', () async {
      final gw = GatewayPrixReferenceFictive()..avecParts = true;
      final c = await _vente(gw);
      await _bA80(c);
      final l1 = c.items.first;
      expect((await c.addProduct(produitDeuxMille, 1)).isOk, isTrue);
      await c.idle();
      final ligne = c.items.firstWhere((i) => i.lgPREENREGISTREMENTDETAILID == l1.lgPREENREGISTREMENTDETAILID);
      expect(c.repartitionDe(ligne), isEmpty);
    });

    test('simple relecture sans changement : répartition gardée', () async {
      final gw = GatewayPrixReferenceFictive()..avecParts = true;
      final c = await _vente(gw);
      await _bA80(c);
      await c.reload();
      expect(_rep(c), [('TP-A', 800, 800, false), ('TP-B', 800, 200, false)]);
    });

    test('références changées ailleurs (relecture) : plus de répartition', () async {
      final gw = GatewayPrixReferenceFictive()..avecParts = true;
      final c = await _vente(gw);
      await _bA80(c);
      gw.saisies[(_l1(c), 'TP-A')] = (700, 80); // saisie faite sur un autre poste (fictif)
      await c.reload();
      expect(c.repartitionDe(c.items.first), isEmpty);
    });

    test('nouvelle vente : plus rien', () async {
      final gw = GatewayPrixReferenceFictive()..avecParts = true;
      final c = await _vente(gw);
      await _bA80(c);
      final ancienne = c.items.first;
      c.reset();
      expect(c.repartitionDe(ancienne), isEmpty);
    });
  });

  group('aperçu « passe en premier » (POST …/parts) : lecture seule', () {
    test('avant / après rendus par le serveur ; aucune écriture, aucun changement de la vente', () async {
      final gw = GatewayPrixReferenceFictive()..avecParts = true;
      final c = await _vente(gw);
      final b = c.referencesDe(c.items.first)[1];
      final changes = c.changes;
      final net = c.summary!.montantNet;
      final p = await c.partsSiPremier(_l1(c), b, 1000);
      final l = avantApresPremier(p, c.referencesDe(c.items.first));
      expect([for (final x in l) (x.tpId, x.avant, x.apres)], [('TP-A', 800, 0), ('TP-B', 200, 1000)]);
      expect(gw.ecritures, 0);
      expect(gw.appels.where((a) => a.startsWith('PUT ')), isEmpty);
      expect((c.changes, c.summary!.montantNet, c.netUpToDate), (changes, net, true));
      expect(c.referencesDe(c.items.first)[1].premier, isFalse);
    });

    test('route absente (404), 403, échec : null → confirmation de la 5.20.0', () async {
      for (final gw in [
        GatewayPrixReferenceFictive(),
        GatewayPrixReferenceFictive()
          ..avecParts = true
          ..partsPremierEnEchec = true,
      ]) {
        final c = await _vente(gw);
        final b = c.referencesDe(c.items.first)[1];
        expect(avantApresPremier(await c.partsSiPremier(_l1(c), b, 1000), c.referencesDe(c.items.first)), isEmpty);
        expect(gw.ecritures, 0);
      }
    });
  });
}
