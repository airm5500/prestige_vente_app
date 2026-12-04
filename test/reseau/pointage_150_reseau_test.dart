// RÉSEAU — Prestige Pointage 1.5.0 (vrai HTTP, faux serveur réglé comme le plan du 03/12, point 21) : demandes RH sur
// un serveur lent (attendu), coupé (message « hors réseau », la demande n'est pas annoncée enregistrée), Prestige en
// redémarrage (503 : « Serveur indisponible »), réponse illisible (jamais « enregistrée ») ; nouvel essai avec la MÊME
// clé : une seule demande ; « Vérifier de nouveau » serveur coupé : état gardé, aucune exception. Données fictives.
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/prestigepointage/employe/mes_demandes.dart';
import 'package:prestige_vente_app/prestigepointage/employe/session_employe.dart';
import 'package:prestige_vente_app/prestigepointage/employe/telephone_employe.dart';
import 'package:prestige_vente_app/serveur/panne_serveur.dart';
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
  final n = NouvelleDemande(type: 'REPOS', debut: DateTime(2026, 12, 27), fin: DateTime(2026, 12, 27));

  setUp(() => avecVraiHttp(() async {
        SharedPreferences.setMockInitialValues({});
        FlutterSecureStorage.setMockInitialValues({});
        ReseauTelephone.type = () async => TypeReseau.wifi;
        ReseauTelephone.adresses = () async => const ['192.168.1.23'];
        SessionEmploye.empreinteConnue = 'abcd0123' * 8;
        srv = FauxServeurPrestige();
        srv.activerPointageSession({DonneesFictives.login: 'Awa KOUASSI (fictif)'});
        srv.activerAppareilsEtDemandes();
        await srv.demarrer();
        await DioClient.cookieJar.deleteAll();
        s = SessionEmploye(baseUrl: () => srv.base, coffre: _Coffre());
        expect(await s.connexion(DonneesFictives.login, DonneesFictives.motDePasse), isNull);
      }));
  tearDown(() => avecVraiHttp(() async {
        SessionEmploye.empreinteConnue = null;
        ReseauTelephone.reinitialiser();
        await srv.arreter();
        await DioClient.cookieJar.deleteAll();
      }));

  test('serveur lent : demande attendue et enregistrée', () => avecVraiHttp(() async {
        srv.latence = const Duration(milliseconds: 1500);
        final r = await s.mesDemandes.demander(n, MesDemandesApi.nouvelleCle());
        expect(r.ok, isTrue);
        expect(srv.demandesRh, hasLength(1));
      }));

  test('serveur coupé : hors réseau, jamais « enregistrée » ; au retour, même clé : une seule demande', () => avecVraiHttp(() async {
        final cle = MesDemandesApi.nouvelleCle();
        await srv.arreter();
        final a = await s.mesDemandes.demander(n, cle);
        expect((a.ok, a.horsReseau), (false, true));
        expect(a.message, isNot(contains('enregistrée :')));
        final l = await s.mesDemandes.lire();
        expect(l.type, IssueDemandesType.horsReseau);
        await s.verifierAppareil();
        expect(s.appareil, isNotNull, reason: 'dernier état gardé');
        await srv.demarrer();
        expect((await s.mesDemandes.demander(n, cle)).ok, isTrue);
        expect((await s.mesDemandes.demander(n, cle)).ok, isTrue, reason: 'même clé : même réponse');
        expect(srv.demandesRh, hasLength(1));
      }));

  test('Prestige en redémarrage (503) : « Serveur indisponible » ; réponse illisible : refus lisible', () => avecVraiHttp(() async {
        srv.routes['POST /rh/moi/demandes'] = (_) => const ReponseLocale('<html>503</html>', statut: 503);
        final a = await s.mesDemandes.demander(n, MesDemandesApi.nouvelleCle());
        expect(a.message, startsWith(MessagesServeur.indisponible));
        srv.routes['POST /rh/moi/demandes'] = (_) => const ReponseLocale('{"success":tr', entetes: {'content-type': 'application/json'});
        final b = await s.mesDemandes.demander(n, MesDemandesApi.nouvelleCle());
        expect((b.ok, b.message), (false, 'Réponse illisible du serveur (200).'));
        srv.routes['GET /rh/moi/demandes'] = (_) => const ReponseLocale('<html>Erreur</html>', statut: 500, entetes: {'content-type': 'text/html'});
        expect((await s.mesDemandes.lire()).message, 'Réponse illisible du serveur (500).');
      }));
}
