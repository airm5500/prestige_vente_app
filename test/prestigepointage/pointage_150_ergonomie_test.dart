// ERGONOMIE — Prestige Pointage 1.5.0 : 320 dp, téléphone 360 dp, Sunmi V2s (360 × 640) et tablette, texte ×1,0 et
// ×1,3 : bandeau de l'appareil (message entier, « Vérifier de nouveau » ≥ 48 dp), boutons grisés lisibles, « Mes
// demandes », onglets et cartes des demandes, « Confirmer le retrait ? », nouvelle demande (types, dates,
// demi-journée, motif, « Envoyer ») : aucun débordement. Données fictives.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/prestigepointage/employe/pointage_employe_screen.dart';
import 'package:prestige_vente_app/prestigepointage/employe/session_employe.dart';

import 'pointage_employe_140_e2e_test.dart' show CoffreMemoire, installationNeuve, toucher;
import 'outils/pointage_e2e.dart';

void main() {
  setUp(() {
    PointageEmployeOutils.coffre = CoffreMemoire();
    SessionEmploye.empreinteConnue = 'e7e7e7e7' * 8;
  });
  tearDown(() {
    PointageEmployeOutils.coffre = null;
    SessionEmploye.empreinteConnue = null;
  });

  for (final (nom, dp) in const [('320 dp', Size(320, 568)), ('telephone 360 dp', Size(360, 720)), ('Sunmi V2s', Size(360, 640)), ('tablette', Size(1280, 800))]) {
    for (final texte in const [1.0, 1.3]) {
      testWidgets('$nom, texte ×$texte : bandeau de l\'appareil, demandes, nouvelle demande', (t) async {
        t.view.physicalSize = dp * 2;
        t.view.devicePixelRatio = 2;
        t.platformDispatcher.textScaleFactorTestValue = texte;
        addTearDown(t.view.reset);
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        final e = await installationNeuve();
        e.serveur.activerAppareilsEtDemandes();
        e.serveur.demandesRh.addAll([
          {'id': 'A-0', 'login': DonneesFictives.login, 'type': 'PERMISSION', 'debut': '2026-12-21', 'fin': '2026-12-21', 'demiJournee': 'APRES_MIDI',
            'motif': 'Rendez-vous médical fictif assez long pour passer sur deux lignes au moins', 'statut': 'DEMANDE', 'demandeLe': '2026-12-01 08:00',
            'decidePar': '', 'decideLe': ''},
          {'id': 'A-9', 'login': DonneesFictives.login, 'type': 'CONGE', 'debut': '2026-11-02', 'fin': '2026-11-06', 'demiJournee': '', 'motif': '',
            'statut': 'REFUSE', 'demandeLe': '2026-10-20 08:30', 'decidePar': 'Jean-Baptiste TRAORE-KOUADIO (fictif)', 'decideLe': '2026-10-21 11:02'},
        ]);
        e.serveur.routesRetraitDemandes();
        await e.lancer(t);
        expect(await e.attendreQue(t, find.byKey(const Key('pe_serveur'))), isTrue);
        await t.enterText(find.byKey(const Key('pe_serveur_adresse')), FauxServeurPrestige.hoteMemoire);
        await toucher(t, e, 'pe_serveur_suivant');
        expect(await e.attendreQue(t, find.byKey(const Key('pe_connexion_ecran'))), isTrue);
        await t.enterText(find.byKey(const Key('pe_login')), DonneesFictives.login);
        await t.enterText(find.byKey(const Key('pe_mdp')), DonneesFictives.motDePasse);
        await toucher(t, e, 'pe_connexion');
        expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
        await e.attendre(t, const Duration(seconds: 1));
        expect(t.takeException(), isNull);
        await t.ensureVisible(find.byKey(const Key('pe_verifier')));
        await t.pump();
        expect(t.getSize(find.byKey(const Key('pe_verifier'))).height, greaterThanOrEqualTo(48));
        expect(t.getRect(find.byKey(const Key('pe_appareil_attente'))).right, lessThanOrEqualTo(dp.width));
        expect(t.getSize(find.byKey(const Key('pe_demandes'))).height, greaterThanOrEqualTo(48));
        await toucher(t, e, 'pe_demandes');
        expect(t.takeException(), isNull);
        await toucher(t, e, 'pd_retirer_A-0');
        expect(find.text('Confirmer le retrait ?'), findsOneWidget);
        expect(t.takeException(), isNull);
        expect(t.getSize(find.byKey(const Key('pd_retirer_A-0'))).height, greaterThanOrEqualTo(48));
        await t.pump(const Duration(seconds: 5));
        await toucher(t, e, 'pd_onglet_traitees');
        expect(t.takeException(), isNull);
        await toucher(t, e, 'pd_nouvelle');
        await toucher(t, e, 'pd_type_PERMISSION');
        expect(t.takeException(), isNull);
        expect(t.getSize(find.byKey(const Key('pd_envoyer'))).height, greaterThanOrEqualTo(48));
        await toucher(t, e, 'pd_du');
        expect(find.byKey(const Key('pd_calendrier')), findsOneWidget);
        expect(t.takeException(), isNull);
        await t.tap(find.byKey(const Key('pd_cal_annuler')));
        await e.attendre(t, const Duration(milliseconds: 500));
        await e.fermer(t);
      });
    }
  }
}
