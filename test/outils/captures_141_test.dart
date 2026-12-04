// Captures RÉELLES (polices Roboto) de Prestige Pointage 1.4.1, données FICTIVES (badge fictif évident, jamais un vrai
// badge) : historique daté (« hier ») avec motifs rendus par le serveur, « en sortie momentanée » après réinstallation
// (d'après le serveur), badge « Trop d'affichages » ; Sunmi V2s et téléphone 360 dp. Outil hors CI :
//   CAPTURES=/dossier flutter test test/outils/captures_141_test.dart --update-goldens
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/prestigepointage/employe/pointage_employe_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../prestigepointage/outils/pointage_e2e.dart';
import '../prestigepointage/pointage_employe_140_e2e_test.dart' show CoffreMemoire, installationNeuve, toucher;
import 'captures_store_v3_test.dart' show chargerPolicesReelles, capturerFidele;

final _base = Platform.environment['CAPTURES'] ?? '/tmp/captures_141';
final _actif = Platform.environment['CAPTURES'] != null;

Future<void> _capture(WidgetTester t, String nom) => capturerFidele(t, find.byType(MaterialApp).first, Uri.file('$_base/$nom.png'));

String _jour(DateTime t) => '${t.year.toString().padLeft(4, '0')}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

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
    testWidgets('Prestige Pointage 1.4.1 — $nom', (t) async {
      _taille(t, dp, sys);
      final coffre = CoffreMemoire();
      PointageEmployeOutils.coffre = coffre;
      addTearDown(() => PointageEmployeOutils.coffre = null);
      // 1. Historique daté : garde de nuit d'hier, sortie de la pointeuse avec motif, sortie momentanée et retour.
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
      e.serveur.routes['GET /rh/moi/badge'] = (_) => const ReponseLocale({'success': false, 'message': 'Trop d\'affichages du badge. Réessayez dans 30 s.'});
      await e.lancer(t);
      await _connecter(t, e);
      await t.ensureVisible(find.byKey(const Key('pe_historique')));
      await t.pump(const Duration(milliseconds: 400));
      await _capture(t, '1_historique_date_motif_$nom');
      // 2. Badge : limite des affichages.
      await toucher(t, e, 'pe_badge');
      await e.attendre(t, const Duration(milliseconds: 600));
      await _capture(t, '3_badge_trop_d_affichages_$nom');
      await t.pageBack();
      await e.attendre(t, const Duration(milliseconds: 500));
      await e.fermer(t);

      // 3. Sortie momentanée puis réinstallation : « Pointer mon retour » d'après le serveur.
      SharedPreferences.setMockInitialValues({});
      coffre.v = null;
      final f = await installationNeuve(heures: ['08:00', '12:30']);
      f.serveur.serveurDemandes76a78();
      await f.lancer(t);
      await _connecter(t, f);
      await toucher(t, f, 'pe_pointer');
      await toucher(t, f, 'pe_sortie_momentanee');
      await t.pumpWidget(const SizedBox());
      SharedPreferences.setMockInitialValues({});
      coffre.v = null;
      f.serveur.expirerSessions();
      await f.lancer(t);
      await f.attendre(t, const Duration(seconds: 1));
      await _connecter(t, f);
      await t.ensureVisible(find.byKey(const Key('pe_nom')));
      await t.pump(const Duration(milliseconds: 400));
      await _capture(t, '2_sortie_momentanee_apres_reinstallation_$nom');
      await f.fermer(t);
    }, skip: !_actif);
  }
}
