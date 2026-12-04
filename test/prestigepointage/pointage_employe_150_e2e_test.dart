// Prestige Pointage 1.5.0 — E2E : application ENTIÈRE (PrestigePointageApp) contre le faux serveur Prestige en mémoire,
// réglé comme le serveur du plan du 03/12, point 21 (PRES-/plan0312-lot-f-facture-ca-500136) :
//  1. nouveau téléphone EN ATTENTE : bandeau orange avec le message du serveur tel quel, boutons de pointage grisés,
//     « Vérifier de nouveau » ; autorisé par le responsable : bandeau parti, pointage accepté ;
//  2. téléphone RETIRÉ : bandeau rouge ; refus d'un pointage pour l'appareil (retiré entre-temps) : message tel quel,
//     rien gardé ni renvoyé ;
//  3. « Mes demandes (n en cours) » : nouvelle demande, retour à « En cours » relu, retrait confirmé dans le bouton ;
//  4. serveur ancien (sans `appareil` ni demandes) : accueil et pointage comme 1.4.3, « Mes demandes » dit
//     « Disponible avec une version plus récente du serveur. » (1.5.1 : « Les demandes RH ne sont pas encore activées
//     sur le serveur de l'officine (mise à jour du serveur nécessaire). », « Nouvelle demande » visible et désactivé) ;
//  5. rien de personnel dans les journaux (motif, nom, identifiant complet de l'appareil). Données FICTIVES.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/horsligne/journal/journal_terminal.dart';
import 'package:prestige_vente_app/prestigepointage/employe/pointage_employe_screen.dart';
import 'package:prestige_vente_app/prestigepointage/employe/session_employe.dart';

import 'pointage_employe_140_e2e_test.dart' show CoffreMemoire, installationNeuve, messageDe, serveurPuisConnexion, telephone, texteBouton, toucher;
import 'outils/pointage_e2e.dart';

final _empreinte = 'e2e15000' * 8;

bool _actif(WidgetTester t, String cle) => t.widget<ButtonStyleButton>(find.byKey(Key(cle))).onPressed != null;

