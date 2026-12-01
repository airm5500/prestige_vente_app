// Prestige Pointage 1.4.0 — E2E : retours du pharmacien du 01/12 sur le TÉLÉPHONE DE L'EMPLOYÉ. Application ENTIÈRE
// (PrestigePointageApp, initialisation de lib/main_pointage.dart) contre le faux serveur Prestige en mémoire.
//  1. connexion au design de Prestige Mobile V3 (en-tête bleu, logo, état du serveur, « Connexion », bouton ambre,
//     pied), nommée « Prestige Pointage », sans rien de la vente ;
//  2. mot de passe retenu (coché par défaut, stockage sécurisé, jamais en clair) : CONNEXION AUTOMATIQUE à l'ouverture ;
//     mot de passe changé → écran de connexion pré-rempli avec le message du serveur ; « Se déconnecter » le GARDE
//     (décision du pharmacien : un appui sur « Se connecter » suffit) ;
//  3. adresse par défaut 192.168.1.50 / 8080 / prestige (celle de Prestige Mobile), modifiable à la 1re configuration,
//     ensuite sous code administrateur ;
//  4. hors du réseau de la pharmacie : message explicite + Réessayer, distinct du mot de passe refusé ; reconnexion
//     seule quand le serveur répond de nouveau ;
//  5. sortie momentanée → retour → départ (sens et motif envoyés) ;
//  6. badge : celui du web (QR « PRESTIGE-BADGE|1|… », correction M ; Code 128 pour un badge en code-barres) lu par
//     GET v1/rh/moi/badge (demande 77), écran protégé, luminosité, masqué après le délai, rien d'écrit ni journalisé ; route
//     absente ; pas de badge. Données FICTIVES (code de badge fictif évident).
//  - ÉCHOUE SUR 1.3.0 : ni connexion automatique annoncée, ni adresse par défaut (champ vide), ni message « hors du
//    réseau de la pharmacie », ni sortie momentanée, ni bouton badge.
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/connexion/connexion_commun.dart';
import 'package:prestige_vente_app/horsligne/journal/journal_terminal.dart';
import 'package:prestige_vente_app/prestigepointage/employe/connexion_employe_screen.dart';
import 'package:prestige_vente_app/prestigepointage/employe/pointage_employe_screen.dart';
import 'package:prestige_vente_app/prestigepointage/employe/session_employe.dart';
import 'package:prestige_vente_app/prestigepointage/employe/telephone_employe.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'outils/pointage_e2e.dart';

const _nomFictif = 'Awa KOUASSI (fictif)';

/// Badge FICTIF au format du web (BadgeQr.contenu : PRESTIGE-BADGE|1|numéro|login|secret) — jamais un vrai badge.
const codeBadgeFictif = 'PRESTIGE-BADGE|1|B-FICTIF|demo.fictif|SECRET-FICTIF-DU-BADGE-000000000000000000000000';

class CoffreMemoire implements CoffreEmploye {
  ({String login, String motDePasse})? v;
  @override
  Future<({String login, String motDePasse})?> lire() async => v;
  @override
  Future<void> ecrire(String login, String motDePasse) async => v = (login: login, motDePasse: motDePasse);
  @override
  Future<void> effacer() async => v = null;
}

void telephone(WidgetTester t, [Size dp = const Size(360, 720)]) {
  t.view.physicalSize = dp * 2;
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
}

/// Installation neuve : usage par défaut, routes de la demande 51 pour le compte fictif.
Future<PointageE2E> installationNeuve({List<String>? heures}) async {
  final e = PointageE2E();
  await e.preparer(borne: false);
  e.serveur.activerPointageSession({DonneesFictives.login: _nomFictif});
  e.serveur.heuresSession = heures;
  return e;
}

