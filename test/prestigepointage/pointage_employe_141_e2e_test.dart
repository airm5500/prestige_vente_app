// Prestige Pointage 1.4.1 — E2E : application ENTIÈRE (PrestigePointageApp) contre le faux serveur Prestige en mémoire,
// réglé comme le serveur des demandes 76 à 78 (branche PRES-/demandes-76-77-pointage, acdf470) :
//  1. historique : pointages de la veille marqués « hier » (garde de nuit), « Sortie momentanée » et « Retour » d'après
//     le motif rendu par le serveur, autre motif en sous-titre ;
//  2. sortie momentanée puis RÉINSTALLATION de l'application : « Pointer mon retour » d'après le serveur ;
//  3. badge : « Trop d'affichages du badge. Réessayez dans 30 s. » tel quel, Réessayer grisé, aucune relecture seule ;
//     un double appui sur le bouton du badge ne fait qu'un affichage. Données FICTIVES.
//  - ÉCHOUE SUR 1.4.0 : veille cachée (1), « Réessayer » actif sous la limite et deux écrans au double appui (3) ; le
//    scénario 2 passait déjà (1.4.0 lisait le motif) : il garde ce comportement avec le serveur réel.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/prestigepointage/employe/pointage_employe_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pointage_employe_140_e2e_test.dart'
    show CoffreMemoire, codeBadgeFictif, installationNeuve, messageDe, serveurPuisConnexion, telephone, texteBouton, toucher;
import 'outils/pointage_e2e.dart';

String _jour(DateTime t) => '${t.year.toString().padLeft(4, '0')}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

