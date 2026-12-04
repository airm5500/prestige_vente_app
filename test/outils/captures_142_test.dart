// Captures RÉELLES (polices Roboto) de Prestige Pointage 1.4.2, données FICTIVES : ouverture d'une ANCIENNE borne
// (enrôlée avec 1.0.0 à 1.4.1, usage « borne ») après la mise à jour : espace employé (connexion), bandeau
// « 2 pointage(s) de l'ancienne borne en attente d'envoi » tant que le serveur ne répond pas, écran de pointage avec le
// bouton du badge après la connexion, puis bandeau disparu une fois la file envoyée. Sunmi V2s et téléphone 360 dp.
// Outil hors CI :
//   CAPTURES=/dossier flutter test test/outils/captures_142_test.dart --update-goldens
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/prestigepointage/employe/pointage_employe_screen.dart';

import '../prestigepointage/outils/pointage_e2e.dart';
import '../prestigepointage/pointage_employe_140_e2e_test.dart' show CoffreMemoire, toucher;
import 'captures_store_v3_test.dart' show chargerPolicesReelles, capturerFidele;

final _base = Platform.environment['CAPTURES'] ?? '/tmp/captures_142';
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
    testWidgets('Prestige Pointage 1.4.2 — ancienne borne mise à jour — $nom', (t) async {
      _taille(t, dp, sys);
      PointageEmployeOutils.coffre = CoffreMemoire();
      PointageEmployeOutils.relance = const Duration(seconds: 20);
      addTearDown(() => PointageEmployeOutils.coffre = null);
      final e = PointageE2E();
      await e.preparer(
        configure: true,
        borne: true,
        ancienneBorne: true,
        serveurCoupe: true,
        intervalleAncienneBorne: const Duration(seconds: 20),
        fileBorne: [
          pointageAncienneBorne('PT-CAPTURE-0001', il: const Duration(hours: 2)),
          pointageAncienneBorne('PT-CAPTURE-0002', il: const Duration(hours: 1), employe: 'E3'),
        ],
      );
      e.serveur.activerPointageSession({DonneesFictives.login: 'Awa KOUASSI (fictif)'});
      await e.lancer(t);
      await e.attendre(t, const Duration(seconds: 2));
      // 1. Ouverture après la mise à jour, serveur injoignable : connexion de l'employé + bandeau.
      await _capture(t, '1_ouverture_ancienne_borne_hors_reseau_$nom');
      // 2. Serveur revenu : connexion de l'employé, écran de pointage (bouton du badge), bandeau encore là.
      await e.serveur.retablir();
      await e.attendre(t, const Duration(seconds: 11));
      await t.enterText(find.byKey(const Key('pe_login')), DonneesFictives.login);
      await t.enterText(find.byKey(const Key('pe_mdp')), DonneesFictives.motDePasse);
      FocusManager.instance.primaryFocus?.unfocus();
      await e.attendre(t, const Duration(milliseconds: 600));
      await toucher(t, e, 'pe_connexion');
      await e.attendreQue(t, find.byKey(const Key('pe_pointage')));
      await e.attendre(t, const Duration(seconds: 1));
      await _capture(t, '2_espace_employe_bandeau_$nom');
      // 3. Nouvel essai de la migration : file envoyée, identité effacée, bandeau retiré.
      await e.attendre(t, const Duration(seconds: 22));
      await t.ensureVisible(find.byKey(const Key('pe_badge')));
      await t.pump(const Duration(milliseconds: 400));
      await _capture(t, '3_file_envoyee_badge_$nom');
      await e.fermer(t);
    }, skip: !_actif);
  }
}