Future<void> serveurPuisConnexion(WidgetTester t, PointageE2E e, {String mdp = DonneesFictives.motDePasse, bool decocher = false}) async {
  expect(await e.attendreQue(t, find.byKey(const Key('pe_serveur'))), isTrue);
  await t.enterText(find.byKey(const Key('pe_serveur_adresse')), FauxServeurPrestige.hoteMemoire);
  await t.enterText(find.byKey(const Key('pe_serveur_port')), FauxServeurPrestige.portMemoire);
  await t.tap(find.byKey(const Key('pe_serveur_suivant')));
  expect(await e.attendreQue(t, find.byKey(const Key('pe_connexion_ecran'))), isTrue);
  await t.enterText(find.byKey(const Key('pe_login')), DonneesFictives.login);
  await t.enterText(find.byKey(const Key('pe_mdp')), mdp);
  if (decocher) {
    await t.ensureVisible(find.byKey(const Key('pe_garder')));
    await t.tap(find.byKey(const Key('pe_garder')));
    await t.pump();
  }
  await t.ensureVisible(find.byKey(const Key('pe_connexion')));
  await t.tap(find.byKey(const Key('pe_connexion')));
  await e.attendre(t, const Duration(seconds: 1));
}

Future<void> relancer(WidgetTester t, PointageE2E e) async {
  await t.pumpWidget(const SizedBox());
  await e.lancer(t);
  await e.attendre(t, const Duration(seconds: 1));
}

Future<void> toucher(WidgetTester t, PointageE2E e, String cle) async {
  await t.ensureVisible(find.byKey(Key(cle)));
  await t.pump();
  await t.tap(find.byKey(Key(cle)));
  await e.attendre(t, const Duration(seconds: 1));
}

String messageDe(WidgetTester t, String cle) {
  final f = find.descendant(of: find.byKey(Key(cle)), matching: find.byType(Text), matchRoot: true);
  return f.evaluate().map((x) => (x.widget as Text).data ?? '').join(' | ');
}

String texteBouton(WidgetTester t, String cle) =>
    find.descendant(of: find.byKey(Key(cle)), matching: find.byType(Text)).evaluate().map((x) => (x.widget as Text).data ?? '').join(' ');

