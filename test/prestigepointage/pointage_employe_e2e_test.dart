// Prestige Pointage 1.3.0 — E2E : TÉLÉPHONE DE L'EMPLOYÉ (retour du pharmacien du 30/11 : « une application de
// pointage seule, installée sur le téléphone de chaque employé, juste pour pointer »). Application ENTIÈRE
// (PrestigePointageApp, initialisation de lib/main_pointage.dart) contre le faux serveur Prestige en mémoire, routes
// de la demande 51 (GET v1/rh/moi, GET / POST v1/rh/moi/pointages + X-Client-Ref).
//  - ÉCHOUE SUR 1.2.1 : l'installation neuve ouvrait l'assistant d'enrôlement de la BORNE (compte administrateur,
//    badge / empreinte), aucun parcours employé, aucun bouton « Pointer mon arrivée » ;
//  - serveur (une fois) → connexion avec SES identifiants → écran unique (nom, heure du serveur, gros bouton,
//    pointages des 16 h, déconnexion) ; aucune vente, aucun menu de Prestige Mobile ;
//  - le bouton réagit TOUJOURS (succès, refus du serveur, réseau coupé → en attente, même X-Client-Ref au renvoi) ;
//  - « Rester connecté » : réouverture directe. 1.4.2 : plus de borne dans Prestige Pointage (aucun menu) ; une
//    borne déjà enrôlée s'ouvre sur l'espace employé. Données FICTIVES.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/prestigepointage/employe/pointage_employe_screen.dart';
import 'package:prestige_vente_app/prestigepointage/employe/session_employe.dart';
import 'package:prestige_vente_app/prestigepointage/mode_pointage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'outils/pointage_e2e.dart';

const _nomFictif = 'Awa KOUASSI (fictif)';

class _CoffreMemoire implements CoffreEmploye {
  ({String login, String motDePasse})? v;
  @override
  Future<({String login, String motDePasse})?> lire() async => v;
  @override
  Future<void> ecrire(String login, String motDePasse) async => v = (login: login, motDePasse: motDePasse);
  @override
  Future<void> effacer() async => v = null;
}

