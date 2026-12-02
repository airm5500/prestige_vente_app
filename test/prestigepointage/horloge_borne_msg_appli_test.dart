// Prestige Pointage 1.2.1 (Prestige Mobile 5.6.1) — demande 73 livrée (serveur integration 936be80) : le 423
// « heure du serveur fausse » porte `msgAppli` (texte propre aux applications) à côté du `msg`. Borne enrôlée contre le
// faux serveur Prestige en mémoire, pour chaque forme du champ (présent → `msgAppli` ; "" ou absent → `msg`, comme
// en 1.2.0) : pointage gardé en file avec ce message (jamais refusé, borne « en service », aucune relance), puis envoyé
// une fois après correction ; enrôlement refusé avec ce message. Journal par catégorie seulement. Données fictives.
// 1.4.2 : plus d'enrôlement dans Prestige Pointage : la borne FICTIVE est créée directement sur le faux serveur
// (identité d'une ancienne borne, dont la file est envoyée par la migration) ; les 3 tests « enrôlement refusé en 423 »
// sont retirés avec EnrolementBorne.
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/horsligne/journal/journal_terminal.dart';
import 'package:prestige_vente_app/prestigepointage/client_borne.dart';
import 'package:prestige_vente_app/prestigepointage/identite_borne.dart';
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

  /// Borne FICTIVE enrôlée par une version précédente : connue du serveur, identité locale.
  IdentiteBorne borne() {
    final secret = List<int>.generate(32, (i) => 60 + i);
    bornes.bornes['BORNE-M'] = BorneServeur('BORNE-M', 'Borne entrée', 'ab12cd34' * 8, secret, DonneesFictives.admin);
    return IdentiteBorne(borneId: 'BORNE-M', secret: secret, empreinte: 'ab12cd34' * 8, nom: 'Borne entrée', serveur: srv.base);
  }

  for (final (nom, appli, attendu) in _variantes) {
    test('msgAppli $nom : pointage de la borne gardé en file avec ce message, puis envoyé une fois', () async {
      final c = ClientBorne(borne());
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

  }
}