void main() {
  late CoffreMemoire coffre;

  setUp(() {
    coffre = CoffreMemoire();
    PointageEmployeOutils.coffre = coffre;
    PointageEmployeOutils.relance = const Duration(seconds: 20);
    PointageEmployeOutils.dureeBadge = const Duration(seconds: 60);
  });
  tearDown(() {
    PointageEmployeOutils.coffre = null;
    PointageEmployeOutils.scanner = null;
    PointageEmployeOutils.dureeBadge = const Duration(seconds: 60);
    ConnexionServices.intervalleReessai = const Duration(seconds: 10);
  });

  group('1. connexion au design de Prestige Mobile V3', () {
    testWidgets('en-tête bleu (logo, « Prestige Pointage », état du serveur), « Connexion », bouton ambre, pied ; rien de la vente', (t) async {
      telephone(t);
      final e = await installationNeuve();
      await e.lancer(t);
      expect(await e.attendreQue(t, find.byKey(const Key('pe_serveur'))), isTrue);
      await t.enterText(find.byKey(const Key('pe_serveur_adresse')), FauxServeurPrestige.hoteMemoire);
      await t.tap(find.byKey(const Key('pe_serveur_suivant')));
      expect(await e.attendreQue(t, find.byKey(const Key('pe_connexion_ecran'))), isTrue);
      await e.attendre(t, const Duration(seconds: 1));
      expect(find.byType(LogoPointage), findsOneWidget);
      expect(find.text('Prestige Pointage'), findsOneWidget);
      expect(find.byType(IndicateurServeur), findsOneWidget, reason: 'état du serveur de Prestige Mobile');
      expect(find.text('Serveur local connecté'), findsOneWidget);
      expect(find.text('Connexion'), findsOneWidget);
      expect(find.text('Saisissez vos identifiants Prestige.'), findsOneWidget);
      expect(find.text('Identifiant'), findsOneWidget);
      expect(find.text('Mot de passe'), findsOneWidget);
      expect(find.byType(PiedConnexion), findsOneWidget);
      expect(find.byKey(const Key('appeler_assistance')), findsOneWidget);
      final b = t.widget<ElevatedButton>(find.byKey(const Key('pe_connexion')));
      expect(b.style!.backgroundColor!.resolve({}), const Color(0xFFF59E0B), reason: 'bouton ambre de Prestige Mobile');
      expect(t.getSize(find.byKey(const Key('pe_connexion'))).height, 54);
      expect(find.text('Retenir le mot de passe'), findsOneWidget);
      final c = t.widget<Checkbox>(find.descendant(of: find.byKey(const Key('pe_garder')), matching: find.byType(Checkbox)));
      expect(c.value, isTrue, reason: '« Retenir le mot de passe » coché par défaut');
      for (final x in ['Prestige Mobile V3', 'Pointer (Prestige Pointage)', 'Vente', 'Clé de licence', 'Qui êtes-vous ?']) {
        expect(find.text(x), findsNothing, reason: x);
      }
      expect(t.takeException(), isNull);
      await e.fermer(t);
    });
  });

  group('2. mot de passe retenu et connexion automatique', () {
    testWidgets('1re connexion → relance : écran Pointer SANS rien ressaisir ; mot de passe jamais en clair', (t) async {
      telephone(t);
      PointageEmployeOutils.coffre = null; // vrai coffre (stockage sécurisé simulé)
      final e = await installationNeuve();
      await e.lancer(t);
      await serveurPuisConnexion(t, e);
      expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
      final sur = await const FlutterSecureStorage().readAll();
      expect(sur.values.join(), contains(DonneesFictives.motDePasse), reason: 'retenu dans le stockage sécurisé');
      final p = await SharedPreferences.getInstance();
      for (final k in p.getKeys()) {
        expect('${p.get(k)}', isNot(contains(DonneesFictives.motDePasse)), reason: '$k : jamais en clair');
      }
      final connexions = e.serveur.connexions;
      e.serveur.expirerSessions();
      await relancer(t, e);
      expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue, reason: 'connexion automatique');
      expect(e.serveur.connexions, connexions + 1);
      expect(e.journaux.join('\n'), isNot(contains(DonneesFictives.motDePasse)), reason: 'rien au journal');
      final j = await JournalTerminal.instance.lire();
      expect(j.map((x) => '${x.action} ${x.motif} ${x.refLocale} ${x.refServeur}').join(), isNot(contains(DonneesFictives.motDePasse)));
      await e.fermer(t);
    });

    testWidgets('mot de passe changé sur le serveur → connexion pré-remplie, message du serveur, mot de passe retenu effacé', (t) async {
      telephone(t);
      final e = await installationNeuve();
      await e.lancer(t);
      await serveurPuisConnexion(t, e);
      expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
      e.serveur.comptes[DonneesFictives.login] = 'nouveau-mdp-fictif';
      e.serveur.expirerSessions();
      await relancer(t, e);
      expect(await e.attendreQue(t, find.byKey(const Key('pe_connexion_ecran'))), isTrue);
      expect(t.widget<TextFormField>(find.byKey(const Key('pe_login'))).controller!.text, DonneesFictives.login, reason: 'pré-rempli');
      expect(find.byKey(const Key('pe_info_auto')), findsOneWidget);
      expect(messageDe(t, 'pe_erreur'), 'Identifiants incorrects', reason: 'message du serveur');
      expect(find.byKey(const Key('pe_hors_reseau')), findsNothing, reason: 'mot de passe refusé ≠ hors réseau');
      expect(coffre.v, isNull, reason: 'mot de passe refusé : effacé');
      await t.enterText(find.byKey(const Key('pe_mdp')), 'nouveau-mdp-fictif');
      await toucher(t, e, 'pe_connexion');
      expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
      expect(coffre.v?.motDePasse, 'nouveau-mdp-fictif');
      await e.fermer(t);
    });

    testWidgets('« Retenir le mot de passe » décoché : rien de retenu, connexion demandée à la relance', (t) async {
      telephone(t);
      final e = await installationNeuve();
      await e.lancer(t);
      await serveurPuisConnexion(t, e, decocher: true);
      expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
      expect(coffre.v, isNull);
      e.serveur.expirerSessions();
      await relancer(t, e);
      expect(await e.attendreQue(t, find.byKey(const Key('pe_connexion_ecran'))), isTrue);
      expect(find.byKey(const Key('pe_erreur')), findsNothing);
      await e.fermer(t);
    });

    testWidgets('« Se déconnecter » GARDE le mot de passe : connexion pré-remplie, un appui reconnecte ; pas d\'auto à l\'ouverture', (t) async {
      telephone(t);
      final e = await installationNeuve();
      await e.lancer(t);
      await serveurPuisConnexion(t, e);
      expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
      expect(coffre.v, isNotNull);
      await t.tap(find.byKey(const Key('pe_menu')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('pe_deconnexion')));
      await e.attendre(t);
      expect(coffre.v?.motDePasse, DonneesFictives.motDePasse, reason: 'décision du pharmacien : gardé');
      expect(find.byKey(const Key('pe_connexion_ecran')), findsOneWidget);
      expect(t.widget<TextFormField>(find.byKey(const Key('pe_login'))).controller!.text, DonneesFictives.login);
      expect(find.text('Retenu sur ce téléphone'), findsOneWidget);
      final n = e.serveur.connexions;
      await relancer(t, e);
      expect(await e.attendreQue(t, find.byKey(const Key('pe_connexion_ecran'))), isTrue);
      expect(e.serveur.connexions, n, reason: 'déconnecté par l\'employé : pas de connexion automatique');
      await toucher(t, e, 'pe_connexion');
      expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue, reason: 'un appui suffit');
      await e.fermer(t);
    });
  });

  group('3. adresse par défaut du serveur', () {
    testWidgets('1re configuration : 192.168.1.50, port 8080, application « prestige » (Prestige Mobile) ; « Changer » ensuite sous code', (t) async {
      telephone(t);
      final e = await installationNeuve();
      await e.lancer(t);
      expect(await e.attendreQue(t, find.byKey(const Key('pe_serveur'))), isTrue);
      await e.attendre(t, const Duration(milliseconds: 300));
      expect(t.widget<TextField>(find.byKey(const Key('pe_serveur_adresse'))).controller!.text, '192.168.1.50');
      expect(t.widget<TextField>(find.byKey(const Key('pe_serveur_port'))).controller!.text, '8080');
      expect(t.widget<TextField>(find.byKey(const Key('pe_serveur_appli'))).controller!.text, 'prestige');
      await serveurPuisConnexion(t, e);
      expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
      await t.tap(find.byKey(const Key('pe_menu')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('pe_deconnexion')));
      await e.attendre(t);
      final codes = e.codesAdmin;
      await t.tap(find.byKey(const Key('changer_serveur')));
      await e.attendre(t);
      expect(e.codesAdmin, codes + 1, reason: 'code administrateur demandé');
      expect(find.byKey(const Key('pe_serveur')), findsOneWidget);
      expect(t.widget<TextField>(find.byKey(const Key('pe_serveur_adresse'))).controller!.text, FauxServeurPrestige.hoteMemoire, reason: 'adresse enregistrée');
      await e.fermer(t);
    });
  });

  group('4. hors du réseau de la pharmacie', () {
    const horsReseau = 'Vous n\'êtes pas sur le réseau de la pharmacie : connectez le téléphone au Wi-Fi de l\'officine '
        '(serveur prestige.test injoignable).';

    testWidgets('1re configuration, serveur injoignable : message explicite et « Réessayer »', (t) async {
      telephone(t);
      final e = await installationNeuve();
      await e.lancer(t);
      expect(await e.attendreQue(t, find.byKey(const Key('pe_serveur'))), isTrue);
      await e.serveur.couper();
      await t.enterText(find.byKey(const Key('pe_serveur_adresse')), FauxServeurPrestige.hoteMemoire);
      await toucher(t, e, 'pe_serveur_suivant');
      expect(await e.attendreQue(t, find.byKey(const Key('pe_hors_reseau'))), isTrue);
      expect(messageDe(t, 'pe_hors_reseau_message'), horsReseau);
      expect(find.text('Hors du réseau de la pharmacie'), findsOneWidget);
      await e.serveur.retablir();
      await toucher(t, e, 'pe_reessayer_connexion');
      expect(await e.attendreQue(t, find.byKey(const Key('pe_connexion_ecran'))), isTrue);
      await e.fermer(t);
    });

    testWidgets('ouverture hors réseau : mot de passe GARDÉ, message ≠ mot de passe incorrect, Réessayer → connecté', (t) async {
      telephone(t);
      final e = await installationNeuve();
      await e.lancer(t);
      await serveurPuisConnexion(t, e);
      expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
      e.serveur.expirerSessions();
      await e.serveur.couper();
      await relancer(t, e);
      expect(await e.attendreQue(t, find.byKey(const Key('pe_hors_reseau'))), isTrue);
      expect(messageDe(t, 'pe_hors_reseau_message'), horsReseau);
      expect(find.byKey(const Key('pe_erreur')), findsNothing, reason: 'pas « mot de passe incorrect »');
      expect(coffre.v?.motDePasse, DonneesFictives.motDePasse, reason: 'mot de passe gardé');
      await e.serveur.retablir();
      await toucher(t, e, 'pe_reessayer_connexion');
      expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue, reason: 'sans rien ressaisir');
      await e.fermer(t);
    });

    testWidgets('le serveur répond de nouveau : connexion automatique sans geste', (t) async {
      telephone(t);
      ConnexionServices.intervalleReessai = const Duration(seconds: 2);
      final e = await installationNeuve();
      await e.lancer(t);
      await serveurPuisConnexion(t, e);
      expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
      e.serveur.expirerSessions();
      await e.serveur.couper();
      await relancer(t, e);
      expect(await e.attendreQue(t, find.byKey(const Key('pe_hors_reseau'))), isTrue);
      await e.serveur.retablir();
      expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage')), max: const Duration(seconds: 8)), isTrue);
      await e.fermer(t);
    });

    testWidgets('données mobiles : le message le dit', (t) async {
      telephone(t);
      final e = await installationNeuve();
      e.reseau = TypeReseau.cellulaire;
      await e.lancer(t);
      await serveurPuisConnexion(t, e);
      expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
      e.serveur.expirerSessions();
      await e.serveur.couper();
      await relancer(t, e);
      expect(await e.attendreQue(t, find.byKey(const Key('pe_hors_reseau'))), isTrue);
      expect(messageDe(t, 'pe_hors_reseau_message'), '$horsReseau Le téléphone utilise les données mobiles.');
      await e.fermer(t);
    });

    testWidgets('mot de passe incorrect : message du serveur, AUCUN encadré hors réseau', (t) async {
      telephone(t);
      final e = await installationNeuve();
      await e.lancer(t);
      await serveurPuisConnexion(t, e, mdp: 'faux-fictif');
      expect(messageDe(t, 'pe_erreur'), 'Identifiants incorrects');
      expect(find.byKey(const Key('pe_hors_reseau')), findsNothing);
      expect(coffre.v, isNull);
      await e.fermer(t);
    });

    testWidgets('Prestige en redémarrage (503) : « Serveur indisponible », pas « hors réseau »', (t) async {
      telephone(t);
      final e = await installationNeuve();
      await e.lancer(t);
      expect(await e.attendreQue(t, find.byKey(const Key('pe_serveur'))), isTrue);
      await t.enterText(find.byKey(const Key('pe_serveur_adresse')), FauxServeurPrestige.hoteMemoire);
      await toucher(t, e, 'pe_serveur_suivant');
      expect(await e.attendreQue(t, find.byKey(const Key('pe_connexion_ecran'))), isTrue);
      e.serveur.routes['POST /user/auth'] = (_) => const ReponseLocale('<html>503</html>', statut: 503);
      await t.enterText(find.byKey(const Key('pe_login')), DonneesFictives.login);
      await t.enterText(find.byKey(const Key('pe_mdp')), DonneesFictives.motDePasse);
      await toucher(t, e, 'pe_connexion');
      expect(messageDe(t, 'pe_hors_reseau_titre'), 'Serveur indisponible');
      expect(messageDe(t, 'pe_hors_reseau_message'), isNot(contains('réseau de la pharmacie')));
      await e.fermer(t);
    });

    testWidgets('pointage hors réseau : gardé en attente avec le message hors réseau (pas « injoignable » seul)', (t) async {
      telephone(t);
      final e = await installationNeuve();
      await e.lancer(t);
      await serveurPuisConnexion(t, e);
      expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
      await e.serveur.couper();
      await toucher(t, e, 'pe_pointer');
      expect(messageDe(t, 'pe_message'), startsWith(horsReseau));
      expect(messageDe(t, 'pe_message'), contains('Pointage gardé'));
      await e.fermer(t);
    });
  });

  group('5. sortie momentanée', () {
    testWidgets('arrivée → « Sortie momentanée » / « Pointer mon départ » → retour → départ ; sens et motif envoyés', (t) async {
      telephone(t);
      final e = await installationNeuve(heures: ['08:00', '12:30', '13:05', '18:00']);
      await e.lancer(t);
      await serveurPuisConnexion(t, e);
      expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
      expect(texteBouton(t, 'pe_pointer'), 'Pointer mon arrivée');
      expect(find.byKey(const Key('pe_sortie_momentanee')), findsNothing);
      await toucher(t, e, 'pe_pointer');
      expect(messageDe(t, 'pe_message'), 'Entrée enregistrée à 08:00.');
      // Après l'arrivée : deux actions claires.
      expect(texteBouton(t, 'pe_sortie_momentanee'), 'Sortie momentanée Pause, course… je reviens');
      expect(texteBouton(t, 'pe_pointer'), 'Pointer mon départ Fin de journée');
      await toucher(t, e, 'pe_sortie_momentanee');
      expect(messageDe(t, 'pe_message'), 'Sortie momentanée enregistrée à 12:30. Touchez « Pointer mon retour » en revenant.');
      final posts = e.serveur.recues.where((r) => r.methode == 'POST' && r.chemin.endsWith('/rh/moi/pointages')).toList();
      expect(posts[1].json, {'sens': 'SORTIE', 'motif': 'Sortie momentanée'}, reason: 'SORTIE + motif (ignoré par le serveur actuel)');
      expect(texteBouton(t, 'pe_pointer'), 'Pointer mon retour Fin de la sortie momentanée');
      expect(find.byKey(const Key('pe_sortie_momentanee')), findsNothing);
      expect(messageDe(t, 'pe_info_momentanee'), contains('Sortie momentanée à 12:30'));
      expect(find.text('Sortie momentanée à 12:30'), findsOneWidget, reason: 'mes pointages');
      // Relance de l'application : toujours « Pointer mon retour ».
      e.serveur.expirerSessions();
      await relancer(t, e);
      expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
      expect(texteBouton(t, 'pe_pointer'), 'Pointer mon retour Fin de la sortie momentanée');
      await toucher(t, e, 'pe_pointer');
      expect(messageDe(t, 'pe_message'), 'Retour enregistré à 13:05.');
      expect(e.serveur.recues.where((r) => r.methode == 'POST' && r.chemin.endsWith('/rh/moi/pointages')).last.json, {'sens': 'ENTREE'});
      expect(find.text('Retour à 13:05'), findsOneWidget);
      await toucher(t, e, 'pe_pointer');
      expect(messageDe(t, 'pe_message'), 'Départ enregistré à 18:00.');
      expect(e.serveur.recues.where((r) => r.methode == 'POST' && r.chemin.endsWith('/rh/moi/pointages')).last.json, {'sens': 'SORTIE'});
      expect(texteBouton(t, 'pe_pointer'), 'Pointer mon arrivée');
      expect(e.serveur.pointagesSession.map((p) => p.sens), ['ENTREE', 'SORTIE', 'ENTREE', 'SORTIE'], reason: 'deux paires : calcul du serveur intact');
      expect(t.takeException(), isNull);
      await e.fermer(t);
    });

    testWidgets('demande 78 : le serveur rend le motif → reconnu même sans la mémoire du téléphone', (t) async {
      telephone(t);
      final e = await installationNeuve(heures: ['08:00', '12:30']);
      e.serveur.motifsSession = true;
      await e.lancer(t);
      await serveurPuisConnexion(t, e);
      expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
      await toucher(t, e, 'pe_pointer');
      await toucher(t, e, 'pe_sortie_momentanee');
      (await SharedPreferences.getInstance()).remove(SessionEmploye.prefMomentanees);
      e.serveur.expirerSessions();
      await relancer(t, e);
      expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
      expect(texteBouton(t, 'pe_pointer'), 'Pointer mon retour Fin de la sortie momentanée');
      await e.fermer(t);
    });

    testWidgets('sortie momentanée hors réseau : gardée en attente comme sortie momentanée, renvoyée avec son motif', (t) async {
      telephone(t);
      final e = await installationNeuve(heures: ['08:00', '12:30']);
      await e.lancer(t);
      await serveurPuisConnexion(t, e);
      expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
      await toucher(t, e, 'pe_pointer');
      await e.serveur.couper();
      await toucher(t, e, 'pe_sortie_momentanee');
      expect(messageDe(t, 'pe_attente'), contains('Sortie momentanée touchée à'));
      expect(texteBouton(t, 'pe_pointer'), 'Pointer mon retour Fin de la sortie momentanée');
      await e.serveur.retablir();
      await toucher(t, e, 'pe_reessayer');
      final p = e.serveur.recues.where((r) => r.methode == 'POST' && r.chemin.endsWith('/rh/moi/pointages')).last;
      expect(p.json, {'sens': 'SORTIE', 'motif': 'Sortie momentanée'});
      expect(e.serveur.pointagesSession, hasLength(2));
      await e.fermer(t);
    });
  });

  group('6. badge : se connecter à un poste', () {
    Future<PointageE2E> connecte(WidgetTester t, {Map<String, dynamic>? reponse, int statut = 200}) async {
      final e = await installationNeuve();
      if (reponse != null) e.serveur.routes['GET /rh/moi/badge'] = (_) => ReponseLocale(reponse, statut: statut);
      await e.lancer(t);
      await serveurPuisConnexion(t, e);
      expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
      return e;
    }

    testWidgets('code affiché en QR, écran protégé, luminosité maximale, masqué après le délai ; jamais écrit ni journalisé', (t) async {
      telephone(t);
      PointageEmployeOutils.dureeBadge = const Duration(seconds: 5);
      final e = await connecte(t, reponse: {
        'success': true,
        'badge': true,
        'format': 'QR',
        'contenu': codeBadgeFictif,
        'numero': 'B-FICTIF',
        'expiration': '2027-12-31',
        'pinDemande': true,
        'pinDefini': true,
      });
      expect(texteBouton(t, 'pe_badge'), 'Se connecter à un poste (badge)');
      await toucher(t, e, 'pe_badge');
      expect(find.byKey(const Key('pe_badge_ecran')), findsOneWidget);
      final qr = t.widget<QrImageView>(find.byKey(const Key('pe_badge_code')));
      expect(qr.errorCorrectionLevel, QrErrorCorrectLevel.M, reason: 'comme BadgePdf du web');
      expect(messageDe(t, 'pe_badge_numero'), 'Badge n° B-FICTIF', reason: 'numéro imprimé en clair sur la carte du web');
      expect(find.textContaining('SECRET-FICTIF'), findsNothing, reason: 'jamais affiché en clair');
      expect(e.ecran, containsAllInOrder(['proteger:true', 'luminosite:1.0']));
      expect(find.text('Présentez votre badge au lecteur du poste'), findsOneWidget);
      expect(find.text('Le code PIN de votre badge sera demandé au poste.'), findsOneWidget, reason: 'pinDemande');
      expect(find.textContaining('Masqué dans'), findsOneWidget);
      await e.attendre(t, const Duration(seconds: 5));
      expect(find.byKey(const Key('pe_badge_code')), findsNothing, reason: 'masqué après le délai');
      expect(find.text('Badge masqué. Affichez-le de nouveau pour vous connecter.'), findsOneWidget);
      expect(e.ecran.last, 'luminosite:-1.0', reason: 'luminosité rendue');
      // Rien d'écrit, rien au journal.
      final p = await SharedPreferences.getInstance();
      expect(p.getKeys().map((k) => '${p.get(k)}').join(), isNot(contains('SECRET-FICTIF')));
      expect((await const FlutterSecureStorage().readAll()).values.join(), isNot(contains('SECRET-FICTIF')));
      expect(e.journaux.join('\n'), isNot(contains('SECRET-FICTIF')));
      final j = await JournalTerminal.instance.lire();
      expect(j.map((x) => '${x.action} ${x.motif} ${x.refLocale} ${x.refServeur}').join(), isNot(contains('SECRET-FICTIF')));
      // Afficher de nouveau : nouvelle lecture sur le serveur (rien gardé).
      await toucher(t, e, 'pe_badge_nouveau');
      expect(e.serveur.recues.where((r) => r.chemin.endsWith('/rh/moi/badge')), hasLength(2));
      expect(find.byKey(const Key('pe_badge_code')), findsOneWidget);
      await t.pageBack();
      await e.attendre(t, const Duration(milliseconds: 500));
      expect(e.ecran.last, 'proteger:false', reason: 'écran protégé retiré à la fermeture');
      await e.fermer(t);
    });

    testWidgets('badge imprimé en code-barres : Code 128 du numéro, comme la carte du web', (t) async {
      telephone(t);
      final e = await connecte(t, reponse: {'success': true, 'badge': true, 'format': 'CODE_BARRES', 'contenu': 'B-FICTIF-0001', 'numero': 'B-FICTIF-0001'});
      await toucher(t, e, 'pe_badge');
      expect(find.byKey(const Key('pe_badge_code')), findsOneWidget);
      expect(find.byType(QrImageView), findsNothing);
      final reste = int.parse(RegExp(r'Masqué dans (\d+) s').firstMatch(messageDe(t, 'pe_badge_reste'))!.group(1)!);
      expect(reste, inInclusiveRange(58, 60));
      expect(find.text('Le code PIN de votre badge sera demandé au poste.'), findsNothing);
      await t.pageBack();
      await e.attendre(t, const Duration(milliseconds: 500));
      await e.fermer(t);
    });

    testWidgets('application en arrière-plan : code masqué aussitôt', (t) async {
      telephone(t);
      final e = await connecte(t, reponse: {'success': true, 'badge': true, 'format': 'QR', 'contenu': codeBadgeFictif});
      await toucher(t, e, 'pe_badge');
      expect(find.byKey(const Key('pe_badge_code')), findsOneWidget);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await t.pump();
      expect(find.byKey(const Key('pe_badge_code')), findsNothing);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pageBack();
      await e.attendre(t, const Duration(milliseconds: 500));
      await e.fermer(t);
    });

    testWidgets('serveur actuel (route absente, 404) : « Disponible avec une version plus récente du serveur. »', (t) async {
      telephone(t);
      final e = await connecte(t);
      e.serveur.routes['GET /rh/moi/badge'] = (_) => FauxServeurPrestige.payara404;
      await toucher(t, e, 'pe_badge');
      expect(messageDe(t, 'pe_badge_texte'), 'Disponible avec une version plus récente du serveur.');
      expect(find.byKey(const Key('pe_badge_code')), findsNothing);
      await t.pageBack();
      await e.attendre(t, const Duration(milliseconds: 500));
      await e.fermer(t);
    });

    testWidgets('aucun badge créé (badge:false) : demandez-le à l\'administrateur', (t) async {
      telephone(t);
      final e = await connecte(t, reponse: {'success': true, 'badge': false});
      await toucher(t, e, 'pe_badge');
      expect(messageDe(t, 'pe_badge_texte'), 'Aucun badge créé pour votre compte : demandez-le à l\'administrateur.');
      await t.pageBack();
      await e.attendre(t, const Duration(milliseconds: 500));
      await e.fermer(t);
    });

    testWidgets('hors réseau : message hors réseau et Réessayer', (t) async {
      telephone(t);
      final e = await connecte(t, reponse: {'success': true, 'badge': true, 'format': 'QR', 'contenu': codeBadgeFictif});
      await e.serveur.couper();
      await toucher(t, e, 'pe_badge');
      expect(messageDe(t, 'pe_badge_texte'), contains('Vous n\'êtes pas sur le réseau de la pharmacie'));
      await e.serveur.retablir();
      await toucher(t, e, 'pe_badge_reessayer');
      expect(find.byKey(const Key('pe_badge_code')), findsOneWidget);
      await t.pageBack();
      await e.attendre(t, const Duration(milliseconds: 500));
      await e.fermer(t);
    });

    testWidgets('success:false (secret illisible) : message du serveur tel quel', (t) async {
      telephone(t);
      final e = await connecte(t, reponse: {'success': false, 'message': 'Badge à réimprimer par l\'administrateur.'});
      await toucher(t, e, 'pe_badge');
      expect(messageDe(t, 'pe_badge_texte'), 'Badge à réimprimer par l\'administrateur.');
      await t.pageBack();
      await e.attendre(t, const Duration(milliseconds: 500));
      await e.fermer(t);
    });
  });
}
