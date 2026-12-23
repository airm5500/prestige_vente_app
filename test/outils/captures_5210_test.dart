// Aperçus RÉELS de Prestige Mobile V3 5.21.0 (rapport de pixels 2, polices Roboto), données FICTIVES : répartition
// entre assurances rendue par le serveur (`parts` du PUT, « avant → après » de POST …/parts) :
//  - panier A / B / C : répartition sous la petite ligne, « plafonné » ;
//  - panneau : « Répartition enregistrée » avec l'avertissement de la 5.20.0 ;
//  - confirmation « passe en premier » : avant → après ; clavier ouvert 320 × 568, nom long texte × 1,3 ;
//  - panier 320 × 568 texte × 1,3, nom d'assurance long.
// Les montants sont fabriqués ici (simulation du serveur pour l'aperçu) ; l'application ne fait que les afficher.
// Les aperçus « sans parts » (identiques à la 5.20.0) viennent de test/outils/captures_5200_pec_test.dart, exécuté sur
// 5.20.0+74 et 5.21.0+75. Outil hors CI : CAPTURES=/dossier flutter test test/outils/captures_5210_test.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:prestige_vente_app/api/models/reference_tp.dart';
import 'package:prestige_vente_app/ventes/assurance/prix_reference.dart';
import 'package:prestige_vente_app/ventes/core/vente_gateway.dart';
import 'package:prestige_vente_app/ventes/core/vente_result.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'captures_5200_pec_test.dart' show GwApercuPec;
import 'captures_5200_test.dart';
import 'captures_store_v3_test.dart' show chargerPolicesReelles;

final _base = Platform.environment['CAPTURES'] ?? '/tmp/apercus_5210/nouveaux';
final _actif = Platform.environment['CAPTURES'] != null;

/// Vente de l'aperçu 5.20.0, avec `parts` (simulation du serveur : l'assurance en premier d'abord, chacune bornée au
/// reste de la ligne) et POST …/parts.
class GwApercu5210 extends GwApercuPec {
  final Set<String> plafonnes = {};

  List<PartLigneTp> _parts(String detailId, {String? premierForce}) {
    final l = lignes.firstWhere((x) => x['lgPREENREGISTREMENTDETAILID'] == detailId);
    final pu = l['intPRICEUNITAIR'] as int, q = l['intQUANTITY'] as int;
    final p = premierForce ?? premier[detailId];
    final ordre = [...tpsApercu.where((t) => t.$1 == p), ...tpsApercu.where((t) => t.$1 != p)];
    var reste = pu * q;
    return [
      for (final t in ordre)
        () {
          final s = saisies[(detailId, t.$1)];
          final d = (s?.$1 ?? pu) * q * (t.$1 == p ? 100 : (s?.$2 ?? t.$4)) ~/ 100;
          final part = d < reste ? d : reste;
          reste -= part;
          return PartLigneTp(tiersPayantId: t.$1, demande: d, part: part, plafonne: plafonnes.contains(t.$1));
        }(),
    ];
  }

  @override
  Future<VenteResult<ReponseSaisieReference>> enregistrerReference(
      {required String venteId,
      required String detailId,
      required String tiersPayantId,
      required int valeur,
      required int taux,
      required List<VenteTp> tierspayants}) async {
    final r = await super
        .enregistrerReference(venteId: venteId, detailId: detailId, tiersPayantId: tiersPayantId, valeur: valeur, taux: taux, tierspayants: tierspayants);
    return VenteOk(ReponseSaisieReference(net: r.valueOrNull!.net, parts: _parts(detailId)));
  }

  @override
  Future<({List<PartLigneTp> avant, List<PartLigneTp> parts})?> partsSiPremier(
          {required String venteId, required String detailId, required String tiersPayantId, required int valeur, required List<VenteTp> tierspayants}) async =>
      (avant: _parts(detailId), parts: _parts(detailId, premierForce: tiersPayantId));
}

Future<void> _panneau(WidgetTester t) async {
  await t.tap(find.byTooltip('Modifier').first);
  await t.pumpAndSettle();
  await t.tap(find.byKey(const ValueKey('ligne-supplement')));
  await t.pumpAndSettle();
}

/// B à 80 % alors que A a 80 % : le serveur limite B au reste (avertissement, panneau ouvert).
Future<void> _bA80(WidgetTester t) async {
  await _panneau(t);
  await t.enterText(find.byKey(const ValueKey('pec-taux-TP-B')), '80');
  await t.pump();
  await t.tap(find.byKey(const ValueKey('pec-enregistrer')));
  await t.pumpAndSettle();
  FocusManager.instance.primaryFocus?.unfocus();
  await t.pumpAndSettle();
}

