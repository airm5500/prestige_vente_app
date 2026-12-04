// INTÉGRATION — Prestige Pointage 1.5.0 : SessionEmploye contre le faux serveur Prestige en VRAI HTTP, réglé comme le
// serveur du plan du 03/12, point 21 (PRES-/plan0312-lot-f-facture-ca-500136 : RhRessource.appareil / moi /
// pointerPourMoi / mesDemandes / demanderPourMoi / annulerMaDemande, MobileServiceImpl, RhServiceImpl) :
//  - X-Appareil = empreinte de l'appareil (celle de v1/appareil/nom) et X-Appareil-Nom (ASCII) sur TOUS les appels
//    v1/rh/moi*, jamais sur v1/user/auth ; à défaut d'empreinte, un identifiant gardé sur le téléphone (stable) ;
//  - nouvel appareil EN_ATTENTE : pointage refusé (message tel quel, rien de gardé, aucune relance) ; autorisé par le
//    responsable : « Vérifier de nouveau » puis pointage accepté ; retiré : refus ;
//  - serveur ancien (sans `appareil`) : comme 1.4.3 ;
//  - demandes : lecture, envoi (une clé par demande, la même après une coupure : une seule demande), chevauchement
//    refusé tel quel, retrait ; route absente (404). Données fictives.
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/prestigepointage/employe/mes_demandes.dart';
import 'package:prestige_vente_app/prestigepointage/employe/session_employe.dart';
import 'package:prestige_vente_app/prestigepointage/employe/telephone_employe.dart';
import 'package:prestige_vente_app/rh/rh_models.dart';
import 'package:prestige_vente_app/serveur/nom_appareil.dart';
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

final _empreinte = '5eed1234' * 8;
const _login = DonneesFictives.login;

