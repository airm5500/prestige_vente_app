// ERGONOMIE — Prestige Pointage 1.4.2 : ouverture d'une ANCIENNE borne après la mise à jour, sur téléphone 360 dp,
// Sunmi V2s (360 × 640) et tablette, texte ×1 / ×1,3 / ×2 : espace employé (connexion puis écran de pointage) au-dessus
// du bandeau discret « N pointage(s) de l'ancienne borne en attente d'envoi » ; bandeau entier, sur toute la largeur,
// bas (≤ 20 % de l'écran), au-dessus des boutons système ; aucun débordement ; « Se connecter », « Pointer » et le
// bouton du badge restent atteignables (≥ 48 dp, au-dessus du bandeau). Données fictives.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/prestigepointage/employe/pointage_employe_screen.dart';

import 'outils/pointage_e2e.dart';
import 'pointage_employe_140_e2e_test.dart' show CoffreMemoire, toucher;

void main() {
  setUp(() => PointageEmployeOutils.coffre = CoffreMemoire());
  tearDown(() => PointageEmployeOutils.coffre = null);

  for (final (nom, dp) in const [('telephone 360 dp', Size(360, 720)), ('Sunmi V2s', Size(360, 640)), ('tablette', Size(1280, 800))]) {
    for (final texte in const [1.0, 1.3, 2.0]) {
      testWidgets('$nom, texte ×$texte : espace employé et bandeau de l\'ancienne borne', (t) async {
        t.view.physicalSize = dp * 2;
        t.view.devicePixelRatio = 2;
        t.view.padding = const FakeViewPadding(top: 48, bottom: 96);
        t.view.viewPadding = const FakeViewPadding(top: 48, bottom: 96);
        t.platformDispatcher.textScaleFactorTestValue = texte;
        addTearDown(t.view.reset);
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        final e = PointageE2E();
        await e.preparer(
          configure: true,
          borne: true,
          ancienneBorne: true,
          serveurCoupe: true,
          fileBorne: [pointageAncienneBorne('PT-ERGO-0001'), pointageAncienneBorne('PT-ERGO-0002', il: const Duration(minutes: 5))],
        );
        e.serveur.activerPointageSession({DonneesFictives.login: 'Awa KOUASSI (fictif)'});
        await e.lancer(t);
        await e.attendre(t, const Duration(seconds: 2));
        final b = find.byKey(const Key('pp_bandeau_ancienne_borne'));
        void controler(String ecran) {
          expect(b, findsOneWidget, reason: ecran);
          final r = t.getRect(b);
          expect(r.left, 0, reason: ecran);
          expect(r.right, dp.width, reason: ecran);
          expect(r.bottom, dp.height, reason: '$ecran : en bas de l\'écran');
          expect(r.height, lessThanOrEqualTo(dp.height * 0.2), reason: '$ecran : discret');
          final txt = t.getRect(find.text('2 pointage(s) de l\'ancienne borne en attente d\'envoi'));
          expect(txt.bottom, lessThanOrEqualTo(dp.height - 48), reason: '$ecran : au-dessus des boutons système');
          expect(t.takeException(), isNull, reason: ecran);
        }

        expect(await e.attendreQue(t, find.byKey(const Key('pe_connexion_ecran'))), isTrue);
        controler('connexion');
        await e.serveur.retablir();
        await t.enterText(find.byKey(const Key('pe_login')), DonneesFictives.login);
        await t.enterText(find.byKey(const Key('pe_mdp')), DonneesFictives.motDePasse);
        await t.ensureVisible(find.byKey(const Key('pe_connexion')));
        await t.pump();
        expect(t.getRect(find.byKey(const Key('pe_connexion'))).bottom, lessThanOrEqualTo(t.getRect(b).top), reason: '« Se connecter » au-dessus du bandeau');
        // Défilement vers le champ saisi (texte ×2) terminé avant le toucher, comme pour un vrai doigt.
        await e.attendre(t, const Duration(milliseconds: 600));
        await toucher(t, e, 'pe_connexion');
        expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
        controler('pointage');
        expect(t.getSize(find.byKey(const Key('pe_pointer'))).height, greaterThanOrEqualTo(96));
        await t.ensureVisible(find.byKey(const Key('pe_badge')));
        await t.pump();
        expect(t.getSize(find.byKey(const Key('pe_badge'))).height, greaterThanOrEqualTo(48));
        expect(t.getRect(find.byKey(const Key('pe_badge'))).bottom, lessThanOrEqualTo(t.getRect(b).top), reason: 'badge au-dessus du bandeau');
        await e.fermer(t);
      });
    }
  }
}
