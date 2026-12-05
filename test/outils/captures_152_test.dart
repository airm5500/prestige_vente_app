// Captures RÉELLES (polices Roboto) de Prestige Pointage 1.5.2, données FICTIVES (QR fictif évident
// « PRESTIGE-BADGE|1|000123|demo|xxxx », jamais un vrai badge) : badge jamais imprimé (mention « Badge pas encore
// imprimé » sous le code) au texte ×1 et ×1,3, avec le rappel du code PIN, badge déjà imprimé en QR (aucune mention),
// badge imprimé en code-barres (aucune mention), badge masqué après 60 s ; Sunmi V2s et téléphone 360 dp. Outil hors
// CI, comme les autres test/outils/captures_* :
//   CAPTURES=/dossier flutter test test/outils/captures_152_test.dart --update-goldens
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/prestigepointage/employe/pointage_employe_screen.dart';
import 'package:prestige_vente_app/prestigepointage/employe/session_employe.dart';

import '../prestigepointage/outils/pointage_e2e.dart';
import '../prestigepointage/pointage_employe_140_e2e_test.dart' show CoffreMemoire, installationNeuve, toucher;
import 'captures_store_v3_test.dart' show chargerPolicesReelles, capturerFidele;

final _base = Platform.environment['CAPTURES'] ?? '/tmp/captures_152';
final _actif = Platform.environment['CAPTURES'] != null;

const _qrFictif = 'PRESTIGE-BADGE|1|000123|demo|xxxx';

Future<void> _capture(WidgetTester t, String nom) => capturerFidele(t, find.byType(MaterialApp).first, Uri.file('$_base/$nom.png'));

void _taille(WidgetTester t, Size dp, EdgeInsets systeme) {
  const dpr = 2.0;
  t.view.physicalSize = dp * dpr;
  t.view.devicePixelRatio = dpr;
  t.view.padding = FakeViewPadding(top: systeme.top * dpr, bottom: systeme.bottom * dpr);
  t.view.viewPadding = FakeViewPadding(top: systeme.top * dpr, bottom: systeme.bottom * dpr);
  addTearDown(t.view.reset);
}

ReponseLocale _badge({required Object? imprime, String format = 'QR', bool pin = false}) => ReponseLocale({
      'success': true,
      'badge': true,
      'format': format,
      'contenu': format == 'QR' ? _qrFictif : '000123',
      'imprime': imprime,
      'numero': '000123',
      'expiration': '2027-12-31',
      'pinDemande': pin,
      'pinDefini': pin,
    });

void main() {
  setUpAll(() async {
    if (_actif) await chargerPolicesReelles();
  });

  final tailles = [
    (const Size(360, 720), 'sunmi_v2s', const EdgeInsets.only(top: 24, bottom: 48)),
    (const Size(360, 640), 'telephone_360', const EdgeInsets.only(top: 24, bottom: 48)),
  ];

  for (final (dp, nom, sys) in tailles) {
    testWidgets('Prestige Pointage 1.5.2 — $nom', (t) async {
      _taille(t, dp, sys);
      PointageEmployeOutils.coffre = CoffreMemoire();
      SessionEmploye.empreinteConnue = 'cafe1520' * 8;
      addTearDown(() {
        PointageEmployeOutils.coffre = null;
        SessionEmploye.empreinteConnue = null;
        t.platformDispatcher.clearTextScaleFactorTestValue();
      });
      final e = await installationNeuve();
      e.serveur.routes['GET /rh/moi/badge'] = (_) => _badge(imprime: null);
      await e.lancer(t);
      await e.attendreQue(t, find.byKey(const Key('pe_serveur')));
      await t.enterText(find.byKey(const Key('pe_serveur_adresse')), FauxServeurPrestige.hoteMemoire);
      await toucher(t, e, 'pe_serveur_suivant');
      await e.attendreQue(t, find.byKey(const Key('pe_connexion_ecran')));
      await t.enterText(find.byKey(const Key('pe_login')), DonneesFictives.login);
      await t.enterText(find.byKey(const Key('pe_mdp')), DonneesFictives.motDePasse);
      await toucher(t, e, 'pe_connexion');
      await e.attendreQue(t, find.byKey(const Key('pe_pointage')));
      await e.attendre(t, const Duration(seconds: 1));

      Future<void> afficher(String fichier, ReponseLocale r, {double texte = 1.0}) async {
        t.platformDispatcher.textScaleFactorTestValue = texte;
        e.serveur.routes['GET /rh/moi/badge'] = (_) => r;
        await toucher(t, e, 'pe_badge');
        await e.attendre(t, const Duration(milliseconds: 600));
        await _capture(t, '${fichier}_$nom');
      }

      Future<void> retour() async {
        await t.pageBack();
        await e.attendre(t, const Duration(milliseconds: 500));
      }

      await afficher('1_jamais_imprime_mention', _badge(imprime: null));
      await retour();
      await afficher('2_jamais_imprime_mention_texte_1_3', _badge(imprime: null), texte: 1.3);
      await retour();
      await afficher('3_jamais_imprime_mention_pin_texte_1_3', _badge(imprime: null, pin: true), texte: 1.3);
      await retour();
      await afficher('4_imprime_qr_sans_mention_texte_1_3', _badge(imprime: 'QR'), texte: 1.3);
      await retour();
      await afficher('5_imprime_code128_sans_mention_texte_1_3', _badge(imprime: 'CODE128', format: 'CODE_BARRES'), texte: 1.3);
      await retour();
      await afficher('6_serveur_ancien_sans_imprime', const ReponseLocale({
        'success': true, 'badge': true, 'format': 'QR', 'contenu': _qrFictif, 'numero': '000123', 'pinDemande': false}));
      await t.pump(const Duration(seconds: 61));
      await e.attendre(t, const Duration(milliseconds: 300));
      await _capture(t, '7_masque_apres_60_s_$nom');
      await retour();
      await e.fermer(t);
    }, skip: !_actif);
  }
}
