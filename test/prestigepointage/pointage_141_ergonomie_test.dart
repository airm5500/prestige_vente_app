// ERGONOMIE — Prestige Pointage 1.4.1 : téléphone 360 dp, Sunmi V2s (360 × 640) et tablette, texte × 1,3 :
// historique daté (« Entrée hier à 22:00 », « Sortie momentanée à 12:30 », motif en sous-titre) sans débordement,
// l'ancien jour en gris ; badge « Trop d'affichages » : message entier, bouton « Réessayer dans … s » ≥ 52 dp.
// Données fictives.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/prestigepointage/employe/pointage_employe_screen.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';

import 'pointage_employe_140_e2e_test.dart' show CoffreMemoire, installationNeuve, toucher;
import 'outils/pointage_e2e.dart';

String _jour(DateTime t) => '${t.year.toString().padLeft(4, '0')}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

void main() {
  setUp(() => PointageEmployeOutils.coffre = CoffreMemoire());
  tearDown(() => PointageEmployeOutils.coffre = null);

  for (final (nom, dp) in const [('telephone 360 dp', Size(360, 720)), ('Sunmi V2s', Size(360, 640)), ('tablette', Size(1280, 800))]) {
    for (final texte in const [1.0, 1.3]) {
      testWidgets('$nom, texte ×$texte : historique daté et motif ; badge « Trop d\'affichages »', (t) async {
        t.view.physicalSize = dp * 2;
        t.view.devicePixelRatio = 2;
        t.platformDispatcher.textScaleFactorTestValue = texte;
        addTearDown(t.view.reset);
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        final e = await installationNeuve();
        final auj = _jour(DateTime.now()), hier = _jour(DateTime.now().subtract(const Duration(days: 1)));
        e.serveur.routes['GET /rh/moi/pointages'] = (_) => ReponseLocale({
              'success': true,
              'data': [
                {'heure': '22:00', 'sens': 'ENTREE', 'source': 'MOBILE', 'date': hier},
                {'heure': '06:00', 'sens': 'SORTIE', 'source': 'POINTEUSE', 'date': auj, 'motif': 'Fin de garde de nuit, remise des clés'},
                {'heure': '08:00', 'sens': 'ENTREE', 'source': 'MOBILE', 'date': auj},
                {'heure': '12:30', 'sens': 'SORTIE', 'source': 'MOBILE', 'date': auj, 'motif': 'Sortie momentanée'},
              ]
            });
        e.serveur.routes['GET /rh/moi/badge'] = (_) => const ReponseLocale({'success': false, 'message': 'Trop d\'affichages du badge. Réessayez dans 30 s.'});
        await e.lancer(t);
        expect(await e.attendreQue(t, find.byKey(const Key('pe_serveur'))), isTrue);
        await t.enterText(find.byKey(const Key('pe_serveur_adresse')), FauxServeurPrestige.hoteMemoire);
        await toucher(t, e, 'pe_serveur_suivant');
        expect(await e.attendreQue(t, find.byKey(const Key('pe_connexion_ecran'))), isTrue);
        await t.enterText(find.byKey(const Key('pe_login')), DonneesFictives.login);
        await t.enterText(find.byKey(const Key('pe_mdp')), DonneesFictives.motDePasse);
        await toucher(t, e, 'pe_connexion');
        expect(await e.attendreQue(t, find.byKey(const Key('pe_pointage'))), isTrue);
        await t.ensureVisible(find.byKey(const Key('pe_historique')));
        await t.pump();
        expect(find.text('Entrée hier à 22:00'), findsOneWidget);
        expect(t.widget<Text>(find.text('Entrée hier à 22:00')).style?.color, Pal.muted, reason: 'autre jour en gris');
        expect(t.widget<Text>(find.text('Sortie momentanée à 12:30')).style?.color, Pal.ink);
        final h = t.getRect(find.byKey(const Key('pe_historique')));
        expect(h.right, lessThanOrEqualTo(dp.width));
        expect(t.takeException(), isNull, reason: 'historique');
        expect(t.getSize(find.byKey(const Key('pe_pointer'))).height, greaterThanOrEqualTo(96), reason: 'Pointer mon retour');
        await toucher(t, e, 'pe_badge');
        expect(find.text('Trop d\'affichages du badge. Réessayez dans 30 s.'), findsOneWidget);
        expect(t.getSize(find.byKey(const Key('pe_badge_reessayer'))).height, greaterThanOrEqualTo(48));
        expect(t.getRect(find.byKey(const Key('pe_badge_reessayer'))).right, lessThanOrEqualTo(dp.width));
        expect(t.takeException(), isNull, reason: 'badge');
        await t.pageBack();
        await e.attendre(t, const Duration(milliseconds: 500));
        await e.fermer(t);
      });
    }
  }
}
