// E2E — 5.6.0 : application entière contre le faux serveur Prestige (données FICTIVES), téléphone 360 × 640 dp,
// Sunmi V2s et tablette : Pré-vente / Vente comptant, 8 modes de l'officine, mobile money choisi à l'encaissement →
// QR statique configuré ENTIÈREMENT visible (au-dessus de « VALIDER »), sans faire défiler ; lecture des QR en échec
// pendant la vente → QR lu à la connexion ; agrégateur désactivé : aucun bouton « Payer par QR / lien ».
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';

import 'outils/app_e2e.dart';
import 'outils/parcours_vente.dart';
import 'outils/qr_statique_fictif.dart';

final _qr = find.byKey(const ValueKey('encaissement-qr'));

Future<AppE2E> _encaissement(WidgetTester t, TailleEcran taille, {bool qrEnEchecPendantLaVente = false}) async {
  taille.appliquer(t);
  final app = AppE2E();
  CatalogueFictif(app.serveur, nombre: 10);
  app.serveur.routes['GET /common/reglement'] = (_) => FauxServeurPrestige.ok({
        'data': [
          for (final e in modesOfficineFictive.entries) {'lgTYPEREGLEMENTID': e.key, 'strNAME': e.value}
        ]
      });
  var lectures = 0;
  app.serveur.routes['GET /modereglement/all'] = (_) {
    lectures++;
    // Connexion : 2 lectures (session et copie hors ligne) ; ensuite, échec si demandé.
    if (qrEnEchecPendantLaVente && lectures > 2) return FauxServeurPrestige.erreurServeur();
    return FauxServeurPrestige.ok(modereglementAllFictif());
  };
  await app.preparer(prefs: {...prefsVente, ...prefsModesFictifs});
  await app.lancer(t);
  expect(await app.seConnecter(t), isTrue);
  await app.ouvrirMenu(t, ListPresentation.dashboard, 'prevente');
  expect(await ajouterAuPanier(t, app, nomCourt(3)), isTrue);
  await app.attendre(t, const Duration(seconds: 2));
  await t.tap(find.byKey(const ValueKey('vente-encaisser')));
  expect(await app.attendreQue(t, find.byKey(const ValueKey('mode-7'))), isTrue);
  return app;
}

void main() {
  for (final taille in [TailleEcran.telephone, TailleEcran.sunmiV2s, TailleEcran.tablette]) {
    testWidgets('${taille.nom} : mobile money choisi → QR configuré entièrement visible', (t) async {
      final app = await _encaissement(t, taille);
      await t.tap(find.byKey(const ValueKey('mode-7')));
      await app.attendre(t, const Duration(milliseconds: 600));
      expect(_qr, findsOneWidget);
      expect(entierementVisible(t, _qr), isTrue, reason: 'sous la barre « VALIDER » avant la 5.6.0 (360 × 640)');
      expect(find.text('Faites scanner ce QR au client'), findsOneWidget);
      expect(find.byKey(const ValueKey('pm-qr-unique')), findsNothing, reason: 'agrégateur désactivé');
      expect(t.takeException(), isNull);
      await app.fermer(t);
    });
  }

  testWidgets('lecture des QR en échec pendant la vente → QR lu à la connexion', (t) async {
    final app = await _encaissement(t, TailleEcran.telephone, qrEnEchecPendantLaVente: true);
    await t.tap(find.byKey(const ValueKey('mode-10')));
    await app.attendre(t, const Duration(milliseconds: 600));
    expect(entierementVisible(t, _qr), isTrue);
    await app.fermer(t);
  });
}
