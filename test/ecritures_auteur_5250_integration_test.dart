// INTÉGRATION (vrai client HTTP de la session, vrai AuthProvider, faux serveur Prestige) — Prestige Mobile V3 5.25.0 :
// une écriture saisie par un utilisateur ne part jamais sous la session d'un autre utilisateur ; rien n'est perdu.
//  1. quantité en cours à la fermeture de l'écran du BL (envoyée avec l'auteur de l'écran) après la connexion de Marie
//     ou un 409 sessionChangee : rien ne part, gardée « non enregistrée » de Paul ; Paul revient : elle part ;
//  2. quantités « non enregistrées » de Paul : « Réessayer » de Marie n'envoie rien (elles restent, « autre
//     utilisateur ») ; Paul revient : « Réessayer » les envoie sous SA session ;
//  3. explication en attente de Paul : rien ne part à l'ouverture du BL par Marie ; Paul revient : envoyée ; explication
//     sans auteur (5.24 ou avant) : jamais envoyée automatiquement, envoyée après confirmation (adopter) ;
//  4. intercepteur de session : écriture de Paul refusée en 401 après la connexion de Marie : PAS de rejeu sous Marie
//     (l'appel échoue, la quantité reste à Paul) ; même utilisateur reconnecté : rejouée comme avant ;
//  et rien dans le journal (ni nom, ni identifiant de compte, ni quantité, ni commentaire).
// Données fictives.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/api/models/bon_livraison.dart';
import 'package:prestige_vente_app/api/session_expiree.dart';
import 'package:prestige_vente_app/api/utilisateur_session.dart';
import 'package:prestige_vente_app/providers/auth_provider.dart';
import 'package:prestige_vente_app/providers/bl_control_provider.dart';
import 'package:prestige_vente_app/reception/controle_bl_serveur.dart';
import 'package:prestige_vente_app/reception/explications_ecarts.dart';
import 'package:prestige_vente_app/reception/presence_bl.dart';
import 'package:prestige_vente_app/services/identifiants_securises.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'outils/explications_v2_fictives.dart';
import 'outils/faux_serveur_prestige.dart';

/// Paul et Marie : deux comptes fictifs du même appareil.
const _paul = DonneesFictives.login;
const _mdpPaul = DonneesFictives.motDePasse;
const _marie = DonneesFictives.admin;
const _mdpMarie = DonneesFictives.motDePasseAdmin;

const _cheminQuantite = '/commande/bon/items/checked-quantities';

BonLivraison _bl() => BonLivraison(
    id: 'bl1', ref: 'BL-FICTIF-1', grossiste: 'GROSSISTE FICTIF', date: '24/12/2026', nbreLignes: 3, montantTotal: 1000, statutTraitement: 'EN_COURS', strStatut: '');

