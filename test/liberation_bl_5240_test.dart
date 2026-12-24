// UNITAIRES — Prestige Mobile V3 5.24.0, demande 90 (le serveur libère, sur DELETE …/presence?appareil=…, la réservation
// de l'UTILISATEUR CONNECTÉ sur cet appareil) : libération du BL sous la bonne session au changement d'utilisateur.
//  - délai nommé [delaiLiberationChangementSession] (2 à 3 s) ;
//  - fermeture de session (déconnexion, connexion d'un autre compte) : signal arrêté, DELETE du détenteur attendu au plus
//    ce délai ; demande de réservation en vol attendue dans le même délai ; rien n'est renvoyé ensuite ;
//  - session absente (expiration, 409 sessionChangee, 401 reçu) : aucun DELETE ;
//  - l'écran fermé ensuite n'envoie plus rien ; garde : aucun DELETE si l'utilisateur de la session n'est plus celui qui
//    a obtenu la réservation ;
//  - terminal non détenteur, serveur sans réservation (règle 5.17) : aucun DELETE ; retour normal : comme en 5.23.
// Données fictives (client en mémoire, test/outils/presence_bl_fictive.dart).
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/reception/presence_bl.dart';

import 'outils/presence_bl_fictive.dart';

void main() {
  late TablePresenceFictive table;
  late FauxPresenceApi api;
  String? utilisateur;

  setUp(() {
    table = TablePresenceFictive();
    api = FauxPresenceApi(table);
    utilisateur = 'U-FICTIF-1';
    PresencePointageBl.reinitialiser();
  });
  tearDown(PresencePointageBl.reinitialiser);

  GardePresenceBl garde({bool reservation = true}) => GardePresenceBl(
        blId: 'bl1',
        api: api,
        appareil: () async => empreinteFictiveA,
        horsLigne: () => false,
        reservation: () => reservation,
        utilisateur: () => utilisateur,
      );

  test('délai nommé : entre 2 et 3 secondes', () {
    expect(delaiLiberationChangementSession, const Duration(milliseconds: 2500));
    expect(delaiLiberationChangementSession, greaterThanOrEqualTo(const Duration(seconds: 2)));
    expect(delaiLiberationChangementSession, lessThanOrEqualTo(const Duration(seconds: 3)));
  });

  test('détenteur : signal arrêté, DELETE attendu avant la fin, puis l\'écran fermé n\'envoie plus rien', () async {
    final g = garde();
    await g.ouvrir();
    expect(g.detenteur, isTrue);
    expect(g.signalActif, isTrue);
    await GardePresenceBl.libererAvantFermetureSession(sessionActive: true);
    expect(g.signalActif, isFalse, reason: 'minuteur des signaux arrêté à la fermeture de session');
    expect(api.liberations, hasLength(1));
    expect(api.delaisLiberation.single, lessThanOrEqualTo(delaiLiberationChangementSession));
    expect(table.detenteur('bl1'), isNull, reason: 'réservation rendue sous la session encore ouverte');
    expect(g.fermeeParSession, isTrue);
    utilisateur = 'U-FICTIF-2';
    g.dispose();
    expect(api.liberations, hasLength(1), reason: 'l\'écran fermé ensuite n\'envoie plus rien');
    expect(GardePresenceBl.ouvertes, 0);
  });

  test('DELETE lent : la fermeture continue au bout du délai ; rien n\'est renvoyé ensuite', () async {
    api.retenirLiberation = Completer<void>();
    final g = garde();
    await g.ouvrir();
    expect(g.detenteur, isTrue);
    const delai = Duration(milliseconds: 300);
    var fini = false;
    final chrono = Stopwatch()..start();
    final f = GardePresenceBl.libererAvantFermetureSession(sessionActive: true, delai: delai).then((_) => fini = true);
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(fini, isFalse, reason: 'réponse attendue jusqu\'au délai');
    await f;
    expect(chrono.elapsed, greaterThanOrEqualTo(delai - const Duration(milliseconds: 20)));
    expect(chrono.elapsed, lessThan(delai + const Duration(milliseconds: 500)), reason: 'délai dépassé : la session se ferme quand même');
    expect(api.delaisLiberation.single, lessThanOrEqualTo(delai));
    api.retenirLiberation!.complete();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    g.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(api.liberations, hasLength(1), reason: 'aucun renvoi, ni par la garde ni par l\'écran');
    expect(api.reservations, hasLength(1), reason: 'plus aucun signal');
  });

  test('session absente : aucun DELETE (fermerSansLiberer, ou sessionActive faux)', () async {
    final g = garde();
    await g.ouvrir();
    GardePresenceBl.fermerSansLiberer();
    await Future<void>.delayed(Duration.zero);
    expect(g.signalActif, isFalse);
    g.dispose();
    expect(api.liberations, isEmpty);
    expect(g.liberationsEcartees, 1);
    expect(table.detenteur('bl1'), isNotNull, reason: 'la réservation expire seule (120 s)');

    final h = garde();
    await h.ouvrir();
    await GardePresenceBl.libererAvantFermetureSession(sessionActive: false);
    h.dispose();
    expect(api.liberations, isEmpty);
  });

  test('401 reçu par la garde (session perdue) : aucun DELETE à la fermeture de session', () async {
    final g = garde();
    await g.ouvrir();
    api.force = IssuePresence.session;
    g.premierPlan(false);
    g.premierPlan(true);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    await GardePresenceBl.libererAvantFermetureSession(sessionActive: true);
    g.dispose();
    expect(api.liberations, isEmpty);
  });

  test('terminal non détenteur (409 BL_OCCUPE) : aucun DELETE', () async {
    table.reserver('bl1', utilisateurId: 'U-FICTIF-2', utilisateur: 'AGENT FICTIF DEUX', appareil: empreinteFictiveB);
    final g = garde();
    await g.ouvrir();
    expect(g.etat, EtatPresenceBl.refuse);
    await GardePresenceBl.libererAvantFermetureSession(sessionActive: true);
    g.dispose();
    expect(api.liberations, isEmpty);
  });

  test('réservation en vol à la fermeture : attendue dans le délai, puis rendue', () async {
    final lente = _ReservationRetenue(table);
    api = lente;
    final g = garde();
    // Première réservation (ouverture) partie, réponse pas encore reçue au moment de la déconnexion.
    unawaited(g.ouvrir());
    while (lente.reservations.isEmpty) {
      await Future<void>.delayed(Duration.zero);
    }
    final f = GardePresenceBl.libererAvantFermetureSession(sessionActive: true);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    lente.porte.complete();
    await f;
    expect(api.reservations, hasLength(1));
    expect(api.liberations, hasLength(1));
    expect(table.detenteur('bl1'), isNull);
    g.dispose();
    expect(api.liberations, hasLength(1));
  });

  test('garde : utilisateur de la session différent de celui qui a réservé → aucun DELETE (retour, réponse tardive)', () async {
    final g = garde();
    await g.ouvrir();
    utilisateur = 'U-FICTIF-2';
    g.dispose();
    expect(api.liberations, isEmpty);
    expect(g.liberationsEcartees, 1);

    utilisateur = 'U-FICTIF-1';
    final h = garde();
    await h.ouvrir();
    utilisateur = null;
    await GardePresenceBl.libererAvantFermetureSession(sessionActive: true);
    expect(api.liberations, isEmpty, reason: 'session déjà vidée : rien sous une autre session');
    h.dispose();
  });

  test('retour normal (écran fermé) : DELETE comme en 5.23', () async {
    final g = garde();
    await g.ouvrir();
    g.dispose();
    expect(api.liberations, hasLength(1));
    expect(api.delaisLiberation, isEmpty, reason: 'libération de la 5.22 (sans délai de fermeture de session)');
    expect(table.detenteur('bl1'), isNull);
  });

  test('serveur sans réservation (règle 5.17) : aucun DELETE ; seul le signal s\'arrête plus tôt', () async {
    final g = garde(reservation: false);
    await g.ouvrir();
    expect(g.etat, EtatPresenceBl.libre);
    final signaux = api.signaux.length;
    await GardePresenceBl.libererAvantFermetureSession(sessionActive: true);
    expect(g.signalActif, isFalse);
    g.premierPlan(false);
    g.premierPlan(true);
    await Future<void>.delayed(Duration.zero);
    g.dispose();
    expect(api.liberations, isEmpty);
    expect(api.signaux.length, signaux, reason: 'plus aucun signal après la fermeture de session');
  });
}

/// Réservation dont la réponse est retenue jusqu'à [porte].
class _ReservationRetenue extends FauxPresenceApi {
  _ReservationRetenue(super.table);
  final Completer<void> porte = Completer<void>();

  @override
  Future<ReponseReservation> reserver(String blId, {required String appareil, String? detailId}) async {
    final r = super.reserver(blId, appareil: appareil, detailId: detailId);
    await porte.future;
    return r;
  }
}
