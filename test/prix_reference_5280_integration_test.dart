// INTÉGRATION (vrai client HTTP, vraie passerelle DioVenteGateway, faux serveur Prestige sur un port local) —
// Prestige Mobile V3 5.28.0 : prix de référence à la caisse, réponse du serveur du 25/12/2026 (en attendant ses
// corrections 1, 3 et 5, proposées, pas encore livrées). Contrôleur réel de la vente assurance.
//  1. autre assurance déjà en premier : ni POST …/parts, ni question ; « <assurance> passe déjà en premier sur cette
//     ligne. » ; 400 sur POST …/parts → motif du serveur tel quel, sans montants ;
//  2. prix ou taux modifié non enregistré : aucun POST …/parts (question sans montants) ;
//  3. après …/premier (sans `parts`) : UN POST …/parts, même corps, `avant` = « Répartition enregistrée » ; `parts` dans
//     …/premier → aucun appel de plus ; relecture en échec → rien d'affiché, aucun calcul ;
//  4. `plafonne` gardé tel que rendu (indicateur de vente, texte vérifié dans prix_reference_5280_ecrans_test) ;
//  5. 200 sans `net` ni `msgNet` : net redemandé par POST v1/vente/net/assurance ; encaissement bloqué tant qu'aucun
//     net valide n'est revenu ; relecture en échec → message et « Réessayer » ; ventes sans prix de référence intactes ;
//  6. écriture seulement sur la vente ouverte ; 7. ligne au comptant : aucune saisie (non-régression).
// Données fictives seulement.
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/ventes/assurance/assurance_controller.dart';
import 'package:prestige_vente_app/ventes/assurance/prix_reference.dart';
import 'package:prestige_vente_app/ventes/core/vente_gateway.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'outils/faux_serveur_prestige.dart';
import 'outils/prix_reference_fictif.dart';
import 'outils/prix_reference_http_fictif.dart';