void main() {
  late _CoffreMemoire coffre;

  void telephone(WidgetTester t, [Size dp = const Size(360, 720)]) {
    t.view.physicalSize = dp * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
  }

  setUp(() {
    coffre = _CoffreMemoire();
    PointageEmployeOutils.coffre = coffre;
    PointageEmployeOutils.relance = const Duration(seconds: 20);
  });
  tearDown(() {
    PointageEmployeOutils.coffre = null;
    PointageEmployeOutils.scanner = null;
  });

  /// Installation neuve : usage par défaut, routes de la demande 51 pour le compte fictif ; Date HTTP du serveur.
  Future<PointageE2E> neuve({Map<String, Object> prefs = const {}}) async {
    final e = PointageE2E();
    await e.preparer(borne: false, prefs: prefs);
    e.serveur.activerPointageSession({DonneesFictives.login: _nomFictif});
    final base = e.serveur.routesParDefaut['GET /rh/moi/pointages']!;
    e.serveur.routes['GET /rh/moi/pointages'] = (r) async {
      final x = await base(r);
      return ReponseLocale(x.corps, statut: x.statut, entetes: {...x.entetes, 'date': 'Mon, 30 Nov 2026 07:58:30 GMT'});
    };
    return e;
  }

  Future<void> serveurPuisConnexion(WidgetTester t, PointageE2E e, {String mdp = DonneesFictives.motDePasse}) async {
    expect(await e.attendreQue(t, find.byKey(const Key('pe_serveur'))), isTrue, reason: 'installation neuve : parcours employé');
    await t.enterText(find.byKey(const Key('pe_serveur_adresse')), FauxServeurPrestige.hoteMemoire);
    await t.enterText(find.byKey(const Key('pe_serveur_port')), FauxServeurPrestige.portMemoire);
    await t.tap(find.byKey(const Key('pe_serveur_suivant')));
    expect(await e.attendreQue(t, find.byKey(const Key('pe_connexion_ecran'))), isTrue);
    await t.enterText(find.byKey(const Key('pe_login')), DonneesFictives.login);
    await t.enterText(find.byKey(const Key('pe_mdp')), mdp);
    await t.tap(find.byKey(const Key('pe_connexion')));
    await e.attendre(t, const Duration(seconds: 1));
  }

  Future<void> pointer(WidgetTester t, PointageE2E e, [String cle = 'pe_pointer']) async {
    await t.ensureVisible(find.byKey(Key(cle)));
    await t.pump();
    await t.tap(find.byKey(Key(cle)));
    await e.attendre(t, const Duration(seconds: 1));
  }

  String message(WidgetTester t) {
    final f = find.descendant(of: find.byKey(const Key('pe_message')), matching: find.byType(Text));
    return f.evaluate().isEmpty ? '' : (t.widget<Text>(f.first).data ?? '');
  }

  testWidgets('installation neuve : serveur → SES identifiants → « Pointer mon arrivée » → arrivée enregistrée, puis « mon départ »', (t) async {
    telephone(t);
    final e = await neuve();
    await e.lancer(t);
    expect(find.byKey(const Key('pointage_assistant')), findsNothing, reason: 'plus l\'assistant de la borne');
    await serveurPuisConnexion(t, e);
    expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
    expect(find.text(_nomFictif), findsOneWidget);
    expect(find.text('Pointer mon arrivée'), findsOneWidget);
    expect(find.textContaining('Heure du serveur : 07:58'), findsOneWidget, reason: 'heure du serveur (en-tête Date)');
    // Rien d'autre : aucune vente, aucun menu de l'appli de vente.
    for (final x in ['Vente', 'Prévente', 'Encaisser', 'Accueil', 'Stock']) {
      expect(find.text(x), findsNothing, reason: x);
    }
    await pointer(t, e);
    expect(message(t), 'Entrée enregistrée à 08:02.');
    final p = e.serveur.pointagesSession.single;
    expect(p.login, DonneesFictives.login);
    expect(p.sens, 'ENTREE');
    expect(p.cle, startsWith('PT-'), reason: 'X-Client-Ref');
    expect(find.text('Pointer mon départ'), findsOneWidget, reason: 'sens suivant');
    expect(find.textContaining('Entrée à 08:0'), findsOneWidget, reason: 'mes pointages');
    await pointer(t, e);
    expect(e.serveur.pointagesSession.last.sens, 'SORTIE');
    expect(t.takeException(), isNull);
    await e.fermer(t);
  });

  testWidgets('réseau coupé : le bouton RÉAGIT (pointage en attente), puis renvoyé avec la MÊME clé — un seul pointage', (t) async {
    telephone(t);
    final e = await neuve();
    await e.lancer(t);
    await serveurPuisConnexion(t, e);
    expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
    await e.serveur.couper();
    await pointer(t, e);
    expect(message(t), contains('Pointage gardé'));
    expect(find.byKey(const Key('pe_attente')), findsOneWidget);
    expect(e.serveur.pointagesSession, isEmpty);
    // Nouvel appui pendant l'attente : message, aucun second pointage.
    await pointer(t, e);
    expect(message(t), contains('attend encore l\'envoi'));
    await e.serveur.retablir();
    await t.ensureVisible(find.byKey(const Key('pe_reessayer')));
    await t.tap(find.byKey(const Key('pe_reessayer')));
    await e.attendre(t, const Duration(seconds: 1));
    expect(e.serveur.pointagesSession, hasLength(1));
    expect(find.byKey(const Key('pe_attente')), findsNothing);
    expect(message(t), 'Entrée enregistrée à 08:02.');
    // Renvoi d'une même clé (réponse perdue) : le serveur rend la même réponse, aucun doublon.
    final cle = e.serveur.pointagesSession.single.cle;
    expect(e.serveur.recues.where((r) => r.chemin.endsWith('/rh/moi/pointages') && r.methode == 'POST').map((r) => r.clientRef).toSet(), {cle});
    await e.fermer(t);
  });

  testWidgets('relance automatique du pointage en attente (sans geste)', (t) async {
    telephone(t);
    PointageEmployeOutils.relance = const Duration(seconds: 2);
    final e = await neuve();
    await e.lancer(t);
    await serveurPuisConnexion(t, e);
    expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
    await e.serveur.couper();
    await pointer(t, e);
    await e.serveur.retablir();
    await e.attendre(t, const Duration(seconds: 3));
    expect(e.serveur.pointagesSession, hasLength(1));
    await e.fermer(t);
  });

  // Prestige Pointage 1.4.1 : la veille n'est plus cachée, elle est marquée « hier » (demande 76 livrée, acdf470).
  testWidgets('demande 76 (facultative) : pointages datés par le serveur → la veille marquée « hier » ; sans date → 16 h', (t) async {
    telephone(t);
    final e = await neuve();
    e.serveur.routes['GET /rh/moi/pointages'] = (_) => const ReponseLocale({
          'success': true,
          'data': [
            {'heure': '22:10', 'sens': 'SORTIE', 'source': 'MOBILE', 'date': '2026-11-29'},
            {'heure': '07:55', 'sens': 'ENTREE', 'source': 'MOBILE', 'date': '2026-11-30'},
          ]
        }, entetes: {'date': 'Mon, 30 Nov 2026 07:58:30 GMT'});
    await e.lancer(t);
    await serveurPuisConnexion(t, e);
    expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
    expect(find.text('MES POINTAGES (DERNIÈRES 16 H)'), findsOneWidget);
    expect(find.text('Entrée à 07:55'), findsOneWidget);
    expect(find.text('Sortie à 22:10'), findsNothing, reason: 'veille');
    expect(find.text('Sortie hier à 22:10'), findsOneWidget, reason: '1.4.1 : veille marquée « hier »');
    expect(find.text('Pointer mon départ'), findsOneWidget);
    await e.fermer(t);
  });

  testWidgets('mauvais mot de passe : message clair, rien d\'autre', (t) async {
    telephone(t);
    final e = await neuve();
    await e.lancer(t);
    await serveurPuisConnexion(t, e, mdp: 'faux-fictif');
    expect(find.byKey(const Key('pe_erreur')), findsOneWidget);
    expect(find.byKey(const Key('pe_pointage')), findsNothing);
    expect(coffre.v, isNull, reason: 'mot de passe refusé jamais gardé');
    await e.fermer(t);
  });

  testWidgets('compte sans employé rattaché : le bouton dit pourquoi (aucun envoi)', (t) async {
    telephone(t);
    final e = PointageE2E();
    await e.preparer(borne: false);
    e.serveur.activerPointageSession({});
    await e.lancer(t);
    await serveurPuisConnexion(t, e);
    expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
    await pointer(t, e);
    expect(message(t), contains('aucun employé actif'));
    expect(e.serveur.pointagesSession, isEmpty);
    await e.fermer(t);
  });

  testWidgets('QR de l\'officine exigé : scan annulé → message ; scanné → code envoyé', (t) async {
    telephone(t);
    final e = await neuve();
    e.serveur.routes['GET /rh/moi'] = (r) => ReponseLocale({
          'success': true,
          'utilisateur': {'id': 'U-${DonneesFictives.login}', 'login': DonneesFictives.login, 'nom': _nomFictif},
          'employe': {'id': 'E-1', 'matricule': 'M-1', 'nom': _nomFictif},
          'droits': {'pointage': true, 'photos': false},
          'pointage': {'qr': true, 'gps': false},
        });
    String? lu;
    PointageEmployeOutils.scanner = (_) async => lu;
    await e.lancer(t);
    await serveurPuisConnexion(t, e);
    expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
    await pointer(t, e);
    expect(message(t), contains('QR code'));
    expect(e.serveur.pointagesSession, isEmpty);
    lu = 'CODE-FICTIF-123';
    await pointer(t, e);
    final post = e.serveur.recues.lastWhere((r) => r.chemin.endsWith('/rh/moi/pointages') && r.methode == 'POST');
    expect(post.json['code'], 'CODE-FICTIF-123');
    await e.fermer(t);
  });

  testWidgets('« Rester connecté » : réouverture directe sur l\'écran Pointer ; déconnexion → identifiants', (t) async {
    telephone(t);
    final e = await neuve();
    await e.lancer(t);
    await serveurPuisConnexion(t, e);
    expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
    expect(coffre.v?.login, DonneesFictives.login);
    // Relance de l'application (session de Payara perdue).
    e.serveur.expirerSessions();
    await t.pumpWidget(const SizedBox());
    await e.lancer(t);
    expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue, reason: 'reconnexion silencieuse');
    await t.tap(find.byKey(const Key('pe_menu')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('pe_deconnexion')));
    await e.attendre(t);
    expect(find.byKey(const Key('pe_connexion_ecran')), findsOneWidget);
    // 1.4.0 (décision du pharmacien du 01/12) : la déconnexion garde le mot de passe retenu (« Oublier mes
    // identifiants » l'efface) ; l'écran de connexion revient pré-rempli.
    expect(coffre.v?.login, DonneesFictives.login);
    await e.fermer(t);
  });

  // 1.4.2 (décision du pharmacien du 02/12 : application de l'employé seulement) : ce test vérifiait l'entrée de la
  // borne par le menu « Borne de l'officine (administrateur) » ; le menu n'existe plus : il vérifie son absence.
  testWidgets('1.4.2 : plus de « Borne de l\'officine » — aucun menu borne (serveur, connexion, pointage), aucun code demandé', (t) async {
    telephone(t);
    final e = await neuve();
    await e.lancer(t);
    expect(await e.attendreQue(t, find.byKey(const Key('pe_serveur'))), isTrue);
    expect(find.byKey(const Key('pe_menu')), findsNothing, reason: 'en-tête de la connexion sans menu');
    expect(find.textContaining('Borne'), findsNothing);
    await serveurPuisConnexion(t, e);
    expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
    await t.tap(find.byKey(const Key('pe_menu')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('pe_deconnexion')), findsOneWidget);
    expect(find.byKey(const Key('pe_mode_borne')), findsNothing);
    expect(find.textContaining('Borne'), findsNothing);
    expect(e.codesAdmin, 0);
    expect((await SharedPreferences.getInstance()).getString(ModePointage.cle), isNull, reason: 'aucun usage écrit');
    await e.fermer(t);
  });

  // 1.4.2 : ce test vérifiait qu'une borne déjà enrôlée restait une borne ; la décision du pharmacien l'inverse : elle
  // s'ouvre sur l'espace employé (connexion), plus jamais sur le terminal de la borne (migration : ancienne_borne.dart).
  testWidgets('borne DÉJÀ enrôlée (mise à jour en 1.4.2) : espace employé, plus la borne', (t) async {
    telephone(t);
    final e = PointageE2E();
    await e.preparer(configure: true, ancienneBorne: true);
    await e.lancer(t);
    expect(await e.attendreQue(t, find.byKey(const Key('pe_connexion_ecran'))), isTrue);
    expect(find.byKey(const Key('pe_accueil')), findsOneWidget);
    expect(find.byKey(const Key('rh_badge_champ')), findsNothing, reason: 'plus le terminal de la borne');
    await e.fermer(t);
  });

  for (final taille in const [Size(360, 640), Size(1280, 800)]) {
    testWidgets('ergonomie ${taille.width.toInt()} dp : gros bouton ≥ 96 dp, cibles ≥ 48 dp, aucun débordement', (t) async {
      telephone(t, taille);
      final e = await neuve();
      await e.lancer(t);
      await serveurPuisConnexion(t, e);
      expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
      expect(t.getSize(find.byKey(const Key('pe_pointer'))).height, greaterThanOrEqualTo(96));
      expect(t.getSize(find.byKey(const Key('pe_autre_sens'))).height, greaterThanOrEqualTo(48));
      expect(t.takeException(), isNull);
      await e.fermer(t);
    });
  }
}
