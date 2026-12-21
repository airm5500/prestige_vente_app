// UNITAIRES — Prestige Mobile V3 5.17.0 : un même BL n'est pas pointé sur deux terminaux (lib/reception/presence_bl.dart).
//  - règle : un AUTRE appareil plus ancien (depuis antérieur ; égalité : utilisateurId + appareil) refuse l'ouverture ;
//    le même utilisateur sur un autre terminal compte ; une ancienne session de MON appareil ne compte pas ;
//  - lecture de `depuis` (ISO, « AAAA-MM-JJ HH:MM:SS », millisecondes) et du message « Ce BL est déjà ouvert par X sur
//    l'appareil Y depuis HH:MM. » (empreinte jamais affichée entière) ;
//  - garde : refus, Réessayer, signal toutes les 20 s avec la ligne en cours, arrière-plan / retour, course → lecture
//    seule, hors ligne / route absente / BL inconnu / réseau → avis, pas de blocage ; session absente : plus de signal.
// Faux serveur en mémoire (table t_reception_session imitée), données fictives.
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/reception/presence_bl.dart';

import 'outils/presence_bl_fictive.dart';

PresenceTerminal _p(String u, String a, DateTime? d, {String nom = 'AGENT FICTIF'}) =>
    PresenceTerminal(utilisateurId: u, utilisateur: nom, appareil: a, depuis: d);

final _t0 = DateTime(2026, 12, 21, 9, 0, 0);

