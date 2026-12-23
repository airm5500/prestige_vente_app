// UNITAIRES — Prestige Mobile V3 5.22.0 : demandes 86, 87 et 88 (contrat du serveur du 22/12/2026).
//  - 88 : garde du BL en mode réservation (annonce `reservationBl`) contre l'imitation de ReservationBl /
//    ReceptionMobileService.reserver (outils/presence_bl_fictive.dart) : accordée, prolongée toutes les 20 s, refusée
//    (message du serveur tel quel), course → lecture seule, libération en quittant le BL (détenteur seulement), un refus
//    n'enregistre aucun signal, route absente malgré l'annonce → règle 5.17, session précédente sur CE terminal ;
//    serveur sans l'annonce → exactement la règle 5.17 (aucune réservation, aucune libération) ;
//  - 409 BL_OCCUPE lu (champs du contrat, `nomAppareil` null) ;
//  - 87 : « part à N personnes », « aucun destinataire » (0), extrait du serveur ;
//  - 86 : formes envoyées inchangées (« contient » : %mot%mot, mode=contient, numéro sans séparateurs).
// Données fictives uniquement.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/messagerie/messagerie_modeles.dart';
import 'package:prestige_vente_app/reception/presence_bl.dart';
import 'package:prestige_vente_app/services/search_mode.dart';

import 'outils/faux_serveur_messagerie.dart';
import 'outils/presence_bl_fictive.dart';

