// Captures RÉELLES (polices Roboto) de Prestige Pointage 1.5.0, données FICTIVES : téléphone en attente d'autorisation
// (bandeau orange, boutons grisés, « Vérifier de nouveau »), téléphone retiré (bandeau rouge), accueil autorisé avec
// « Mes demandes (n en cours) », « Mes demandes » (en cours, « Confirmer le retrait ? », traitées), nouvelle demande,
// calendrier ; Sunmi V2s et téléphone 360 dp. Outil hors CI :
//   CAPTURES=/dossier flutter test test/outils/captures_150_test.dart --update-goldens
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/prestigepointage/employe/pointage_employe_screen.dart';
import 'package:prestige_vente_app/prestigepointage/employe/session_employe.dart';

import '../prestigepointage/outils/pointage_e2e.dart';
import '../prestigepointage/pointage_employe_140_e2e_test.dart' show CoffreMemoire, installationNeuve, toucher;
import 'captures_store_v3_test.dart' show chargerPolicesReelles, capturerFidele;

final _base = Platform.environment['CAPTURES'] ?? '/tmp/captures_150';
final _actif = Platform.environment['CAPTURES'] != null;

Future<void> _capture(WidgetTester t, String nom) => capturerFidele(t, find.byType(MaterialApp).first, Uri.file('$_base/$nom.png'));

void _taille(WidgetTester t, Size dp, EdgeInsets systeme) {
  const dpr = 2.0;
  t.view.physicalSize = dp * dpr;
  t.view.devicePixelRatio = dpr;
  t.view.padding = FakeViewPadding(top: systeme.top * dpr, bottom: systeme.bottom * dpr);
  t.view.viewPadding = FakeViewPadding(top: systeme.top * dpr, bottom: systeme.bottom * dpr);
  addTearDown(t.view.reset);
}

Future<void> _connecter(WidgetTester t, PointageE2E e) async {
  await e.attendreQue(t, find.byKey(const Key('pe_serveur')));
  await t.enterText(find.byKey(const Key('pe_serveur_adresse')), FauxServeurPrestige.hoteMemoire);
  await toucher(t, e, 'pe_serveur_suivant');
  await e.attendreQue(t, find.byKey(const Key('pe_connexion_ecran')));
  await t.enterText(find.byKey(const Key('pe_login')), DonneesFictives.login);
  await t.enterText(find.byKey(const Key('pe_mdp')), DonneesFictives.motDePasse);
  await toucher(t, e, 'pe_connexion');
  await e.attendreQue(t, find.byKey(const Key('pe_pointage')));
  await e.attendre(t, const Duration(seconds: 1));
}

void main() {
  setUpAll(() async {
    if (_actif) await chargerPolicesReelles();
  });

  final tailles = [
    (const Size(360, 720), 'sunmi_v2s', const EdgeInsets.only(top: 24, bottom: 48)),
    (const Size(360, 640), 'telephone_360', const EdgeInsets.only(top: 24, bottom: 48)),
  ];

  for (final (dp, nom, sys) in tailles) {
    testWidgets('Prestige Pointage 1.5.0 — $nom', (t) async {
      _taille(t, dp, sys);
      PointageEmployeOutils.coffre = CoffreMemoire();
      SessionEmploye.empreinteConnue = 'cafe1500' * 8;
      addTearDown(() {
        PointageEmployeOutils.coffre = null;
        SessionEmploye.empreinteConnue = null;
      });
      final e = await installationNeuve();
      e.serveur.activerAppareilsEtDemandes();
      e.serveur.demandesRh.addAll([
        {'id': 'A-0', 'login': DonneesFictives.login, 'type': 'PERMISSION', 'debut': '2026-12-10', 'fin': '2026-12-10', 'demiJournee': 'APRES_MIDI',
          'motif': 'Rendez-vous médical', 'statut': 'DEMANDE', 'demandeLe': '2026-12-03 09:12', 'decidePar': '', 'decideLe': ''},
        {'id': 'A-8', 'login': DonneesFictives.login, 'type': 'CONGE', 'debut': '2026-11-02', 'fin': '2026-11-06', 'demiJournee': '', 'motif': '',
          'statut': 'VALIDE', 'demandeLe': '2026-10-20 08:30', 'decidePar': 'Jean TRAORE', 'decideLe': '2026-10-21 11:02'},
        {'id': 'A-9', 'login': DonneesFictives.login, 'type': 'REPOS', 'debut': '2026-11-20', 'fin': '2026-11-20', 'demiJournee': 'MATIN', 'motif': '',
          'statut': 'REFUSE', 'demandeLe': '2026-11-18 08:30', 'decidePar': 'Jean TRAORE', 'decideLe': '2026-11-19 09:00'},
      ]);
      e.serveur.routesRetraitDemandes();
      await e.lancer(t);
      await _connecter(t, e);
      await _capture(t, '1_accueil_telephone_en_attente_$nom');
      e.serveur.changerAppareil(DonneesFictives.login, 'REVOQUE');
      await toucher(t, e, 'pe_verifier');
      await t.ensureVisible(find.byKey(const Key('pe_nom')));
      await e.attendre(t, const Duration(milliseconds: 300));
      await _capture(t, '2_accueil_telephone_retire_$nom');
      e.serveur.changerAppareil(DonneesFictives.login, 'ACTIF');
      await toucher(t, e, 'pe_verifier');
      await t.ensureVisible(find.byKey(const Key('pe_nom')));
      await e.attendre(t, const Duration(milliseconds: 300));
      await _capture(t, '3_accueil_autorise_mes_demandes_$nom');
      await toucher(t, e, 'pe_demandes');
      await _capture(t, '4_mes_demandes_en_cours_$nom');
      await toucher(t, e, 'pd_retirer_A-0');
      await _capture(t, '5_retrait_confirmer_dans_le_bouton_$nom');
      await t.pump(const Duration(seconds: 5));
      await toucher(t, e, 'pd_onglet_traitees');
      await _capture(t, '6_mes_demandes_traitees_$nom');
      await toucher(t, e, 'pd_nouvelle');
      await toucher(t, e, 'pd_type_PERMISSION');
      await toucher(t, e, 'pd_demi_MATIN');
      await t.enterText(find.byKey(const Key('pd_motif')), 'Rendez-vous à la banque');
      FocusManager.instance.primaryFocus?.unfocus();
      await e.attendre(t, const Duration(milliseconds: 300));
      await _capture(t, '7_nouvelle_demande_$nom');
      await toucher(t, e, 'pd_au');
      await _capture(t, '8_calendrier_$nom');
      await t.tap(find.byKey(const Key('pd_cal_annuler')));
      await e.attendre(t, const Duration(milliseconds: 300));
      await e.fermer(t);
    }, skip: !_actif);
  }
}