void main() {
  group('règle de l\'occupant', () {
    test('personne d\'autre : null ; moi seul : null', () {
      expect(occupantPlusAncien(const [], appareil: 'A'), isNull);
      expect(occupantPlusAncien([_p('U1', 'A', _t0)], appareil: 'A'), isNull);
    });

    test('autre appareil plus ancien : il tient le BL ; plus récent : c\'est moi', () {
      final autre = _p('U2', 'B', _t0);
      expect(occupantPlusAncien([_p('U1', 'A', _t0.add(const Duration(seconds: 5))), autre], appareil: 'A'), autre);
      expect(occupantPlusAncien([_p('U1', 'A', _t0), _p('U2', 'B', _t0.add(const Duration(seconds: 1)))], appareil: 'A'), isNull);
    });

    test('le même utilisateur sur un autre terminal compte', () {
      final autre = _p('U1', 'B', _t0);
      expect(occupantPlusAncien([_p('U1', 'A', _t0.add(const Duration(minutes: 1))), autre], appareil: 'A'), autre);
    });

    test('égalité de depuis : départage déterministe par utilisateurId + appareil, même verdict des deux côtés', () {
      final a = _p('U1', 'A', _t0), b = _p('U2', 'B', _t0);
      final vuDeA = occupantPlusAncien([a, b], appareil: 'A');
      final vuDeB = occupantPlusAncien([b, a], appareil: 'B');
      expect(vuDeA, isNull, reason: '« U1|A » < « U2|B » : A garde le BL');
      expect(vuDeB, a, reason: 'B est refusé, avec A pour occupant');
    });

    test('ancienne session de MON appareil (autre utilisateur) : ne compte pas', () {
      expect(occupantPlusAncien([_p('U9', 'A', _t0), _p('U1', 'A', _t0.add(const Duration(seconds: 30)))], appareil: 'A'), isNull);
    });

    test('mon signal absent de la liste : tout autre terminal présent est plus ancien', () {
      final autre = _p('U2', 'B', _t0.add(const Duration(hours: 1)));
      expect(occupantPlusAncien([autre], appareil: 'A'), autre);
    });

    test('plusieurs autres : le plus ancien est nommé', () {
      final b = _p('U2', 'B', _t0.add(const Duration(seconds: 2))), c = _p('U3', 'C', _t0.add(const Duration(seconds: 1)));
      expect(occupantPlusAncien([_p('U1', 'A', _t0.add(const Duration(seconds: 9))), b, c], appareil: 'A'), c);
    });
  });

  group('lecture et message', () {
    test('depuis : ISO, avec espace, millisecondes, nombre en texte ; illisible : null', () {
      expect(lireDepuisPresence('2026-12-21T09:15:30'), DateTime(2026, 12, 21, 9, 15, 30));
      expect(lireDepuisPresence('2026-12-21 09:15:30'), DateTime(2026, 12, 21, 9, 15, 30));
      final ms = DateTime(2026, 12, 21, 9, 15).millisecondsSinceEpoch;
      expect(lireDepuisPresence(ms), DateTime(2026, 12, 21, 9, 15));
      expect(lireDepuisPresence('$ms'), DateTime(2026, 12, 21, 9, 15));
      expect(lireDepuisPresence('hier'), isNull);
      expect(lireDepuisPresence(null), isNull);
    });

    test('entrée sans appareil ignorée ; champs nuls lus comme vides', () {
      expect(PresenceTerminal.lire({'utilisateurId': 'U1'}), isNull);
      final p = PresenceTerminal.lire(
          {'utilisateurId': 'U1', 'utilisateur': null, 'appareil': 'T-ABC123', 'detailId': null, 'depuis': '2026-12-21 09:00:00'})!;
      expect(p.utilisateur, '');
      expect(p.detailId, '');
      expect(p.depuis, _t0);
    });

    test('message : nom, appareil (nom connu, T-XXXXXX, sinon 6 derniers caractères), heure HH:MM', () {
      final o = _p('U2', empreinteFictiveB, DateTime(2026, 12, 21, 8, 5), nom: 'AGENT FICTIF DEUX');
      expect(messageBlOccupe(o, nomAppareil: 'Caisse fictive 2'),
          'Ce BL est déjà ouvert par AGENT FICTIF DEUX sur l\'appareil Caisse fictive 2 depuis 08:05.');
      final m = messageBlOccupe(o);
      expect(m, 'Ce BL est déjà ouvert par AGENT FICTIF DEUX sur l\'appareil terminal …BB0B02 depuis 08:05.');
      expect(m, isNot(contains(empreinteFictiveB)), reason: 'empreinte jamais affichée entière');
      expect(libelleAppareilPresence('T-K7P2QZ'), 'T-K7P2QZ');
      expect(messageBlOccupe(const PresenceTerminal(utilisateurId: 'U2', appareil: 'T-K7P2QZ')),
          'Ce BL est déjà ouvert par un autre utilisateur sur l\'appareil T-K7P2QZ.');
    });
  });

  group('garde d\'un BL ouvert', () {
    late TablePresenceFictive table;
    late FauxPresenceApi moi, autre;
    setUp(() {
      table = TablePresenceFictive(debut: _t0);
      moi = FauxPresenceApi(table);
      autre = FauxPresenceApi(table, utilisateurId: 'U-FICTIF-2', utilisateur: 'AGENT FICTIF DEUX');
    });

    GardePresenceBl garde(FauxPresenceApi api, String appareil, {bool Function()? horsLigne}) => GardePresenceBl(
        blId: 'bl1',
        api: api,
        appareil: () async => appareil,
        intervalle: const Duration(seconds: 20),
        horsLigne: horsLigne ?? () => false);

    testWidgets('personne : libre, signal puis lecture, signal toutes les 20 s avec la ligne en cours', (t) async {
      final g = garde(moi, empreinteFictiveA);
      expect(g.etat, EtatPresenceBl.verification);
      expect(g.saisieBloquee, isTrue, reason: 'pas de saisie avant la réponse');
      g.ouvrir();
      await t.pump();
      expect(g.etat, EtatPresenceBl.libre);
      expect(g.saisieBloquee, isFalse);
      expect(moi.signaux.single.appareil, empreinteFictiveA);
      expect(moi.lectures, 1);
      g.ligneEnCours = 'd2';
      await t.pump(const Duration(seconds: 19));
      expect(moi.signaux, hasLength(1));
      await t.pump(const Duration(seconds: 1));
      expect(moi.signaux, hasLength(2));
      expect(moi.signaux.last.detailId, 'd2');
      await t.pump(const Duration(seconds: 40));
      expect(moi.signaux, hasLength(4));
      g.dispose();
      await t.pump(const Duration(minutes: 2));
      expect(moi.signaux, hasLength(4), reason: 'plus rien après la fermeture');
    });

    testWidgets('un autre terminal tient le BL : refus, message, aucun signal périodique ; Réessayer après son départ : libre', (t) async {
      final b = garde(autre, empreinteFictiveB)..ouvrir();
      await t.pump();
      expect(b.etat, EtatPresenceBl.libre);
      b.dispose(); // B quitte… mais son signal vit encore 120 s
      table.avancer(const Duration(seconds: 10));
      moi.noms[empreinteFictiveB] = 'Caisse fictive 2';
      final a = garde(moi, empreinteFictiveA)..ouvrir();
      await t.pump();
      expect(a.etat, EtatPresenceBl.refuse);
      expect(a.saisieBloquee, isTrue);
      expect(a.message, 'Ce BL est déjà ouvert par AGENT FICTIF DEUX sur l\'appareil Caisse fictive 2 depuis 09:00.');
      expect(a.signalActif, isFalse);
      await t.pump(const Duration(minutes: 1));
      expect(moi.signaux, hasLength(1), reason: 'refusé : pas de signal périodique');
      a.reessayer();
      await t.pump();
      expect(a.etat, EtatPresenceBl.refuse, reason: 'B encore vivant');
      table.avancer(const Duration(seconds: 121));
      a.reessayer();
      await t.pump();
      expect(a.etat, EtatPresenceBl.libre);
      expect(a.signalActif, isTrue);
      a.dispose();
    });

    testWidgets('arrière-plan : signal suspendu ; retour : revérification, autre terminal plus ancien → lecture seule (course)', (t) async {
      final a = garde(moi, empreinteFictiveA)..ouvrir();
      await t.pump();
      expect(a.etat, EtatPresenceBl.libre);
      a.premierPlan(false);
      expect(a.signalActif, isFalse);
      await t.pump(const Duration(minutes: 3));
      table.avancer(const Duration(minutes: 3));
      expect(moi.signaux, hasLength(1), reason: 'rien en arrière-plan');
      // Pendant ce temps (mon signal a expiré), B ouvre le BL : il devient le plus ancien.
      final b = garde(autre, empreinteFictiveB)..ouvrir();
      await t.pump();
      expect(b.etat, EtatPresenceBl.libre);
      table.avancer(const Duration(seconds: 5));
      a.premierPlan(true);
      await t.pump();
      expect(moi.signaux, hasLength(2), reason: 'revérification au retour');
      expect(a.etat, EtatPresenceBl.lectureSeule);
      expect(a.courseASignaler, isTrue);
      expect(a.saisieBloquee, isTrue);
      expect(a.message, startsWith('Ce BL est déjà ouvert par AGENT FICTIF DEUX'));
      // B, lui, garde la main.
      await t.pump(const Duration(seconds: 20));
      expect(b.etat, EtatPresenceBl.libre);
      a.dispose();
      b.dispose();
    });

    testWidgets('course pendant le signal périodique (signal perdu puis retrouvé) : lecture seule', (t) async {
      final a = garde(moi, empreinteFictiveA)..ouvrir();
      await t.pump();
      moi.force = IssuePresence.erreur; // réseau coupé
      await t.pump(const Duration(seconds: 20));
      expect(a.etat, EtatPresenceBl.indisponible);
      expect(a.saisieBloquee, isFalse, reason: 'réseau coupé : pointage non bloqué');
      table.avancer(const Duration(minutes: 3));
      final b = garde(autre, empreinteFictiveB)..ouvrir();
      await t.pump();
      table.avancer(const Duration(seconds: 20));
      moi.force = null;
      await t.pump(const Duration(seconds: 20));
      expect(a.etat, EtatPresenceBl.lectureSeule);
      expect(a.signalActif, isFalse);
      a.dispose();
      b.dispose();
    });

    testWidgets('égalité de depuis : un seul des deux terminaux est refusé', (t) async {
      final a = garde(moi, empreinteFictiveA), b = garde(autre, empreinteFictiveB);
      // Les deux signaux arrivent au même instant, avant les deux lectures.
      a.ouvrir();
      b.ouvrir();
      await t.pump();
      expect({a.etat, b.etat}, {EtatPresenceBl.libre, EtatPresenceBl.refuse});
      a.dispose();
      b.dispose();
    });

    testWidgets('vérification impossible : hors ligne (aucune requête), route absente (plus de requête), BL inconnu, réseau', (t) async {
      final h = garde(moi, empreinteFictiveA, horsLigne: () => true)..ouvrir();
      await t.pump();
      expect(h.etat, EtatPresenceBl.indisponible);
      expect(h.saisieBloquee, isFalse);
      expect(moi.signaux, isEmpty);
      h.dispose();

      moi.force = IssuePresence.routeAbsente;
      final r = garde(moi, empreinteFictiveA)..ouvrir();
      await t.pump();
      expect(r.etat, EtatPresenceBl.indisponible);
      expect(r.signalActif, isFalse);
      await t.pump(const Duration(minutes: 2));
      expect(moi.signaux, hasLength(1), reason: 'serveur sans les routes : plus demandé');
      r.dispose();

      moi.force = null;
      final inconnu = GardePresenceBl(blId: 'bl-inconnu', api: moi, appareil: () async => empreinteFictiveA, horsLigne: () => false)
        ..ouvrir();
      await t.pump();
      expect(inconnu.etat, EtatPresenceBl.indisponible);
      inconnu.dispose();

      final sansId = GardePresenceBl(blId: 'bl1', api: moi, appareil: () async => null, horsLigne: () => false)..ouvrir();
      await t.pump();
      expect(sansId.etat, EtatPresenceBl.indisponible, reason: 'identifiant d\'appareil inconnu');
      sansId.dispose();
    });

    testWidgets('session absente (401) : pas de blocage, plus de signal (traitement de session existant)', (t) async {
      moi.force = IssuePresence.session;
      final g = garde(moi, empreinteFictiveA)..ouvrir();
      await t.pump();
      expect(g.saisieBloquee, isFalse);
      expect(g.signalActif, isFalse);
      g.dispose();
    });
  });
}