void main() {
  late TablePresenceFictive table;
  late FauxPresenceApi moi;
  late FauxPresenceApi autre;

  setUp(() {
    table = TablePresenceFictive();
    moi = FauxPresenceApi(table);
    autre = FauxPresenceApi(table, utilisateurId: 'U-FICTIF-2', utilisateur: 'AGENT FICTIF DEUX');
  });

  GardePresenceBl garde(FauxPresenceApi api, String appareil, {bool reservation = true}) =>
      GardePresenceBl(blId: 'bl1', api: api, appareil: () async => appareil, horsLigne: () => false, reservation: () => reservation);

  group('88 — réservation annoncée', () {
    test('accordée : saisie possible, aucune lecture de présence ni nom d\'appareil ; prolongée par le signal', () async {
      final g = garde(moi, empreinteFictiveA);
      await g.ouvrir();
      expect(g.etat, EtatPresenceBl.libre);
      expect(g.modeReservation, isTrue);
      expect(g.detenteur, isTrue);
      expect(moi.reservations.single.appareil, empreinteFictiveA);
      expect(moi.signaux, isEmpty, reason: 'pas de POST …/presence dans ce mode');
      expect(moi.lectures, 0, reason: 'pas de GET …/presence dans ce mode');
      expect(table.detenteur('bl1'), 'u-fictif-1|$empreinteFictiveA');
      g.ligneEnCours = 'd2';
      table.avancer(const Duration(seconds: 20));
      g.premierPlan(false);
      g.premierPlan(true);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(moi.reservations.last.detailId, 'd2', reason: 'ligne en cours avec le signal');
      g.dispose();
    });

    test('refusée : message du serveur tel quel (nom de l\'appareil), aucun signal enregistré pour le refusé', () async {
      table.nomsAppareils[empreinteFictiveA] = 'Comptoir fictif 1';
      final a = garde(moi, empreinteFictiveA);
      await a.ouvrir();
      table.avancer(const Duration(minutes: 1, seconds: 30));
      final b = garde(autre, empreinteFictiveB);
      await b.ouvrir();
      expect(b.etat, EtatPresenceBl.refuse);
      expect(b.saisieBloquee, isTrue);
      expect(b.message, 'Ce BL est déjà ouvert par AGENT FICTIF UN sur l\'appareil Comptoir fictif 1 depuis 09:00.');
      expect(b.signalActif, isFalse, reason: 'un terminal refusé ne signale plus');
      expect(table.lire('bl1').map((e) => e['appareil']), [empreinteFictiveA], reason: 'un refus n\'enregistre aucun signal');
      expect(b.occupantSurCeTerminal, isFalse);
      b.dispose();
      expect(autre.liberations, isEmpty, reason: 'jamais détenteur : rien à libérer');
      a.dispose();
      expect(moi.liberations.single, (bl: 'bl1', appareil: empreinteFictiveA));
      expect(table.detenteur('bl1'), isNull);
      // Le BL libéré est accordé aussitôt à l'autre (pas d'attente de 120 s).
      final b2 = garde(autre, empreinteFictiveB);
      await b2.ouvrir();
      expect(b2.etat, EtatPresenceBl.libre);
      b2.dispose();
    });

    test('appareil sans nom : « un autre appareil » (message du serveur)', () async {
      await garde(moi, empreinteFictiveA).ouvrir();
      final b = garde(autre, empreinteFictiveB);
      await b.ouvrir();
      expect(b.message, 'Ce BL est déjà ouvert par AGENT FICTIF UN sur un autre appareil depuis 09:00.');
    });

    test('Réessayer après la libération : saisie possible', () async {
      final a = garde(moi, empreinteFictiveA);
      await a.ouvrir();
      final b = garde(autre, empreinteFictiveB);
      await b.ouvrir();
      expect(b.etat, EtatPresenceBl.refuse);
      a.dispose();
      await b.reessayer();
      expect(b.etat, EtatPresenceBl.libre);
      expect(b.detenteur, isTrue);
    });

    test('course : signal perdu plus de 120 s, un autre prend le BL → 409 au signal suivant, lecture seule', () async {
      final a = garde(moi, empreinteFictiveA);
      await a.ouvrir();
      a.premierPlan(false);
      table.avancer(const Duration(minutes: 3));
      final b = garde(autre, empreinteFictiveB);
      await b.ouvrir();
      expect(b.etat, EtatPresenceBl.libre);
      table.avancer(const Duration(seconds: 5));
      a.premierPlan(true);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(a.etat, EtatPresenceBl.lectureSeule);
      expect(a.courseASignaler, isTrue);
      expect(a.detenteur, isFalse);
      expect(a.message, 'Ce BL est déjà ouvert par AGENT FICTIF DEUX sur un autre appareil depuis 09:03.');
      a.dispose();
      expect(moi.liberations, isEmpty, reason: 'réservation perdue : rien à rendre');
      expect(table.detenteur('bl1'), 'u-fictif-2|$empreinteFictiveB');
    });

    test('ancien terminal (POST …/presence) présent depuis moins de 120 s : réservation refusée', () async {
      await autre.signaler('bl1', appareil: empreinteFictiveB);
      final a = garde(moi, empreinteFictiveA);
      await a.ouvrir();
      expect(a.etat, EtatPresenceBl.refuse);
    });

    test('écriture refusée (409) : lecture seule, avertissement une fois, plus de signal', () async {
      final a = garde(moi, empreinteFictiveA);
      await a.ouvrir();
      final r = ReponseReservation.occupeDe(409, table.ecritureRefusee('bl1', utilisateurId: 'U-AUTRE') ?? {});
      expect(r, isNotNull);
      a.refusEcriture(r!);
      expect(a.etat, EtatPresenceBl.lectureSeule);
      expect(a.courseASignaler, isTrue);
      expect(a.signalActif, isFalse);
      a.dispose();
    });

    test('session précédente d\'un autre utilisateur sur CE terminal : refus du serveur, explication en plus', () async {
      // Le serveur compte le couple utilisateur + appareil : le même terminal sous un autre compte est un autre
      // détenteur pendant 120 s (écart avec la règle 5.17 de l'application, signalé au serveur).
      final ancien = garde(autre, empreinteFictiveA);
      await ancien.ouvrir();
      final a = garde(moi, empreinteFictiveA);
      await a.ouvrir();
      expect(a.etat, EtatPresenceBl.refuse);
      expect(a.occupantSurCeTerminal, isTrue);
      expect(texteSessionPrecedentePresence, contains('2 minutes'));
      table.avancer(const Duration(seconds: 121));
      await a.reessayer();
      expect(a.etat, EtatPresenceBl.libre);
    });

    test('quitté pendant la demande : la réservation accordée est rendue aussitôt', () async {
      final api = _ReservationLente(table);
      final a = GardePresenceBl(blId: 'bl1', api: api, appareil: () async => empreinteFictiveA, horsLigne: () => false, reservation: () => true);
      final f = a.ouvrir();
      while (api.reservations.isEmpty) {
        await Future<void>.delayed(Duration.zero);
      }
      a.dispose();
      api.reponse.complete(const ReponseReservation(IssuePresence.ok));
      await f;
      expect(api.liberations.single, (bl: 'bl1', appareil: empreinteFictiveA));
    });

    test('route absente malgré l\'annonce (404 de route) : règle 5.17 pour ce BL', () async {
      final api = _RouteReservationAbsente(table);
      final a = GardePresenceBl(blId: 'bl1', api: api, appareil: () async => empreinteFictiveA, horsLigne: () => false, reservation: () => true);
      await a.ouvrir();
      expect(a.etat, EtatPresenceBl.libre);
      expect(a.modeReservation, isFalse);
      expect(api.reservations, hasLength(1));
      expect(api.signaux, hasLength(1));
      expect(api.lectures, 1);
      a.dispose();
      expect(api.liberations, isEmpty);
    });

    test('BL inconnu (404 BL_INCONNU), réseau, session : pointage non bloqué, avis discret', () async {
      for (final issue in [IssuePresence.blInconnu, IssuePresence.erreur, IssuePresence.session]) {
        final api = FauxPresenceApi(table)..force = issue;
        final a = GardePresenceBl(blId: 'bl1', api: api, appareil: () async => empreinteFictiveA, horsLigne: () => false, reservation: () => true);
        await a.ouvrir();
        expect(a.etat, EtatPresenceBl.indisponible, reason: '$issue');
        expect(a.saisieBloquee, isFalse);
        a.dispose();
        expect(api.liberations, isEmpty);
      }
    });
  });

  group('88 — serveur sans l\'annonce : règle 5.17 inchangée', () {
    test('mêmes appels qu\'en 5.21 : POST puis GET …/presence, aucune réservation, aucune libération', () async {
      final a = garde(moi, empreinteFictiveA, reservation: false);
      await a.ouvrir();
      expect(a.etat, EtatPresenceBl.libre);
      expect(moi.signaux, hasLength(1));
      expect(moi.lectures, 1);
      await autre.signaler('bl1', appareil: empreinteFictiveB);
      final b = garde(autre, empreinteFictiveB, reservation: false);
      await b.ouvrir();
      expect(b.etat, EtatPresenceBl.refuse);
      expect(b.message, 'Ce BL est déjà ouvert par AGENT FICTIF UN sur l\'appareil terminal …AA0A01 depuis 09:00.',
          reason: 'message de l\'application (5.17)');
      a.dispose();
      b.dispose();
      expect(moi.reservations, isEmpty);
      expect(autre.reservations, isEmpty);
      expect(moi.liberations, isEmpty);
      expect(autre.liberations, isEmpty);
    });

    test('ancienne session d\'un autre utilisateur sur ce même terminal : ne bloque pas (décision du pharmacien)', () async {
      await autre.signaler('bl1', appareil: empreinteFictiveA);
      final a = garde(moi, empreinteFictiveA, reservation: false);
      await a.ouvrir();
      expect(a.etat, EtatPresenceBl.libre);
      expect(a.occupantSurCeTerminal, isFalse);
    });

    test('appareil d\'écriture : aucun sans l\'annonce ou sans vérification branchée', () async {
      PresencePointageBl.reinitialiser();
      addTearDown(PresencePointageBl.reinitialiser);
      PresencePointageBl.appareil = () async => empreinteFictiveA;
      PresencePointageBl.reservation = () => true;
      expect(await PresencePointageBl.appareilEcriture(), isNull, reason: 'vérification non branchée (autres saveurs)');
      PresencePointageBl.api = () => moi;
      PresencePointageBl.reservation = () => false;
      expect(await PresencePointageBl.appareilEcriture(), isNull, reason: 'serveur sans l\'annonce : corps d\'avant');
      PresencePointageBl.reservation = () => true;
      expect(await PresencePointageBl.appareilEcriture(), empreinteFictiveA);
    });
  });

  group('88 — 409 BL_OCCUPE', () {
    test('champs du contrat ; nomAppareil null ; autre 409 ou autre code : pas un refus BL_OCCUPE', () {
      final r = ReponseReservation.occupeDe(409, {
        'success': false,
        'code': 'BL_OCCUPE',
        'utilisateurId': 'U-FICTIF-2',
        'utilisateur': 'Agent Fictif',
        'appareil': empreinteFictiveB,
        'nomAppareil': null,
        'depuis': '2026-12-22T09:05:59',
        'msg': 'Ce BL est déjà ouvert par Agent Fictif sur un autre appareil depuis 09:05.',
      })!;
      expect(r.issue, IssuePresence.occupe);
      expect(r.occupant!.utilisateur, 'Agent Fictif');
      expect(r.occupant!.appareil, empreinteFictiveB);
      expect(r.occupant!.depuis, DateTime(2026, 12, 22, 9, 5, 59));
      expect(r.nomAppareil, isNull);
      expect(r.message, 'Ce BL est déjà ouvert par Agent Fictif sur un autre appareil depuis 09:05.');
      expect(ReponseReservation.occupeDe(409, '{"success":false,"code":"BL_OCCUPE","appareil":"T-FICT01","nomAppareil":"Caisse"}')!.nomAppareil, 'Caisse');
      expect(ReponseReservation.occupeDe(409, {'success': false, 'code': 'AUTRE'}), isNull);
      expect(ReponseReservation.occupeDe(400, {'success': false, 'code': 'BL_OCCUPE'}), isNull);
      expect(ReponseReservation.occupeDe(409, '<html>409</html>'), isNull);
    });
  });

  group('87 — messagerie', () {
    test('« part à N personnes » ; 0 : « aucun destinataire » ; absent : « N membres » comme avant', () {
      expect(DestinataireMsg.depuis({'cle': 'g:G1', 'nom': 'Groupe Caisse', 'type': 'groupe', 'membres': 3, 'destinataires': 2}).detailGroupe, 'part à 2 personnes');
      expect(DestinataireMsg.depuis({'cle': 'g:G1', 'nom': 'Groupe Caisse', 'type': 'groupe', 'membres': 2, 'destinataires': 1}).detailGroupe, 'part à 1 personne');
      expect(DestinataireMsg.depuis({'cle': 'g:G1', 'nom': 'Groupe Caisse', 'type': 'groupe', 'membres': 1, 'destinataires': 0}).detailGroupe, 'aucun destinataire');
      expect(DestinataireMsg.depuis({'cle': 'g:G1', 'nom': 'Groupe Caisse', 'type': 'groupe', 'membres': 3}).detailGroupe, '3 membres');
    });

    test('extrait : 80 points de code puis « … » (faux serveur fidèle à MessagesInternes.extraitConversation) ; vide : rien', () {
      final long = '😀' * 81;
      expect(FauxServeurMessagerie.extraitConversation(long), '${'😀' * 80}…');
      expect(FauxServeurMessagerie.extraitConversation('a' * 80), 'a' * 80);
      expect(FauxServeurMessagerie.extraitConversation('ligne 1\nligne 2'), 'ligne 1\nligne 2', reason: 'retours à la ligne gardés');
      expect(ConversationMsg.depuis({'avec': 'U2', 'nom': 'Koffi', 'extrait': 'Bonjour'}).extrait, 'Bonjour');
      expect(ConversationMsg.depuis({'avec': 'U2', 'nom': 'Koffi', 'extrait': ''}).extrait, isNull);
      expect(ConversationMsg.depuis({'avec': 'U2', 'nom': 'Koffi'}).extrait, isNull);
    });

    test('horloge de la messagerie : « HH:mm » le jour même, « jj/mm HH:mm » sinon, quelle que soit l\'heure', () {
      for (final maintenant in [DateTime(2026, 12, 23, 0, 10), DateTime(2026, 12, 23, 23, 55), DateTime(2026, 12, 23, 14)]) {
        expect(heureAffichee('2026-12-23 00:05:00', maintenant: maintenant), '00:05');
        expect(heureAffichee('2026-12-22 23:40:00', maintenant: maintenant), '22/12 23:40');
      }
      horlogeMessagerie = () => DateTime(2026, 12, 23, 0, 10);
      addTearDown(() => horlogeMessagerie = DateTime.now);
      expect(heureAffichee('2026-12-22 23:40:00'), '22/12 23:40');
      expect(heureAffichee('2026-12-23 00:01:00'), '00:01');
    });
  });

  group('86 — recherche « contient » : formes envoyées inchangées', () {
    test('produits : %mot%mot ; clients : mode=contient, numéro sans séparateurs ; « commence par » inchangé', () {
      expect(serverQuery('doli 1000', SearchMode.contient), '%doli%1000');
      expect(serverQuery('1000 doli', SearchMode.contient), '%1000%doli');
      expect(serverQuery("L'OREAL", SearchMode.contient), "%L'OREAL");
      expect(serverQuery('doli 1000', SearchMode.commencePar), 'doli 1000');
      expect(parametresRechercheClient('%awa%kouassi'), {'query': '%awa%kouassi', 'mode': 'contient'});
      expect(parametresRechercheClient('%07%08%09%10'), {'query': '07080910', 'mode': 'contient'});
      expect(parametresRechercheClient('kouassi'), {'query': 'kouassi'});
    });
  });
}

/// Serveur qui annonce la réservation mais n'a pas la route (404 de route) : routes de présence 5.17 présentes.
class _RouteReservationAbsente extends FauxPresenceApi {
  _RouteReservationAbsente(super.table);
  @override
  Future<ReponseReservation> reserver(String blId, {required String appareil, String? detailId}) async {
    reservations.add((bl: blId, appareil: appareil, detailId: detailId));
    return const ReponseReservation(IssuePresence.routeAbsente);
  }
}

/// Réservation dont la réponse arrive quand le test le décide.
class _ReservationLente extends FauxPresenceApi {
  _ReservationLente(super.table);
  final reponse = Completer<ReponseReservation>();
  @override
  Future<ReponseReservation> reserver(String blId, {required String appareil, String? detailId}) {
    reservations.add((bl: blId, appareil: appareil, detailId: detailId));
    return reponse.future;
  }
}
