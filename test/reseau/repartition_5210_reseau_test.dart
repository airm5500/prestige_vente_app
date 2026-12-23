// RÉSEAU — 5.21.0 : répartition entre assurances (prix de référence, § 7 livré dans la version commune du serveur,
// commit 3032e0de8) en VRAI HTTP (faux serveur Prestige sur un port local, session par cookie), données FICTIVES.
//  - PUT v1/prix-reference/vente/{venteId}/ligne/{detailId} : `parts` [{tiersPayantId, demande, part, plafonne}] tel
//    que le serveur le sérialise (PartLigneTp : getters → clés, isPlafonne → `plafonne`), `parts: []` (tiers-payants
//    absents, erreur du calcul) → vide, `parts` absent (officine non mise à jour) → null ; aussi avec `msgNet` ;
//  - POST …/ligne/{detailId}/parts (lecture seule) : méthode POST, corps du § 3.3 (aucun PUT, aucune écriture) ;
//    200 {success, avant, parts} lu ; `avant: [] / parts: []` (serveur sans tiers-payants) → rien ; 400
//    (`tiersPayantId` absent), 403 (KEY_PRISE_EN_CHARGE_TOTALE ou KEY_PRIX_REF_CAISSE à 0), 404, délai dépassé,
//    serveur coupé, page HTML → null, sans exception.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/ventes/core/vente_gateway.dart';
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

  Future<Object?> parts() => gw().enregistrerReference(venteId: 'V-FICT-1', detailId: 'L1', tiersPayantId: 'TP-B', valeur: 1000, taux: 80, tierspayants: _tps)
      .then((r) => r.valueOrNull?.parts?.map((p) => (p.tiersPayantId, p.demande, p.part, p.plafonne)).toList());

  test('PUT saisie : `parts` tel que sérialisé par le serveur (plafonne compris) ; vide ; absent', () => avecVraiHttp(() async {
        srv.routes['PUT $saisie'] = (_) => ReponseLocale({
              'success': true,
              'reference': {'tpId': 'TP-B', 'valeur': 1000, 'taux': 80, 'defaut': false},
              'net': _net(0, 800, 200),
              'parts': [
                {'demande': 800, 'part': 800, 'plafonne': false, 'tiersPayantId': 'TP-A'},
                {'demande': 800, 'part': 200, 'plafonne': true, 'tiersPayantId': 'TP-B'},
              ],
            });
        expect(await parts(), [('TP-A', 800, 800, false), ('TP-B', 800, 200, true)]);
        srv.routes['PUT $saisie'] = (_) => ReponseLocale({'success': true, 'reference': {}, 'net': _net(0, 800, 200), 'parts': []});
        expect(await parts(), isEmpty);
        srv.routes['PUT $saisie'] = (_) => ReponseLocale({'success': true, 'reference': {}, 'net': _net(0, 800, 200)});
        expect(await parts(), isNull, reason: 'officine non mise à jour');
        srv.routes['PUT $saisie'] = (_) => const ReponseLocale({
              'success': true,
              'reference': {},
              'msgNet': 'Net non calculé (fictif).',
              'parts': [
                {'tiersPayantId': 'TP-A', 'demande': 800, 'part': 800, 'plafonne': false}
              ],
            });
        expect(await parts(), [('TP-A', 800, 800, false)], reason: '`parts` est rendu aussi avec `msgNet`');
        expect(srv.recuesSur(saisie).every((r) => r.methode == 'PUT'), isTrue);
        expect(srv.recuesSur('$saisie/parts'), isEmpty, reason: 'aucun appel de plus après une saisie');
      }));

  Future<({List<dynamic> avant, List<dynamic> parts})?> apercu() async {
    final p = await gw().partsSiPremier(venteId: 'V-FICT-1', detailId: 'L1', tiersPayantId: 'TP-B', valeur: 1000, tierspayants: _tps);
    if (p == null) return null;
    return (avant: [for (final x in p.avant) (x.tiersPayantId, x.part)], parts: [for (final x in p.parts) (x.tiersPayantId, x.part)]);
  }

  test('POST …/parts : POST, corps du § 3.3, réponse lue ; jamais de PUT', () => avecVraiHttp(() async {
        srv.routes['POST $saisie/parts'] = (_) => const ReponseLocale({
              'success': true,
              'avant': [
                {'tiersPayantId': 'TP-A', 'demande': 800, 'part': 800, 'plafonne': false},
                {'tiersPayantId': 'TP-B', 'demande': 200, 'part': 200, 'plafonne': false},
              ],
              'parts': [
                {'tiersPayantId': 'TP-A', 'demande': 800, 'part': 0, 'plafonne': false},
                {'tiersPayantId': 'TP-B', 'demande': 1000, 'part': 1000, 'plafonne': false},
              ],
            });
        final p = await apercu();
        expect(p!.avant, [('TP-A', 800), ('TP-B', 200)]);
        expect(p.parts, [('TP-A', 0), ('TP-B', 1000)]);
        final recue = srv.recuesSur('$saisie/parts').single;
        expect(recue.methode, 'POST');
        expect(jsonDecode(recue.corps), {
          'tiersPayantId': 'TP-B',
          'valeur': 1000,
          'taux': 100,
          'remiseId': null,
          'tierspayants': [
            {'cmu': 'false', 'compteTp': 'CPT-A', 'numBon': 'BON-FICT-1', 'taux': 80},
            {'cmu': 'false', 'compteTp': 'CPT-B', 'numBon': 'BON-FICT-2', 'taux': 20},
          ],
        });
        expect(srv.recues.where((r) => r.methode == 'PUT'), isEmpty, reason: 'lecture seule : aucune écriture');
        expect(srv.recuesSur('$saisie/premier'), isEmpty);
      }));

  test('POST …/parts : vides, 400, 403, 404, HTML, délai dépassé, serveur coupé → null, sans exception', () => avecVraiHttp(() async {
        srv.routes['POST $saisie/parts'] = (_) => const ReponseLocale({'success': true, 'avant': [], 'parts': []});
        final vide = await apercu();
        expect(vide == null || (vide.avant.isEmpty && vide.parts.isEmpty), isTrue, reason: 'rien à montrer');
        srv.routes['POST $saisie/parts'] = (_) => const ReponseLocale({'success': false, 'msg': 'Aucune donnée reçue.'}, statut: 400);
        expect(await apercu(), isNull);
        srv.routes['POST $saisie/parts'] = (_) => const ReponseLocale(
            {'success': false, 'interdit': true, 'msg': 'Droit manquant : prise en charge totale d\'une ligne (paramètre KEY_PRISE_EN_CHARGE_TOTALE)'},
            statut: 403);
        expect(await apercu(), isNull);
        srv.routes.remove('POST $saisie/parts');
        expect(await apercu(), isNull, reason: '404 : officine non mise à jour');
        srv.routes['POST $saisie/parts'] = (_) => FauxServeurPrestige.erreurServeur(502);
        expect(await apercu(), isNull);
        srv.routes['POST $saisie/parts'] = (_) => const ReponseLocale({'success': true, 'avant': [], 'parts': []}, delai: Duration(seconds: 10));
        final debut = DateTime.now();
        expect(await apercu(), isNull, reason: 'délai de lecture de 8 s');
        expect(DateTime.now().difference(debut), lessThan(const Duration(seconds: 10)));
        await srv.couper();
        expect(await apercu(), isNull);
        await srv.retablir();
        expect(srv.recues.where((r) => r.methode == 'PUT'), isEmpty);
      }), timeout: const Timeout(Duration(seconds: 60)));
}
