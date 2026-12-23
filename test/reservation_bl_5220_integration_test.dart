// INTÉGRATION (vrai client HTTP de la session contre le faux serveur Prestige) — Prestige Mobile V3 5.22.0, demande 88
// (contrat du serveur du 22/12/2026 ; ReceptionMobileRessource / ReceptionMobileService / CommandeRessource relus) :
//  - capacité `reservationBl` lue dans GET v1/reception/parametres (absente, 404 : règle 5.17) ; lecture en cours
//    partagée (aucune requête de plus) ;
//  - POST v1/reception/{blId}/reservation {appareil, detailId?} : 200, 409 BL_OCCUPE, 404 BL_INCONNU ≠ 404 de route,
//    400 APPAREIL, 500 ;
//  - DELETE v1/reception/{blId}/presence?appareil=… SANS corps (Payara : 400 sur tout DELETE avec corps) ; 401 sans
//    reconnexion ;
//  - POST v1/commande/bon/items/checked-quantities : `appareil` dans le corps SEULEMENT avec l'annonce ; 409 → quantité
//    non enregistrée, message du serveur ; sans l'annonce : corps exactement celui de la 5.21 ;
//  - serveur sans l'annonce : requêtes de la garde exactement celles de la 5.21 (POST puis GET …/presence, aucune
//    réservation, aucun DELETE).
// Rien n'est journalisé : ni nom d'utilisateur, ni identifiant d'appareil. Données fictives.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/api/models/bon_livraison.dart';
import 'package:prestige_vente_app/api/models/bon_livraison_item.dart';
import 'package:prestige_vente_app/api/session_expiree.dart';
import 'package:prestige_vente_app/providers/bl_control_provider.dart';
import 'package:prestige_vente_app/reception/controle_bl_serveur.dart';
import 'package:prestige_vente_app/reception/presence_bl.dart';

import 'outils/faux_serveur_prestige.dart';
import 'outils/presence_bl_fictive.dart';