void main() {
  late CoffreMemoire coffre;

  setUp(() {
    coffre = CoffreMemoire();
    PointageEmployeOutils.coffre = coffre;
    SessionEmploye.empreinteConnue = _empreinte;
  });
  tearDown(() {
    PointageEmployeOutils.coffre = null;
    SessionEmploye.empreinteConnue = null;
  });

  Future<PointageE2E> serveur03() async {
    final e = await installationNeuve();
    e.serveur.activerAppareilsEtDemandes();
    return e;
  }

  testWidgets('1. nouveau téléphone EN ATTENTE : bandeau orange, Pointer grisé, « Vérifier de nouveau » ; autorisé : pointage', (t) async {
    telephone(t);
    final e = await serveur03();
    await e.lancer(t);
    await serveurPuisConnexion(t, e);
    expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
    expect(find.byKey(const Key('pe_appareil_attente')), findsOneWidget);
    expect(messageDe(t, 'pe_appareil_message'),
        'Votre téléphone attend l\'autorisation de l\'officine : demandez au responsable de l\'autoriser (Ressources humaines, onglet « Pointage mobile »).');
    expect(_actif(t, 'pe_pointer'), isFalse, reason: 'bouton « Pointer » grisé');
    expect(_actif(t, 'pe_autre_sens'), isFalse);
    expect(e.serveur.appareils.keys, ['${DonneesFictives.login}|$_empreinte'], reason: 'enregistré au premier appel, en attente');
    await toucher(t, e, 'pe_verifier');
    expect(find.byKey(const Key('pe_appareil_attente')), findsOneWidget, reason: 'toujours en attente');
    e.serveur.changerAppareil(DonneesFictives.login, 'ACTIF');
    await toucher(t, e, 'pe_verifier');
    expect(find.byKey(const Key('pe_appareil_attente')), findsNothing);
    expect(messageDe(t, 'pe_message'), 'Téléphone autorisé : vous pouvez pointer.');
    expect(_actif(t, 'pe_pointer'), isTrue);
    await toucher(t, e, 'pe_pointer');
    expect(messageDe(t, 'pe_message'), 'Entrée enregistrée à 08:02.');
    expect(e.serveur.pointagesSession, hasLength(1));
    await e.fermer(t);
  });

  testWidgets('2. téléphone RETIRÉ : bandeau rouge ; refus pour l\'appareil : message tel quel, rien gardé ni renvoyé', (t) async {
    telephone(t);
    final e = await serveur03();
    await e.lancer(t);
    await serveurPuisConnexion(t, e);
    expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
    e.serveur.changerAppareil(DonneesFictives.login, 'ACTIF');
    await toucher(t, e, 'pe_verifier');
    // Retiré par le responsable pendant que l'écran est ouvert (bouton encore actif).
    e.serveur.changerAppareil(DonneesFictives.login, 'REVOQUE');
    await toucher(t, e, 'pe_pointer');
    expect(messageDe(t, 'pe_message'), 'Ce téléphone a été retiré par l\'officine. Demandez au responsable de le réactiver.');
    expect(find.byKey(const Key('pe_attente')), findsNothing, reason: 'rien gardé pour un nouvel envoi');
    expect(find.byKey(const Key('pe_appareil_retire')), findsOneWidget);
    final c = t.widget<Container>(find.byKey(const Key('pe_appareil_retire')));
    expect((c.decoration as BoxDecoration).color, const Color(0xFFFDECEC), reason: 'bandeau rouge');
    expect(_actif(t, 'pe_pointer'), isFalse);
    final posts = e.serveur.recues.where((r) => r.methode == 'POST' && r.chemin.endsWith('/rh/moi/pointages')).length;
    await e.attendre(t, const Duration(seconds: 25));
    expect(e.serveur.recues.where((r) => r.methode == 'POST' && r.chemin.endsWith('/rh/moi/pointages')).length, posts, reason: 'aucune relance');
    await e.fermer(t);
  });

  testWidgets('3. « Mes demandes » : nombre en cours, nouvelle demande, retour à « En cours » relu, retrait confirmé dans le bouton', (t) async {
    telephone(t);
    final e = await serveur03();
    e.serveur.demandesRh.add({
      'id': 'A-0', 'login': DonneesFictives.login, 'type': 'CONGE', 'debut': '2026-12-21', 'fin': '2026-12-24', 'demiJournee': '', 'motif': '',
      'statut': 'DEMANDE', 'demandeLe': '2026-12-01 08:00', 'decidePar': '', 'decideLe': '',
    });
    e.serveur.routesRetraitDemandes();
    await e.lancer(t);
    await serveurPuisConnexion(t, e);
    expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
    await e.attendre(t, const Duration(seconds: 1));
    expect(texteBouton(t, 'pe_demandes'), 'Mes demandes (1 en cours)');
    await toucher(t, e, 'pe_demandes');
    expect(find.text('En cours (1)'), findsOneWidget);
    await toucher(t, e, 'pd_nouvelle');
    await toucher(t, e, 'pd_type_PERMISSION');
    await toucher(t, e, 'pd_demi_APRES_MIDI');
    await t.enterText(find.byKey(const Key('pd_motif')), 'Rendez-vous fictif');
    await toucher(t, e, 'pd_envoyer');
    expect(find.text('En cours (2)'), findsOneWidget);
    expect(find.text('Demande enregistrée : elle attend d\'être validée.'), findsOneWidget);
    final recue = e.serveur.demandesRecues.single;
    expect(recue.cle, startsWith('DM-'));
    expect(recue.corps.keys.toSet(), {'type', 'debut', 'fin', 'demiJournee', 'motif'});
    await toucher(t, e, 'pd_retirer_A-0');
    expect(find.text('Confirmer le retrait ?'), findsOneWidget);
    await toucher(t, e, 'pd_retirer_A-0');
    expect(find.text('En cours (1)'), findsOneWidget);
    expect(e.serveur.demandesRh.map((d) => d['id']), ['A-1']);
    await t.pageBack();
    await e.attendre(t, const Duration(seconds: 1));
    expect(texteBouton(t, 'pe_demandes'), 'Mes demandes (1 en cours)');
    await e.fermer(t);
  });

  testWidgets('4. serveur ancien : accueil et pointage comme avant ; « Mes demandes » : demandes pas encore activées', (t) async {
    telephone(t);
    final e = await installationNeuve();
    await e.lancer(t);
    await serveurPuisConnexion(t, e);
    expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
    expect(find.byKey(const Key('pe_appareil_attente')), findsNothing);
    expect(_actif(t, 'pe_pointer'), isTrue);
    await toucher(t, e, 'pe_pointer');
    expect(messageDe(t, 'pe_message'), 'Entrée enregistrée à 08:02.');
    expect(texteBouton(t, 'pe_demandes'), 'Mes demandes');
    await toucher(t, e, 'pe_demandes');
    // 1.5.1 : phrase claire au-dessus de « Nouvelle demande », visible et désactivé (avant : bouton absent).
    expect(find.text('Les demandes RH ne sont pas encore activées sur le serveur de l\'officine (mise à jour du serveur nécessaire).'), findsOneWidget);
    expect(_actif(t, 'pd_nouvelle'), isFalse);
    await e.fermer(t);
  });

  testWidgets('5. rien de personnel dans les journaux : ni motif, ni nom, ni identifiant de l\'appareil', (t) async {
    telephone(t);
    final e = await serveur03();
    await e.lancer(t);
    await serveurPuisConnexion(t, e);
    expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
    await toucher(t, e, 'pe_demandes');
    await toucher(t, e, 'pd_nouvelle');
    await toucher(t, e, 'pd_type_MALADIE');
    await t.enterText(find.byKey(const Key('pd_motif')), 'Motif-Confidentiel-Fictif');
    await toucher(t, e, 'pd_envoyer');
    final journal = (await JournalTerminal.instance.store.lire(const JournalFiltre())).map((x) => '${x.action} ${x.motif} ${x.refLocale}').join('\n');
    for (final texte in [...e.journaux, journal]) {
      for (final interdit in ['Motif-Confidentiel-Fictif', _empreinte.substring(0, 16), 'Awa', 'KOUASSI']) {
        expect(texte.contains(interdit), isFalse, reason: interdit);
      }
    }
    await e.fermer(t);
  });
}
