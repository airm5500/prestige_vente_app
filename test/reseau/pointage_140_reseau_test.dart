// RÉSEAU — Prestige Pointage 1.4.0 en VRAI HTTP : serveur qui ne répond pas (connexion refusée, délai dépassé :
// serveur muet), Prestige en redémarrage (503) : la connexion (automatique ou non), le pointage et le badge disent
// « hors du réseau de la pharmacie » (ou « Serveur indisponible ») — jamais « mot de passe incorrect » — et le mot de
// passe retenu est GARDÉ ; reprise : reconnexion sans rien ressaisir, pointage en attente renvoyé avec la même
// X-Client-Ref. Données fictives.
import 'dart:async';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/prestigepointage/employe/session_employe.dart';
import 'package:prestige_vente_app/prestigepointage/employe/telephone_employe.dart';
import 'package:prestige_vente_app/rh/rh_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../outils/faux_serveur_prestige.dart';

class _Coffre implements CoffreEmploye {
  ({String login, String motDePasse})? v;
  @override
  Future<({String login, String motDePasse})?> lire() async => v;
  @override
  Future<void> ecrire(String login, String motDePasse) async => v = (login: login, motDePasse: motDePasse);
  @override
  Future<void> effacer() async => v = null;
}

const _hors = 'Vous n\'êtes pas sur le réseau de la pharmacie';

void main() {
  late FauxServeurPrestige srv;
  late _Coffre coffre;
  setUp(() => avecVraiHttp(() async {
        SharedPreferences.setMockInitialValues({});
        FlutterSecureStorage.setMockInitialValues({});
        ReseauTelephone.type = () async => TypeReseau.wifi;
        ReseauTelephone.adresses = () async => const ['192.168.0.40'];
        SessionEmploye.delaiConnexion = const Duration(seconds: 1);
        SessionEmploye.delaiReponse = const Duration(seconds: 1);
        srv = FauxServeurPrestige();
        srv.activerPointageSession({DonneesFictives.login: 'Awa KOUASSI (fictif)'});
        await srv.demarrer();
        await DioClient.cookieJar.deleteAll();
        coffre = _Coffre()..v = (login: DonneesFictives.login, motDePasse: DonneesFictives.motDePasse);
      }));
  tearDown(() => avecVraiHttp(() async {
        ReseauTelephone.reinitialiser();
        SessionEmploye.delaiConnexion = const Duration(seconds: 10);
        SessionEmploye.delaiReponse = const Duration(seconds: 20);
        await srv.arreter();
        await DioClient.cookieJar.deleteAll();
      }));

  test(
      'connexion refusée (serveur arrêté) : hors réseau, mot de passe gardé ; reprise sans ressaisie',
      () => avecVraiHttp(() async {
            await srv.couper();
            final s = SessionEmploye(baseUrl: () => srv.base, coffre: coffre);
            await s.demarrer();
            expect(s.echec!.panne, PanneConnexionEmploye.horsReseau);
            expect(s.echec!.message, startsWith(_hors));
            expect(coffre.v, isNotNull);
            await srv.retablir();
            expect(await s.connexionRetenue(), isNull);
          }));

  test(
      'serveur muet (délai dépassé) : hors réseau, pas « mot de passe incorrect »',
      () => avecVraiHttp(() async {
            final muet = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
            final sockets = <Socket>[];
            muet.listen(sockets.add);
            final s = SessionEmploye(baseUrl: () => 'http://127.0.0.1:${muet.port}/prestige/api/v1', coffre: coffre);
            final sw = Stopwatch()..start();
            await s.demarrer();
            expect(sw.elapsed, lessThan(const Duration(seconds: 8)));
            expect(s.echec!.panne, PanneConnexionEmploye.horsReseau);
            expect(s.echec!.message, startsWith('$_hors : connectez le téléphone au Wi-Fi de l\'officine (serveur 127.0.0.1 injoignable).'));
            expect(coffre.v, isNotNull);
            for (final x in sockets) {
              x.destroy();
            }
            await muet.close();
          }));

  test(
      'Prestige en redémarrage (503) : indisponible, ni hors réseau ni mot de passe',
      () => avecVraiHttp(() async {
            srv.routes['POST /user/auth'] = (_) => const ReponseLocale('<html>503</html>', statut: 503);
            final s = SessionEmploye(baseUrl: () => srv.base, coffre: coffre);
            await s.demarrer();
            expect(s.echec!.panne, PanneConnexionEmploye.indisponible);
            expect(s.echec!.message, isNot(contains('réseau de la pharmacie')));
            expect(coffre.v, isNotNull);
          }));

  test(
      'pointage pendant une coupure : en attente (hors réseau), renvoyé avec la même X-Client-Ref ; badge : hors réseau',
      () => avecVraiHttp(() async {
            srv.heuresSession = ['12:30'];
            final s = SessionEmploye(baseUrl: () => srv.base, coffre: coffre);
            await s.demarrer();
            expect(s.etat, EtatEmploye.pret);
            await srv.couper();
            final r = await s.pointer(SensPointage.sortie, momentanee: true);
            expect(r.enAttente, isTrue);
            expect(r.message, startsWith(_hors));
            expect((await s.monBadge()).type, IssueBadgeType.horsReseau);
            await srv.retablir();
            final r2 = await s.renvoyerAttente();
            expect(r2!.ok, isTrue);
            final posts = srv.recues.where((x) => x.methode == 'POST' && x.chemin.endsWith('/rh/moi/pointages')).toList();
            expect(posts.map((x) => x.clientRef).toSet(), hasLength(1));
            expect(posts.last.json, {'sens': 'SORTIE', 'motif': 'Sortie momentanée'});
            expect(s.etatJournee, EtatJournee.sortieMomentanee);
          }));
}
