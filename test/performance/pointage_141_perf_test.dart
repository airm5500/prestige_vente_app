// PERFORMANCE — Prestige Pointage 1.4.1 (vrai HTTP, faux serveur réglé comme acdf470) : la lecture de date et motif
// ne coûte aucune requête de plus (ouverture : 4 au plus) ; état de la journée et jours (« hier ») sur 500
// pointages en moins de 100 ms (l'écran en montre une dizaine) ; limite des affichages : 11 gestes = 11 lectures, jamais plus. Données fictives.
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/prestigepointage/employe/session_employe.dart';
import 'package:prestige_vente_app/prestigepointage/employe/telephone_employe.dart';
import 'package:prestige_vente_app/rh/rh_models.dart';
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
        srv.serveurDemandes76a78();
        await srv.demarrer();
        await DioClient.cookieJar.deleteAll();
      }));
  tearDown(() => avecVraiHttp(() async {
        ReseauTelephone.reinitialiser();
        await srv.arreter();
        await DioClient.cookieJar.deleteAll();
      }));

  test(
      'ouverture sur un serveur 76-78 : aucune requête de plus',
      () => avecVraiHttp(() async {
            final c = _Coffre()..v = (login: DonneesFictives.login, motDePasse: DonneesFictives.motDePasse);
            final s = SessionEmploye(baseUrl: () => srv.base, coffre: c);
            final avant = srv.recues.length;
            await s.demarrer();
            final n = srv.recues.length - avant;
            mesurer('Prestige Pointage 1.4.1 : ouverture (date et motif lus) — requêtes', n, seuil: 4, unite: 'requêtes');
            expect(n, lessThanOrEqualTo(4));
          }));

  test('état de la journée, jours et sorties momentanées sur 500 pointages', () {
    final s = SessionEmploye(baseUrl: () => '', horloge: () => DateTime(2026, 12, 1, 13, 10));
    final l = [
      for (var i = 0; i < 500; i++)
        PointageMobile(
            heure: '${(i % 24).toString().padLeft(2, '0')}:00',
            sens: i.isEven ? SensPointage.entree : SensPointage.sortie,
            date: i < 250 ? '2026-11-30' : '2026-12-01',
            motif: i % 4 == 1 ? 'Sortie momentanée' : ''),
    ];
    // Mise en route (compilation à la volée) hors mesure, comme les autres mesures de performance.
    for (final p in l.take(50)) {
      s.jourDe(p);
      s.estMomentanee(p);
    }
    final sw = Stopwatch()..start();
    var hier = 0, momentanees = 0;
    for (final p in l) {
      if (s.jourDe(p) == 'hier') hier++;
      if (s.estMomentanee(p) && s.duJour(p)) momentanees++;
    }
    sw.stop();
    expect(hier, 250);
    expect(momentanees, 62);
    mesurer('Prestige Pointage 1.4.1 : jours et sorties momentanées (500 pointages)', sw.elapsedMilliseconds, seuil: 100, unite: 'ms');
  });

  test(
      'limite des affichages : 11 gestes = 11 lectures (aucune relecture)',
      () => avecVraiHttp(() async {
            final s = SessionEmploye(baseUrl: () => srv.base, coffre: _Coffre());
            expect(await s.connexion(DonneesFictives.login, DonneesFictives.motDePasse), isNull);
            var lectures = 0;
            srv.routes['GET /rh/moi/badge'] = (_) => ++lectures > 10
                ? const ReponseLocale({'success': false, 'message': 'Trop d\'affichages du badge. Réessayez dans 30 s.'})
                : const ReponseLocale({'success': true, 'badge': true, 'format': 'CODE_BARRES', 'contenu': 'B-FICTIF', 'numero': 'B-FICTIF', 'expiration': null});
            for (var i = 0; i < 11; i++) {
              await s.monBadge();
            }
            mesurer('Prestige Pointage 1.4.1 : 11 affichages du badge — lectures', lectures, seuil: 11, unite: 'requêtes');
            expect(lectures, 11);
          }));
}
