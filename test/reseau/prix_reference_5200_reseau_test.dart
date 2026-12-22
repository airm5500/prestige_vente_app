// RÉSEAU — 5.20.0 : prix et taux de référence en VRAI HTTP (faux serveur Prestige sur un port local, session par
// cookie), données FICTIVES. Routes de la transmission du 22/12/2026 telles que le serveur de recette les sert :
//  - GET v1/app-params/value/{clé} : "1" → actif ; "0", vide, 403 (secret), 404, page HTML, coupure → inactif ;
//  - PUT v1/prix-reference/vente/{venteId}/ligne/{detailId} : chemin et corps exacts ; 200 avec `net` (forme de
//    net/assurance), avec `msgNet`, avec `parts` (§ 7) ; 400 `msg` (refus, jamais « peut-être appliqué ») ; 403
//    (fonction inactive) ; 404 (serveur ancien) ; délai de réponse dépassé (peut-être appliqué) ; serveur coupé ;
//  - PUT …/premier ; POST …/parts (lecture seule : 404 → rien, sans erreur).
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/ventes/assurance/prix_reference.dart';
import 'package:prestige_vente_app/ventes/core/vente_gateway.dart';
import 'package:prestige_vente_app/ventes/core/vente_result.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../outils/faux_serveur_prestige.dart';

const _tps = <VenteTp>[(compteTp: 'CPT-A', numBon: 'BON-FICT-1', taux: 80), (compteTp: 'CPT-B', numBon: 'BON-FICT-2', taux: 20)];

Map<String, dynamic> _net(int net, int a, int b) => {
      'hasRestructuring': false,
      'success': true,
      'msg': null,
      'data': {
        'montant': 1000,
        'montantNet': net,
        'montantTp': 1000 - net,
        'remise': 0,
        'marge': 0,
        'tierspayants': [
          {'compteTp': 'CPT-A', 'numBon': 'BON-FICT-1', 'taux': 80, 'tpnet': a},
          {'compteTp': 'CPT-B', 'numBon': 'BON-FICT-2', 'taux': 20, 'tpnet': b},
        ],
      },
    };

const _interdit = ReponseLocale({
  'success': false,
  'interdit': true,
  'msg': 'Droit manquant : saisie des prix de référence à la caisse (paramètre KEY_PRIX_REF_CAISSE)',
}, statut: 403);