void main() {
  late FauxServeurPrestige srv;
  late SessionEmploye s;

  setUp(() => avecVraiHttp(() async {
        SharedPreferences.setMockInitialValues({});
        FlutterSecureStorage.setMockInitialValues({});
        ReseauTelephone.type = () async => TypeReseau.inconnu;
        ReseauTelephone.adresses = () async => const [];
        SessionEmploye.empreinteConnue = _empreinte;
        NomAppareil.reinitialiser();
        NomAppareil.instance.enregistrerEnMemoire('Téléphone de la caisse');
        srv = FauxServeurPrestige();
        srv.activerPointageSession({_login: 'Awa KOUASSI (fictif)'});
        srv.activerAppareilsEtDemandes();
        await srv.demarrer();
        await DioClient.cookieJar.deleteAll();
        s = SessionEmploye(baseUrl: () => srv.base, coffre: _Coffre());
      }));
  tearDown(() => avecVraiHttp(() async {
        SessionEmploye.empreinteConnue = null;
        ReseauTelephone.reinitialiser();
        await srv.arreter();
        await DioClient.cookieJar.deleteAll();
      }));

  Future<void> connecte([SessionEmploye? x]) async => expect(await (x ?? s).connexion(_login, DonneesFictives.motDePasse), isNull);

  test(
      'en-têtes de l\'appareil sur TOUS les appels v1/rh/moi*, jamais sur la connexion',
      () => avecVraiHttp(() async {
            await connecte();
            srv.changerAppareil(_login, 'ACTIF');
            await s.verifierAppareil();
            await s.mesDemandes.lire();
            expect((await s.pointer(SensPointage.entree)).ok, isTrue);
            final moi = srv.recues.where((r) => r.chemin.contains('/rh/moi')).toList();
            expect({for (final r in moi) '${r.methode} ${r.chemin.split('/api/v1').last}'},
                {'GET /rh/moi', 'GET /rh/moi/pointages', 'GET /rh/moi/demandes', 'POST /rh/moi/pointages'});
            for (final r in moi) {
              expect(r.entete('x-appareil'), _empreinte);
              expect(r.entete('x-appareil-nom'), 'Telephone de la caisse');
            }
            for (final r in srv.recues.where((r) => !r.chemin.contains('/rh/moi'))) {
              expect(r.entete('x-appareil'), isNull, reason: r.chemin);
            }
            expect(srv.nomsAppareilsRecus['$_login|$_empreinte'], 'Telephone de la caisse');
          }));

  test(
      'nouvel appareil EN ATTENTE : refus tel quel, rien gardé ; autorisé : « Vérifier de nouveau » puis pointage',
      () => avecVraiHttp(() async {
            await connecte();
            expect(s.appareil!.statut, 'EN_ATTENTE');
            expect(s.appareilBloque, isTrue);
            expect(s.appareil!.message, startsWith('Votre téléphone attend l\'autorisation de l\'officine'));
            // Appel forcé (le bouton est grisé) : rien n'est envoyé, message du serveur.
            final a = await s.pointer(SensPointage.entree);
            expect((a.ok, a.enAttente), (false, false));
            expect(a.message, s.appareil!.message);
            expect(srv.pointagesSession, isEmpty);
            // Le responsable autorise le téléphone.
            srv.changerAppareil(_login, 'ACTIF');
            await s.verifierAppareil();
            expect(s.appareilBloque, isFalse);
            final b = await s.pointer(SensPointage.entree);
            expect(b.ok, isTrue);
            expect(srv.pointagesSession.single.login, _login);
          }));

  test(
      'refus du POST pour l\'appareil (retiré entre-temps) : message tel quel, état relu, rien en file, aucune relance',
      () => avecVraiHttp(() async {
            await connecte();
            srv.changerAppareil(_login, 'ACTIF');
            await s.verifierAppareil();
            expect(s.appareilBloque, isFalse);
            srv.changerAppareil(_login, 'REVOQUE');
            final r = await s.pointer(SensPointage.entree);
            expect(r.message, 'Ce téléphone a été retiré par l\'officine. Demandez au responsable de le réactiver.');
            expect((r.ok, r.enAttente, s.attente), (false, false, null));
            expect(s.appareil!.retire, isTrue, reason: 'état relu pour le bandeau rouge');
            final posts = srv.recues.where((x) => x.methode == 'POST' && x.chemin.endsWith('/rh/moi/pointages')).length;
            expect(await s.renvoyerAttente(), isNull);
            expect(srv.recues.where((x) => x.methode == 'POST' && x.chemin.endsWith('/rh/moi/pointages')).length, posts);
          }));

  test(
      'sans empreinte : identifiant de repli gardé sur le téléphone, le même à la connexion suivante',
      () => avecVraiHttp(() async {
            SessionEmploye.empreinteConnue = null;
            await connecte();
            final id = s.identifiantAppareil;
            expect(id, startsWith('PP-'));
            await s.deconnecter();
            final n = SessionEmploye(baseUrl: () => srv.base, coffre: _Coffre());
            await connecte(n);
            expect(n.identifiantAppareil, id);
            expect(srv.appareils.keys, ['$_login|$id'], reason: 'un seul appareil enregistré');
          }));

  test(
      'serveur ancien (sans objet `appareil`) : rien de bloqué, pointage comme avant',
      () => avecVraiHttp(() async {
            final ancien = FauxServeurPrestige()..activerPointageSession({_login: 'Awa KOUASSI (fictif)'});
            await ancien.demarrer();
            addTearDown(() => avecVraiHttp(() => ancien.arreter()));
            await DioClient.cookieJar.deleteAll();
            final x = SessionEmploye(baseUrl: () => ancien.base, coffre: _Coffre());
            expect(await x.connexion(_login, DonneesFictives.motDePasse), isNull);
            expect((x.appareil, x.appareilBloque), (null, false));
            expect((await x.pointer(SensPointage.entree)).ok, isTrue);
            // 1.5.1 : phrase de la route absente (avant : « Disponible avec une version plus récente du serveur. »).
            expect((await x.mesDemandes.lire()).message,
                'Les demandes RH ne sont pas encore activées sur le serveur de l\'officine (mise à jour du serveur nécessaire).');
          }));

  test(
      'demandes : envoi (une clé), coupure puis nouvel essai avec la MÊME clé = une seule demande ; chevauchement ; retrait',
      () => avecVraiHttp(() async {
            await connecte();
            expect((await s.mesDemandes.lire()).enCours, isEmpty);
            final n = NouvelleDemande(type: 'PERMISSION', debut: DateTime(2026, 12, 10), fin: DateTime(2026, 12, 10), demiJournee: 'APRES_MIDI', motif: 'Rendez-vous fictif');
            // Première tentative : la demande est enregistrée puis la connexion tombe avant la réponse.
            final route = srv.routesParDefaut['POST /rh/moi/demandes']!;
            var coupe = true;
            srv.routes['POST /rh/moi/demandes'] = (r) async {
              final rep = await route(r);
              if (coupe) {
                coupe = false;
                await srv.arreter();
              }
              return rep;
            };
            final cle = MesDemandesApi.nouvelleCle();
            final a = await s.mesDemandes.demander(n, cle);
            expect((a.ok, a.horsReseau), (false, true));
            await srv.demarrer();
            final b = await s.mesDemandes.demander(n, cle);
            expect((b.ok, b.message), (true, 'Demande enregistrée : elle attend d\'être validée.'));
            expect(srv.demandesRh, hasLength(1), reason: 'une seule demande');
            expect(srv.demandesRecues.map((x) => x.cle).toSet(), {cle});
            expect(srv.demandesRecues.first.corps, {'type': 'PERMISSION', 'debut': '2026-12-10', 'fin': '2026-12-10', 'demiJournee': 'APRES_MIDI', 'motif': 'Rendez-vous fictif'});
            final l = await s.mesDemandes.lire();
            expect(s.demandesEnCours, 1);
            expect(l.enCours.single.texteResultat, 'En attente');
            final c = await s.mesDemandes.demander(NouvelleDemande(type: 'CONGE', debut: DateTime(2026, 12, 9), fin: DateTime(2026, 12, 12)), MesDemandesApi.nouvelleCle());
            expect(c.message, 'Chevauche une absence déjà saisie : PERMISSION du 10/12/2026 au 10/12/2026.');
            final d = await s.mesDemandes.retirer(l.enCours.single.id);
            expect((d.ok, d.message), (true, 'Demande retirée.'));
            expect((await s.mesDemandes.lire()).enCours, isEmpty);
            expect(s.demandesEnCours, 0);
          }));

  test(
      'demandes traitées : validée / refusée, décidée par et le ; retrait d\'une demande décidée refusé tel quel',
      () => avecVraiHttp(() async {
            srv.demandesRh.addAll([
              {'id': 'A-V', 'login': _login, 'type': 'CONGE', 'debut': '2026-11-02', 'fin': '2026-11-06', 'demiJournee': '', 'motif': '', 'statut': 'VALIDE',
                'demandeLe': '2026-10-20 08:30', 'decidePar': 'Jean TRAORE (fictif)', 'decideLe': '2026-10-21 11:02'},
              {'id': 'A-R', 'login': _login, 'type': 'REPOS', 'debut': '2026-11-20', 'fin': '2026-11-20', 'demiJournee': 'MATIN', 'motif': '', 'statut': 'REFUSE',
                'demandeLe': '2026-11-18 08:30', 'decidePar': 'Jean TRAORE (fictif)', 'decideLe': '2026-11-19 09:00'},
            ]);
            srv.routesRetraitDemandes();
            await connecte();
            final l = await s.mesDemandes.lire();
            expect([for (final d in l.traitees) (d.id, d.texteResultat, d.decidePar, d.decideLe)], [
              ('A-R', 'Refusée', 'Jean TRAORE (fictif)', '2026-11-19 09:00'),
              ('A-V', 'Validée', 'Jean TRAORE (fictif)', '2026-10-21 11:02'),
            ]);
            expect((await s.mesDemandes.retirer('A-V')).message, 'Seule une de vos demandes non encore décidée peut être retirée.');
          }));
}
