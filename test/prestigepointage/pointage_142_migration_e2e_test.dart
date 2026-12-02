// Prestige Pointage 1.4.2 — E2E : MISE À JOUR d'un appareil qui était une borne (décision du pharmacien du 02/12 :
// « cette application sera uniquement pour les employés et sur leur téléphone »). Application ENTIÈRE
// (PrestigePointageApp, initialisation de lib/main_pointage.dart) contre le faux serveur Prestige en mémoire, bornes
// de la demande 57 comprises (le serveur recalcule chaque signature). Données FICTIVES.
//  1. appareil enrôlé comme borne (1.0.0 à 1.4.1), file vide → l'écran de CONNEXION de l'employé (plus jamais le
//     terminal de la borne ni l'assistant), bouton du badge après la connexion ; identité effacée, usage « employe » ;
//  2. usage « borne » (SharedPreferences de 1.3.0 à 1.4.1) sans identité → connexion de l'employé, badge ; sans
//     adresse de serveur enregistrée → première configuration de l'employé (jamais l'assistant de la borne) ;
//  3. file NON vide → envoyée au lancement avec l'identité de la borne (signée, même identifiant), puis identité
//     effacée ; aucun bandeau ;
//  4. envoi impossible (serveur injoignable) → file et identité GARDÉES, bandeau « 2 pointage(s) de l'ancienne borne
//     en attente d'envoi » sur l'espace employé (connexion et pointage) ; retour du serveur → envoi en arrière-plan,
//     bandeau retiré, identité effacée ;
//  5. aucune donnée personnelle, badge ni secret dans les journaux (debugPrint, journal du terminal).
//  - ÉCHOUE SUR 1.4.1 : (1) ouvrait le terminal de la borne (rh_badge_champ), (2) l'assistant d'enrôlement
//    (pointage_assistant) ; ni migration ni bandeau.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/horsligne/journal/journal_terminal.dart';
import 'package:prestige_vente_app/prestigepointage/employe/pointage_employe_screen.dart';
import 'package:prestige_vente_app/prestigepointage/mode_pointage.dart';
import 'package:prestige_vente_app/prestigepointage/pointage_app.dart';
import 'package:prestige_vente_app/rh/rh_models.dart';

import 'outils/pointage_e2e.dart';
import 'pointage_employe_140_e2e_test.dart' show CoffreMemoire, telephone, toucher;

const _nomFictif = 'Awa KOUASSI (fictif)';

