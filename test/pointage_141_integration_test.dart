// INTÉGRATION — Prestige Pointage 1.4.1 : SessionEmploye contre le faux serveur Prestige en VRAI HTTP, réglé comme le
// serveur des demandes 76 à 78 (acdf470 : date sur chaque pointage, motif gardé et rendu) :
//  - sortie momentanée → réinstallation (mémoire du téléphone vide) → « en sortie momentanée » d'après le serveur ;
//  - sortie momentanée de la veille : journée finie (arrivée proposée) ;
//  - serveur sans 76 ni 78 (ancien) : la mémoire du téléphone suffit, comme 1.4.0 ;
//  - badge (demande 77) : refus `message` tels quels, « Trop d'affichages » (limite de 10 en 15 min simulée comme
//    RhRessource.monBadge : chaque lecture compte), une seule lecture par appel (jamais de relecture automatique),
//    `expiration` null accepté. Données fictives.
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

const _code = 'PRESTIGE-BADGE|1|B-FICTIF|demo.fictif|SECRET-FICTIF-INTEGRATION-141';

String _jour(DateTime t) => '${t.year.toString().padLeft(4, '0')}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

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

  Future<void> connecte([SessionEmploye? x]) async => expect(await (x ?? s).connexion(DonneesFictives.login, DonneesFictives.motDePasse), isNull);

  /// Réinstallation : préférences effacées (mémoire des sorties momentanées comprise), nouvelle session.
  Future<SessionEmploye> reinstaller() async {
    SharedPreferences.setMockInitialValues({});
    await DioClient.cookieJar.deleteAll();
    final n = SessionEmploye(baseUrl: () => srv.base, coffre: _Coffre());
    await connecte(n);
    return n;
  }

  group('demandes 76 et 78 : état de la journée d\'après le serveur', () {
    test(
        'sortie momentanée puis RÉINSTALLATION : « Pointer mon retour » d\'après le motif rendu par le serveur',
        () => avecVraiHttp(() async {
              srv.serveurDemandes76a78();
              srv.heuresSession = ['08:00', '12:30', '13:05'];
              await connecte();
              await s.pointer(SensPointage.entree);
              await s.pointer(SensPointage.sortie, momentanee: true);
              expect(srv.motifsRecus, [null, 'Sortie momentanée']);
              final n = await reinstaller();
              expect((await SharedPreferences.getInstance()).getString(SessionEmploye.prefMomentanees), isNull, reason: 'mémoire vide');
              expect(n.pointages.last.motif, 'Sortie momentanée');
              expect(n.pointages.last.date, n.jourServeur);
              expect(n.jourDe(n.pointages.last), '');
              expect(n.etatJournee, EtatJournee.sortieMomentanee);
              expect(n.heureSortieMomentanee, '12:30');
              final r = await n.pointer(SensPointage.entree);
              expect(r.message, 'Retour enregistré à 13:05.');
              expect(n.etatJournee, EtatJournee.present);
            }));

    test(
        'sortie momentanée de la VEILLE (garde de nuit, oubli du retour) : journée finie → arrivée',
        () => avecVraiHttp(() async {
              srv.serveurDemandes76a78();
              srv.heuresSession = ['22:00', '23:30'];
              await connecte();
              await s.pointer(SensPointage.entree);
              await s.pointer(SensPointage.sortie, momentanee: true);
              final hier = DateTime.now().subtract(const Duration(days: 1));
              srv.datesSession = [_jour(hier)];
              final n = await reinstaller();
              expect(n.jourDe(n.pointages.last), 'hier');
              expect(n.estMomentanee(n.pointages.last), isTrue);
              expect(n.etatJournee, EtatJournee.absent);
              expect(n.sensPropose, SensPointage.entree);
              expect(n.heureSortieMomentanee, '');
            }));

    test(
        'départ (SORTIE sans motif) : absent, jamais « en sortie momentanée »',
        () => avecVraiHttp(() async {
              srv.serveurDemandes76a78();
              srv.heuresSession = ['08:00', '18:00'];
              await connecte();
              await s.pointer(SensPointage.entree);
              await s.pointer(SensPointage.sortie);
              final n = await reinstaller();
              expect(n.pointages.last.motif, '');
              expect(n.etatJournee, EtatJournee.absent);
            }));

    test(
        'serveur ANCIEN (ni date ni motif) : la mémoire du téléphone suffit (comme 1.4.0) ; réinstallé : départ supposé',
        () => avecVraiHttp(() async {
              srv.heuresSession = ['08:00', '12:30'];
              await connecte();
              await s.pointer(SensPointage.entree);
              await s.pointer(SensPointage.sortie, momentanee: true);
              expect(s.pointages.every((p) => p.date.isEmpty && p.motif.isEmpty), isTrue);
              expect(s.etatJournee, EtatJournee.sortieMomentanee);
              final n = await reinstaller();
              expect(n.etatJournee, EtatJournee.absent, reason: 'rien ne le dit : la sortie compte comme le départ');
            }));

    test(
        'motif de plus de 60 caractères ou entouré d\'espaces : rogné par le serveur, toujours reconnu',
        () => avecVraiHttp(() async {
              srv.serveurDemandes76a78();
              srv.heuresSession = ['08:00', '12:30'];
              await connecte();
              await s.pointer(SensPointage.entree);
              await s.pointer(SensPointage.sortie, momentanee: true);
              srv.motifsRecus[1] = '  Sortie momentanée${' (course)' * 10}  ';
              final n = await reinstaller();
              expect(n.pointages.last.motif.length, 60);
              expect(n.etatJournee, EtatJournee.sortieMomentanee);
            }));
  });

  group('demande 77 : refus du badge et limite des affichages', () {
    test(
        'limite de 10 affichages (comme RhRessource.monBadge) : une lecture par appel, la 11e dit « Trop d\'affichages » tel quel',
        () => avecVraiHttp(() async {
              await connecte();
              var lectures = 0;
              srv.routes['GET /rh/moi/badge'] = (_) {
                lectures++;
                if (lectures > 10) return const ReponseLocale({'success': false, 'message': 'Trop d\'affichages du badge. Réessayez dans 30 s.'});
                return const ReponseLocale(
                    {'success': true, 'badge': true, 'format': 'QR', 'contenu': _code, 'numero': 'B-FICTIF', 'expiration': null, 'pinDemande': false, 'pinDefini': false});
              };
              for (var i = 0; i < 10; i++) {
                expect((await s.monBadge()).type, IssueBadgeType.affiche, reason: 'expiration null acceptée');
              }
              expect(lectures, 10, reason: 'jamais de relecture automatique');
              final r = await s.monBadge();
              expect(lectures, 11);
              expect(r.type, IssueBadgeType.tropDAffichages);
              expect(r.message, 'Trop d\'affichages du badge. Réessayez dans 30 s.');
              expect(r.attente, const Duration(seconds: 30));
              expect(r.badge, isNull);
              await Future<void>.delayed(const Duration(milliseconds: 300));
              expect(lectures, 11, reason: 'aucun nouvel essai seul');
            }));

    test(
        'clé `message` (contrat du serveur) ; « Badge à réimprimer » : refus du serveur, sans nouvel essai',
        () => avecVraiHttp(() async {
              await connecte();
              srv.routes['GET /rh/moi/badge'] = (_) => const ReponseLocale({'success': false, 'message': 'Badge à réimprimer par l\'administrateur.'});
              final r = await s.monBadge();
              expect(r.type, IssueBadgeType.refusServeur);
              expect(r.message, 'Badge à réimprimer par l\'administrateur.');
              expect(srv.recues.where((x) => x.chemin.endsWith('/rh/moi/badge')), hasLength(1));
            }));

    test(
        '« Trop d\'affichages … dans 2 min. » (attente doublée) : 2 min',
        () => avecVraiHttp(() async {
              await connecte();
              srv.routes['GET /rh/moi/badge'] = (_) => const ReponseLocale({'success': false, 'message': 'Trop d\'affichages du badge. Réessayez dans 2 min.'});
              final r = await s.monBadge();
              expect(r.type, IssueBadgeType.tropDAffichages);
              expect(r.attente, const Duration(minutes: 2));
            }));

    test(
        'badge CODE_BARRES sans expiration : Code 128 du numéro ; rien d\'écrit',
        () => avecVraiHttp(() async {
              await connecte();
              srv.routes['GET /rh/moi/badge'] = (_) => const ReponseLocale(
                  {'success': true, 'badge': true, 'format': 'CODE_BARRES', 'contenu': 'B-FICTIF-0001', 'numero': 'B-FICTIF-0001', 'expiration': null, 'pinDemande': true, 'pinDefini': true});
              final r = await s.monBadge();
              expect(r.badge!.symbologie, 'CODE128');
              expect(r.badge!.pinDemande, isTrue);
              final p = await SharedPreferences.getInstance();
              expect(p.getKeys().map((k) => '${p.get(k)}').join(), isNot(contains('B-FICTIF-0001')));
            }));
  });
}
