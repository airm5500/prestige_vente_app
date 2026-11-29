// Prestige Pointage 1.2.1 (Prestige Mobile 5.6.1) — demande 73 livrée (serveur integration 936be80) : le 423
// « heure du serveur fausse » porte `msgAppli` (texte propre aux applications) à côté du `msg`. Borne enrôlée contre le
// faux serveur Prestige en mémoire, pour chaque forme du champ (présent → `msgAppli` ; "" ou absent → `msg`, comme
// en 1.2.0) : pointage gardé en file avec ce message (jamais refusé, borne « en service », aucune relance), puis envoyé
// une fois après correction ; enrôlement refusé avec ce message. Journal par catégorie seulement. Données fictives.
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/horsligne/journal/journal_terminal.dart';
import 'package:prestige_vente_app/prestigepointage/client_borne.dart';
import 'package:prestige_vente_app/prestigepointage/enrolement_borne.dart';
import 'package:prestige_vente_app/rh/pointage_rh.dart';
import 'package:prestige_vente_app/rh/rh_models.dart';
import 'package:prestige_vente_app/rh/rh_store.dart';
import 'package:prestige_vente_app/serveur/horloge_serveur.dart';
import 'package:prestige_vente_app/serveur/panne_serveur.dart';

import '../outils/faux_serveur_borne.dart';
import '../outils/faux_serveur_prestige.dart';

const _appli = 'Opération refusée : l\'heure du serveur Prestige est fausse (texte fictif des applications).';
const _msg = FauxServeurPrestige.messageHorloge;
const _variantes = [('présent', _appli, _appli), ('vide', '', _msg), ('absent', null, _msg)];

void main() {
  late FauxServeurPrestige srv;
  late FauxBornes bornes;

  setUp(() async {
    srv = FauxServeurPrestige()..installerEnMemoire();
    bornes = FauxBornes(srv);
    SondeDeploiement.vider();
    HorlogeServeur.instance.reinitialiser();
    await DioClient.cookieJar.deleteAll();
  });
  tearDown(() async {
    srv.desinstaller();
    await DioClient.cookieJar.deleteAll();
  });

  Future<ResultatEnrolement> enroler() => EnrolementBorne().enroler(
      baseUrl: srv.base, login: DonneesFictives.admin, motDePasse: DonneesFictives.motDePasseAdmin, nom: 'Borne entrée', empreinte: 'ab12cd34' * 8);

  for (final (nom, appli, attendu) in _variantes) {
    test('msgAppli $nom : pointage de la borne gardé en file avec ce message, puis envoyé une fois', () async {
      final r = await enroler();
      expect(r.reussi, isTrue, reason: r.message);
      final c = ClientBorne(r.identite!);
      final n = DateTime.now();
      final store = MemoryJournalStore();
      final rh = PointageRh(
        store: MemoryRhStore(),
        serveur: c,
        clock: () => n,
        horsLigne: () => false,
        nomTerminal: () => 'Borne entrée',
        journal: () => JournalTerminal(store: store),
      );
      srv
        ..msgAppliHorloge = appli
        ..horlogeBloquee = true;
      const e = EmployeRh(id: 'E1', nom: 'KOUASSI', prenoms: 'Awa', badge: 'B001');
      final res = await rh.enregistrer(BadgeAConfirmer(e, SensPointage.entree, n), SensPointage.entree);
      expect(res.issue, IssueBadge.enFile);
      expect(res.horloge, isTrue);
      expect(res.message, startsWith(attendu));
      expect(c.etat, EtatBorne.ok);
      final b = await rh.envoyer();
      expect(b.horloge, attendu);
      expect(rh.enAttente, 1);
      expect(srv.refusHorloge, hasLength(2), reason: 'aucune relance automatique');
      final l = (await store.lire(const JournalFiltre())).map((x) => '${x.action} ${x.motif}').join('\n');
      expect(l, isNot(contains('texte fictif des applications')));
      expect(l, isNot(contains('administrateur doit')));

      srv.horlogeBloquee = false;
      expect((await rh.envoyer()).envoyes, 1);
      expect(bornes.pointages, hasLength(1));
    });

    test('msgAppli $nom : enrôlement refusé en 423 avec ce message', () async {
      srv
        ..msgAppliHorloge = appli
        ..horlogeBloquee = true;
      final r = await enroler();
      expect(r.reussi, isFalse);
      expect(r.message, attendu);
    });
  }
}
