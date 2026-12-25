// 5.20.0 — prix et taux de référence : contrôleur de la vente assurance avec un serveur FICTIF (§ 8 de la
// transmission du 22/12/2026). Le faux serveur fabrique les montants ; le téléphone affiche ceux qu'il reçoit.
//
// Non-régression d'abord : fonction inactive, serveur ancien → aucun appel de plus, aucune différence.
// Puis les cas du § 8 : une puis deux assurances, quantité 1 puis 3, refus locaux, « Enregistrer » sans changement,
// B à 80 % quand A a 80 % (saisie gardée, B limitée, avertissement `parts`), deux prix à 60 % et 80 / 80, 100 %
// confirmé, 100 % sur une 2ᵉ assurance (refus du serveur), retour 100 → 30, coupure pendant l'envoi, `msgNet`,
// 403, vente abandonnée / clôturée (fiche article), prévente reprise.
// Données fictives seulement.
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:prestige_vente_app/ventes/assurance/assurance_controller.dart';
import 'package:prestige_vente_app/ventes/assurance/prix_reference.dart';
import 'package:prestige_vente_app/ventes/core/vente_result.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'outils/prix_reference_fictif.dart';

Future<AssuranceController> _vente(GatewayPrixReferenceFictive gw, {List<TpFictif> tps = const [tpA], int qte = 1}) async {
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

int _part(AssuranceController c, String compteTp) => c.summary!.tierspayants.firstWhere((t) => t.compteTp == compteTp).tpnet;

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('non-régression (en premier)', () {
    test('KEY_PRIX_REF_CAISSE à 0 : aucun appel de plus (ni paramètre, ni prix de référence), rien affiché', () async {
      final gw = GatewayPrixReferenceFictive()..parametres[ClesPrixReference.caisse] = '0';
      final c = await _vente(gw);
      expect(gw.appels.where((a) => !const ['POST add/item', 'GET deatails', 'POST net'].contains(a)), isEmpty,
          reason: 'mêmes appels qu\'avant : ajout, relecture, net');
      expect(c.prixReferenceActif, isFalse);
      expect(c.items.first.referencesTp, isNull);
      expect(c.resumePriseEnCharge(c.items.first), isNull);
      expect(c.priseEnChargeProposee(c.items.first), isFalse);
      expect(c.canFinish, isTrue);
    });

    test('serveur ancien (ni champ, ni routes) : aucun appel de plus, la vente va jusqu\'à la clôture', () async {
      final gw = GatewayPrixReferenceFictive()..serveurAncien = true;
      final c = await _vente(gw, tps: const [tpA, tpB]);
      expect(gw.lecturesParametres, 0);
      expect(c.prixReferenceActif, isFalse);
      final r = await c.cloturer(expectedChanges: c.changes);
      expect(r.isOk, isTrue);
      expect(c.finished, isTrue);
    });

    test('fonction active : les réglages sont lus une fois pour l\'écran, puis plus aucune lecture', () async {
      final gw = GatewayPrixReferenceFictive();
      final c = await _vente(gw);
      expect(gw.lecturesParametres, 3);
      expect(c.prixReferenceActif, isTrue);
      await c.reload();
      await c.updateLine(c.items.first, 2, 1000);
      expect(gw.lecturesParametres, 3, reason: 'aucun cache durable, mais une seule lecture par ouverture de l\'écran');
    });

    test('lecture d\'un réglage impossible : fonction inactive', () async {
      final gw = GatewayPrixReferenceFictive()..parametres[ClesPrixReference.caisse] = '';
      final c = await _vente(gw);
      expect(c.prixReferenceActif, isFalse);
    });

    test('ligne au comptant : ni petite ligne, ni action', () async {
      final gw = GatewayPrixReferenceFictive();
      final c = await _vente(gw);
      gw.saisies[(_l1(c), 'TP-A')] = (800, 80);
      gw.mettreAuComptant(_l1(c));
      await c.reload();
      expect(c.items.first.comptant, isTrue);
      expect(c.resumePriseEnCharge(c.items.first), isNull);
      expect(c.priseEnChargeProposee(c.items.first), isFalse);
    });
  });

  group('cas du § 8 (montants du serveur affichés)', () {
    test('une, puis deux assurances ; quantité 1 puis 3 : net et parts = ceux du serveur', () async {
      final gw = GatewayPrixReferenceFictive();
      final c = await _vente(gw);
      final r1 = await c.enregistrerPriseEnCharge(_l1(c), [EtapeReference.saisie(c.referencesDe(c.items.first).single, valeur: 800, taux: 80)]);
      expect(r1.succes, isTrue);
      expect(c.netUpToDate, isTrue);
      expect(c.summary!.montantNet, gw.netServeur.montantNet);
      expect(_part(c, 'CPT-A'), 640);
      expect(c.resumePriseEnCharge(c.items.first), 'ASSUREUR A 80 % sur 800');

      final c2 = await _vente(GatewayPrixReferenceFictive(), tps: const [tpA, tpB], qte: 3);
      final gw2 = c2.gateway as GatewayPrixReferenceFictive;
      final refs = c2.referencesDe(c2.items.first);
      expect(refs.map((r) => (r.tpId, r.valeur, r.taux, r.defaut)), [('TP-A', 1000, 80, true), ('TP-B', 1000, 20, true)]);
      final r2 = await c2.enregistrerPriseEnCharge(_l1(c2), [EtapeReference.saisie(refs[1], valeur: 500, taux: 20)]);
      expect(r2.succes, isTrue);
      expect(c2.summary!.montantNet, gw2.netServeur.montantNet);
      expect(_part(c2, 'CPT-A'), gw2.netServeur.tierspayants[0].tpnet);
      expect(_part(c2, 'CPT-B'), gw2.netServeur.tierspayants[1].tpnet);
    });

    test('après une saisie : net rendu affiché tel quel, sans second calcul ; lignes relues', () async {
      final gw = GatewayPrixReferenceFictive();
      final c = await _vente(gw);
      gw.appels.clear();
      await c.enregistrerPriseEnCharge(_l1(c), [EtapeReference.saisie(c.referencesDe(c.items.first).single, valeur: 900, taux: 70)]);
      expect(gw.appels, ['PUT saisie L1 TP-A 900 70', 'GET deatails'], reason: 'aucun POST net en plus');
    });

    test('valeurs invalides : rien d\'envoyé (contrôle du plan avant tout appel)', () async {
      final gw = GatewayPrixReferenceFictive();
      final c = await _vente(gw);
      final refs = c.referencesDe(c.items.first);
      for (final s in [(valeur: '4', taux: '80'), (valeur: '1200', taux: '80'), (valeur: '1000', taux: '4'), (valeur: '1000', taux: '101'), (valeur: '', taux: '80')]) {
        final plan = planReference(refs, {'TP-A': s}, prixVente: c.items.first.intPRICEUNITAIR, priseEnChargeTotale: true);
        expect(plan.refus, isNotNull);
        expect(plan.etapes, isEmpty);
      }
      expect(gw.ecritures, 0);
    });

    test('« Enregistrer » sans changement : rien d\'envoyé, fiche article intacte même après clôture', () async {
      final gw = GatewayPrixReferenceFictive();
      final c = await _vente(gw);
      final plan = planReference(c.referencesDe(c.items.first), {'TP-A': (valeur: '1000', taux: '80')}, prixVente: 1000, priseEnChargeTotale: true);
      expect(plan.vide, isTrue);
      final r = await c.enregistrerPriseEnCharge(_l1(c), plan.etapes);
      expect(r.succes, isTrue);
      expect(gw.ecritures, 0);
      await c.cloturer(expectedChanges: c.changes);
      expect(gw.fiche, isEmpty);
    });

    test('B à 80 % quand A a déjà 80 % : saisie gardée, B limitée au reste, avertissement (avec `parts`)', () async {
      final gw = GatewayPrixReferenceFictive()..avecParts = true;
      final c = await _vente(gw, tps: const [tpA, tpB]);
      final b = c.referencesDe(c.items.first)[1];
      final r = await c.enregistrerPriseEnCharge(_l1(c), [EtapeReference.saisie(b, valeur: 1000, taux: 80)], avecNom: true);
      expect(r.succes, isTrue);
      expect(r.avertissement, isTrue);
      expect(r.message, 'MUTUELLE B : 80 % demandé, soit 800, mais il ne reste que 200 à payer sur cette ligne.');
      expect((_part(c, 'CPT-A'), _part(c, 'CPT-B'), c.summary!.montantNet), (800, 200, 0));
      expect(c.referencesDe(c.items.first)[1].taux, 80, reason: 'saisie gardée');
    });

    test('même cas sans `parts` (serveur livré) : affichage simple, aucun message', () async {
      final gw = GatewayPrixReferenceFictive();
      final c = await _vente(gw, tps: const [tpA, tpB]);
      final b = c.referencesDe(c.items.first)[1];
      final r = await c.enregistrerPriseEnCharge(_l1(c), [EtapeReference.saisie(b, valeur: 1000, taux: 80)]);
      expect((r.succes, r.message), (true, null));
      expect(_part(c, 'CPT-B'), 200);
    });

    test('deux prix de référence à 60 % du prix, taux 80 et 80 : accepté, aucun avertissement', () async {
      final gw = GatewayPrixReferenceFictive()..avecParts = true;
      final c = await _vente(gw, tps: const [tpA, tpB]);
      final refs = c.referencesDe(c.items.first);
      final plan = planReference(refs, {'TP-A': (valeur: '600', taux: '80'), 'TP-B': (valeur: '600', taux: '80')}, prixVente: 1000, priseEnChargeTotale: true);
      final r = await c.enregistrerPriseEnCharge(_l1(c), plan.etapes, avecNom: true);
      expect((r.succes, r.message), (true, null));
      expect(gw.appels.where((a) => a.startsWith('PUT ') && !a.contains('terminer')), ['PUT saisie L1 TP-A 600 80', 'PUT saisie L1 TP-B 600 80'], reason: 'l\'une après l\'autre');
      expect((_part(c, 'CPT-A'), _part(c, 'CPT-B')), (480, 480));
    });

    test('100 % confirmé : `premier` seul ; « passe en premier » ; parts du serveur', () async {
      final gw = GatewayPrixReferenceFictive();
      final c = await _vente(gw, tps: const [tpA, tpB]);
      final plan = planReference(c.referencesDe(c.items.first), {'TP-A': (valeur: '1000', taux: '80'), 'TP-B': (valeur: '1000', taux: '100')},
          prixVente: 1000, priseEnChargeTotale: c.reglagesPrixReference.priseEnChargeTotale);
      expect(plan.aConfirmer?.tpId, 'TP-B');
      expect(gw.ecritures, 0, reason: 'rien avant la confirmation');
      final r = await c.enregistrerPriseEnCharge(_l1(c), plan.etapes);
      expect(r.succes, isTrue);
      expect(gw.appels.where((a) => a.startsWith('PUT ') && !a.contains('terminer')), ['PUT premier L1 TP-B']);
      expect(c.resumePriseEnCharge(c.items.first), 'MUTUELLE B passe en premier');
      expect((_part(c, 'CPT-A'), _part(c, 'CPT-B'), c.summary!.montantNet), (0, 1000, 0));
    });

    test('100 % avec prix changé : prix d\'abord (taux d\'avant), puis `premier` ; la fiche n\'aura jamais 100', () async {
      final gw = GatewayPrixReferenceFictive();
      final c = await _vente(gw, tps: const [tpA, tpB]);
      final plan = planReference(c.referencesDe(c.items.first), {'TP-A': (valeur: '1000', taux: '80'), 'TP-B': (valeur: '700', taux: '100')},
          prixVente: 1000, priseEnChargeTotale: true);
      await c.enregistrerPriseEnCharge(_l1(c), plan.etapes);
      expect(gw.appels.where((a) => a.startsWith('PUT ') && !a.contains('terminer')), ['PUT saisie L1 TP-B 700 20', 'PUT premier L1 TP-B']);
      await c.cloturer(expectedChanges: c.changes);
      expect(gw.fiche[('PF-1000', 'TP-B')], (700, 20), reason: 'clôture : prix et taux saisis, jamais le 100 % du « premier »');
    });

    test('100 % sur une 2ᵉ assurance de la même ligne : refus du serveur affiché, rien d\'autre envoyé', () async {
      final gw = GatewayPrixReferenceFictive();
      final c = await _vente(gw, tps: const [tpA, tpB]);
      gw.premier[_l1(c)] = 'TP-A';
      await c.reload();
      final plan = planReference(c.referencesDe(c.items.first), {'TP-A': (valeur: '1000', taux: '100'), 'TP-B': (valeur: '1000', taux: '100')},
          prixVente: 1000, priseEnChargeTotale: true);
      // 5.28.0 : le plan le refuse désormais sur le téléphone (réponse du serveur du 25/12/2026, point 1) ; le refus du
      // serveur reste vérifié avec l'étape « premier » envoyée telle quelle (panneau ouvert avant la relecture).
      expect(plan.refus, 'ASSUREUR A passe déjà en premier sur cette ligne.');
      final b = c.referencesDe(c.items.first)[1];
      final r = await c.enregistrerPriseEnCharge(_l1(c), [EtapeReference.premier(b, valeur: 1000)]);
      expect(r.succes, isFalse);
      expect(r.message, 'ASSUREUR A passe déjà en premier sur cette ligne : une seule assurance par ligne.');
      expect(c.netUpToDate, isTrue, reason: 'rien n\'a été écrit : le net reste valable');
    });

    test('retour de 100 à 30 : le « passe en premier » disparaît', () async {
      final gw = GatewayPrixReferenceFictive();
      final c = await _vente(gw, tps: const [tpA, tpB]);
      gw.premier[_l1(c)] = 'TP-B';
      await c.reload();
      final b = c.referencesDe(c.items.first)[1];
      expect(b.premier, isTrue);
      final plan = planReference(c.referencesDe(c.items.first), {'TP-A': (valeur: '1000', taux: '80'), 'TP-B': (valeur: '1000', taux: '30')},
          prixVente: 1000, priseEnChargeTotale: true);
      expect(plan.aConfirmer, isNull);
      await c.enregistrerPriseEnCharge(_l1(c), plan.etapes);
      expect(c.referencesDe(c.items.first)[1].premier, isFalse);
      expect(c.resumePriseEnCharge(c.items.first), matches(RegExp(r'^MUTUELLE B 30 % sur 1\s000$')));
    });

    test('au premier refus : arrêt, les suivantes ne partent pas', () async {
      final gw = GatewayPrixReferenceFictive();
      final c = await _vente(gw, tps: const [tpA, tpB]);
      final refs = c.referencesDe(c.items.first);
      // Le serveur revérifie : une étape fabriquée hors des bornes est refusée par lui, la suivante ne part pas.
      final r = await c.enregistrerPriseEnCharge(_l1(c), [EtapeReference.saisie(refs[0], valeur: 3, taux: 80), EtapeReference.saisie(refs[1], valeur: 900, taux: 20)]);
      expect(r.succes, isFalse);
      expect(r.message, contains('au moins 5'));
      expect(gw.ecritures, 1);
    });
  });

  group('réseau et net périmé (§ 6.4, § 6.5)', () {
    test('coupure pendant l\'envoi, saisie appliquée : relecture, pas de double envoi, net relu', () async {
      final gw = GatewayPrixReferenceFictive();
      final c = await _vente(gw);
      gw.perdreProchaine = true;
      final r = await c.enregistrerPriseEnCharge(_l1(c), [EtapeReference.saisie(c.referencesDe(c.items.first).single, valeur: 800, taux: 80)]);
      expect(r.succes, isTrue, reason: 'la relecture montre la saisie : pas d\'échec supposé');
      expect(gw.ecritures, 1, reason: 'jamais de renvoi automatique');
      expect(c.netUpToDate, isTrue);
      expect(c.summary!.montantNet, gw.netServeur.montantNet);
    });

    test('coupure, saisie non appliquée : message, l\'utilisateur peut recommencer', () async {
      final gw = GatewayPrixReferenceFictive();
      final c = await _vente(gw);
      gw.perdreSansAppliquer = true;
      final r = await c.enregistrerPriseEnCharge(_l1(c), [EtapeReference.saisie(c.referencesDe(c.items.first).single, valeur: 800, taux: 80)]);
      expect(r.succes, isFalse);
      expect(r.message, contains('Vous pouvez recommencer'));
      expect(gw.ecritures, 1);
    });

    test('coupure qui dure : encaissement bloqué tant qu\'aucun net à jour n\'est revenu', () async {
      final gw = GatewayPrixReferenceFictive();
      final c = await _vente(gw);
      final avant = c.changes;
      gw
        ..perdreProchaine = true
        ..detailsEnEchec = true
        ..netEnEchec = true;
      final r = await c.enregistrerPriseEnCharge(_l1(c), [EtapeReference.saisie(c.referencesDe(c.items.first).single, valeur: 800, taux: 80)]);
      expect(r.succes, isFalse);
      expect(r.message, contains('vérification impossible'));
      expect(c.changes, greaterThan(avant));
      expect(c.netUpToDate, isFalse);
      expect(c.canFinish, isFalse);
      expect((await c.cloturer(expectedChanges: c.changes)).isOk, isFalse, reason: 'l\'ancien net ne peut pas servir à encaisser');
      expect((await c.terminerPrevente(expectedChanges: c.changes)).isOk, isFalse);
      gw
        ..detailsEnEchec = false
        ..netEnEchec = false;
      await c.reload();
      expect(c.canFinish, isTrue);
    });

    test('ancien net refusé à la clôture : la page d\'encaissement ouverte avant la saisie ne peut plus valider', () async {
      final gw = GatewayPrixReferenceFictive();
      final c = await _vente(gw);
      final attendu = c.changes;
      await c.enregistrerPriseEnCharge(_l1(c), [EtapeReference.saisie(c.referencesDe(c.items.first).single, valeur: 800, taux: 80)]);
      final r = await c.cloturer(expectedChanges: attendu);
      expect(r, isA<VenteRefused<AssuranceClotureOk>>());
      expect(r.message, contains('La vente a changé'));
    });

    test('`msgNet` : message affiché, puis net redemandé par le chemin habituel', () async {
      final gw = GatewayPrixReferenceFictive();
      final c = await _vente(gw);
      gw
        ..msgNetProchain = 'Plafond du tiers payant atteint.'
        ..appels.clear();
      final r = await c.enregistrerPriseEnCharge(_l1(c), [EtapeReference.saisie(c.referencesDe(c.items.first).single, valeur: 800, taux: 80)]);
      expect(r.succes, isTrue);
      expect(r.message, 'Plafond du tiers payant atteint.');
      expect(gw.appels, contains('POST net'));
      expect(c.netUpToDate, isTrue);
    });

    test('réponse sans net ni msgNet : net relu par le chemin habituel', () async {
      final gw = GatewayPrixReferenceFictive();
      final c = await _vente(gw);
      gw
        ..sansNetProchain = true
        ..appels.clear();
      final r = await c.enregistrerPriseEnCharge(_l1(c), [EtapeReference.saisie(c.referencesDe(c.items.first).single, valeur: 800, taux: 80)]);
      expect((r.succes, r.message), (true, null));
      expect(gw.appels, contains('POST net'));
      expect(c.netUpToDate, isTrue);
    });

    test('403 (fonction coupée entre-temps) : plus rien d\'affiché, aucun message, la vente continue', () async {
      final gw = GatewayPrixReferenceFictive();
      final c = await _vente(gw);
      gw.interditProchain = true;
      final r = await c.enregistrerPriseEnCharge(_l1(c), [EtapeReference.saisie(c.referencesDe(c.items.first).single, valeur: 800, taux: 80)]);
      expect((r.succes, r.message, r.fermer), (false, null, true));
      expect(c.prixReferenceActif, isFalse);
      expect(c.resumePriseEnCharge(c.items.first), isNull);
      expect(c.canFinish, isTrue);
    });

    test('quantité changée : lignes et net relus par le chemin actuel, références du serveur (aucune copie locale)', () async {
      final gw = GatewayPrixReferenceFictive();
      final c = await _vente(gw);
      await c.enregistrerPriseEnCharge(_l1(c), [EtapeReference.saisie(c.referencesDe(c.items.first).single, valeur: 800, taux: 80)]);
      await c.updateLine(c.items.first, 3, 1000);
      expect(c.items.first.intQUANTITY, 3);
      expect(_part(c, 'CPT-A'), 1920);
      expect(c.summary!.montantNet, gw.netServeur.montantNet);
      gw.saisies.clear(); // ex. passage au comptant : le serveur efface les saisies
      await c.reload();
      expect(c.resumePriseEnCharge(c.items.first), isNull);
    });
  });

  group('vie de la vente', () {
    test('vente abandonnée : la fiche article ne change pas', () async {
      final gw = GatewayPrixReferenceFictive();
      final c = await _vente(gw);
      await c.enregistrerPriseEnCharge(_l1(c), [EtapeReference.saisie(c.referencesDe(c.items.first).single, valeur: 800, taux: 80)]);
      c.reset();
      gw.abandonner();
      expect(gw.fiche, isEmpty);
      expect(gw.saisies, isNotEmpty, reason: 'saisie gardée sur la vente seulement');
    });

    test('vente clôturée : aucun champ de plus envoyé ; le serveur reporte prix et taux sur la fiche', () async {
      final gw = GatewayPrixReferenceFictive();
      final c = await _vente(gw);
      await c.enregistrerPriseEnCharge(_l1(c), [EtapeReference.saisie(c.referencesDe(c.items.first).single, valeur: 800, taux: 70)]);
      final r = await c.cloturer(expectedChanges: c.changes);
      expect(r.isOk, isTrue);
      expect(gw.fiche[('PF-1000', 'TP-A')], (800, 70));
    });

    test('vente terminée ou hors ligne : action non proposée / désactivée, écriture refusée', () async {
      final gw = GatewayPrixReferenceFictive();
      final c = await _vente(gw);
      await c.terminerPrevente(expectedChanges: c.changes);
      expect(c.priseEnChargeProposee(c.items.first), isFalse);
      final r = await c.enregistrerPriseEnCharge(_l1(c), [EtapeReference.saisie(c.referencesDe(c.items.first).single, valeur: 800, taux: 80)]);
      expect(r.succes, isFalse);
      expect(gw.ecritures, 0);
    });

    test('journaux et corps : aucun nom de patient ; numéros de bon seulement dans le corps attendu par le serveur', () async {
      final gw = GatewayPrixReferenceFictive();
      final c = await _vente(gw, tps: const [tpA, tpB]);
      await c.enregistrerPriseEnCharge(_l1(c), [EtapeReference.saisie(c.referencesDe(c.items.first)[1], valeur: 900, taux: 20)]);
      final corps = gw.corpsEcrits.single;
      expect(corps.keys.toSet(), {'tiersPayantId', 'valeur', 'taux', 'remiseId', 'tierspayants'});
      expect('$corps', isNot(contains('CLIENT FICTIF')));
      expect((corps['tierspayants'] as List), hasLength(2), reason: 'toutes les assurances de la vente');
    });
  });
}
