// PERFORMANCE — Prestige Pointage 1.5.0 (vrai HTTP, faux serveur réglé comme le plan du 03/12, point 21) : l'état de
// l'appareil ne coûte aucune requête de plus à l'ouverture (4 au plus, comme 1.4.1) ; « Mes demandes » : une seule
// lecture ; 300 demandes lues en moins de 100 ms ; écran des demandes (300) affiché en moins de 2 000 ms. Données fictives.
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/prestigepointage/employe/mes_demandes.dart';
import 'package:prestige_vente_app/prestigepointage/employe/mes_demandes_screen.dart';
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

Map<String, dynamic> _demande(int i) => {
      'id': 'A$i',
      'type': const ['CONGE', 'PERMISSION', 'REPOS', 'MALADIE', 'AUTRE'][i % 5],
      'debut': '2026-${(1 + i % 12).toString().padLeft(2, '0')}-10',
      'fin': '2026-${(1 + i % 12).toString().padLeft(2, '0')}-12',
      'demiJournee': '',
      'motif': 'Motif fictif $i',
      'statut': i.isEven ? 'VALIDE' : 'REFUSE',
      'resultat': i.isEven ? 'Validée' : 'Refusée',
      'jours': 3,
      'demandeLe': '2026-01-01 08:00',
      'decidePar': 'Responsable fictif',
      'decideLe': '2026-01-02 09:00',
    };

void main() {
  late FauxServeurPrestige srv;
  setUp(() => avecVraiHttp(() async {
        SharedPreferences.setMockInitialValues({});
        FlutterSecureStorage.setMockInitialValues({});
        ReseauTelephone.type = () async => TypeReseau.inconnu;
        ReseauTelephone.adresses = () async => const [];
        SessionEmploye.empreinteConnue = 'b0b0b0b0' * 8;
        srv = FauxServeurPrestige();
        srv.activerPointageSession({DonneesFictives.login: 'Awa KOUASSI (fictif)'});
        srv.activerAppareilsEtDemandes();
        await srv.demarrer();
        await DioClient.cookieJar.deleteAll();
      }));
  tearDown(() => avecVraiHttp(() async {
        SessionEmploye.empreinteConnue = null;
        ReseauTelephone.reinitialiser();
        await srv.arreter();
        await DioClient.cookieJar.deleteAll();
      }));

  test(
      'ouverture sur un serveur du 03/12 : aucune requête de plus ; « Mes demandes » : une lecture',
      () => avecVraiHttp(() async {
            final c = _Coffre()..v = (login: DonneesFictives.login, motDePasse: DonneesFictives.motDePasse);
            final s = SessionEmploye(baseUrl: () => srv.base, coffre: c);
            final avant = srv.recues.length;
            await s.demarrer();
            final n = srv.recues.length - avant;
            mesurer('Prestige Pointage 1.5.0 : ouverture (état de l\'appareil lu) — requêtes', n, seuil: 4, unite: 'requêtes');
            expect(n, lessThanOrEqualTo(4));
            expect(s.appareil, isNotNull);
            final a = srv.recues.length;
            await s.mesDemandes.lire();
            expect(srv.recues.length - a, 1);
          }));

  test('300 demandes lues en moins de 100 ms', () {
    final j = {'success': true, 'enCours': [for (var i = 0; i < 20; i++) {..._demande(i), 'statut': 'DEMANDE'}], 'traitees': [for (var i = 0; i < 280; i++) _demande(i)]};
    for (var k = 0; k < 3; k++) {
      [for (final o in j['traitees'] as List) DemandeRh.fromJson(o as Map<String, dynamic>)];
    }
    final sw = Stopwatch()..start();
    final l = [for (final o in [...j['enCours'] as List, ...j['traitees'] as List]) DemandeRh.fromJson(o as Map<String, dynamic>)];
    for (final d in l) {
      d.texteDates;
      d.texteResultat;
    }
    sw.stop();
    mesurer('Prestige Pointage 1.5.0 : 300 demandes lues', sw.elapsedMilliseconds, seuil: 100, unite: 'ms');
    expect(sw.elapsedMilliseconds, lessThan(100));
  });

  testWidgets('écran des demandes (300) affiché en moins de 2 000 ms', (t) async {
    t.view.physicalSize = const Size(720, 1280);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final api = _Api([for (var i = 0; i < 300; i++) DemandeRh.fromJson(_demande(i))]);
    final sw = Stopwatch()..start();
    await t.pumpWidget(MaterialApp(home: MesDemandesEcran(api: api)));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('pd_onglet_traitees')));
    await t.pumpAndSettle();
    sw.stop();
    expect(find.byKey(const Key('pd_demande_A0')), findsOneWidget);
    mesurer('Prestige Pointage 1.5.0 : écran des demandes (300)', sw.elapsedMilliseconds, seuil: 2000, unite: 'ms');
    expect(sw.elapsedMilliseconds, lessThan(2000));
    expect(api.lectures, 1);
  });
}

class _Api extends MesDemandesApi {
  final List<DemandeRh> traitees;
  int lectures = 0;
  _Api(this.traitees)
      : super(envoyer: (m, c, {corps, clientRef}) async => (status: 500, body: null), horsReseau: (e) async => '', reouvrir: () async => false, surLecture: (_) {});

  @override
  Future<IssueDemandes> lire() async {
    lectures++;
    return IssueDemandes(IssueDemandesType.ok, traitees: traitees, types: libellesTypesDemande.keys.toList());
  }
}
