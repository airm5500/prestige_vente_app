// PERFORMANCE — Prestige Pointage 1.4.0 (vrai HTTP, faux serveur local) : connexion automatique à l'ouverture en
// 4 requêtes au plus (auth, rh/moi ×2, rh/moi/pointages) et en moins de 2 s ; badge : UNE requête par affichage quand le
// serveur a la route (GET v1/rh/moi/badge), une aussi sur le serveur actuel (404). Données fictives.
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/prestigepointage/employe/session_employe.dart';
import 'package:prestige_vente_app/prestigepointage/employe/telephone_employe.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../outils/faux_serveur_prestige.dart';
import '../outils/performance.dart';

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
  setUp(() => avecVraiHttp(() async {
        SharedPreferences.setMockInitialValues({});
        FlutterSecureStorage.setMockInitialValues({});
        ReseauTelephone.type = () async => TypeReseau.inconnu;
        ReseauTelephone.adresses = () async => const [];
        srv = FauxServeurPrestige();
        srv.activerPointageSession({DonneesFictives.login: 'Awa KOUASSI (fictif)'});
        await srv.demarrer();
        await DioClient.cookieJar.deleteAll();
      }));
  tearDown(() => avecVraiHttp(() async {
        ReseauTelephone.reinitialiser();
        await srv.arreter();
        await DioClient.cookieJar.deleteAll();
      }));

  test(
      'connexion automatique à l\'ouverture : requêtes et temps',
      () => avecVraiHttp(() async {
            final c = _Coffre()..v = (login: DonneesFictives.login, motDePasse: DonneesFictives.motDePasse);
            final s = SessionEmploye(baseUrl: () => srv.base, coffre: c);
            final avant = srv.recues.length;
            final sw = Stopwatch()..start();
            await s.demarrer();
            sw.stop();
            expect(s.etat, EtatEmploye.pret);
            final r = srv.recues.skip(avant).map((x) => '${x.methode} ${x.chemin.split('/api/v1').last}').toList();
            mesurer('Prestige Pointage : ouverture → écran Pointer (connexion automatique)', sw.elapsedMilliseconds, seuil: 2000, unite: 'ms');
            mesurer('Prestige Pointage : connexion automatique — requêtes', r.length, seuil: 4, unite: 'requêtes', detail: r.join(', '));
            expect(r.length, lessThanOrEqualTo(4));
          }));

  test(
      'badge : une requête par affichage (route présente comme absente)',
      () => avecVraiHttp(() async {
            final s = SessionEmploye(baseUrl: () => srv.base, coffre: _Coffre());
            expect(await s.connexion(DonneesFictives.login, DonneesFictives.motDePasse), isNull);
            srv.routes['GET /rh/moi/badge'] = (_) =>
                const ReponseLocale({'success': true, 'badge': true, 'format': 'QR', 'contenu': 'PRESTIGE-BADGE|1|B-FICTIF|demo.fictif|SECRET-FICTIF-PERF'});
            var avant = srv.recues.length;
            final sw = Stopwatch()..start();
            expect((await s.monBadge()).type, IssueBadgeType.affiche);
            sw.stop();
            mesurer('Prestige Pointage : lecture du badge', sw.elapsedMilliseconds, seuil: 1000, unite: 'ms');
            expect(srv.recues.length - avant, 1);
            srv.routes['GET /rh/moi/badge'] = (_) => FauxServeurPrestige.payara404;
            avant = srv.recues.length;
            expect((await s.monBadge()).type, IssueBadgeType.routeAbsente);
            final n = srv.recues.skip(avant).where((x) => !x.chemin.endsWith('/officine')).length;
            mesurer('Prestige Pointage : badge sur le serveur actuel — requêtes', n, seuil: 1, unite: 'requêtes');
            expect(n, 1);
          }));
}
