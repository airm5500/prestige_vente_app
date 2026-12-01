// RÉSEAU — Prestige Pointage 1.4.1 en VRAI HTTP : réponses du serveur 76-78 tronquées, illisibles ou partielles
// (date ou motif absents, nuls, de mauvais type) : jamais d'exception, comportement d'avant ; badge : serveur muet
// → hors réseau (Réessayer permis, ce n'est pas la limite), réponse tronquée → message, jamais « Trop d'affichages ».
// Données fictives.

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/prestigepointage/employe/session_employe.dart';
import 'package:prestige_vente_app/prestigepointage/employe/telephone_employe.dart';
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

void main() {
  late FauxServeurPrestige srv;
  late SessionEmploye s;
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
        s = SessionEmploye(baseUrl: () => srv.base, coffre: _Coffre());
        expect(await s.connexion(DonneesFictives.login, DonneesFictives.motDePasse), isNull);
      }));
  tearDown(() => avecVraiHttp(() async {
        ReseauTelephone.reinitialiser();
        SessionEmploye.delaiConnexion = const Duration(seconds: 10);
        SessionEmploye.delaiReponse = const Duration(seconds: 20);
        await srv.arreter();
        await DioClient.cookieJar.deleteAll();
      }));

  test(
      'date / motif nuls, numériques, vides : lus sans exception, état d\'avant',
      () => avecVraiHttp(() async {
            srv.routes['GET /rh/moi/pointages'] = (_) => const ReponseLocale({
                  'success': true,
                  'data': [
                    {'heure': '08:00', 'sens': 'ENTREE', 'source': 'MOBILE', 'date': null},
                    {'heure': '12:30', 'sens': 'SORTIE', 'source': 'MOBILE', 'date': 20261201, 'motif': null},
                    {'heure': '12:40', 'sens': 'SORTIE', 'source': 'MOBILE', 'date': '', 'motif': ''},
                  ]
                });
            await s.actualiser();
            expect(s.pointages, hasLength(3));
            expect(s.pointages.map(s.jourDe).toSet(), {''});
            expect(s.etatJournee, EtatJournee.absent);
          }));

  test(
      'liste des pointages tronquée : dernière lecture gardée',
      () => avecVraiHttp(() async {
            srv.serveurDemandes76a78();
            await s.actualiser();
            final avant = s.pointages.length;
            srv.routes['GET /rh/moi/pointages'] = (_) => const ReponseLocale('{"success":true,"data":[{"heure":"12:30","sens":"SOR');
            await s.actualiser();
            expect(s.pointages.length, avant);
          }));

  test(
      'badge, serveur muet : hors réseau (pas la limite des affichages)',
      () => avecVraiHttp(() async {
            srv.routes['GET /rh/moi/badge'] = (_) => const ReponseLocale({'success': true}, delai: Duration(seconds: 5));
            final i = await s.monBadge();
            expect(i.type, IssueBadgeType.horsReseau);
            expect(i.attente, isNull);
          }));

  test(
      'badge, réponse tronquée : message, jamais « Trop d\'affichages »',
      () => avecVraiHttp(() async {
            srv.routes['GET /rh/moi/badge'] = (_) => const ReponseLocale('{"success":false,"message":"Trop d\'aff');
            final i = await s.monBadge();
            expect(i.type, IssueBadgeType.refus);
            expect(i.message, startsWith('Réponse illisible du serveur'));
          }));
}
