// INTÉGRATION (vrai client HTTP de la session, vrai AuthProvider, faux serveur Prestige) — Prestige Mobile V3 5.24.0,
// demande 90 : le serveur libère, sur DELETE v1/reception/{blId}/presence?appareil=…, la réservation de l'UTILISATEUR
// CONNECTÉ (compte de la session) sur cet appareil. Le faux serveur fait de même : le DELETE agit pour le compte du
// cookie reçu, pas pour celui qui a ouvert l'écran.
//  - Paul tient le BL, Marie se connecte (badge, connexion rapide : AuthProvider.login) : DELETE avec le cookie et
//    l'en-tête de Paul, AVANT la connexion de Marie ; aucun DELETE avec le cookie de Marie, sa réservation intacte ;
//  - déconnexion simple, et déconnexion suivie aussitôt d'une connexion : DELETE de Paul avant POST v1/user/logout ;
//  - DELETE lent (> délai) : la déconnexion continue au bout du délai, aucun renvoi ensuite ;
//  - session de Paul expirée (sans reconnexion) : aucun DELETE ; 409 sessionChangee : aucun DELETE ;
//  - terminal non détenteur : aucun DELETE ; écran fermé normalement : DELETE comme en 5.23 ;
//  - rien dans le journal : ni nom d'utilisateur, ni identifiant de compte, ni identifiant d'appareil.
// Données fictives.
import 'dart:async';

import 'package:dio/dio.dart' show Options;
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/api/session_expiree.dart';
import 'package:prestige_vente_app/api/utilisateur_session.dart';
import 'package:prestige_vente_app/providers/auth_provider.dart';
import 'package:prestige_vente_app/reception/controle_bl_serveur.dart';
import 'package:prestige_vente_app/reception/presence_bl.dart';
import 'package:prestige_vente_app/services/identifiants_securises.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'outils/faux_serveur_prestige.dart';
import 'outils/presence_bl_fictive.dart';

/// Paul et Marie : deux comptes fictifs du même appareil.
const _paul = DonneesFictives.login;
const _mdpPaul = DonneesFictives.motDePasse;
const _marie = DonneesFictives.admin;
const _mdpMarie = DonneesFictives.motDePasseAdmin;