void main() {
  late FauxServeurPrestige srv;
  late ApiService api;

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

  DioVenteGateway gw() => DioVenteGateway(api);
  const saisie = '/prix-reference/vente/V-FICT-1/ligne/L1';

  Future<VenteResult<ReponseSaisieReference>> enregistrer({int valeur = 800, int taux = 80}) =>
      gw().enregistrerReference(venteId: 'V-FICT-1', detailId: 'L1', tiersPayantId: 'TP-B', valeur: valeur, taux: taux, tierspayants: _tps);

  test('paramètres : "1" actif ; "0", vide, 403 secret, 404, HTML, coupure → inactif', () => avecVraiHttp(() async {
        srv.routes['GET /app-params/value/KEY_PRIX_REF_CAISSE'] = (_) => const ReponseLocale({'success': true, 'data': '1', 'total': 1});
        srv.routes['GET /app-params/value/KEY_PRISE_EN_CHARGE_TOTALE'] = (_) => const ReponseLocale({'success': true, 'data': '0', 'total': 1});
        srv.routes['GET /app-params/value/KEY_PRIX_REF_BASE_PAR_TP'] = (_) => const ReponseLocale({'success': true, 'data': '', 'total': 1});
        expect(await gw().parametreActif(ClesPrixReference.caisse), isTrue);
        expect(await gw().parametreActif(ClesPrixReference.priseEnChargeTotale), isFalse);
        expect(await gw().parametreActif(ClesPrixReference.baseParTp), isFalse);
        srv.routes['GET /app-params/value/KEY_PRIX_REF_CAISSE'] = (_) => _interdit;
        expect(await gw().parametreActif(ClesPrixReference.caisse), isFalse);
        srv.routes['GET /app-params/value/KEY_PRIX_REF_CAISSE'] = (_) => const ReponseLocale('<html>404</html>', statut: 404, entetes: {'content-type': 'text/html'});
        expect(await gw().parametreActif(ClesPrixReference.caisse), isFalse);
        await srv.couper();
        expect(await gw().parametreActif(ClesPrixReference.caisse), isFalse);
        await srv.retablir();
      }));

  test('PUT saisie : chemin, corps exact, net (forme net/assurance) affiché tel quel', () => avecVraiHttp(() async {
        srv.routes['PUT $saisie'] = (_) => ReponseLocale({
              'success': true,
              'reference': {'id': 'PR-1', 'valeur': 800, 'valeurTaux': 80.0},
              'net': _net(0, 800, 200),
            });
        final r = await enregistrer();
        final v = r.valueOrNull!;
        expect(v.net!.montantNet, 0);
        expect(v.net!.tierspayants.map((t) => t.tpnet), [800, 200]);
        expect((v.msgNet, v.parts), (null, null), reason: '`parts` absent (serveur livré) : rien');
        final req = srv.recuesSur(saisie).single;
        expect(req.methode, 'PUT');
        final corps = jsonDecode(req.corps) as Map<String, dynamic>;
        expect(corps, {
          'tiersPayantId': 'TP-B',
          'valeur': 800,
          'taux': 80,
          'remiseId': null,
          'tierspayants': [
            {'cmu': 'false', 'compteTp': 'CPT-A', 'numBon': 'BON-FICT-1', 'taux': 80},
            {'cmu': 'false', 'compteTp': 'CPT-B', 'numBon': 'BON-FICT-2', 'taux': 20},
          ],
        });
      }));

  test('PUT saisie : `msgNet` au lieu de `net` ; `parts` (§ 7) lus ; net illisible = absent', () => avecVraiHttp(() async {
        srv.routes['PUT $saisie'] = (_) => const ReponseLocale({'success': true, 'reference': {}, 'msgNet': 'Net non calculé : bon manquant.'});
        expect((await enregistrer()).valueOrNull!.msgNet, 'Net non calculé : bon manquant.');
        srv.routes['PUT $saisie'] = (_) => ReponseLocale({
              'success': true,
              'net': _net(0, 800, 200),
              'parts': [
                {'tiersPayantId': 'TP-A', 'demande': 800, 'part': 800, 'plafonne': false},
                {'tiersPayantId': 'TP-B', 'demande': 800, 'part': 200, 'plafonne': false},
              ],
            });
        final p = (await enregistrer()).valueOrNull!.parts!;
        expect(p.map((x) => (x.tiersPayantId, x.demande, x.part)), [('TP-A', 800, 800), ('TP-B', 800, 200)]);
        srv.routes['PUT $saisie'] = (_) => const ReponseLocale({'success': true, 'net': {'success': false, 'msg': 'x'}});
        final sansNet = (await enregistrer()).valueOrNull!;
        expect(sansNet.net, isNull);
      }));

  test('400 : refus avec le motif, rien d\'incertain ; 403 : fonction inactive ; 404 : serveur ancien', () => avecVraiHttp(() async {
        srv.routes['PUT $saisie'] = (_) => const ReponseLocale({'success': false, 'msg': 'Le taux (101) doit être compris entre 5 et 100.'}, statut: 400);
        final refus = await enregistrer(taux: 101);
        expect(refus, isA<VenteRefused<ReponseSaisieReference>>());
        expect(refus.message, 'Le taux (101) doit être compris entre 5 et 100.');
        expect(refus.uncertain, isFalse);
        srv.routes['PUT $saisie'] = (_) => _interdit;
        final inactive = await enregistrer();
        expect((inactive as VenteRefused).code, RefusPrixReference.inactive);
        expect(RefusPrixReference.fonctionAbsente(inactive), isTrue);
        srv.routes['PUT $saisie'] = (_) => const ReponseLocale({'success': false, 'message': 'route inconnue'}, statut: 404);
        final absente = await enregistrer();
        expect((absente as VenteRefused).code, RefusPrixReference.absente);
        expect(RefusPrixReference.fonctionAbsente(absente), isTrue);
        srv.routes['PUT $saisie'] = (_) => const ReponseLocale({'success': false, 'msg': 'Ligne de vente introuvable.'});
        expect((await enregistrer()).message, 'Ligne de vente introuvable.');
      }));

  test('délai de réponse dépassé : peut-être appliquée ; serveur coupé : non appliquée', () => avecVraiHttp(() async {
        api.dio.options.receiveTimeout = const Duration(milliseconds: 400);
        srv.routes['PUT $saisie'] = (_) => ReponseLocale({'success': true, 'net': _net(0, 800, 200)}, delai: const Duration(milliseconds: 1500));
        final perdue = await enregistrer();
        expect(perdue.uncertain, isTrue);
        api.dio.options.receiveTimeout = const Duration(seconds: 30);
        await srv.couper();
        final coupee = await enregistrer();
        expect(coupee.isOk, isFalse);
        expect(coupee.uncertain, isFalse);
        await srv.retablir();
      }));

  test('PUT premier : chemin …/premier, même corps ; 400 « passe déjà en premier »', () => avecVraiHttp(() async {
        srv.routes['PUT $saisie/premier'] = (_) => ReponseLocale({'success': true, 'net': _net(0, 0, 1000)});
        final r = await gw().passerEnPremier(venteId: 'V-FICT-1', detailId: 'L1', tiersPayantId: 'TP-B', valeur: 1000, taux: 100, tierspayants: _tps);
        expect(r.valueOrNull!.net!.tierspayants.map((t) => t.tpnet), [0, 1000]);
        expect(srv.recuesSur('$saisie/premier').single.methode, 'PUT');
        expect(srv.recuesSur(saisie), isEmpty);
        srv.routes['PUT $saisie/premier'] =
            (_) => const ReponseLocale({'success': false, 'msg': 'ASSUREUR A passe déjà en premier sur cette ligne : une seule assurance par ligne.'}, statut: 400);
        final refus = await gw().passerEnPremier(venteId: 'V-FICT-1', detailId: 'L1', tiersPayantId: 'TP-B', valeur: 1000, taux: 100, tierspayants: _tps);
        expect(refus.message, contains('passe déjà en premier'));
      }));

  test('POST parts (§ 7, lecture seule) : lu si présent ; 404, 403 ou réponse illisible → rien', () => avecVraiHttp(() async {
        Future<Object?> lire() => gw().partsSiPremier(venteId: 'V-FICT-1', detailId: 'L1', tiersPayantId: 'TP-B', valeur: 1000, tierspayants: _tps);
        expect(await lire(), isNull, reason: 'route absente (404)');
        srv.routes['POST $saisie/parts'] = (_) => const ReponseLocale({
              'success': true,
              'avant': [
                {'tiersPayantId': 'TP-A', 'demande': 800, 'part': 800}
              ],
              'parts': [
                {'tiersPayantId': 'TP-A', 'demande': 800, 'part': 0}
              ],
            });
        final p = await gw().partsSiPremier(venteId: 'V-FICT-1', detailId: 'L1', tiersPayantId: 'TP-B', valeur: 1000, tierspayants: _tps);
        expect((p!.avant.single.part, p.parts.single.part), (800, 0));
        srv.routes['POST $saisie/parts'] = (_) => _interdit;
        expect(await lire(), isNull);
        srv.routes['POST $saisie/parts'] = (_) => const ReponseLocale({'success': true, 'avant': 'x'});
        expect(await lire(), isNull);
      }));
}
