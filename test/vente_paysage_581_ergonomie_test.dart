// ERGONOMIE — 5.8.1 : écran de vente (panier) sur un téléphone en PAYSAGE, application ENTIÈRE, faux serveur Prestige
// en mémoire, données FICTIVES (produits « PRODUIT 000n », remises « REMISE FICTIVE »).
//  - 731 × 411 dp (1920 × 1080, densité 2,625) et 640 × 360 dp (1280 × 720, densité 2), texte × 1 et × 1,3, présentations
//    A, B et C : panier de 3 articles, zone client et zone Remise affichées : aucun débordement ni exception (la colonne
//    sous « Total à payer » débordait de 26 px en 5.8.0) ;
//  - bouton Remise visible et touchable (au besoin après défilement des zones) : liste des remises ouverte, remise
//    fictive appliquée, « Brut … · remise … » au pied, toujours sans débordement ;
//  - Prévente et Encaisser entiers à l'écran, touchables, ≥ 48 dp de haut ; total, articles et boîtes au pied ;
//  - panier atteignable : glisser le panier fait défiler les zones, la dernière ligne est visible et touchable ;
//  - portrait (Sunmi V2s, téléphone 360 × 800, texte × 1 et × 1,3) et tablette paysage : disposition d'avant (une
//    colonne, total au-dessus des deux boutons, aucun défilement des zones).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';

import 'outils/app_e2e.dart';
import 'outils/parcours_vente.dart';
import 'outils/remises_fictives.dart';

const _paysages = [
  TailleEcran('Téléphone paysage 731×411 dp', Size(1920, 1080), 2.625),
  TailleEcran('Téléphone paysage 640×360 dp', Size(1280, 720), 2.0),
];

const _defilement = ValueKey('vente-defilement-paysage');

/// Lance l'application (administrateur), ouvre la vente et ajoute 3 articles fictifs. Un débordement (erreur de rendu)
/// fait échouer le test (rapport d'erreurs de flutter_test) ; t.takeException() le vérifie à chaque étape.
Future<AppE2E> _venteDeTroisArticles(WidgetTester t, TailleEcran taille, double texte, ListPresentation style) async {
  taille.appliquer(t);
  t.platformDispatcher.textScaleFactorTestValue = texte;
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  final app = AppE2E();
  CatalogueFictif(app.serveur, nombre: 12);
  RemisesFictives(app.serveur);
  await app.preparer(prefs: {...prefsVente, 'presentation_listes_v1': style.name});
  await app.lancer(t);
  expect(await app.seConnecter(t, login: DonneesFictives.admin, motDePasse: DonneesFictives.motDePasseAdmin), isTrue);
  await app.attendre(t);
  await app.ouvrirMenu(t, style, 'prevente');
  for (final i in [1, 3, 5]) {
    expect(await ajouterAuPanier(t, app, nomCourt(i), qte: '2'), isTrue);
    await app.attendre(t);
  }
  FocusManager.instance.primaryFocus?.unfocus();
  await app.attendre(t, const Duration(seconds: 1));
  return app;
}

/// [f] entier dans l'écran et touchable en son centre.
void _entierEtTouchable(WidgetTester t, Finder f, String nom) {
  final ecran = Offset.zero & (t.view.physicalSize / t.view.devicePixelRatio);
  final r = t.getRect(f);
  expect(ecran.contains(r.topLeft) && ecran.contains(r.bottomRight - const Offset(0.01, 0.01)), isTrue, reason: '$nom hors de l\'écran : $r');
  expect(f.hitTestable(), findsOneWidget, reason: '$nom recouvert');
}

