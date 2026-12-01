// INTÉGRATION — Prestige Pointage 1.4.0 : SessionEmploye (téléphone de l'employé) contre le faux serveur Prestige en
// VRAI HTTP. Connexion automatique, mot de passe changé (effacé) ≠ serveur injoignable (gardé), sortie momentanée
// (corps exact envoyé, état de la journée), badge : GET v1/rh/moi/badge de la demande 77 (QR, code-barres, pas de
// badge, refus, 404, 401 → session rouverte), rien d'écrit. Données fictives.
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/prestigepointage/employe/session_employe.dart';
import 'package:prestige_vente_app/prestigepointage/employe/telephone_employe.dart';
import 'package:prestige_vente_app/rh/rh_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'outils/faux_serveur_prestige.dart';

class _Coffre implements CoffreEmploye {
  ({String login, String motDePasse})? v;
  @override
  Future<({String login, String motDePasse})?> lire() async => v;
  @override
  Future<void> ecrire(String login, String motDePasse) async => v = (login: login, motDePasse: motDePasse);
  @override
  Future<void> effacer() async => v = null;
}

const _code = 'PRESTIGE-BADGE|1|B-FICTIF|demo.fictif|SECRET-FICTIF-INTEGRATION';

void main() {
  late FauxServeurPrestige srv;
  late _Coffre coffre;
  late SessionEmploye s;

  setUp(() => avecVraiHttp(() async {
        SharedPreferences.setMockInitialValues({});
        FlutterSecureStorage.setMockInitialValues({});
        ReseauTelephone.type = () async => TypeReseau.inconnu;
        ReseauTelephone.adresses = () async => const [];
        srv = FauxServeurPrestige();
        srv.activerPointageSession({DonneesFictives.login: 'Awa KOUASSI (fictif)'});
        await srv.demarrer();
        await DioClient.cookieJar.deleteAll();
        coffre = _Coffre();
        s = SessionEmploye(baseUrl: () => srv.base, coffre: coffre);
      }));
  tearDown(() => avecVraiHttp(() async {
        ReseauTelephone.reinitialiser();
        await srv.arreter();
        await DioClient.cookieJar.deleteAll();
      }));

  group('connexion automatique', () {
    test(
        'mot de passe retenu → demarrer() connecte sans saisie (auth, rh/moi, pointages)',
        () => avecVraiHttp(() async {
              expect(await s.connexion(DonneesFictives.login, DonneesFictives.motDePasse), isNull);
              expect(coffre.v?.motDePasse, DonneesFictives.motDePasse);
              final s2 = SessionEmploye(baseUrl: () => srv.base, coffre: coffre);
              await DioClient.cookieJar.deleteAll();
              await s2.demarrer();
              expect(s2.etat, EtatEmploye.pret);
              expect(s2.motDePasseRetenu, isTrue);
              expect(s2.echec, isNull);
            }));

    test(
        'mot de passe changé : refus du serveur → effacé, message du serveur, identifiant gardé',
        () => avecVraiHttp(() async {
              coffre.v = (login: DonneesFictives.login, motDePasse: 'ancien-mdp-fictif');
              await s.demarrer();
              expect(s.etat, EtatEmploye.connexion);
              expect(s.echec!.panne, PanneConnexionEmploye.identifiants);
              expect(s.echec!.automatique, isTrue);
              expect(s.echec!.message, 'Identifiants incorrects');
              expect(coffre.v, isNull);
              expect(s.motDePasseRetenu, isFalse);
              expect(s.login, DonneesFictives.login);
            }));

    test(
        'serveur arrêté : hors réseau, mot de passe GARDÉ ; reprise : connexionRetenue()',
        () => avecVraiHttp(() async {
              coffre.v = (login: DonneesFictives.login, motDePasse: DonneesFictives.motDePasse);
              await srv.couper();
              await s.demarrer();
              expect(s.echec!.panne, PanneConnexionEmploye.horsReseau);
              expect(
                  s.echec!.message,
                  startsWith(
                      'Vous n\'êtes pas sur le réseau de la pharmacie : connectez le téléphone au Wi-Fi de l\'officine (serveur 127.0.0.1 injoignable).'));
              expect(coffre.v, isNotNull, reason: 'mot de passe non en cause');
              await srv.retablir();
              expect(await s.connexionRetenue(), isNull);
              expect(s.etat, EtatEmploye.pret);
            }));

    test(
        'trop d\'essais (attente du serveur) : le mot de passe retenu n\'est pas effacé',
        () => avecVraiHttp(() async {
              srv.routes['POST /user/auth'] = (_) => const ReponseLocale({'success': false, 'attente': 30, 'msg': 'Trop d\'essais : réessayez dans 30 s.'});
              coffre.v = (login: DonneesFictives.login, motDePasse: DonneesFictives.motDePasse);
              await s.demarrer();
              expect(s.echec!.message, 'Trop d\'essais : réessayez dans 30 s.');
              expect(coffre.v, isNotNull);
            }));

    test(
        'déconnexion : mot de passe GARDÉ, pas de connexion automatique ; connexionRetenue() reconnecte',
        () => avecVraiHttp(() async {
              await s.connexion(DonneesFictives.login, DonneesFictives.motDePasse);
              await s.deconnecter();
              expect(coffre.v?.motDePasse, DonneesFictives.motDePasse);
              expect(s.motDePasseRetenu, isTrue);
              final n = srv.connexions;
              final s2 = SessionEmploye(baseUrl: () => srv.base, coffre: coffre);
              await s2.demarrer();
              expect(srv.connexions, n, reason: 'déconnecté par l\'employé');
              expect(s2.login, DonneesFictives.login);
              expect(await s2.connexionRetenue(), isNull);
              // Reconnecté : la connexion automatique reprend à l'ouverture suivante.
              final s3 = SessionEmploye(baseUrl: () => srv.base, coffre: coffre);
              await s3.demarrer();
              expect(srv.connexions, n + 2);
              expect(s3.etat, EtatEmploye.pret);
            }));
  });

  group('sortie momentanée', () {
    test(
        'corps envoyés : ENTREE ; SORTIE + motif ; ENTREE ; SORTIE — états de la journée',
        () => avecVraiHttp(() async {
              srv.heuresSession = ['08:00', '12:30', '13:05', '18:00'];
              await s.connexion(DonneesFictives.login, DonneesFictives.motDePasse);
              expect(s.etatJournee, EtatJournee.absent);
              expect((await s.pointer(SensPointage.entree)).ok, isTrue);
              expect(s.etatJournee, EtatJournee.present);
              final r = await s.pointer(SensPointage.sortie, momentanee: true);
              expect(r.message, 'Sortie momentanée enregistrée à 12:30. Touchez « Pointer mon retour » en revenant.');
              expect(s.etatJournee, EtatJournee.sortieMomentanee);
              expect(s.heureSortieMomentanee, '12:30');
              expect((await s.pointer(SensPointage.entree)).message, 'Retour enregistré à 13:05.');
              expect(s.etatJournee, EtatJournee.present);
              expect((await s.pointer(SensPointage.sortie)).message, 'Départ enregistré à 18:00.');
              expect(s.etatJournee, EtatJournee.absent);
              final corps = srv.recues.where((x) => x.methode == 'POST' && x.chemin.endsWith('/rh/moi/pointages')).map((x) => x.json).toList();
              expect(corps, [
                {'sens': 'ENTREE'},
                {'sens': 'SORTIE', 'motif': 'Sortie momentanée'},
                {'sens': 'ENTREE'},
                {'sens': 'SORTIE'},
              ]);
              // X-Client-Ref : une clé par pointage.
              expect(srv.pointagesSession.map((p) => p.cle).toSet(), hasLength(4));
            }));

    test(
        'heure retenue seulement (jamais le mot de passe ni autre chose) ; oubliée à la déconnexion',
        () => avecVraiHttp(() async {
              srv.heuresSession = ['08:00', '12:30'];
              await s.connexion(DonneesFictives.login, DonneesFictives.motDePasse);
              await s.pointer(SensPointage.entree);
              await s.pointer(SensPointage.sortie, momentanee: true);
              final p = await SharedPreferences.getInstance();
              expect(p.getString(SessionEmploye.prefMomentanees), contains('"h":"12:30"'));
              await s.deconnecter();
              expect(p.getString(SessionEmploye.prefMomentanees), isNull);
            }));
  });

  group('badge (demande 77 : GET v1/rh/moi/badge)', () {
    Future<void> connecte() async => expect(await s.connexion(DonneesFictives.login, DonneesFictives.motDePasse), isNull);

    test(
        'QR : contenu du web tel quel, numéro, pinDemande ; 60 s ; rien d\'écrit',
        () => avecVraiHttp(() async {
              await connecte();
              srv.routes['GET /rh/moi/badge'] = (_) => const ReponseLocale({
                    'success': true,
                    'badge': true,
                    'format': 'QR',
                    'contenu': _code,
                    'numero': 'B-FICTIF',
                    'expiration': '2027-12-31',
                    'pinDemande': true,
                    'pinDefini': false,
                  });
              final i = await s.monBadge();
              expect(i.type, IssueBadgeType.affiche);
              expect(i.badge!.contenu, _code);
              expect(i.badge!.symbologie, 'QR');
              expect(i.badge!.numero, 'B-FICTIF');
              expect(i.badge!.pinDemande, isTrue);
              expect(i.badge!.duree, const Duration(seconds: 60));
              expect(srv.recues.where((x) => x.chemin.endsWith('/rh/moi/badge')).single.methode, 'GET');
              final p = await SharedPreferences.getInstance();
              expect(p.getKeys().map((k) => '${p.get(k)}').join(), isNot(contains('SECRET-FICTIF')));
              expect((await const FlutterSecureStorage().readAll()).values.join(), isNot(contains('SECRET-FICTIF')));
            }));

    test(
        'CODE_BARRES : numéro seul, Code 128 (comme BadgePdf)',
        () => avecVraiHttp(() async {
              await connecte();
              srv.routes['GET /rh/moi/badge'] =
                  (_) => const ReponseLocale({'success': true, 'badge': true, 'format': 'CODE_BARRES', 'contenu': 'B-FICTIF', 'numero': 'B-FICTIF'});
              final i = await s.monBadge();
              expect(i.badge!.symbologie, 'CODE128');
              expect(i.badge!.contenu, 'B-FICTIF');
            }));

    test(
        'badge:false → pas de badge ; success:false → message tel quel ; 404 (serveur actuel) → route absente',
        () => avecVraiHttp(() async {
              await connecte();
              srv.routes['GET /rh/moi/badge'] = (_) => const ReponseLocale({'success': true, 'badge': false});
              expect((await s.monBadge()).message, IssueBadge.pasDeBadge);
              srv.routes['GET /rh/moi/badge'] = (_) => const ReponseLocale({'success': false, 'message': 'Badge à réimprimer par l\'administrateur.'});
              expect((await s.monBadge()).message, 'Badge à réimprimer par l\'administrateur.');
              srv.routes['GET /rh/moi/badge'] = (_) => FauxServeurPrestige.payara404;
              final i = await s.monBadge();
              expect(i.type, IssueBadgeType.routeAbsente);
              expect(i.message, 'Disponible avec une version plus récente du serveur.');
            }));

    test(
        'session expirée (401) : rouverte avec le mot de passe retenu, puis le badge',
        () => avecVraiHttp(() async {
              await connecte();
              srv.routes['GET /rh/moi/badge'] = (_) => const ReponseLocale({'success': true, 'badge': true, 'format': 'QR', 'contenu': _code});
              srv.expirerSessions();
              expect((await s.monBadge()).type, IssueBadgeType.affiche);
            }));

    test(
        'serveur arrêté : hors réseau',
        () => avecVraiHttp(() async {
              await connecte();
              await srv.couper();
              final i = await s.monBadge();
              expect(i.type, IssueBadgeType.horsReseau);
              expect(i.message, contains('pas sur le réseau de la pharmacie'));
              await srv.retablir();
            }));
  });
}