void main() {
  late CoffreMemoire coffreEmploye;

  setUp(() {
    coffreEmploye = CoffreMemoire();
    PointageEmployeOutils.coffre = coffreEmploye;
    PointageEmployeOutils.relance = const Duration(seconds: 20);
  });
  tearDown(() => PointageEmployeOutils.coffre = null);

  Future<PointageE2E> ancienAppareil({
    bool configure = true,
    bool identite = true,
    bool modeBorne = false,
    List<PointageBadge> file = const [],
    bool serveurCoupe = false,
  }) async {
    final e = PointageE2E();
    await e.preparer(
      configure: configure,
      borne: modeBorne,
      ancienneBorne: identite,
      fileBorne: file,
      serveurCoupe: serveurCoupe,
      intervalleAncienneBorne: const Duration(seconds: 20),
    );
    e.serveur.activerPointageSession({DonneesFictives.login: _nomFictif});
    return e;
  }

  Future<void> connecter(WidgetTester t, PointageE2E e) async {
    expect(await e.attendreQue(t, find.byKey(const Key('pe_connexion_ecran'))), isTrue);
    await t.enterText(find.byKey(const Key('pe_login')), DonneesFictives.login);
    await t.enterText(find.byKey(const Key('pe_mdp')), DonneesFictives.motDePasse);
    await toucher(t, e, 'pe_connexion');
    expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
  }

  void pasDeBorne() {
    for (final k in ['rh_badge_champ', 'pointage_assistant', 'pointage_admin', 'pe_mode_borne']) {
      expect(find.byKey(Key(k)), findsNothing, reason: k);
    }
  }

  Finder bandeau() => find.byKey(const Key('pp_bandeau_ancienne_borne'));

  testWidgets('1. borne enrôlée (1.0.0 à 1.4.1), file vide → connexion de l\'employé, badge après connexion ; identité effacée', (t) async {
    telephone(t);
    final e = await ancienAppareil();
    await e.lancer(t);
    await e.attendre(t, const Duration(seconds: 1));
    expect(await e.coffre.lire(), isNull, reason: 'file vide : identité effacée dès le lancement');
    pasDeBorne();
    expect(find.byKey(const Key('pe_serveur')), findsNothing, reason: 'adresse de la borne reprise : pas de nouvelle configuration');
    expect(find.byKey(const Key('pe_connexion_ecran')), findsOneWidget);
    expect(bandeau(), findsNothing);
    await connecter(t, e);
    expect(find.text(_nomFictif), findsOneWidget);
    await t.ensureVisible(find.byKey(const Key('pe_badge')));
    expect(find.text('Se connecter à un poste (badge)'), findsOneWidget);
    expect(find.text('Pointer mon arrivée'), findsOneWidget);
    expect(await ModePointage.lire(), ModePointage.employe);
    expect(t.takeException(), isNull);
    await e.fermer(t);
  });

  testWidgets('2. usage « borne » (préférences de 1.3.0 à 1.4.1) sans identité → connexion de l\'employé, badge ; usage remis à « employe »', (t) async {
    telephone(t);
    final e = await ancienAppareil(identite: false, modeBorne: true);
    await e.lancer(t);
    await e.attendre(t, const Duration(seconds: 1));
    pasDeBorne();
    expect(find.byKey(const Key('pointage_retour_employe')), findsNothing);
    await connecter(t, e);
    await t.ensureVisible(find.byKey(const Key('pe_badge')));
    expect(find.byKey(const Key('pe_badge')), findsOneWidget);
    expect(await ModePointage.lire(), ModePointage.employe);
    await e.fermer(t);
  });

  testWidgets('2 bis. usage « borne » sans adresse enregistrée → première configuration de l\'employé, jamais l\'assistant', (t) async {
    telephone(t);
    final e = await ancienAppareil(identite: false, modeBorne: true, configure: false);
    await e.lancer(t);
    expect(await e.attendreQue(t, find.byKey(const Key('pe_serveur'))), isTrue);
    pasDeBorne();
    expect(await ModePointage.lire(), ModePointage.employe);
    await e.fermer(t);
  });

  testWidgets('3. file NON vide : envoyée au lancement avec l\'identité de la borne (signée), puis identité effacée ; aucun bandeau', (t) async {
    telephone(t);
    final file = [
      pointageAncienneBorne('PT-ANCIENNE-0001', il: const Duration(hours: 3)),
      pointageAncienneBorne('PT-ANCIENNE-0002', il: const Duration(minutes: 40), employe: 'E3', sens: SensPointage.sortie),
    ];
    final e = await ancienAppareil(modeBorne: true, file: file);
    await e.lancer(t);
    await e.attendre(t);
    expect(e.bornes.pointages.keys.toSet(), {'PT-ANCIENNE-0001', 'PT-ANCIENNE-0002'}, reason: 'mêmes identifiants (idempotent)');
    expect(e.bornes.pointages.values.map((p) => p['borne']).toSet(), {'BORNE-E2E'}, reason: 'envoyés avec l\'identité de la borne');
    expect(e.bornes.refusSignature, 0);
    final envoi = e.serveur.recues.where((r) => r.chemin.endsWith('/borne-pointage/pointages')).toList();
    expect(envoi, hasLength(2));
    expect(envoi.every((r) => r.entete('x-borne') == 'BORNE-E2E' && (r.entete('x-borne-signature') ?? '').isNotEmpty), isTrue);
    expect([for (final p in await e.rhStore.pointages()) p.statut].toSet(), {StatutPointageBadge.envoye}, reason: 'historique gardé, marqué envoyé');
    expect(await e.coffre.lire(), isNull, reason: 'identité effacée après l\'envoi');
    expect(await ModePointage.lire(), ModePointage.employe);
    expect(PointageApp.ancienneBorne.terminee, isTrue);
    expect(bandeau(), findsNothing);
    expect(find.byKey(const Key('pe_connexion_ecran')), findsOneWidget);
    await e.fermer(t);
  });

  testWidgets('4. envoi impossible : file et identité gardées, bandeau discret ; serveur revenu → envoyée en arrière-plan, bandeau retiré', (t) async {
    telephone(t);
    final file = [
      pointageAncienneBorne('PT-ATTENTE-0001', il: const Duration(hours: 2)),
      pointageAncienneBorne('PT-ATTENTE-0002', il: const Duration(hours: 1), sens: SensPointage.sortie),
    ];
    final e = await ancienAppareil(modeBorne: true, file: file, serveurCoupe: true);
    await e.lancer(t);
    await e.attendre(t, const Duration(seconds: 3));
    pasDeBorne();
    expect(bandeau(), findsOneWidget);
    expect(find.text('2 pointage(s) de l\'ancienne borne en attente d\'envoi'), findsOneWidget);
    expect(find.byKey(const Key('pe_connexion_ecran')), findsOneWidget, reason: 'espace employé au-dessus du bandeau');
    expect(await e.coffre.lire(), isNotNull, reason: 'identité gardée tant que la file n\'est pas envoyée');
    expect(await ModePointage.lire(), ModePointage.borne);
    expect(await e.rhStore.pointages(), hasLength(2));
    expect(e.bornes.pointages, isEmpty);
    // Clavier ouvert : bandeau masqué (toute la place pour la saisie), revient à la fermeture.
    t.view.viewInsets = const FakeViewPadding(bottom: 600);
    await t.pump();
    expect(bandeau(), findsNothing);
    t.view.resetViewInsets();
    await t.pump();
    expect(bandeau(), findsOneWidget);
    // Le serveur revient : l'employé se connecte ; l'ancienne file part seule au nouvel essai (20 s ici, 1 min en vrai).
    await e.serveur.retablir();
    await e.attendre(t, const Duration(seconds: 11));
    await connecter(t, e);
    await t.ensureVisible(find.byKey(const Key('pe_badge')));
    expect(find.byKey(const Key('pe_badge')), findsOneWidget);
    final espace = t.state(find.byKey(const Key('pe_accueil')));
    await e.attendre(t, const Duration(seconds: 22));
    expect(e.bornes.pointages.keys.toSet(), {'PT-ATTENTE-0001', 'PT-ATTENTE-0002'});
    expect(bandeau(), findsNothing);
    expect(find.byKey(const Key('pe_pointage')), findsOneWidget, reason: 'l\'employé reste sur son écran');
    expect(identical(t.state(find.byKey(const Key('pe_accueil'))), espace), isTrue, reason: 'espace employé jamais reconstruit (session gardée)');
    expect(await e.coffre.lire(), isNull);
    expect(await ModePointage.lire(), ModePointage.employe);
    expect(t.takeException(), isNull);
    await e.fermer(t);
  });

  testWidgets('5. rien de personnel dans les journaux : ni nom d\'employé, ni badge, ni secret de la borne', (t) async {
    telephone(t);
    final e = await ancienAppareil(modeBorne: true, file: [pointageAncienneBorne('PT-JOURNAL-0001', employe: 'E3')]);
    final secret = base64Url.encode(e.identiteBorne!.secret).replaceAll('=', '');
    await e.lancer(t);
    await e.attendre(t);
    expect(e.bornes.pointages.keys, ['PT-JOURNAL-0001']);
    final journal = (await JournalTerminal.instance.store.lire(const JournalFiltre())).map((x) => '${x.action} ${x.motif} ${x.refLocale}').join('\n');
    for (final texte in [...e.journaux, journal]) {
      for (final interdit in ['KONE', 'Mariam', 'Employé fictif', 'B001', '04A1B2C3', secret.substring(0, 12)]) {
        expect(texte.contains(interdit), isFalse, reason: interdit);
      }
    }
    await e.fermer(t);
  });
}