void main() {
  late CoffreMemoire coffre;

  setUp(() {
    coffre = CoffreMemoire();
    PointageEmployeOutils.coffre = coffre;
    PointageEmployeOutils.relance = const Duration(seconds: 20);
    PointageEmployeOutils.dureeBadge = const Duration(seconds: 60);
  });
  tearDown(() => PointageEmployeOutils.coffre = null);

  testWidgets('1. historique daté : « hier » pour la veille, sortie momentanée et retour d\'après le motif du serveur', (t) async {
    telephone(t);
    final e = await installationNeuve();
    final auj = _jour(DateTime.now()), hier = _jour(DateTime.now().subtract(const Duration(days: 1)));
    e.serveur.routes['GET /rh/moi/pointages'] = (_) => ReponseLocale({
          'success': true,
          'data': [
            {'heure': '22:00', 'sens': 'ENTREE', 'source': 'MOBILE', 'date': hier},
            {'heure': '06:00', 'sens': 'SORTIE', 'source': 'POINTEUSE', 'date': auj, 'motif': 'Fin de garde'},
            {'heure': '08:00', 'sens': 'ENTREE', 'source': 'MOBILE', 'date': auj},
            {'heure': '12:30', 'sens': 'SORTIE', 'source': 'MOBILE', 'date': auj, 'motif': 'Sortie momentanée'},
            {'heure': '13:05', 'sens': 'ENTREE', 'source': 'MOBILE', 'date': auj},
          ]
        });
    await e.lancer(t);
    await serveurPuisConnexion(t, e);
    expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
    expect(find.text('MES POINTAGES (DERNIÈRES 16 H)'), findsOneWidget);
    await t.ensureVisible(find.byKey(const Key('pe_historique')));
    await t.pump();
    expect(find.text('Entrée hier à 22:00'), findsOneWidget);
    expect(find.text('Sortie à 06:00'), findsOneWidget);
    expect(find.text('pointeuse · Fin de garde'), findsOneWidget, reason: 'autre motif rendu par le serveur');
    expect(find.text('Entrée à 08:00'), findsOneWidget);
    expect(find.text('Sortie momentanée à 12:30'), findsOneWidget);
    expect(find.text('Retour à 13:05'), findsOneWidget);
    expect(texteBouton(t, 'pe_pointer'), 'Pointer mon départ Fin de journée');
    expect(t.takeException(), isNull);
    await e.fermer(t);
  });

  testWidgets('2. sortie momentanée puis RÉINSTALLATION : « Pointer mon retour » d\'après le serveur (demande 78)', (t) async {
    telephone(t);
    final e = await installationNeuve(heures: ['08:00', '12:30', '13:05']);
    e.serveur.serveurDemandes76a78();
    await e.lancer(t);
    await serveurPuisConnexion(t, e);
    expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
    await toucher(t, e, 'pe_pointer');
    await toucher(t, e, 'pe_sortie_momentanee');
    expect(e.serveur.motifsRecus.last, 'Sortie momentanée');
    // Réinstallation : préférences (dont la mémoire des sorties momentanées) et mot de passe retenu effacés.
    await t.pumpWidget(const SizedBox());
    SharedPreferences.setMockInitialValues({});
    coffre.v = null;
    e.serveur.expirerSessions();
    await e.lancer(t);
    await e.attendre(t, const Duration(seconds: 1));
    await serveurPuisConnexion(t, e);
    expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
    expect(texteBouton(t, 'pe_pointer'), 'Pointer mon retour Fin de la sortie momentanée');
    expect(messageDe(t, 'pe_info_momentanee'), contains('Sortie momentanée à 12:30'));
    expect(find.text('MES POINTAGES DU JOUR'), findsOneWidget);
    await toucher(t, e, 'pe_pointer');
    expect(messageDe(t, 'pe_message'), 'Retour enregistré à 13:05.');
    expect(e.serveur.recues.where((r) => r.methode == 'POST' && r.chemin.endsWith('/rh/moi/pointages')).last.json, {'sens': 'ENTREE'});
    expect(texteBouton(t, 'pe_sortie_momentanee'), 'Sortie momentanée Pause, course… je reviens');
    await e.fermer(t);
  });

  testWidgets('3. badge : « Trop d\'affichages » tel quel, Réessayer grisé ; double appui = un seul affichage', (t) async {
    telephone(t);
    final e = await installationNeuve();
    var lectures = 0;
    e.serveur.routes['GET /rh/moi/badge'] = (_) {
      lectures++;
      return lectures == 1
          ? const ReponseLocale({'success': true, 'badge': true, 'format': 'QR', 'contenu': codeBadgeFictif, 'numero': 'B-FICTIF', 'expiration': null})
          : const ReponseLocale({'success': false, 'message': 'Trop d\'affichages du badge. Réessayez dans 30 s.'});
    };
    await e.lancer(t);
    await serveurPuisConnexion(t, e);
    expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
    await t.ensureVisible(find.byKey(const Key('pe_badge')));
    await t.pump();
    await t.tap(find.byKey(const Key('pe_badge')));
    await t.tap(find.byKey(const Key('pe_badge')), warnIfMissed: false);
    await e.attendre(t, const Duration(seconds: 1));
    expect(lectures, 1, reason: 'double appui : un seul affichage compté par le serveur');
    expect(find.byKey(const Key('pe_badge_code')), findsOneWidget);
    await t.pageBack();
    await e.attendre(t, const Duration(milliseconds: 500));
    expect(find.byKey(const Key('pe_badge_ecran')), findsNothing, reason: 'un seul écran ouvert');
    await toucher(t, e, 'pe_badge');
    expect(lectures, 2);
    expect(messageDe(t, 'pe_badge_texte'), 'Trop d\'affichages du badge. Réessayez dans 30 s.');
    expect(texteBouton(t, 'pe_badge_reessayer'), startsWith('Réessayer dans'));
    expect(t.widget<ButtonStyleButton>(find.byKey(const Key('pe_badge_reessayer'))).onPressed, isNull);
    await e.attendre(t, const Duration(seconds: 3));
    expect(lectures, 2, reason: 'aucune relecture automatique');
    await t.pageBack();
    await e.attendre(t, const Duration(milliseconds: 500));
    await e.fermer(t);
  });
}
