// Prestige Pointage 1.5.1 — E2E : application ENTIÈRE (PrestigePointageApp) contre le faux serveur Prestige en mémoire.
// Retour d'un employé sur iPhone (1.5.0, build 10.2) : « je ne vois pas où créer une demande, aucun bouton ».
//  1. serveur de l'officine SANS les demandes RH (route absente, 404 : branche du plan du 03/12 pas encore installée) :
//     « Mes demandes » visible à l'accueil ; l'écran montre « Nouvelle demande » désactivé avec, juste au-dessus, « Les
//     demandes RH ne sont pas encore activées sur le serveur de l'officine (mise à jour du serveur nécessaire). » ; aucune
//     demande envoyée ;
//  2. lecture des demandes en erreur (réponse illisible du serveur) mais envoi possible : « Nouvelle demande »
//     utilisable, demande enregistrée par le serveur ;
//  3. compte sans employé : refus du serveur tel quel à la lecture ET à l'envoi ; le motif saisi n'apparaît dans aucun
//     journal. Données FICTIVES.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/horsligne/journal/journal_terminal.dart';
import 'package:prestige_vente_app/prestigepointage/employe/pointage_employe_screen.dart';
import 'package:prestige_vente_app/prestigepointage/employe/session_employe.dart';

import 'pointage_employe_140_e2e_test.dart' show CoffreMemoire, installationNeuve, messageDe, serveurPuisConnexion, telephone, texteBouton, toucher;
import 'outils/pointage_e2e.dart';

final _empreinte = 'e2e15100' * 8;
const _phrase = 'Les demandes RH ne sont pas encore activées sur le serveur de l\'officine (mise à jour du serveur nécessaire).';
const _sansEmploye = 'Votre compte n\'est rattaché à aucun employé actif : voyez le responsable RH.';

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
    e.serveur.changerAppareil(DonneesFictives.login, 'ACTIF');
    return e;
  }

  int postsDemandes(PointageE2E e) => e.serveur.recues.where((r) => r.methode == 'POST' && r.chemin.endsWith('/rh/moi/demandes')).length;

  testWidgets('1. serveur sans demandes RH : « Mes demandes » à l\'accueil, « Nouvelle demande » désactivé, phrase juste au-dessus', (t) async {
    telephone(t);
    final e = await installationNeuve();
    await e.lancer(t);
    await serveurPuisConnexion(t, e);
    expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
    expect(find.byKey(const Key('pe_demandes')), findsOneWidget, reason: 'point d\'entrée à l\'accueil');
    expect(texteBouton(t, 'pe_demandes'), 'Mes demandes');
    await toucher(t, e, 'pe_demandes');
    expect(find.byKey(const Key('pd_ecran')), findsOneWidget);
    expect(find.byKey(const Key('pd_nouvelle')), findsOneWidget, reason: 'toujours visible');
    expect(_actif(t, 'pd_nouvelle'), isFalse);
    expect(find.text(_phrase), findsOneWidget);
    expect(t.getRect(find.byKey(const Key('pd_route_absente'))).bottom, lessThanOrEqualTo(t.getRect(find.byKey(const Key('pd_nouvelle'))).top));
    await t.tap(find.byKey(const Key('pd_nouvelle')), warnIfMissed: false);
    await e.attendre(t, const Duration(milliseconds: 300));
    expect(find.byKey(const Key('pd_nouvelle_ecran')), findsNothing);
    expect(postsDemandes(e), 0);
    await e.fermer(t);
  });

  testWidgets('2. lecture en erreur (réponse illisible) : « Nouvelle demande » utilisable, demande enregistrée', (t) async {
    telephone(t);
    final e = await serveur03();
    e.serveur.routesParDefaut['GET /rh/moi/demandes'] = (r) => const ReponseLocale('<html>erreur fictive</html>');
    await e.lancer(t);
    await serveurPuisConnexion(t, e);
    expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
    await toucher(t, e, 'pe_demandes');
    expect(messageDe(t, 'pd_message'), 'Réponse illisible du serveur (200).');
    expect(find.text(_phrase), findsNothing);
    expect(_actif(t, 'pd_nouvelle'), isTrue);
    await toucher(t, e, 'pd_nouvelle');
    for (final k in ['CONGE', 'PERMISSION', 'REPOS', 'MALADIE', 'AUTRE']) {
      expect(find.byKey(Key('pd_type_$k')), findsOneWidget, reason: k);
    }
    await toucher(t, e, 'pd_type_CONGE');
    await toucher(t, e, 'pd_envoyer');
    expect(postsDemandes(e), 1);
    expect(e.serveur.demandesRh.single['type'], 'CONGE');
    expect(find.byKey(const Key('pd_nouvelle_ecran')), findsNothing, reason: 'retour à la liste');
    expect(find.text('Demande enregistrée : elle attend d\'être validée.'), findsOneWidget);
    await e.fermer(t);
  });

  testWidgets('3. compte sans employé : refus tel quel à la lecture et à l\'envoi ; aucun motif dans les journaux', (t) async {
    telephone(t);
    final e = await serveur03();
    e.serveur.routesParDefaut['GET /rh/moi/demandes'] = (r) => const ReponseLocale({'success': false, 'message': _sansEmploye, 'msg': _sansEmploye});
    e.serveur.routesParDefaut['POST /rh/moi/demandes'] = (r) => const ReponseLocale({'success': false, 'message': _sansEmploye, 'msg': _sansEmploye});
    await e.lancer(t);
    await serveurPuisConnexion(t, e);
    expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
    await toucher(t, e, 'pe_demandes');
    expect(messageDe(t, 'pd_message'), _sansEmploye);
    expect(_actif(t, 'pd_nouvelle'), isTrue);
    await toucher(t, e, 'pd_nouvelle');
    await toucher(t, e, 'pd_type_MALADIE');
    await t.enterText(find.byKey(const Key('pd_motif')), 'Motif-Confidentiel-151');
    await toucher(t, e, 'pd_envoyer');
    expect(postsDemandes(e), 1);
    expect(messageDe(t, 'pd_message_envoi'), _sansEmploye);
    final journal = (await JournalTerminal.instance.store.lire(const JournalFiltre())).map((x) => '${x.action} ${x.motif} ${x.refLocale}').join('\n');
    for (final texte in [...e.journaux, journal]) {
      expect(texte.contains('Motif-Confidentiel-151'), isFalse);
    }
    await e.fermer(t);
  });
}
