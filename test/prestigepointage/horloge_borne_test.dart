// Prestige Pointage 1.2.0 (Prestige Mobile 5.5.0) — transmission du serveur du 24/11/2026 : HEURE DU SERVEUR FAUSSE.
// Borne enrôlée (client signé) contre le faux serveur Prestige en mémoire : le pointage (POST v1/borne-pointage/…)
// refusé en 423 `{horlogeBloquee:true, msg}` est GARDÉ en file avec le message du serveur (jamais « refusé », jamais
// « hors ligne »), l'état de la borne reste « en service » (pas une panne), aucune relance automatique ; après la
// correction : envoyé une fois, même identifiant. Données fictives uniquement.
// 1.4.2 : plus d'enrôlement ni de contrôleur de borne dans Prestige Pointage ; la borne FICTIVE est créée directement
// sur le faux serveur (identité écrite par une version précédente) et le 2e test porte sur la MIGRATION d'une ancienne
// borne (AncienneBorne) : même règle (horloge/public seulement pendant le blocage), puis file envoyée et identité
// effacée.
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/horsligne/journal/journal_terminal.dart';
import 'package:prestige_vente_app/prestigepointage/client_borne.dart';
import 'package:prestige_vente_app/prestigepointage/ancienne_borne.dart';
import 'package:prestige_vente_app/prestigepointage/identite_borne.dart';
import 'package:prestige_vente_app/prestigepointage/mode_pointage.dart';
import 'package:prestige_vente_app/rh/pointage_rh.dart';
import 'package:prestige_vente_app/rh/rh_models.dart';
import 'package:prestige_vente_app/rh/rh_store.dart';
import 'package:prestige_vente_app/serveur/horloge_serveur.dart';
import 'package:prestige_vente_app/serveur/panne_serveur.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../outils/faux_serveur_borne.dart';
import '../outils/faux_serveur_prestige.dart';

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
    final secret = List<int>.generate(32, (i) => 90 + i);
    bornes.bornes['BORNE-H'] = BorneServeur('BORNE-H', 'Borne entrée', 'ab12cd34' * 8, secret, DonneesFictives.admin);
    return IdentiteBorne(borneId: 'BORNE-H', secret: secret, empreinte: 'ab12cd34' * 8, nom: 'Borne entrée', serveur: srv.base);
  }

  test('borne : pointage refusé en 423 gardé en file avec le msg, puis envoyé une fois après correction', () async {
    final c = ClientBorne(borne());
    final n = DateTime.now();
    final rh = PointageRh(
      store: MemoryRhStore(),
      serveur: c,
      clock: () => n,
      horsLigne: () => false,
      nomTerminal: () => 'Borne entrée',
      journal: () => JournalTerminal(store: MemoryJournalStore()),
    );
    srv.horlogeBloquee = true;
    const e = EmployeRh(id: 'E1', nom: 'KOUASSI', prenoms: 'Awa', badge: 'B001');
    final res = await rh.enregistrer(BadgeAConfirmer(e, SensPointage.entree, n), SensPointage.entree);
    expect(res.issue, IssueBadge.enFile);
    expect(res.horloge, isTrue);
    expect(res.message, startsWith(FauxServeurPrestige.messageHorloge));
    expect(c.etat, EtatBorne.ok, reason: 'serveur joignable : ni hors ligne, ni « heure du terminal incorrecte »');
    expect(bornes.pointages, isEmpty);
    final b = await rh.envoyer();
    expect(b.horloge, FauxServeurPrestige.messageHorloge);
    expect(rh.enAttente, 1);
    expect(srv.refusHorloge, hasLength(2), reason: 'aucune relance automatique');

    srv.horlogeBloquee = false;
    expect((await rh.envoyer()).envoyes, 1);
    expect(bornes.pointages, hasLength(1));
    expect(rh.enAttente, 0);
  });

  test('migration d\'une ancienne borne : horloge/public lu tant que c\'est bloqué (aucune écriture rejouée), puis file envoyée et identité effacée', () async {
    SharedPreferences.setMockInitialValues({ModePointage.cle: ModePointage.borne});
    final coffre = CoffreBorneMemoire();
    await coffre.ecrire(borne());
    final store = MemoryRhStore();
    final lu = DateTime.now().subtract(const Duration(minutes: 20));
    await store.enregistrer(PointageBadge(
        id: 'PT-HORLOGE-0001', employeId: 'E1', lu: DateTime(lu.year, lu.month, lu.day, lu.hour, lu.minute), sens: SensPointage.entree, motif: 'Badge terminal Borne entrée', horsLigne: true));
    srv.horlogeBloquee = true;
    srv.etatHorloge = 'BLOQUE';
    final m = AncienneBorne(coffre: coffre, store: store, intervalle: const Duration(milliseconds: 200));
    addTearDown(m.dispose);
    await m.charger();
    expect(m.enAttente, 1);
    for (var i = 0; i < 20 && !HorlogeServeur.instance.bloquee; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(HorlogeServeur.instance.bloquee, isTrue, reason: '423 au premier envoi');
    await Future<void>.delayed(const Duration(milliseconds: 700));
    expect(srv.recuesSur('/horloge/public'), isNotEmpty, reason: 'vérification légère, sans écriture');
    expect(srv.refusHorloge, hasLength(1), reason: 'aucune écriture rejouée pendant le blocage');
    expect(m.enAttente, 1);
    expect(await coffre.lire(), isNotNull, reason: 'identité gardée tant que la file n\'est pas envoyée');
    srv.horlogeBloquee = false;
    srv.etatHorloge = 'OK';
    for (var i = 0; i < 30 && !m.terminee; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(HorlogeServeur.instance.bloquee, isFalse);
    expect(bornes.pointages.keys, ['PT-HORLOGE-0001'], reason: 'même identifiant, envoyé une fois');
    expect(m.terminee, isTrue);
    expect(m.enAttente, 0);
    expect(await coffre.lire(), isNull, reason: 'identité effacée une fois la file vide');
    expect(await ModePointage.lire(), ModePointage.employe);
  });
}
