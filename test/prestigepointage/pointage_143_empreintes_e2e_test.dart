// Prestige Pointage 1.4.3 — E2E : effacement des données des employés gardées par une ANCIENNE borne (décision du
// pharmacien : « oui efface les empreintes de l'ancienne borne »). Application ENTIÈRE (PrestigePointageApp) contre le
// faux serveur Prestige en mémoire. Modèles d'empreinte FICTIFS (octets évidents), données FICTIVES.
//  1. ancienne borne avec empreintes, état du partage et copie des employés, file de 2 pointages, serveur injoignable
//     → au PREMIER lancement, tout est effacé tout de suite (sans attendre la file) ; la file reste intacte (bandeau),
//     puis elle est envoyée au retour du serveur ; rien de tout cela dans les journaux ;
//  2. usage « borne » sans identité → effacé aussi ;
//  3. installation neuve → rien d'effacé ni d'écrit ; les données de Prestige Mobile ne sont pas concernées (autre
//     application : autre stockage).
//  - ÉCHOUE SUR 1.4.2 : les modèles et la copie des employés restaient sur l'appareil.
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/horsligne/journal/journal_terminal.dart';
import 'package:prestige_vente_app/prestigepointage/ancienne_borne.dart';
import 'package:prestige_vente_app/prestigepointage/employe/pointage_employe_screen.dart';
import 'package:prestige_vente_app/rh/rh_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'outils/pointage_e2e.dart';
import 'pointage_employe_140_e2e_test.dart' show CoffreMemoire, telephone;

/// Modèle d'empreinte FICTIF (base64 évident, jamais un vrai modèle).
const modeleFictif = 'TU9ERUxFLUZJQ1RJRi1FTVBSRUlOVEU=';
const empreintesFictives = '{"E1":{"modeles":["$modeleFictif"],"recueilliPar":"admin.fictif"}}';
const _employes = [EmployeRh(id: 'E1', matricule: '01', nom: 'KOUASSI', prenoms: 'Awa', badge: 'B001')];

void main() {
  setUp(() => PointageEmployeOutils.coffre = CoffreMemoire());
  tearDown(() => PointageEmployeOutils.coffre = null);

  Future<String?> modeles() => const FlutterSecureStorage().read(key: AncienneBorne.cleEmpreintes);

  testWidgets('1. ancienne borne : empreintes et employés effacés au 1er lancement, file intacte puis envoyée', (t) async {
    telephone(t);
    final e = PointageE2E();
    await e.preparer(
      configure: true,
      borne: true,
      ancienneBorne: true,
      serveurCoupe: true,
      intervalleAncienneBorne: const Duration(seconds: 20),
      stockageSecurise: {AncienneBorne.cleEmpreintes: empreintesFictives},
      prefs: {AncienneBorne.prefPartageEmpreintes: '{"etat":"actif","depuis":"2026-11-30T08:00:00"}'},
      employesBorne: _employes,
      fileBorne: [pointageAncienneBorne('PT-EMPR-0001'), pointageAncienneBorne('PT-EMPR-0002', il: const Duration(minutes: 10))],
    );
    // Effacé pendant l'initialisation, avant tout envoi (serveur injoignable).
    expect(await modeles(), isNull, reason: 'modèles d\'empreinte effacés');
    final p = await SharedPreferences.getInstance();
    expect(p.containsKey(AncienneBorne.prefPartageEmpreintes), isFalse);
    expect(p.containsKey(AncienneBorne.prefNettoyage), isFalse, reason: 'nettoyage réussi');
    expect(await e.rhStore.employes(), isEmpty, reason: 'copie des employés de la borne effacée');
    expect([for (final x in await e.rhStore.pointages()) x.statut], [StatutPointageBadge.enAttente, StatutPointageBadge.enAttente],
        reason: 'file intacte');
    expect(await e.coffre.lire(), isNotNull, reason: 'identité gardée pour envoyer la file');
    await e.lancer(t);
    await e.attendre(t, const Duration(seconds: 2));
    expect(find.text('2 pointage(s) de l\'ancienne borne en attente d\'envoi'), findsOneWidget);
    await e.serveur.retablir();
    await e.attendre(t, const Duration(seconds: 22));
    expect(e.bornes.pointages.keys.toSet(), {'PT-EMPR-0001', 'PT-EMPR-0002'}, reason: 'la file n\'avait pas besoin des modèles');
    expect(await e.coffre.lire(), isNull);
    expect(find.byKey(const Key('pp_bandeau_ancienne_borne')), findsNothing);
    final journal = (await JournalTerminal.instance.store.lire(const JournalFiltre())).map((x) => '${x.action} ${x.motif}').join('\n');
    for (final texte in [...e.journaux, journal]) {
      for (final interdit in [modeleFictif, 'KOUASSI', 'Awa', 'admin.fictif', 'B001']) {
        expect(texte.contains(interdit), isFalse, reason: interdit);
      }
    }
    await e.fermer(t);
  });

  testWidgets('2. usage « borne » sans identité : empreintes et employés effacés aussi', (t) async {
    telephone(t);
    final e = PointageE2E();
    await e.preparer(
      configure: true,
      borne: true,
      stockageSecurise: {AncienneBorne.cleEmpreintes: empreintesFictives},
      employesBorne: _employes,
    );
    expect(await modeles(), isNull);
    expect(await e.rhStore.employes(), isEmpty);
    await e.lancer(t);
    expect(await e.attendreQue(t, find.byKey(const Key('pe_connexion_ecran'))), isTrue);
    await e.fermer(t);
  });

  testWidgets('3. installation neuve : rien d\'effacé ni d\'écrit', (t) async {
    telephone(t);
    final e = PointageE2E();
    // Valeur témoin : une installation neuve n'a pas de modèles ; si elle en avait, ils ne seraient pas touchés.
    await e.preparer(stockageSecurise: {'autre_cle': 'témoin'});
    expect(await const FlutterSecureStorage().read(key: 'autre_cle'), 'témoin');
    final p = await SharedPreferences.getInstance();
    expect(p.containsKey(AncienneBorne.prefNettoyage), isFalse);
    await e.lancer(t);
    expect(await e.attendreQue(t, find.byKey(const Key('pe_serveur'))), isTrue);
    await e.fermer(t);
  });
}