/// Lignes et BL fictifs en mémoire ; les écritures passent par le VRAI client HTTP.
class _ApiBl extends ApiService {
  _ApiBl(String base) : super(baseUrl: base);
  @override
  Future<List<BonLivraison>> getBonsLivraison({String query = '', String? dtStart, String? dtEnd}) async => [
        BonLivraison(
            id: 'bl1', ref: 'BL-FICTIF-1', grossiste: 'GROSSISTE FICTIF', date: '22/12/2026', nbreLignes: 1, montantTotal: 0, statutTraitement: 'EN_COURS', strStatut: 'is_Closed'),
      ];
  @override
  Future<List<BonLivraisonItem>> getBonLivraisonItems(String blId) async => [
        BonLivraisonItem(
            id: 'd1', produitId: 'P1', nomProduit: 'ALPHA FICTIF', cip: '3400930000011', qteCommandee: 5, qteRecue: 5, stockFinal: 10, stockInitialReel: 5,
            freeQty: 0, isChecked: false, checkedQuantity: 0, prixAchat: 1000, prixVente: 1500, zoneGeoName: 'RAYON A1'),
      ];
}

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
        api = _ApiBl(srv.base);
        expect(await api.login(DonneesFictives.login, DonneesFictives.motDePasse), isNotNull);
        table = TablePresenceFictive();
        console = [];
        avant = debugPrint;
        debugPrint = (String? m, {int? wrapWidth}) => console.add(m ?? '');
        PresencePointageBl.reinitialiser();
        ControleBlServeur.instance.oublier();
      }));
  tearDown(() => avecVraiHttp(() async {
        debugPrint = avant;
        PresencePointageBl.reinitialiser();
        ControleBlServeur.instance.oublier();
        SessionExpiree.instance = SessionExpiree();
        await srv.arreter();
        await DioClient.cookieJar.deleteAll();
      }));

  void rienDansLeJournal() {
    for (final l in console) {
      expect(l, isNot(contains(empreinteFictiveA)));
      expect(l, isNot(contains(empreinteFictiveB)));
      expect(l, isNot(contains('AGENT FICTIF')));
      expect(l, isNot(contains('Comptoir fictif')));
    }
  }

  List<String> requetesBl() => [
        for (final r in srv.recues)
          if (r.chemin.contains('/reception/') || r.chemin.endsWith('/checked-quantities')) '${r.methode} ${r.chemin.replaceFirst('/prestige/api/v1', '')}${r.query.isEmpty ? '' : '?${r.query.keys.join('&')}'}'
      ];

  test('capacité : reservationBl lue ; absente ou 404 : faux ; lecture en cours partagée', () => avecVraiHttp(() async {
        final c = ControleBlServeur();
        table.installerReservation(srv, 'bl1');
        await c.actualiser(api.dio);
        expect(c.reservationBl, isTrue);
        table.installerReservation(srv, 'bl1', annonce: false);
        await c.actualiser(api.dio);
        expect(c.reservationBl, isFalse);
        table.installerReservation(srv, 'bl1');
        await c.actualiser(api.dio);
        srv.routes.remove('GET /reception/parametres');
        await c.actualiser(api.dio);
        expect(c.reservationBl, isFalse, reason: '404 : serveur ancien');
        table.installerReservation(srv, 'bl1');
        final n = srv.recuesSur('/reception/parametres').length;
        final f1 = c.relire(dio: api.dio);
        final f2 = c.relire(dio: api.dio);
        await Future.wait([f1, f2]);
        expect(srv.recuesSur('/reception/parametres'), hasLength(n + 1), reason: 'une seule lecture');
        expect(c.reservationBl, isTrue, reason: 'la seconde attend la fin de la lecture');
      }));

  test('POST …/reservation : corps {appareil, detailId} ; 200 ; 409 BL_OCCUPE lu ; 404 BL_INCONNU ≠ route ; 400 ; 500', () => avecVraiHttp(() async {
        table.installerReservation(srv, 'bl1');
        final c = DioPresenceBlApi(() => api.dio);
        expect((await c.reserver('bl1', appareil: empreinteFictiveA, detailId: 'd1')).issue, IssuePresence.ok);
        final r = srv.recuesSur('/reception/bl1/reservation').single;
        expect(r.methode, 'POST');
        expect(jsonDecode(r.corps), {'appareil': empreinteFictiveA, 'detailId': 'd1'});
        table.nomsAppareils[empreinteFictiveA] = 'Comptoir fictif 1';
        // Autre couple (même session HTTP, autre appareil = autre terminal du même utilisateur) : 409.
        final o = await c.reserver('bl1', appareil: empreinteFictiveB);
        expect(o.issue, IssuePresence.occupe);
        expect(o.occupant!.appareil, empreinteFictiveA);
        expect(o.occupant!.utilisateur, 'AGENT FICTIF UN');
        expect(o.nomAppareil, 'Comptoir fictif 1');
        expect(o.message, 'Ce BL est déjà ouvert par AGENT FICTIF UN sur l\'appareil Comptoir fictif 1 depuis 09:00.');
        srv.routes['POST /reception/bl9/reservation'] = (_) => const ReponseLocale({'success': false, 'code': 'BL_INCONNU', 'msg': 'Ce BL n\'existe pas.'}, statut: 404);
        expect((await c.reserver('bl9', appareil: empreinteFictiveA)).issue, IssuePresence.blInconnu);
        expect((await c.reserver('bl8', appareil: empreinteFictiveA)).issue, IssuePresence.routeAbsente, reason: '404 de route');
        srv.routes['POST /reception/bl7/reservation'] = (_) => FauxServeurPrestige.payara404;
        expect((await c.reserver('bl7', appareil: empreinteFictiveA)).issue, IssuePresence.routeAbsente);
        expect((await c.reserver('bl1', appareil: '')).issue, IssuePresence.erreur, reason: '400 APPAREIL');
        srv.routes['POST /reception/bl6/reservation'] = (_) => FauxServeurPrestige.erreurServeur();
        expect((await c.reserver('bl6', appareil: empreinteFictiveA)).issue, IssuePresence.erreur);
        srv.routes['POST /reception/bl5/reservation'] = (_) => const ReponseLocale({'success': false, 'code': 'AUTRE'}, statut: 409);
        expect((await c.reserver('bl5', appareil: empreinteFictiveA)).issue, IssuePresence.erreur, reason: '409 sans BL_OCCUPE');
        rienDansLeJournal();
      }));

  test('DELETE …/presence : appareil en paramètre d\'URL, aucun corps ; 200 ; 401 : aucune reconnexion', () => avecVraiHttp(() async {
        table.installerReservation(srv, 'bl1');
        final c = DioPresenceBlApi(() => api.dio);
        await c.reserver('bl1', appareil: empreinteFictiveA);
        expect(await c.liberer('bl1', appareil: empreinteFictiveA), isTrue);
        final d = srv.recuesSur('/reception/bl1/presence').where((r) => r.methode == 'DELETE').single;
        expect(d.query, {'appareil': empreinteFictiveA});
        expect(d.corps, isEmpty, reason: 'Payara refuse en 400 tout DELETE qui porte un corps');
        expect(table.detenteur('bl1'), isNull);
        expect(table.lire('bl1'), isEmpty);
        final redirections = <String>[];
        SessionExpiree.instance = SessionExpiree()
          ..connecte = (() => true)
          ..reconnecter = (() async => false)
          ..versConnexion = redirections.add;
        srv.routes['DELETE /reception/bl1/presence'] = (_) => FauxServeurPrestige.nonConnecte401;
        expect(await c.liberer('bl1', appareil: empreinteFictiveA), isFalse);
        expect(redirections, isEmpty, reason: 'déconnexion en cours : pas de retour à la connexion pour la libération');
        rienDansLeJournal();
      }));

  test('écriture des quantités : appareil dans le corps avec l\'annonce, 409 → non enregistrée avec le message du serveur', () => avecVraiHttp(() async {
        table.installerReservation(srv, 'bl1', utilisateurId: 'U-FICTIF-2', utilisateur: 'AGENT FICTIF DEUX');
        // Un autre couple tient le BL : AGENT FICTIF DEUX sur B (la session HTTP joue le rôle de ce couple pour la table).
        table.reserver('bl1', utilisateurId: 'U-FICTIF-2', utilisateur: 'AGENT FICTIF DEUX', appareil: empreinteFictiveB);
        PresencePointageBl.api = () => DioPresenceBlApi(() => api.dio);
        PresencePointageBl.appareil = () async => empreinteFictiveA;
        PresencePointageBl.reservation = () => true;
        final p = BlControlProvider(api);
        await p.fetchBonsLivraison();
        await p.selectBonLivraison(p.bonsLivraison.first);
        expect(await p.updateCheckedQuantity('d1', 4), isFalse);
        final r = srv.recuesSur('/commande/bon/items/checked-quantities').single;
        expect(jsonDecode(r.corps), {'id': 'd1', 'checked': true, 'checkedQuantity': 4, 'appareil': empreinteFictiveA});
        expect(p.unsyncedCount, 1, reason: 'quantité gardée « non enregistrée »');
        final refus = p.prendreRefusOccupe()!;
        expect(refus.occupant!.appareil, empreinteFictiveB);
        expect(p.prendreRefusOccupe(), isNull, reason: 'lu une fois');
        expect(RefusControleBl.prendre(), 'Ce BL est déjà ouvert par AGENT FICTIF DEUX sur un autre appareil depuis 09:00.');
        // Le BL libéré : écriture acceptée (202).
        table.liberer('bl1', utilisateurId: 'U-FICTIF-2', appareil: empreinteFictiveB);
        expect(await p.retryUnsyncedQuantities(), 0);
        rienDansLeJournal();
      }));

  test('écriture des quantités sans l\'annonce : corps exactement celui de la 5.21 (aucun appareil)', () => avecVraiHttp(() async {
        srv.routes['POST /commande/bon/items/checked-quantities'] = (_) => const ReponseLocale('', statut: 202);
        PresencePointageBl.api = () => DioPresenceBlApi(() => api.dio);
        PresencePointageBl.appareil = () async => empreinteFictiveA;
        PresencePointageBl.reservation = () => false;
        final p = BlControlProvider(api);
        await p.fetchBonsLivraison();
        await p.selectBonLivraison(p.bonsLivraison.first);
        expect(await p.updateCheckedQuantity('d1', 4), isTrue);
        final r = srv.recuesSur('/commande/bon/items/checked-quantities').single;
        expect(r.corps, '{"id":"d1","checked":true,"checkedQuantity":4}');
        expect(p.prendreRefusOccupe(), isNull);
      }));

  test('serveur sans l\'annonce : requêtes de la garde de la 5.21 (POST puis GET …/presence, aucune réservation, aucun DELETE)', () => avecVraiHttp(() async {
        table.installer(srv, 'bl1');
        srv.routes['GET /reception/parametres'] = (_) => const ReponseLocale({'success': true, 'controleBlCentralise': false, 'mouvementsPointageBl': true});
        final controle = ControleBlServeur();
        final lecture = controle.relire(dio: api.dio);
        final g = GardePresenceBl(
            blId: 'bl1',
            api: DioPresenceBlApi(() => api.dio),
            appareil: () async => empreinteFictiveA,
            horsLigne: () => false,
            reservation: () => controle.reservationBl,
            capacites: () => lecture);
        await g.ouvrir();
        expect(g.etat, EtatPresenceBl.libre);
        g.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(requetesBl(), ['GET /reception/parametres', 'POST /reception/bl1/presence', 'GET /reception/bl1/presence']);
        // Serveur encore plus ancien : GET v1/reception/parametres absent (404).
        srv.recues.clear();
        srv.routes.remove('GET /reception/parametres');
        final c2 = ControleBlServeur();
        final l2 = c2.relire(dio: api.dio);
        final g2 = GardePresenceBl(
            blId: 'bl1', api: DioPresenceBlApi(() => api.dio), appareil: () async => empreinteFictiveA, horsLigne: () => false, reservation: () => c2.reservationBl, capacites: () => l2);
        await g2.ouvrir();
        g2.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(requetesBl(), ['GET /reception/parametres', 'POST /reception/bl1/presence', 'GET /reception/bl1/presence']);
      }));

  test('serveur avec l\'annonce : réservation à l\'ouverture, aucune lecture de présence, DELETE en quittant', () => avecVraiHttp(() async {
        table.installerReservation(srv, 'bl1');
        final controle = ControleBlServeur();
        final lecture = controle.relire(dio: api.dio);
        final g = GardePresenceBl(
            blId: 'bl1',
            api: DioPresenceBlApi(() => api.dio),
            appareil: () async => empreinteFictiveA,
            horsLigne: () => false,
            reservation: () => controle.reservationBl,
            capacites: () => lecture);
        await g.ouvrir();
        expect(g.etat, EtatPresenceBl.libre);
        g.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(requetesBl(), ['GET /reception/parametres', 'POST /reception/bl1/reservation', 'DELETE /reception/bl1/presence?appareil']);
        expect(table.detenteur('bl1'), isNull);
        rienDansLeJournal();
      }));
}
