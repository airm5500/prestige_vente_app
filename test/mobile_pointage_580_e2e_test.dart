// 5.8.0 — e2e, Prestige Mobile V3 entière (faux serveur Prestige en mémoire, données fictives) : « Mon pointage » sous
// la session sur un serveur du plan du 03/12, point 21 (code partagé avec Prestige Pointage 1.5.0, lib/rh/mobile_api.dart) :
//  - X-Appareil (identifiant du terminal, le même que l'« appareil » de v1/mobile/connexion) et X-Appareil-Nom sur les
//    appels v1/rh/moi*, rien ailleurs ;
//  - téléphone en attente d'autorisation : message du serveur tel quel au-dessus des boutons, pointage refusé tel quel,
//    rien d'enregistré ; une fois autorisé : pointage accepté comme avant.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/rh/mobile_pointage_screen.dart';
import 'package:prestige_vente_app/rh/pointage_rh.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';

import 'outils/app_e2e.dart';

void main() {
  testWidgets('« Mon pointage » : appareil en attente (message tel quel, refus), puis autorisé ; en-têtes sur v1/rh/moi* seulement', (t) async {
    TailleEcran.telephone360x800.appliquer(t);
    final app = AppE2E()..serveur.activerPointageSession({DonneesFictives.login: 'TEST Awa'});
    app.serveur.activerAppareilsEtDemandes();
    await app.preparer(prefs: const {'hiddenMenuIds': <String>[]});
    await app.lancer(t);
    expect(await app.seConnecter(t), isTrue);
    await app.ouvrirMenu(t, ListPresentation.dashboard, 'pointage_rh');
    expect(await app.attendreQue(t, find.byKey(const Key('rh_voie_a'))), isTrue);
    await app.attendre(t, const Duration(seconds: 1));
    await t.tap(find.byKey(const Key('rh_voie_a')));
    expect(await app.attendreQue(t, find.byType(MobilePointageScreen)), isTrue);
    await app.attendre(t, const Duration(seconds: 1));
    const attente = 'Votre téléphone attend l\'autorisation de l\'officine : demandez au responsable de l\'autoriser'
        ' (Ressources humaines, onglet « Pointage mobile »).';
    expect(find.descendant(of: find.byKey(const Key('rh_appareil_bloque')), matching: find.text(attente)), findsOneWidget);
    await t.tap(find.byKey(const Key('rh_arrivee')));
    await app.attendre(t, const Duration(seconds: 6));
    expect(find.text(attente), findsWidgets, reason: 'refus tel quel');
    expect(app.serveur.pointagesSession, isEmpty);
    final id = PointageRh.appareilMobile();
    final moi = app.serveur.recues.where((r) => r.chemin.contains('/rh/moi')).toList();
    expect(moi, isNotEmpty);
    for (final r in moi) {
      expect(r.entete('x-appareil'), id);
      expect(r.entete('x-appareil-nom'), isNotEmpty);
    }
    expect(app.serveur.recues.where((r) => !r.chemin.contains('/rh/moi') && r.entete('x-appareil') != null), isEmpty);
    // Le responsable autorise le téléphone : réouverture de « Mon pointage ».
    app.serveur.changerAppareil(DonneesFictives.login, 'ACTIF');
    Navigator.of(t.element(find.byType(MobilePointageScreen))).pop();
    await app.attendre(t, const Duration(seconds: 1));
    await t.tap(find.byKey(const Key('rh_voie_a')));
    expect(await app.attendreQue(t, find.byType(MobilePointageScreen)), isTrue);
    await app.attendre(t, const Duration(seconds: 1));
    expect(find.byKey(const Key('rh_appareil_bloque')), findsNothing);
    await t.tap(find.byKey(const Key('rh_arrivee')));
    await app.attendre(t, const Duration(seconds: 6));
    expect(app.serveur.pointagesSession.map((p) => p.login), [DonneesFictives.login]);
    expect(find.text('Entrée enregistrée à 08:02.'), findsOneWidget);
    expect(t.takeException(), isNull);
    await app.fermer(t);
  });
}