void main() {
  late FauxServeurPrestige srv;
  late ApiService api;

  setUpAll(() => initializeDateFormatting('fr_FR'));
  setUp(() => avecVraiHttp(() async {
        SharedPreferences.setMockInitialValues({});
        srv = FauxServeurPrestige();
        await srv.demarrer();
        await DioClient.cookieJar.deleteAll();
        api = ApiService(baseUrl: srv.base);
        expect(await api.login(DonneesFictives.login, DonneesFictives.motDePasse), isNotNull);
      }));
  tearDown(() => avecVraiHttp(() async {
        await srv.arreter();
        await DioClient.cookieJar.deleteAll();
      }));

  GatewayPrixReferenceHttp nouveau() => GatewayPrixReferenceHttp(srv, DioVenteGateway(api));

  Future<AssuranceController> vente(GatewayPrixReferenceHttp gw, {List<TpFictif> tps = const [tpA, tpB]}) async {
    gw.tpsClient = tps;
    final c = AssuranceController(gateway: gw, userId: 'U-FICT');
    await c.selectClient(clientFictif(tps));
    expect(c.validateCouverture({for (final (i, t) in tps.indexed) t.compteTp: 'BON-FICT-${i + 1}'}), isNull);
    await c.idle();
    expect((await c.addProduct(produitMille, 1)).isOk, isTrue);
    await c.idle();
    await c.reglagesPrixReferenceLus();
    expect(c.netUpToDate, isTrue);
    srv.recues.clear();
    return c;
  }

  String l1(AssuranceController c) => c.items.first.lgPREENREGISTREMENTDETAILID;
  List<(String, int, int, bool)> rep(AssuranceController c) => [for (final l in c.repartitionDe(c.items.first)) (l.tpId, l.demande, l.part, l.plafonne)];

  /// Plan du panneau : B mise à 100 % (prix [valeurB]), A inchangée.
  PlanReference planB100(AssuranceController c, {String valeurB = '1000'}) {
    final refs = c.referencesDe(c.items.first);
    final a = refs.firstWhere((r) => r.tpId == 'TP-A');
    return planReference(refs, {'TP-A': (valeur: '${a.valeur}', taux: '${a.taux}'), 'TP-B': (valeur: valeurB, taux: '100')},
        prixVente: 1000, priseEnChargeTotale: c.reglagesPrixReference.priseEnChargeTotale);
  }

  group('1. autre assurance déjà en premier', () {
    test('A passe déjà en premier : refus local avec le nom de l\'organisme, aucune requête (ni …/parts, ni …/premier)', () => avecVraiHttp(() async {
          final gw = nouveau()..avecParts = true;
          final c = await vente(gw);
          gw.premier[l1(c)] = 'TP-A'; // passé en premier sur un autre poste (fictif)
          await c.reload();
          srv.recues.clear();
          final plan = planB100(c);
          expect(plan.refus, 'ASSUREUR A passe déjà en premier sur cette ligne.');
          expect(plan.etapes, isEmpty, reason: 'rien n\'est envoyé');
          expect(plan.aConfirmer, isNull, reason: 'pas de question « passe en premier »');
          expect(await c.apercuDuPlan(l1(c), plan), isNull);
          final b = c.referencesDe(c.items.first)[1];
          expect(await c.apercuPremier(l1(c), b, 1000), isNull, reason: 'garde aussi au niveau du contrôleur');
          expect(await c.partsSiPremier(l1(c), b, 1000), isNull);
          expect(gw.requetesPrixRef, isEmpty, reason: 'aucun POST …/parts');
          expect(c.netUpToDate, isTrue);
        }));

    test('sans KEY_PRISE_EN_CHARGE_TOTALE : 100 reste un taux comme un autre (inchangé)', () => avecVraiHttp(() async {
          final gw = nouveau()..parametres[ClesPrixReference.priseEnChargeTotale] = '0';
          final c = await vente(gw);
          gw.premier[l1(c)] = 'TP-A';
          await c.reload();
          final plan = planB100(c);
          expect(plan.refus, isNull);
          expect(plan.aConfirmer, isNull);
          expect(plan.etapes.single.toString(), 'saisie(TP-B, 1000, 100)');
        }));

    test('400 sur POST …/parts (correction 1 du serveur) : motif tel quel, aucun montant, aucune écriture', () => avecVraiHttp(() async {
          final gw = nouveau()
            ..avecParts = true
            ..refus400Parts = 'ASSUREUR A passe déjà en premier sur cette ligne : une seule assurance par ligne.';
          final c = await vente(gw);
          final a = await c.apercuDuPlan(l1(c), planB100(c));
          expect(a?.refus, 'ASSUREUR A passe déjà en premier sur cette ligne : une seule assurance par ligne.');
          expect(a?.repartition, isNull);
          expect(gw.requetesPrixRef, ['POST /ligne/L1/parts']);
          expect(gw.ecritures, 0);
        }));
  });

  group('2. prix changé non enregistré', () {
    test('prix de B modifié puis 100 % : question sans montants, aucun POST …/parts', () => avecVraiHttp(() async {
          final gw = nouveau()..avecParts = true;
          final c = await vente(gw);
          final plan = planB100(c, valeurB: '900');
          expect(plan.aConfirmer?.tpId, 'TP-B');
          expect(plan.referenceAEnregistrer, isTrue);
          expect(await c.apercuDuPlan(l1(c), plan), isNull);
          expect(gw.requetesPrixRef, isEmpty);
        }));

    test('taux de A modifié dans le même enregistrement : aucun POST …/parts', () => avecVraiHttp(() async {
          final gw = nouveau()..avecParts = true;
          final c = await vente(gw);
          final plan = planReference(c.referencesDe(c.items.first), {'TP-A': (valeur: '1000', taux: '60'), 'TP-B': (valeur: '1000', taux: '100')},
              prixVente: 1000, priseEnChargeTotale: true);
          expect(plan.aConfirmer?.tpId, 'TP-B');
          expect(await c.apercuDuPlan(l1(c), plan), isNull);
          expect(gw.requetesPrixRef, isEmpty);
        }));

    test('rien de modifié d\'autre : un POST …/parts (aperçu avec montants, comme en 5.21)', () => avecVraiHttp(() async {
          final gw = nouveau()..avecParts = true;
          final c = await vente(gw);
          final plan = planB100(c);
          expect(plan.referenceAEnregistrer, isFalse);
          final a = await c.apercuDuPlan(l1(c), plan);
          expect([for (final x in avantApresPremier(a?.repartition, c.referencesDe(c.items.first))) (x.tpId, x.avant, x.apres)],
              [('TP-A', 800, 0), ('TP-B', 200, 1000)]);
          expect(gw.requetesPrixRef, ['POST /ligne/L1/parts']);
          expect(srv.recues.where((r) => r.chemin.endsWith('/parts')).single.json['tiersPayantId'], 'TP-B');
        }));
  });

  group('3. après …/premier', () {
    test('…/premier sans `parts` : un POST …/parts, même corps ; `avant` affiché en répartition enregistrée', () => avecVraiHttp(() async {
          final gw = nouveau()..avecParts = true;
          final c = await vente(gw);
          final r = await c.enregistrerPriseEnCharge(l1(c), planB100(c).etapes, avecNom: true);
          expect((r.succes, r.message), (true, null));
          expect(gw.derniereEcriture!.containsKey('parts'), isFalse, reason: '…/premier tel que livré');
          expect(gw.requetesPrixRef, ['PUT /ligne/L1/premier', 'POST /ligne/L1/parts']);
          final premier = srv.recues.firstWhere((x) => x.chemin.endsWith('/premier')).json;
          final lecture = srv.recues.firstWhere((x) => x.chemin.endsWith('/parts')).json;
          expect(lecture, premier, reason: 'même corps');
          expect(rep(c), [('TP-A', 800, 0, false), ('TP-B', 1000, 1000, false)]);
          expect(c.resumePriseEnCharge(c.items.first), 'MUTUELLE B passe en premier');
          expect(c.netUpToDate, isTrue);
        }));

    test('prix changé puis premier : PUT saisie, PUT premier, puis un POST …/parts', () => avecVraiHttp(() async {
          final gw = nouveau()..avecParts = true;
          final c = await vente(gw);
          await c.enregistrerPriseEnCharge(l1(c), planB100(c, valeurB: '900').etapes, avecNom: true);
          expect(gw.requetesPrixRef, ['PUT /ligne/L1', 'PUT /ligne/L1/premier', 'POST /ligne/L1/parts']);
          expect(rep(c), [('TP-A', 800, 100, false), ('TP-B', 900, 900, false)]);
        }));

    test('`parts` dans la réponse de …/premier (correction 3) : utilisé tel quel, aucun appel de plus', () => avecVraiHttp(() async {
          final gw = nouveau()
            ..avecParts = true
            ..partsDansPremier = true
            ..plafonnes.add('TP-B');
          final c = await vente(gw);
          await c.enregistrerPriseEnCharge(l1(c), planB100(c).etapes, avecNom: true);
          expect(gw.requetesPrixRef, ['PUT /ligne/L1/premier']);
          expect(rep(c), [('TP-A', 800, 0, false), ('TP-B', 1000, 1000, true)]);
        }));

    test('relecture en échec (404, 400) : rien d\'affiché, passage réussi, aucun calcul local', () => avecVraiHttp(() async {
          for (final refus in [null, 'Refus fictif.']) {
            srv.routes.clear();
            final gw = nouveau()
              ..avecParts = refus != null
              ..refus400Parts = refus;
            final c = await vente(gw);
            final r = await c.enregistrerPriseEnCharge(l1(c), planB100(c).etapes);
            expect((r.succes, r.message), (true, null));
            expect(gw.requetesPrixRef, ['PUT /ligne/L1/premier', 'POST /ligne/L1/parts']);
            expect(c.repartitionDe(c.items.first), isEmpty);
            expect(c.resumePriseEnCharge(c.items.first), 'MUTUELLE B passe en premier');
          }
        }));

    test('…/premier refusé (400) : aucune relecture', () => avecVraiHttp(() async {
          final gw = nouveau()..avecParts = true;
          final c = await vente(gw);
          final plan = planB100(c);
          gw.premier[l1(c)] = 'TP-A'; // passé en premier ailleurs, après l'ouverture du panneau
          final r = await c.enregistrerPriseEnCharge(l1(c), plan.etapes);
          expect(r.succes, isFalse);
          expect(r.message, contains('passe déjà en premier'));
          expect(gw.requetesPrixRef, ['PUT /ligne/L1/premier']);
        }));
  });

  group('4. `plafonne` (indicateur de vente)', () {
    test('rendu tel quel par assurance après une saisie', () => avecVraiHttp(() async {
          final gw = nouveau()
            ..avecParts = true
            ..plafonnes.add('TP-B');
          final c = await vente(gw);
          final b = c.referencesDe(c.items.first)[1];
          await c.enregistrerPriseEnCharge(l1(c), [EtapeReference.saisie(b, valeur: 1000, taux: 80)], avecNom: true);
          expect(rep(c), [('TP-A', 800, 800, false), ('TP-B', 800, 200, true)]);
        }));
  });

  group('5. réponse 200 sans `net` ni `msgNet`', () {
    test('net redemandé par POST v1/vente/net/assurance, puis encaissement possible ; aucun message', () => avecVraiHttp(() async {
          final gw = nouveau()..sansNetProchain = true;
          final c = await vente(gw);
          final b = c.referencesDe(c.items.first)[1];
          final r = await c.enregistrerPriseEnCharge(l1(c), [EtapeReference.saisie(b, valeur: 1000, taux: 80)]);
          expect(gw.derniereEcriture!.keys.toSet().intersection({'net', 'msgNet'}), isEmpty);
          expect((r.succes, r.message), (true, null));
          expect(gw.requetesNet, 1);
          expect((c.netUpToDate, c.canFinish), (true, true));
          expect(c.summary!.montantNet, gw.netServeur.montantNet);
        }));

    test('net relu en échec : message, encaissement bloqué (Terminer, clôture), « Réessayer » le débloque', () => avecVraiHttp(() async {
          final gw = nouveau()..sansNetProchain = true;
          final c = await vente(gw);
          gw.netEnEchec = true;
          final b = c.referencesDe(c.items.first)[1];
          final r = await c.enregistrerPriseEnCharge(l1(c), [EtapeReference.saisie(b, valeur: 1000, taux: 80)]);
          expect(r.succes, isTrue);
          expect(r.avertissement, isTrue);
          expect(r.message,
              'Prise en charge enregistrée, mais le net à payer n\'a pas été recalculé. Encaissement impossible tant qu\'il n\'est pas à jour : touchez « Réessayer ».');
          expect(gw.requetesNet, 1);
          expect((c.netUpToDate, c.canFinish), (false, false));
          expect(c.finishBlockedReason, 'Net à payer non calculé : touchez « Réessayer » avant de terminer.');
          expect(c.netError, isNotNull);
          final clot = await c.cloturer(expectedChanges: c.changes);
          expect(clot.isOk, isFalse);
          expect(gw.appels.where((a) => a == 'POST cloturer'), isEmpty);
          final prev = await c.terminerPrevente(expectedChanges: c.changes);
          expect(prev.isOk, isFalse);
          // « Réessayer » : encore en échec → toujours bloqué ; puis net rendu → débloqué.
          await c.reload();
          expect(c.canFinish, isFalse);
          gw.netEnEchec = false;
          await c.reload();
          expect((c.netUpToDate, c.canFinish), (true, true));
          expect(gw.requetesNet, 3);
        }));

    test('réponse avec `net` : aucun appel de plus (inchangé)', () => avecVraiHttp(() async {
          final gw = nouveau();
          final c = await vente(gw);
          final b = c.referencesDe(c.items.first)[1];
          await c.enregistrerPriseEnCharge(l1(c), [EtapeReference.saisie(b, valeur: 1000, taux: 80)]);
          expect(gw.requetesNet, 0);
          expect(c.canFinish, isTrue);
        }));

    test('`msgNet` : message du serveur, net redemandé (inchangé), pas le message du point 5', () => avecVraiHttp(() async {
          final gw = nouveau()..msgNetProchain = 'Net non calculé (fictif).';
          final c = await vente(gw);
          final b = c.referencesDe(c.items.first)[1];
          final r = await c.enregistrerPriseEnCharge(l1(c), [EtapeReference.saisie(b, valeur: 1000, taux: 80)]);
          expect(r.message, 'Net non calculé (fictif).');
          expect(gw.requetesNet, 1);
          expect(c.canFinish, isTrue);
        }));

    test('vente assurance sans prix de référence (KEY_PRIX_REF_CAISSE à 0) : net, Terminer et clôture comme avant', () => avecVraiHttp(() async {
          final gw = nouveau()..parametres[ClesPrixReference.caisse] = '0';
          final c = await vente(gw);
          expect(c.prixReferenceActif, isFalse);
          expect(c.canFinish, isTrue);
          expect((await c.cloturer(expectedChanges: c.changes)).isOk, isTrue);
          expect(gw.requetesPrixRef, isEmpty);
        }));
  });

  group('6 et 7 : non-régression', () {
    test('6. vente clôturée : aucune écriture ne part (vente ouverte seulement)', () => avecVraiHttp(() async {
          final gw = nouveau();
          final c = await vente(gw);
          final b = c.referencesDe(c.items.first)[1];
          final id = l1(c);
          expect((await c.cloturer(expectedChanges: c.changes)).isOk, isTrue);
          expect(c.priseEnChargeProposee(c.items.first), isFalse);
          final r = await c.enregistrerPriseEnCharge(id, [EtapeReference.saisie(b, valeur: 900, taux: 80)]);
          expect(r.succes, isFalse);
          expect(await c.apercuPremier(id, b, 1000), isNull);
          expect(gw.requetesPrixRef, isEmpty);
        }));

    test('7. ligne au comptant (`comptant: true`) : aucune référence, aucune action, aucune requête', () => avecVraiHttp(() async {
          final gw = nouveau()..avecParts = true;
          final c = await vente(gw);
          gw.mettreAuComptant(l1(c));
          await c.reload();
          expect(c.items.first.comptant, isTrue);
          expect(c.referencesDe(c.items.first), isEmpty);
          expect(c.priseEnChargeProposee(c.items.first), isFalse);
          expect(c.resumePriseEnCharge(c.items.first), isNull);
          expect(gw.requetesPrixRef, isEmpty);
        }));
  });
}
