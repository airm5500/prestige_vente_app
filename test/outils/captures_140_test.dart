// Captures RÉELLES (polices Roboto) de Prestige Pointage 1.4.0, données FICTIVES (badge fictif évident, jamais un vrai
// badge) : connexion au design de Prestige Mobile V3, hors du réseau de la pharmacie, écran après l'arrivée (sortie
// momentanée / départ), après une sortie momentanée (retour), badge affiché, badge absent du serveur ; Sunmi V2s et
// téléphone 360 dp. Outil hors CI, comme les autres test/outils/captures_* :
//   CAPTURES=/dossier flutter test test/outils/captures_140_test.dart --update-goldens
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/prestigepointage/employe/pointage_employe_screen.dart';

import '../prestigepointage/outils/pointage_e2e.dart';
import '../prestigepointage/pointage_employe_140_e2e_test.dart' show CoffreMemoire, codeBadgeFictif, installationNeuve, toucher;
import 'captures_store_v3_test.dart' show chargerPolicesReelles, capturerFidele;

final _base = Platform.environment['CAPTURES'] ?? '/tmp/captures_140';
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

void main() {
  setUpAll(() async {
    if (_actif) await chargerPolicesReelles();
  });

  final tailles = [
    (const Size(360, 720), 'sunmi_v2s', const EdgeInsets.only(top: 24, bottom: 48)),
    (const Size(360, 640), 'telephone_360', const EdgeInsets.only(top: 24, bottom: 48)),
  ];

  for (final (dp, nom, sys) in tailles) {
    testWidgets('Prestige Pointage 1.4.0 — $nom', (t) async {
      _taille(t, dp, sys);
      final coffre = CoffreMemoire();
      PointageEmployeOutils.coffre = coffre;
      addTearDown(() => PointageEmployeOutils.coffre = null);
      final e = await installationNeuve(heures: ['08:00', '12:30', '13:05']);
      e.serveur.routes['GET /rh/moi/badge'] = (_) => const ReponseLocale({
            'success': true,
            'badge': true,
            'format': 'QR',
            'contenu': codeBadgeFictif,
            'numero': 'B-FICTIF',
            'expiration': '2027-12-31',
            'pinDemande': true,
            'pinDefini': true,
          });
      await e.lancer(t);
      await e.attendreQue(t, find.byKey(const Key('pe_serveur')));
      await e.attendre(t, const Duration(milliseconds: 600));
      await _capture(t, '1_serveur_par_defaut_$nom');
      await t.enterText(find.byKey(const Key('pe_serveur_adresse')), FauxServeurPrestige.hoteMemoire);
      await toucher(t, e, 'pe_serveur_suivant');
      await e.attendreQue(t, find.byKey(const Key('pe_connexion_ecran')));
      await t.enterText(find.byKey(const Key('pe_login')), DonneesFictives.login);
      await t.enterText(find.byKey(const Key('pe_mdp')), DonneesFictives.motDePasse);
      FocusManager.instance.primaryFocus?.unfocus();
      await e.attendre(t, const Duration(milliseconds: 600));
      await t.ensureVisible(find.byKey(const Key('pe_logo')));
      await t.pumpAndSettle();
      await _capture(t, '2_connexion_$nom');
      await toucher(t, e, 'pe_connexion');
      await e.attendreQue(t, find.byKey(const Key('pe_pointage')));
      await toucher(t, e, 'pe_pointer');
      await t.ensureVisible(find.byKey(const Key('pe_nom')));
      await t.pump(const Duration(milliseconds: 400));
      await _capture(t, '3_apres_arrivee_$nom');
      await toucher(t, e, 'pe_sortie_momentanee');
      await t.ensureVisible(find.byKey(const Key('pe_nom')));
      await t.pump(const Duration(milliseconds: 400));
      await _capture(t, '4_apres_sortie_momentanee_$nom');
      await toucher(t, e, 'pe_badge');
      await e.attendre(t, const Duration(milliseconds: 600));
      await _capture(t, '5_badge_affiche_$nom');
      await t.pageBack();
      await e.attendre(t, const Duration(milliseconds: 500));
      e.serveur.routes['GET /rh/moi/badge'] = (_) => FauxServeurPrestige.payara404;
      await toucher(t, e, 'pe_badge');
      await _capture(t, '6_badge_serveur_ancien_$nom');
      e.serveur.routes['GET /rh/moi/badge'] = (_) => const ReponseLocale({'success': true, 'badge': false});
      await t.pageBack();
      await e.attendre(t, const Duration(milliseconds: 500));
      await toucher(t, e, 'pe_badge');
      await _capture(t, '7_badge_absent_$nom');
      await t.pageBack();
      await e.attendre(t, const Duration(milliseconds: 500));
      // Ouverture hors du réseau de la pharmacie (mot de passe retenu).
      e.serveur.expirerSessions();
      await e.serveur.couper();
      await t.pumpWidget(const SizedBox());
      await e.lancer(t);
      await e.attendreQue(t, find.byKey(const Key('pe_hors_reseau')));
      await e.attendre(t, const Duration(milliseconds: 600));
      await _capture(t, '8_hors_reseau_$nom');
      await e.serveur.retablir();
      await e.fermer(t);
    }, skip: !_actif);
  }
}