Future<void> _fermer(WidgetTester t) async {
  await t.tap(find.byKey(const ValueKey('pec-fermer')));
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('fr_FR');
    if (_actif) await chargerPolicesReelles();
  });
  setUp(() => SharedPreferences.setMockInitialValues({
        'enabled_payment_method_ids': ['1']
      }));

  for (final style in ListPresentation.values) {
    final lettre = style.name.substring(0, 1);
    testWidgets('panier : répartition sous la ligne — ${style.label}', (t) async {
      if (!_actif) return;
      tailleApercu(t, const Size(360, 760));
      await ouvrirApercuAssurance(t, GwApercu5210(), style);
      await _bA80(t);
      if (style == ListPresentation.dashboard) await captureApercu(t, _base, 'panneau_repartition');
      await _fermer(t);
      await captureApercu(t, _base, 'panier_repartition_$lettre');
    });
  }

  testWidgets('panier : « plafonné »', (t) async {
    if (!_actif) return;
    tailleApercu(t, const Size(360, 760));
    await ouvrirApercuAssurance(t, GwApercu5210()..plafonnes.add('TP-B'), ListPresentation.dashboard);
    await _bA80(t);
    await _fermer(t);
    await captureApercu(t, _base, 'panier_repartition_plafonne');
  });

  for (final (nom, taille, texte) in [
    ('panier_repartition_320x568_texte13', const Size(320, 568), 1.3),
    ('panier_repartition_320x568', const Size(320, 568), 1.0),
    ('panier_repartition_360x640_texte13', const Size(360, 640), 1.3),
  ]) {
    testWidgets('panier — $nom, nom long', (t) async {
      if (!_actif) return;
      tailleApercu(t, const Size(360, 760));
      final gw = GwApercu5210()
        ..longNom = 'MUTUELLE GENERALE DES AGENTS DES ETABLISSEMENTS FICTIFS'
        ..plafonnes.add('TP-B');
      await ouvrirApercuAssurance(t, gw, ListPresentation.dashboard);
      await _bA80(t);
      await _fermer(t);
      t.view.physicalSize = taille * 2;
      t.platformDispatcher.textScaleFactorTestValue = texte;
      await t.pumpAndSettle();
      await t.ensureVisible(find.byKey(const ValueKey('ligne-repartition-TP-B')));
      await t.pumpAndSettle();
      await captureApercu(t, _base, nom);
    });
  }

  testWidgets('confirmation « passe en premier » : avant → après', (t) async {
    if (!_actif) return;
    tailleApercu(t, const Size(360, 760));
    await ouvrirApercuAssurance(t, GwApercu5210(), ListPresentation.dashboard);
    await _panneau(t);
    await t.enterText(find.byKey(const ValueKey('pec-taux-TP-B')), '100');
    await t.pump();
    await t.tap(find.byKey(const ValueKey('pec-enregistrer')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 800));
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pumpAndSettle();
    await captureApercu(t, _base, 'confirmation_avant_apres');
  });

  for (final (nom, taille, texte) in [
    ('confirmation_clavier_320x568', const Size(320, 568), 1.0),
    ('confirmation_nom_long_texte13', const Size(360, 640), 1.3)
  ]) {
    testWidgets('confirmation clavier ouvert — $nom', (t) async {
      if (!_actif) return;
      tailleApercu(t, const Size(360, 760));
      final gw = GwApercu5210()..longNom = 'MUTUELLE GENERALE DES AGENTS DES ETABLISSEMENTS FICTIFS';
      await ouvrirApercuAssurance(t, gw, ListPresentation.dashboard);
      await _panneau(t);
      t.view.physicalSize = taille * 2;
      t.platformDispatcher.textScaleFactorTestValue = texte;
      t.view.viewInsets = FakeViewPadding(bottom: taille.height * 0.42 * 2);
      final avant = FlutterError.onError;
      FlutterError.onError = (_) {}; // écran de vente derrière le panneau : débordement d'avant la 5.20.0 (voir les tests)
      try {
        await t.pumpAndSettle();
        await t.enterText(find.byKey(const ValueKey('pec-taux-TP-B')), '100');
        await t.pump();
        await t.tap(find.byKey(const ValueKey('pec-enregistrer')));
        await t.pump();
        await t.pump(const Duration(milliseconds: 800));
        await t.pumpAndSettle();
        await captureApercu(t, _base, nom);
      } finally {
        FlutterError.onError = avant;
      }
    });
  }
}
