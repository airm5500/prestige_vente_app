// INTÉGRATION (vrai client HTTP de la session contre le faux serveur Prestige) — Prestige Mobile V3 5.17.0 : présence
// sur un BL en pointage, routes existantes du serveur (ReceptionMobileRessource, D16) :
//   POST v1/reception/{blId}/presence {appareil, detailId?} ; GET v1/reception/{blId}/presence → data:[…] ;
//   404 JSON « Ce BL n'existe pas. » ≠ 404 de route (serveur sans ces routes) ; 401 : traitement de session existant ;
//   nom d'un autre appareil par v1/appareil/nom (empreinte seulement).
// Rien n'est journalisé : ni nom d'utilisateur, ni identifiant d'appareil. Données fictives.
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/api/session_expiree.dart';
import 'package:prestige_vente_app/reception/presence_bl.dart';

import 'outils/faux_serveur_prestige.dart';
import 'outils/presence_bl_fictive.dart';

void main() {
  late FauxServeurPrestige srv;
  late ApiService api;
  late TablePresenceFictive table;
  late List<String> console;
  late DebugPrintCallback avant;

  setUp(() => avecVraiHttp(() async {
        SessionExpiree.instance = SessionExpiree();
        srv = FauxServeurPrestige();
        await srv.demarrer();
        await DioClient.cookieJar.deleteAll();
        api = ApiService(baseUrl: srv.base);
        expect(await api.login(DonneesFictives.login, DonneesFictives.motDePasse), isNotNull);
        table = TablePresenceFictive()..installer(srv, 'bl1', utilisateur: 'AGENT FICTIF UN');
        console = [];
        avant = debugPrint;
        debugPrint = (String? m, {int? wrapWidth}) => console.add(m ?? '');
      }));
  tearDown(() => avecVraiHttp(() async {
        debugPrint = avant;
        SessionExpiree.instance = SessionExpiree();
        await srv.arreter();
        await DioClient.cookieJar.deleteAll();
      }));

  void rienDansLeJournal() {
    for (final l in console) {
      expect(l, isNot(contains(empreinteFictiveA)));
      expect(l, isNot(contains(empreinteFictiveB)));
      expect(l, isNot(contains('AGENT FICTIF')));
      expect(l, isNot(contains('T-FICT01')));
    }
  }

  test('signal : appareil et ligne en cours dans le corps ; lecture : entrées du serveur', () => avecVraiHttp(() async {
        final c = DioPresenceBlApi(() => api.dio);
        expect(await c.signaler('bl1', appareil: empreinteFictiveA, detailId: 'd2'), IssuePresence.ok);
        final r = srv.recuesSur('/reception/bl1/presence').single;
        expect(r.methode, 'POST');
        expect(r.corps, contains('"appareil":"$empreinteFictiveA"'));
        expect(r.corps, contains('"detailId":"d2"'));
        expect(r.corps, isNot(contains('numLot')), reason: 'pas de lot au pointage BL');
        final l = await c.lire('bl1');
        expect(l.issue, IssuePresence.ok);
        expect(l.presents.single.appareil, empreinteFictiveA);
        expect(l.presents.single.utilisateur, 'AGENT FICTIF UN');
        expect(l.presents.single.detailId, 'd2');
        expect(l.presents.single.depuis, table.maintenant);
        rienDansLeJournal();
      }));

  test('le même utilisateur sur un autre terminal : le second est refusé, le premier garde le BL', () => avecVraiHttp(() async {
        final c = DioPresenceBlApi(() => api.dio);
        final premier = GardePresenceBl(blId: 'bl1', api: c, appareil: () async => empreinteFictiveA, horsLigne: () => false);
        await premier.ouvrir();
        expect(premier.etat, EtatPresenceBl.libre);
        table.avancer(const Duration(seconds: 30));
        srv.activerNomAppareil();
        srv.nomsAppareils[empreinteFictiveA] = 'Caisse fictive 1';
        final second = GardePresenceBl(blId: 'bl1', api: c, appareil: () async => 'T-FICT01', horsLigne: () => false);
        await second.ouvrir();
        expect(second.etat, EtatPresenceBl.refuse);
        await Future<void>.delayed(const Duration(milliseconds: 50)); // nom de l'appareil lu ensuite
        expect(second.message, 'Ce BL est déjà ouvert par AGENT FICTIF UN sur l\'appareil Caisse fictive 1 depuis 09:00.');
        premier.dispose();
        second.dispose();
        rienDansLeJournal();
      }));

  test('BL inconnu (404 JSON) ≠ route absente (404 de Payara) ; 500 et réponse illisible : erreur', () => avecVraiHttp(() async {
        final c = DioPresenceBlApi(() => api.dio);
        srv.routes['POST /reception/bl9/presence'] = (_) => const ReponseLocale({'success': false, 'msg': 'Ce BL n\'existe pas.'}, statut: 404);
        expect(await c.signaler('bl9', appareil: empreinteFictiveA), IssuePresence.blInconnu);
        expect(await c.signaler('bl8', appareil: empreinteFictiveA), IssuePresence.routeAbsente, reason: 'aucune route : 404 « route inconnue »');
        expect((await c.lire('bl8')).issue, IssuePresence.routeAbsente);
        srv.routes['POST /reception/bl6/presence'] = (_) => FauxServeurPrestige.payara404;
        expect(await c.signaler('bl6', appareil: empreinteFictiveA), IssuePresence.routeAbsente, reason: 'page de Payara');
        srv.routes['GET /reception/bl1/presence'] = (_) => FauxServeurPrestige.erreurServeur();
        expect((await c.lire('bl1')).issue, IssuePresence.erreur);
        srv.routes['GET /reception/bl1/presence'] = (_) => FauxServeurPrestige.jsonInvalide('{"data": [');
        expect((await c.lire('bl1')).issue, IssuePresence.erreur);
      }));

  test('serveur sans les routes : la garde ne bloque pas et ne redemande plus', () => avecVraiHttp(() async {
        final c = DioPresenceBlApi(() => api.dio);
        final g = GardePresenceBl(blId: 'bl7', api: c, appareil: () async => empreinteFictiveA, horsLigne: () => false);
        await g.ouvrir();
        expect(g.etat, EtatPresenceBl.indisponible);
        expect(g.saisieBloquee, isFalse);
        expect(g.signalActif, isFalse);
        expect(srv.recuesSur('/reception/bl7/presence'), hasLength(1));
        g.dispose();
      }));

  test('session absente (401) : traitement de session existant (écran de connexion), aucun blocage', () => avecVraiHttp(() async {
        final redirections = <String>[];
        SessionExpiree.instance = SessionExpiree()
          ..connecte = (() => true)
          ..reconnecter = (() async => false)
          ..versConnexion = redirections.add;
        srv.routes['POST /reception/bl1/presence'] = (_) => FauxServeurPrestige.nonConnecte401;
        final g = GardePresenceBl(blId: 'bl1', api: DioPresenceBlApi(() => api.dio), appareil: () async => empreinteFictiveA, horsLigne: () => false);
        await g.ouvrir();
        expect(redirections, [SessionExpiree.message]);
        expect(g.saisieBloquee, isFalse);
        expect(g.signalActif, isFalse);
        g.dispose();
      }));

  test('nom d\'un appareil : empreinte seulement (sans session) ; autre identifiant : aucune requête', () => avecVraiHttp(() async {
        srv.activerNomAppareil();
        srv.nomsAppareils[empreinteFictiveB] = 'Caisse fictive 2';
        final c = DioPresenceBlApi(() => api.dio);
        expect(await c.nomAppareil(empreinteFictiveB), 'Caisse fictive 2');
        expect(await c.nomAppareil(empreinteFictiveA), isNull);
        final n = srv.recuesSur('/appareil/nom').length;
        expect(await c.nomAppareil('T-FICT01'), isNull);
        expect(srv.recuesSur('/appareil/nom'), hasLength(n));
        rienDansLeJournal();
      }));
}