void main() {
  for (final taille in _paysages) {
    for (final texte in const [1.0, 1.3]) {
      for (final style in ListPresentation.values) {
        testWidgets('$taille, texte ×$texte, présentation ${style.name} : sans débordement, Remise, Prévente et Encaisser touchables',
            (t) async {
          final app = await _venteDeTroisArticles(t, taille, texte, style);
          expect(find.byKey(_defilement), findsOneWidget, reason: 'zones au-dessus du panier qui défilent');
          expect(t.takeException(), isNull, reason: 'aucun débordement');

          // Pied : total, articles et boîtes ; Prévente et Encaisser entiers, ≥ 48 dp.
          expect(find.textContaining('3 articles · 6 boîtes'), findsOneWidget);
          for (final k in ['vente-enregistrer-prevente', 'vente-encaisser']) {
            _entierEtTouchable(t, find.byKey(ValueKey(k)), k);
            expect(t.getSize(find.byKey(ValueKey(k))).height, greaterThanOrEqualTo(48), reason: k);
          }

          // Remise : amenée à l'écran si besoin, touchable, liste des remises, remise fictive appliquée.
          final remise = find.byKey(const ValueKey('remise-vente-choisir'));
          await t.ensureVisible(remise);
          await t.pumpAndSettle();
          final pied = t.getRect(find.byKey(const ValueKey('vente-encaisser'))).top;
          expect(t.getRect(remise).bottom, lessThanOrEqualTo(pied), reason: 'Remise sous le pied');
          expect(t.getSize(remise).height, greaterThanOrEqualTo(48));
          _entierEtTouchable(t, remise, 'Remise');
          await t.tap(remise);
          expect(await app.attendreQue(t, find.byKey(const ValueKey('remise-option-REM-FICT-10'))), isTrue, reason: 'liste des remises');
          await t.pumpAndSettle();
          await t.tap(find.byKey(const ValueKey('remise-option-REM-FICT-10')));
          await app.attendre(t);
          expect(find.textContaining('Brut '), findsOneWidget, reason: 'remise au pied');
          expect(find.text('REMISE FICTIVE 10 %'), findsWidgets);

          // Panier : glisser le panier fait défiler les zones, la dernière ligne est visible et touchable.
          await t.drag(find.byKey(_defilement), const Offset(0, -600));
          await t.pumpAndSettle();
          // Ligne du panier telle que le faux serveur la relit (« PRODUIT F5 »).
          final ligne = find.text('PRODUIT F5');
          await t.ensureVisible(ligne.first);
          await t.pumpAndSettle();
          expect(ligne.first.hitTestable(), findsOneWidget, reason: 'dernière ligne du panier');
          for (final k in ['vente-enregistrer-prevente', 'vente-encaisser']) {
            _entierEtTouchable(t, find.byKey(ValueKey(k)), k);
          }
          expect(t.takeException(), isNull);
          await app.fermer(t);
        });
      }
    }
  }

  // Portrait et tablette paysage : disposition d'avant (une colonne, total au-dessus des deux boutons).
  for (final (taille, texte) in [
    (TailleEcran.sunmiV2s, 1.0),
    (TailleEcran.sunmiV2s, 1.3),
    (TailleEcran.telephone360x800, 1.0),
    (TailleEcran.telephone360x800, 1.3),
    (TailleEcran.tablette, 1.0),
  ]) {
    testWidgets('$taille, texte ×$texte : disposition inchangée (aucun défilement des zones, total au-dessus des boutons)', (t) async {
      final app = await _venteDeTroisArticles(t, taille, texte, ListPresentation.dashboard);
      expect(find.byKey(_defilement), findsNothing);
      expect(find.text('Total à payer'), findsOneWidget);
      expect(t.getRect(find.byKey(const ValueKey('vente-net'))).bottom,
          lessThanOrEqualTo(t.getRect(find.byKey(const ValueKey('vente-encaisser'))).top), reason: 'total au-dessus des boutons');
      for (final k in ['vente-enregistrer-prevente', 'vente-encaisser', 'remise-vente-choisir']) {
        _entierEtTouchable(t, find.byKey(ValueKey(k)), k);
      }
      expect(t.takeException(), isNull);
      await app.fermer(t);
    });
  }
}