void main() {
  late FauxServeurPrestige srv;
  late ApiService api;
  late AuthProvider auth;
  late BlControlProvider bl;
  late List<String> console;
  late DebugPrintCallback avant;
  late Future<void> Function(ApiService, String) droitsAvant;
  late Future<void> Function() nomAvant;

  /// Écriture des quantités : en panne (500) ou acceptée.
  var quantitesEnPanne = false;

  setUp(() => avecVraiHttp(() async {
        SharedPreferences.setMockInitialValues({});
        FlutterSecureStorage.setMockInitialValues({});
        IdentifiantsSecurises.instance = IdentifiantsSecurises();
        SessionExpiree.instance = SessionExpiree();
        await DioClient.cookieJar.deleteAll();
        srv = FauxServeurPrestige();
        await srv.demarrer();
        api = ApiService(baseUrl: srv.base);
        droitsAvant = AuthProvider.lireDroitsVente;
        nomAvant = AuthProvider.synchroniserNomAppareil;
        AuthProvider.lireDroitsVente = (_, __) async {};
        AuthProvider.synchroniserNomAppareil = () async {};
        auth = AuthProvider(api);
        // Branchement de l'application (lib/connexion/session_expiree_app.dart), sans navigateur.
        SessionExpiree.instance = SessionExpiree()
          ..connecte = (() => auth.status == AuthStatus.Authenticated)
          ..reconnecter = (() async => false)
          ..versConnexion = ((_) => auth.sessionExpiree());
        PresencePointageBl.reinitialiser();
        ControleBlServeur.instance.oublier();
        quantitesEnPanne = false;
        srv.routes['POST $_cheminQuantite'] =
            (_) => quantitesEnPanne ? FauxServeurPrestige.erreurServeur() : const ReponseLocale({'success': true});
        srv.routes['GET /commande/bon/items'] = (_) => const ReponseLocale({'data': [], 'total': 0});
        bl = BlControlProvider(api);
        console = [];
        avant = debugPrint;
        debugPrint = (String? m, {int? wrapWidth}) => console.add(m ?? '');
      }));
  tearDown(() => avecVraiHttp(() async {
        debugPrint = avant;
        AuthProvider.lireDroitsVente = droitsAvant;
        AuthProvider.synchroniserNomAppareil = nomAvant;
        PresencePointageBl.reinitialiser();
        ControleBlServeur.instance.oublier();
        ExplicationsEcarts.reinitialiser();
        SessionExpiree.instance = SessionExpiree();
        UtilisateurSession.id = null;
        await srv.arreter();
        await DioClient.cookieJar.deleteAll();
      }));

  List<RequeteRecue> quantites() => [for (final r in srv.recues) if (r.methode == 'POST' && r.chemin.endsWith(_cheminQuantite)) r];

  void rienDansLeJournal() {
    for (final l in console) {
      for (final m in [_paul, _marie, 'U-$_paul', 'U-$_marie', 'COMMENTAIRE FICTIF', '"checkedQuantity"']) {
        expect(l, isNot(contains(m)), reason: 'journal : $l');
      }
    }
  }

  group('quantités du pointage BL', () {
    test('« non enregistrée » de Paul : Marie touche « Réessayer » : rien ne part ; Paul revient : envoyée sous SA session', () => avecVraiHttp(() async {
          expect(await auth.login(_paul, _mdpPaul), isTrue);
          await bl.selectBonLivraison(_bl());
          quantitesEnPanne = true;
          expect(await bl.updateCheckedQuantity('d1', 7), isFalse);
          expect(bl.unsyncedCount, 1);
          expect(quantites(), hasLength(1));
          quantitesEnPanne = false;

          expect(await auth.login(_marie, _mdpMarie), isTrue);
          final sessionMarie = srv.derniereSession;
          expect(bl.unsyncedCount, 0, reason: 'aucune quantité de Marie à renvoyer');
          expect(bl.unsyncedAutresCount, 1);
          expect(bl.isUnsynced('d1'), isTrue);
          expect(bl.isUnsyncedAutre('d1'), isTrue);
          expect(await bl.retryUnsyncedQuantities(), 0);
          expect(quantites(), hasLength(1), reason: 'rien ne part sous la session de Marie');
          expect(quantites().where((r) => r.jsessionid == sessionMarie), isEmpty);
          expect(bl.unsyncedQuantities, {'d1': 7}, reason: 'rien n\'est perdu');

          expect(await auth.login(_paul, _mdpPaul), isTrue);
          final sessionPaul = srv.derniereSession;
          expect(bl.unsyncedCount, 1);
          expect(bl.isUnsyncedAutre('d1'), isFalse);
          expect(await bl.retryUnsyncedQuantities(), 0);
          final q = quantites().last;
          expect(quantites(), hasLength(2));
          expect(q.jsessionid, sessionPaul);
          expect(q.utilisateur, 'U-$_paul');
          expect(jsonDecode(q.corps), {'id': 'd1', 'checked': true, 'checkedQuantity': 7}, reason: 'corps inchangé');
          expect(bl.unsyncedQuantities, isEmpty);
          rienDansLeJournal();
        }));

    test('quantité en cours à la fermeture de l\'écran après la connexion de Marie : rien ne part ; Paul revient : envoyée', () => avecVraiHttp(() async {
          expect(await auth.login(_paul, _mdpPaul), isTrue);
          final auteurEcran = UtilisateurSession.id; // comme BlDetailScreen.initState
          await bl.selectBonLivraison(_bl());
          expect(await auth.login(_marie, _mdpMarie), isTrue);
          // L'écran de Paul se ferme (pile vidée) : quantité en cours envoyée avec l'auteur de l'écran.
          expect(await bl.updateCheckedQuantity('d2', 4, auteur: auteurEcran), isFalse);
          expect(quantites(), isEmpty, reason: 'jamais sous la session de Marie');
          expect(bl.isUnsyncedAutre('d2'), isTrue);
          expect(await auth.login(_paul, _mdpPaul), isTrue);
          expect(await bl.retryUnsyncedQuantities(), 0);
          expect(quantites().single.jsessionid, srv.derniereSession);
          expect(quantites().single.utilisateur, 'U-$_paul');
          rienDansLeJournal();
        }));

    test('409 sessionChangee puis fermeture de l\'écran : la quantité en cours de Paul n\'est pas écrite au nom de Marie', () => avecVraiHttp(() async {
          expect(await auth.login(_paul, _mdpPaul), isTrue);
          final auteurEcran = UtilisateurSession.id;
          await bl.selectBonLivraison(_bl());
          srv.basculerSession(_marie);
          await auth.relireSessionChangee();
          expect(UtilisateurSession.id, 'U-$_marie');
          expect(await bl.updateCheckedQuantity('d1', 3, auteur: auteurEcran), isFalse);
          expect(quantites(), isEmpty, reason: 'en 5.24, elle partait sous la session (et l\'en-tête) de Marie');
          expect(bl.unsyncedQuantities, {'d1': 3});
          expect(bl.isUnsyncedAutre('d1'), isTrue);
          rienDansLeJournal();
        }));

    test('session de Paul fermée (déconnexion) avant la fermeture de l\'écran : gardée, rien n\'est envoyé', () => avecVraiHttp(() async {
          expect(await auth.login(_paul, _mdpPaul), isTrue);
          final auteurEcran = UtilisateurSession.id;
          await bl.selectBonLivraison(_bl());
          await auth.logout();
          expect(await bl.updateCheckedQuantity('d1', 2, auteur: auteurEcran), isFalse);
          expect(quantites(), isEmpty);
          expect(bl.unsyncedQuantities, {'d1': 2});
        }));

    test('même utilisateur : quantité en cours envoyée à la fermeture comme en 5.24', () => avecVraiHttp(() async {
          expect(await auth.login(_paul, _mdpPaul), isTrue);
          final auteurEcran = UtilisateurSession.id;
          await bl.selectBonLivraison(_bl());
          expect(await bl.updateCheckedQuantity('d1', 6, auteur: auteurEcran), isTrue);
          expect(quantites().single.utilisateur, 'U-$_paul');
          expect(bl.unsyncedQuantities, isEmpty);
        }));
  });

  group('explications d\'écart en attente', () {
    late ServeurExplicationsV2 v2;
    late CoffreExplicationsMemoire coffre;
    late ExplicationsEcarts ex;
    const ctx = (serveur: 'http://serveur-fictif', officine: 'OFF-FICTIVE');

    setUp(() {
      v2 = ServeurExplicationsV2();
      v2.installer(srv);
      coffre = CoffreExplicationsMemoire();
      ex = ExplicationsEcarts(
          coffre: coffre, capacite: () => true, horsLigne: () => false, appareil: () async => 'empreinte-fictive-1')
        ..api = () => DioExplicationsEcartsApi(() => api.dio);
    });

    List<RequeteRecue> puts() => [for (final r in srv.recues) if (r.methode == 'PUT' && r.chemin.contains('/explications/')) r];

    ExplicationEcart saisie(String d) =>
        ExplicationEcart(detailId: d, motif: MotifEcart.autre, commentaire: 'COMMENTAIRE FICTIF', le: DateTime(2026, 12, 24));

    test('Paul saisit (serveur en panne : en attente) ; Marie ouvre le BL : rien ne part ; Paul revient : envoyée', () => avecVraiHttp(() async {
          expect(await auth.login(_paul, _mdpPaul), isTrue);
          v2.echecs = 1;
          final r = await ex.enregistrer(ctx, 'bl1', saisie('d1'));
          expect(r.issue, IssueEnregistrement.enAttente);
          expect(puts(), hasLength(1));

          expect(await auth.login(_marie, _mdpMarie), isTrue);
          final sessionMarie = srv.derniereSession;
          final vues = await ex.charger(ctx, 'bl1');
          expect(puts(), hasLength(1), reason: 'rien ne part sous la session de Marie');
          expect(puts().where((p) => p.jsessionid == sessionMarie), isEmpty);
          expect(ex.blocage(vues['d1']!), BlocageExplication.autreUtilisateur);
          expect(BlocageExplication.autreUtilisateur.texte, 'Saisie par un autre utilisateur : non envoyée');
          expect(await ex.envoyerEnAttente(ctx, 'bl1'), 1, reason: 'gardée');
          expect(puts(), hasLength(1));
          expect(await ex.adopter(ctx, 'bl1', 'd1'), isFalse, reason: 'jamais l\'entrée d\'un autre utilisateur');

          expect(await auth.login(_paul, _mdpPaul), isTrue);
          final sessionPaul = srv.derniereSession;
          final apres = await ex.charger(ctx, 'bl1');
          expect(puts(), hasLength(2));
          expect(puts().last.jsessionid, sessionPaul);
          expect(puts().last.utilisateur, 'U-$_paul');
          expect(jsonDecode(puts().last.corps), {'motif': 'AUTRE', 'commentaire': 'COMMENTAIRE FICTIF', 'appareil': 'empreinte-fictive-1'},
              reason: 'corps inchangé : aucun identifiant de plus');
          expect(apres['d1']!.locale, isFalse, reason: 'lue sur le serveur : plus en attente');
          expect(coffre.entrees, isEmpty);
          rienDansLeJournal();
        }));

    test('explication sans auteur (5.24 ou avant) : jamais envoyée automatiquement ; envoyée après confirmation', () => avecVraiHttp(() async {
          // Entrée en attente écrite par la 5.24 (aucun auteur local).
          final ancienne = saisie('d2').copie(aEnvoyer: true, clientRef: 'BLE-00000000-0000-4000-8000-000000000001');
          await coffre.ecrire(
              cleExplication(ctx.serveur, ctx.officine, 'bl1', 'd2'),
              jsonEncode({
                'serveur': ctx.serveur,
                'officine': ctx.officine,
                'bl': 'bl1',
                'ecrit': DateTime.now().toUtc().toIso8601String(),
                'explication': ancienne.versJson(),
              }));
          expect(ancienne.versJson().containsKey('saisiPar'), isFalse);
          expect(await auth.login(_paul, _mdpPaul), isTrue);
          final vues = await ex.charger(ctx, 'bl1');
          expect(puts(), isEmpty, reason: 'en 5.24, elle partait au nom de l\'utilisateur connecté');
          expect(ex.blocage(vues['d2']!), BlocageExplication.auteurInconnu);
          expect(BlocageExplication.auteurInconnu.texte, 'Auteur inconnu : non envoyée');
          expect(coffre.entrees, hasLength(1), reason: 'rien n\'est effacé');
          // Marie se connecte : toujours rien.
          expect(await auth.login(_marie, _mdpMarie), isTrue);
          await ex.charger(ctx, 'bl1');
          expect(puts(), isEmpty);
          // Confirmation « Envoyer sous votre nom ? » par Marie : envoyée sous SA session, avec la même clé.
          expect(await ex.adopter(ctx, 'bl1', 'd2'), isTrue);
          await ex.charger(ctx, 'bl1');
          expect(puts().single.jsessionid, srv.derniereSession);
          expect(puts().single.utilisateur, 'U-$_marie');
          expect(puts().single.clientRef, 'BLE-00000000-0000-4000-8000-000000000001');
          expect(coffre.entrees, isEmpty);
          rienDansLeJournal();
        }));
  });

  group('intercepteur de session', () {
    /// La première écriture des quantités est retenue jusqu'à [libre], puis refusée en 401 (session absente).
    Completer<void> retenir() {
      final libre = Completer<void>();
      var premiere = true;
      srv.filtreAvantSession = (r) async {
        if (r.methode == 'POST' && r.chemin.endsWith(_cheminQuantite) && premiere) {
          premiere = false;
          await libre.future;
          return FauxServeurPrestige.nonConnecte401;
        }
        return null;
      };
      return libre;
    }

    test('écriture de Paul refusée en 401 après la connexion de Marie : PAS de rejeu sous Marie ; la quantité reste à Paul', () => avecVraiHttp(() async {
          expect(await auth.login(_paul, _mdpPaul), isTrue);
          final sessionPaul = srv.derniereSession;
          await bl.selectBonLivraison(_bl());
          final libre = retenir();
          final envoi = bl.updateCheckedQuantity('d1', 9);
          await Future<void>.delayed(const Duration(milliseconds: 100));
          expect(await auth.login(_marie, _mdpMarie), isTrue);
          final sessionMarie = srv.derniereSession;
          libre.complete();
          expect(await envoi, isFalse, reason: 'l\'appel échoue comme un refus de session');
          expect(quantites(), hasLength(1), reason: 'en 5.24, rejouée avec la session et l\'en-tête de Marie');
          expect(quantites().single.jsessionid, sessionPaul);
          expect(quantites().where((r) => r.jsessionid == sessionMarie), isEmpty);
          expect(SessionExpiree.instance.rejouees, 0);
          expect(SessionExpiree.instance.rejeuxRefuses, 1);
          expect(auth.status, AuthStatus.Authenticated, reason: 'la session de Marie reste ouverte');
          expect(bl.isUnsyncedAutre('d1'), isTrue, reason: 'gardée pour Paul');
          // Paul revient : « Réessayer » l'envoie sous sa session.
          expect(await auth.login(_paul, _mdpPaul), isTrue);
          expect(await bl.retryUnsyncedQuantities(), 0);
          expect(quantites().last.utilisateur, 'U-$_paul');
          expect(quantites().last.jsessionid, srv.derniereSession);
          rienDansLeJournal();
        }));

    test('même utilisateur reconnecté pendant l\'envoi : rejouée une fois avec la nouvelle session (comme avant)', () => avecVraiHttp(() async {
          expect(await auth.login(_paul, _mdpPaul), isTrue);
          await bl.selectBonLivraison(_bl());
          final libre = retenir();
          final envoi = bl.updateCheckedQuantity('d1', 9);
          await Future<void>.delayed(const Duration(milliseconds: 100));
          expect(await auth.login(_paul, _mdpPaul), isTrue);
          final nouvelle = srv.derniereSession;
          libre.complete();
          expect(await envoi, isTrue);
          expect(quantites(), hasLength(2));
          expect(quantites().last.jsessionid, nouvelle);
          expect(quantites().last.utilisateur, 'U-$_paul');
          expect(SessionExpiree.instance.rejouees, 1);
          expect(SessionExpiree.instance.rejeuxRefuses, 0);
          expect(bl.unsyncedQuantities, isEmpty);
        }));

    test('utilisateur changé juste avant la requête d\'une écriture en attente : refusée sur le téléphone, rien n\'est envoyé', () => avecVraiHttp(() async {
          expect(await auth.login(_paul, _mdpPaul), isTrue);
          final paul = UtilisateurSession.id;
          expect(await auth.login(_marie, _mdpMarie), isTrue);
          final avantEnvoi = srv.recues.length;
          // Écriture en attente de Paul envoyée alors que Marie est connectée (vérification contournée exprès).
          final ok = await UtilisateurSession.sousAuteur(paul, () => api.postBonItemCheckedQuantity(detailId: 'd1', quantity: 1));
          expect(ok, isFalse);
          expect(srv.recues.length, avantEnvoi, reason: 'aucune requête sur le réseau');
          // Même zone, auteur connecté : envoyée normalement.
          final ok2 = await UtilisateurSession.sousAuteur(UtilisateurSession.id, () => api.postBonItemCheckedQuantity(detailId: 'd1', quantity: 1));
          expect(ok2, isTrue);
          expect(quantites().single.utilisateur, 'U-$_marie');
          rienDansLeJournal();
        }));

    test('toute écriture du client de la session (ici une suppression de vente) : même règle', () => avecVraiHttp(() async {
          expect(await auth.login(_paul, _mdpPaul), isTrue);
          final libre = Completer<void>();
          var premiere = true;
          srv.routes['DELETE /vente/V-FICTIVE-1'] = (_) => const ReponseLocale({'success': true});
          srv.filtreAvantSession = (r) async {
            if (r.methode == 'DELETE' && r.chemin.contains('/vente/') && premiere) {
              premiere = false;
              await libre.future;
              return FauxServeurPrestige.nonConnecte401;
            }
            return null;
          };
          final f = api.dio.delete<dynamic>('/vente/V-FICTIVE-1');
          await Future<void>.delayed(const Duration(milliseconds: 100));
          expect(await auth.login(_marie, _mdpMarie), isTrue);
          libre.complete();
          await expectLater(f, throwsA(predicate((e) => '$e'.contains('401'))));
          expect([for (final r in srv.recues) if (r.methode == 'DELETE') r], hasLength(1), reason: 'pas de rejeu sous Marie');
        }));
  });
}