void main() {
  late FauxServeurPrestige srv;
  late ApiService api;
  late AuthProvider auth;
  late TablePresenceFictive table;
  late List<String> console;
  late DebugPrintCallback avant;
  late Future<void> Function(ApiService, String) droitsAvant;
  late Future<void> Function() nomAvant;

  /// Routes de la demande 88 / 90 du BL bl1 : la réservation et la libération agissent pour le COMPTE DE LA SESSION.
  void installer() {
    String compte(RequeteRecue r) => srv.compteSession[r.jsessionid] ?? '';
    srv.routes['GET /reception/parametres'] = (_) => const ReponseLocale({'success': true, 'controleBlCentralise': false, 'reservationBl': true});
    srv.routes['POST /reception/bl1/reservation'] = (r) {
      final c = compte(r);
      final a = RegExp(r'"appareil"\s*:\s*"([^"]*)"').firstMatch(r.corps)?.group(1) ?? '';
      final (st, corps) = table.reserver('bl1', utilisateurId: 'U-$c', utilisateur: 'AGENT FICTIF ${c.toUpperCase()}', appareil: a);
      return ReponseLocale(corps, statut: st);
    };
    srv.routes['DELETE /reception/bl1/presence'] = (r) {
      table.liberer('bl1', utilisateurId: 'U-${compte(r)}', appareil: r.query['appareil'] ?? '');
      return const ReponseLocale({'success': true});
    };
  }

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
        table = TablePresenceFictive();
        installer();
        PresencePointageBl.reinitialiser();
        ControleBlServeur.instance.oublier();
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
        SessionExpiree.instance = SessionExpiree();
        UtilisateurSession.id = null;
        await srv.arreter();
        await DioClient.cookieJar.deleteAll();
      }));

  /// Écran du BL ouvert par le compte connecté (vrai client de la session).
  Future<GardePresenceBl> ouvrirBl({String appareil = ''}) async {
    final g = GardePresenceBl(
      blId: 'bl1',
      api: DioPresenceBlApi(() => api.dio),
      appareil: () async => appareil.isEmpty ? empreinteFictiveA : appareil,
      horsLigne: () => false,
      reservation: () => true,
    );
    await g.ouvrir();
    return g;
  }

  List<RequeteRecue> deletes() => [for (final r in srv.recues) if (r.methode == 'DELETE' && r.chemin.endsWith('/reception/bl1/presence')) r];
  int indice(bool Function(RequeteRecue r) f) => srv.recues.indexWhere(f);
  bool authDe(RequeteRecue r, String login) => r.methode == 'POST' && r.chemin.endsWith('/user/auth') && r.corps.contains('"$login"');
  bool estLogout(RequeteRecue r) => r.chemin.endsWith('/user/logout');

  void rienDansLeJournal() {
    for (final l in console) {
      for (final m in [empreinteFictiveA, empreinteFictiveB, _paul, _marie, 'U-$_paul', 'U-$_marie', 'AGENT FICTIF']) {
        expect(l, isNot(contains(m)), reason: 'journal : $l');
      }
    }
  }

  test('Paul tient le BL, Marie se connecte : DELETE avec le cookie de Paul AVANT sa connexion ; aucun avec celui de Marie', () => avecVraiHttp(() async {
        expect(await auth.login(_paul, _mdpPaul), isTrue);
        final sessionPaul = srv.derniereSession;
        final g = await ouvrirBl();
        expect(g.detenteur, isTrue);
        expect(table.detenteur('bl1'), startsWith('u-$_paul|'));

        // Connexion de Marie (badge / connexion rapide) pendant que l'écran de Paul est encore ouvert.
        expect(await auth.login(_marie, _mdpMarie), isTrue);
        final sessionMarie = srv.derniereSession;
        expect(sessionMarie, isNot(sessionPaul));
        final d = deletes().single;
        expect(d.jsessionid, sessionPaul, reason: 'sous la session de Paul');
        expect(d.utilisateur, 'U-$_paul');
        expect(d.query, {'appareil': empreinteFictiveA});
        expect(srv.recues.indexOf(d), lessThan(indice((r) => authDe(r, _marie))), reason: 'avant la connexion de Marie');
        expect(table.detenteur('bl1'), isNull, reason: 'réservation de Paul retirée');

        // Marie ouvre le même BL ; l'écran de Paul se ferme ensuite (retour à la connexion, pile vidée).
        final m = await ouvrirBl();
        expect(m.detenteur, isTrue);
        g.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(deletes(), hasLength(1), reason: 'aucun DELETE de plus : la réservation de Marie reste');
        expect(deletes().where((r) => r.jsessionid == sessionMarie), isEmpty);
        expect(table.detenteur('bl1'), startsWith('u-$_marie|'));
        m.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(deletes().last.jsessionid, sessionMarie, reason: 'Marie quitte son écran : sa propre libération (5.23)');
        rienDansLeJournal();
      }));

  test('déconnexion simple : DELETE de Paul avant POST v1/user/logout ; l\'écran fermé n\'envoie rien de plus', () => avecVraiHttp(() async {
        expect(await auth.login(_paul, _mdpPaul), isTrue);
        final sessionPaul = srv.derniereSession;
        final g = await ouvrirBl();
        // Comme l'accueil : déconnexion lancée sans attendre, puis pile vidée (l'écran du BL est fermé).
        final f = auth.logout();
        g.dispose();
        await f;
        final d = deletes().single;
        expect(d.jsessionid, sessionPaul);
        expect(srv.recues.indexOf(d), lessThan(indice(estLogout)));
        expect(table.detenteur('bl1'), isNull);
        expect(srv.sessions, isEmpty, reason: 'session fermée ensuite, comme avant');
        expect(auth.status, AuthStatus.Unauthenticated);
        rienDansLeJournal();
      }));

  test('déconnexion puis connexion aussitôt (badge) : DELETE de Paul, puis déconnexion, puis Marie ; sa session reste ouverte', () => avecVraiHttp(() async {
        expect(await auth.login(_paul, _mdpPaul), isTrue);
        final sessionPaul = srv.derniereSession;
        final g = await ouvrirBl();
        unawaited(auth.logout());
        g.dispose();
        expect(await auth.login(_marie, _mdpMarie), isTrue);
        final sessionMarie = srv.derniereSession;
        final d = deletes().single;
        expect(d.jsessionid, sessionPaul);
        final iDelete = srv.recues.indexOf(d);
        final iLogout = indice(estLogout);
        final iMarie = indice((r) => authDe(r, _marie));
        expect(iDelete, lessThan(iLogout));
        expect(iLogout, lessThan(iMarie), reason: 'la connexion attend la déconnexion en cours');
        expect(srv.sessions, contains(sessionMarie), reason: 'la déconnexion de Paul ne ferme pas la session de Marie');
        expect(auth.user!.login, _marie);
        rienDansLeJournal();
      }));

  test('DELETE lent (> délai) : la déconnexion continue au bout du délai ; aucun renvoi ensuite', () => avecVraiHttp(() async {
        expect(await auth.login(_paul, _mdpPaul), isTrue);
        final g = await ouvrirBl();
        srv.routes['DELETE /reception/bl1/presence'] = (_) => const ReponseLocale({'success': true}, delai: Duration(seconds: 4));
        final chrono = Stopwatch()..start();
        final f = auth.logout();
        g.dispose();
        await f;
        chrono.stop();
        expect(chrono.elapsed, greaterThanOrEqualTo(delaiLiberationChangementSession - const Duration(milliseconds: 50)));
        expect(chrono.elapsed, lessThan(delaiLiberationChangementSession + const Duration(milliseconds: 1500)), reason: 'sous 3 s, plus la déconnexion');
        expect(srv.recuesSur('/user/logout'), hasLength(1), reason: 'déconnexion faite après le délai');
        expect(await auth.login(_marie, _mdpMarie), isTrue);
        await Future<void>.delayed(const Duration(seconds: 2));
        expect(deletes(), hasLength(1), reason: 'jamais renvoyé, ni sous la session de Marie');
        rienDansLeJournal();
      }));

  test('session de Paul expirée (sans reconnexion) : aucun DELETE, ni avant ni après la connexion de Marie', () => avecVraiHttp(() async {
        expect(await auth.login(_paul, _mdpPaul), isTrue);
        final g = await ouvrirBl();
        final redirections = <String>[];
        // Branchement de l'application (lib/connexion/session_expiree_app.dart), sans navigateur.
        SessionExpiree.instance = SessionExpiree()
          ..connecte = (() => auth.status == AuthStatus.Authenticated)
          ..reconnecter = (() async => false)
          ..versConnexion = (m) {
            redirections.add(m);
            auth.sessionExpiree();
          };
        srv.expirerSessions();
        await api.dio.get<dynamic>('/reception/parametres', options: Options(validateStatus: (_) => true));
        expect(redirections, hasLength(1), reason: 'retour à l\'écran de connexion');
        g.dispose();
        expect(await auth.login(_marie, _mdpMarie), isTrue);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(deletes(), isEmpty);
        expect(table.detenteur('bl1'), startsWith('u-$_paul|'), reason: 'réservation de Paul expirée seule (120 s)');
        rienDansLeJournal();
      }));

  test('409 sessionChangee (la session est déjà celle de Marie) : aucun DELETE, même quand l\'écran se ferme ensuite', () => avecVraiHttp(() async {
        expect(await auth.login(_paul, _mdpPaul), isTrue);
        final g = await ouvrirBl();
        srv.basculerSession(_marie);
        await auth.relireSessionChangee();
        expect(UtilisateurSession.id, 'U-$_marie');
        g.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(deletes(), isEmpty, reason: 'en 5.23, ce DELETE partait sous la session de Marie');
        rienDansLeJournal();
      }));

  test('terminal non détenteur : aucun DELETE à la déconnexion', () => avecVraiHttp(() async {
        table.reserver('bl1', utilisateurId: 'U-autre', utilisateur: 'AGENT FICTIF AUTRE', appareil: empreinteFictiveB);
        expect(await auth.login(_paul, _mdpPaul), isTrue);
        final g = await ouvrirBl();
        expect(g.etat, EtatPresenceBl.refuse);
        final f = auth.logout();
        g.dispose();
        await f;
        expect(deletes(), isEmpty);
        rienDansLeJournal();
      }));

  test('écran fermé normalement (retour) : DELETE de Paul comme en 5.23, session gardée', () => avecVraiHttp(() async {
        expect(await auth.login(_paul, _mdpPaul), isTrue);
        final sessionPaul = srv.derniereSession;
        final g = await ouvrirBl();
        g.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        final d = deletes().single;
        expect(d.jsessionid, sessionPaul);
        expect(d.query, {'appareil': empreinteFictiveA});
        expect(d.corps, isEmpty);
        expect(table.detenteur('bl1'), isNull);
        expect(auth.status, AuthStatus.Authenticated);
        // Déconnexion ensuite : plus rien à rendre.
        await auth.logout();
        expect(deletes(), hasLength(1));
        rienDansLeJournal();
      }));
}
