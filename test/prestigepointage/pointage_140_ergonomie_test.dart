// ERGONOMIE — Prestige Pointage 1.4.0 : téléphone 360 dp, Sunmi V2s (360 × 640) et tablette (1280 × 800), texte
// × 1,3 : connexion (bouton 54 dp, cibles ≥ 48 dp), écran après l'arrivée (deux gros boutons ≥ 88 dp), après une
// sortie momentanée (retour ≥ 96 dp), écran du badge (QR entier à l'écran) ; aucun débordement. Données fictives.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/prestigepointage/employe/pointage_employe_screen.dart';

import 'pointage_employe_140_e2e_test.dart' show CoffreMemoire, installationNeuve, toucher, codeBadgeFictif;
import 'outils/pointage_e2e.dart';

void main() {
  setUp(() => PointageEmployeOutils.coffre = CoffreMemoire());
  tearDown(() => PointageEmployeOutils.coffre = null);

  void taille(WidgetTester t, Size dp, double texte) {
    t.view.physicalSize = dp * 2;
    t.view.devicePixelRatio = 2;
    t.platformDispatcher.textScaleFactorTestValue = texte;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  }

  void cibles(WidgetTester t) {
    for (final k in ['pe_connexion', 'pe_garder', 'voir_mdp', 'changer_serveur']) {
      final f = find.byKey(Key(k));
      if (f.evaluate().isEmpty) continue;
      final s = t.getSize(f.first);
      expect(s.height, greaterThanOrEqualTo(48), reason: k);
    }
  }

  for (final (nom, dp) in const [('telephone 360 dp', Size(360, 720)), ('Sunmi V2s', Size(360, 640)), ('tablette', Size(1280, 800))]) {
    for (final texte in const [1.0, 1.3]) {
      testWidgets('$nom, texte ×$texte : connexion, après l\'arrivée, après une sortie momentanée, badge', (t) async {
        taille(t, dp, texte);
        final e = await installationNeuve(heures: ['08:00', '12:30']);
        e.serveur.routes['GET /rh/moi/badge'] =
            (_) => const ReponseLocale({'success': true, 'badge': true, 'format': 'QR', 'numero': 'B-FICTIF', 'contenu': codeBadgeFictif, 'pinDemande': true});
        await e.lancer(t);
        expect(await e.attendreQue(t, find.byKey(const Key('pe_serveur'))), isTrue);
        expect(t.takeException(), isNull, reason: 'étape serveur');
        await t.enterText(find.byKey(const Key('pe_serveur_adresse')), FauxServeurPrestige.hoteMemoire);
        await toucher(t, e, 'pe_serveur_suivant');
        expect(await e.attendreQue(t, find.byKey(const Key('pe_connexion_ecran'))), isTrue);
        expect(t.getSize(find.byKey(const Key('pe_connexion'))).height, 54);
        cibles(t);
        expect(t.takeException(), isNull, reason: 'connexion');
        await t.enterText(find.byKey(const Key('pe_login')), DonneesFictives.login);
        await t.enterText(find.byKey(const Key('pe_mdp')), DonneesFictives.motDePasse);
        await toucher(t, e, 'pe_connexion');
        expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
        expect(t.getSize(find.byKey(const Key('pe_pointer'))).height, greaterThanOrEqualTo(96));
        await toucher(t, e, 'pe_pointer');
        expect(t.getSize(find.byKey(const Key('pe_sortie_momentanee'))).height, greaterThanOrEqualTo(88));
        expect(t.getSize(find.byKey(const Key('pe_pointer'))).height, greaterThanOrEqualTo(88));
        expect(t.getSize(find.byKey(const Key('pe_badge'))).height, greaterThanOrEqualTo(48));
        expect(t.getSize(find.byKey(const Key('pe_autre_sens'))).height, greaterThanOrEqualTo(48));
        expect(t.takeException(), isNull, reason: 'après l\'arrivée');
        await toucher(t, e, 'pe_sortie_momentanee');
        expect(t.getSize(find.byKey(const Key('pe_pointer'))).height, greaterThanOrEqualTo(96));
        expect(t.takeException(), isNull, reason: 'après la sortie momentanée');
        await toucher(t, e, 'pe_badge');
        final q = t.getRect(find.byKey(const Key('pe_badge_code')));
        expect(q.left, greaterThanOrEqualTo(0));
        expect(q.right, lessThanOrEqualTo(dp.width));
        expect(q.width, greaterThanOrEqualTo(160), reason: 'QR lisible par une douchette');
        expect(t.getSize(find.byKey(const Key('pe_badge_masquer'))).height, greaterThanOrEqualTo(48));
        expect(t.takeException(), isNull, reason: 'badge');
        await t.pageBack();
        await e.attendre(t, const Duration(milliseconds: 500));
        await e.fermer(t);
      });
    }
  }
}
