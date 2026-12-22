// Aperçus RÉELS de Prestige Mobile V3 5.20.0 (rapport de pixels 2, polices Roboto), données FICTIVES :
//  - vente assurance avec la fonction ACTIVE mais sans prix de référence (lignes aux valeurs par défaut) : doit être
//    identique au pixel près à l'aperçu « avant » (5.19.0, test/outils/captures_5200_test.dart) ;
//  - fenêtre « Modifier » avec « Prise en charge », panneau (valeurs par défaut, saisie, refus, confirmation « passe en
//    premier », clavier ouvert 320 × 568, nom long texte × 1,3), petite ligne sous le produit, hors ligne ;
//  - PDF du pointage BL avec un commentaire « Expliquer l'écart » de 200 caractères (rastérisé ensuite par pdftoppm).
// Outil hors CI : CAPTURES=/dossier flutter test test/outils/captures_5200_pec_test.dart --update-goldens
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:prestige_vente_app/api/models/assurance_sale_summary.dart';
import 'package:prestige_vente_app/api/models/bon_livraison_item.dart';
import 'package:prestige_vente_app/api/models/reference_tp.dart';
import 'package:prestige_vente_app/api/models/product.dart';
import 'package:prestige_vente_app/horsligne/horsligne.dart';
import 'package:prestige_vente_app/reception/explications_ecarts.dart';
import 'package:prestige_vente_app/services/pdf_service.dart';
import 'package:prestige_vente_app/ventes/assurance/prix_reference.dart';
import 'package:prestige_vente_app/ventes/core/vente_gateway.dart';
import 'package:prestige_vente_app/ventes/core/vente_result.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../commentaire_200_5200_test.dart' show commentaireFictif;
import 'captures_5200_test.dart';
import 'captures_store_v3_test.dart' show chargerPolicesReelles;
import 'pdf_pointage_fictif.dart';

final _base = Platform.environment['CAPTURES'] ?? '/tmp/apercus_5200/panneau';
final _actif = Platform.environment['CAPTURES'] != null;

/// Même vente fictive que l'aperçu « avant », avec les routes des prix de référence (simulation du serveur).
class GwApercuPec extends GwApercu5200 implements PrixReferenceGateway {
  final Map<(String, String), (int, int)> saisies = {};
  final Map<String, String> premier = {};
  String longNom = '';

  @override
  Map<String, dynamic> ligneJson(int i, ProductSearchResult p, int qte) {
    final j = super.ligneJson(i, p, qte);
    return {...j, 'referencesTp': _refs(j)};
  }

  List<Map<String, dynamic>> _refs(Map<String, dynamic> l) {
    final id = l['lgPREENREGISTREMENTDETAILID'] as String, pu = l['intPRICEUNITAIR'] as int;
    return [
      for (final (i, t) in tpsApercu.indexed)
        {
          'detailId': id,
          'tpId': t.$1,
          'compteTpId': t.$2,
          'libelle': i == 1 && longNom.isNotEmpty ? longNom : t.$3,
          'valeur': saisies[(id, t.$1)]?.$1 ?? pu,
          'taux': premier[id] == t.$1 ? 100 : (saisies[(id, t.$1)]?.$2 ?? t.$4),
          'defaut': !saisies.containsKey((id, t.$1)),
          'premier': premier[id] == t.$1,
        },
    ];
  }

  void _maj() {
    for (var i = 0; i < lignes.length; i++) {
      lignes[i] = {...lignes[i], 'referencesTp': _refs(lignes[i])};
    }
  }

  @override
  AssuranceSaleSummary net() {
    final total = lignes.fold<int>(0, (s, l) => s + (l['intPRICE'] as int));
    final parTp = <String, int>{};
    for (final l in lignes) {
      final id = l['lgPREENREGISTREMENTDETAILID'] as String, pu = l['intPRICEUNITAIR'] as int, q = l['intQUANTITY'] as int;
      final ordre = [...tpsApercu.where((t) => premier[id] == t.$1), ...tpsApercu.where((t) => premier[id] != t.$1)];
      var reste = pu * q;
      for (final t in ordre) {
        final s = saisies[(id, t.$1)];
        final d = (s?.$1 ?? pu) * q * (premier[id] == t.$1 ? 100 : (s?.$2 ?? t.$4)) ~/ 100;
        final part = d < reste ? d : reste;
        reste -= part;
        parTp[t.$2] = (parTp[t.$2] ?? 0) + part;
      }
    }
    final r = [for (final t in tps) TiersPayantSummary(numBon: t.numBon, taux: t.taux, compteTp: t.compteTp, tpnet: parTp[t.compteTp] ?? 0)];
    final tp = r.fold<int>(0, (s, x) => s + x.tpnet);
    return AssuranceSaleSummary(montant: total, montantTp: tp, montantNet: total - tp, tierspayants: r);
  }

  @override
  Future<bool> parametreActif(String cle) async => cle != ClesPrixReference.baseParTp;

  @override
  Future<VenteResult<ReponseSaisieReference>> enregistrerReference(
      {required String venteId, required String detailId, required String tiersPayantId, required int valeur, required int taux, required List<VenteTp> tierspayants}) async {
    if (premier[detailId] == tiersPayantId && taux != 100) premier.remove(detailId);
    saisies[(detailId, tiersPayantId)] = (valeur, taux == 100 && premier[detailId] == tiersPayantId ? 20 : taux);
    _maj();
    return VenteOk(ReponseSaisieReference(net: net()));
  }

  @override
  Future<VenteResult<ReponseSaisieReference>> passerEnPremier(
      {required String venteId, required String detailId, required String tiersPayantId, required int valeur, required int taux, required List<VenteTp> tierspayants}) async {
    premier[detailId] = tiersPayantId;
    _maj();
    return VenteOk(ReponseSaisieReference(net: net()));
  }

  @override
  Future<({List<PartLigneTp> avant, List<PartLigneTp> parts})?> partsSiPremier(
          {required String venteId, required String detailId, required String tiersPayantId, required int valeur, required List<VenteTp> tierspayants}) async =>
      null;
}

Future<void> _panneau(WidgetTester t) async {
  await t.tap(find.byTooltip('Modifier').first);
  await t.pumpAndSettle();
  await t.tap(find.byKey(const ValueKey('ligne-supplement')));
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('fr_FR');
    if (_actif) await chargerPolicesReelles();
  });
  setUp(() => SharedPreferences.setMockInitialValues({'enabled_payment_method_ids': ['1']}));
  tearDown(() => HorsLigne.instance.monitor.goOnline());

  for (final style in ListPresentation.values) {
    final lettre = style.name.substring(0, 1);
    testWidgets('fonction active, valeurs par défaut — panier ${style.label} (= avant)', (t) async {
      if (!_actif) return;
      tailleApercu(t, const Size(360, 760));
      await ouvrirApercuAssurance(t, GwApercuPec(), style);
      await captureApercu(t, '$_base/../apres_actif_defaut', 'assurance_panier_$lettre');
    });

    testWidgets('petite ligne sous le produit — ${style.label}', (t) async {
      if (!_actif) return;
      tailleApercu(t, const Size(360, 760));
      final gw = GwApercuPec();
      await ouvrirApercuAssurance(t, gw, style);
      await _panneau(t);
      await t.enterText(find.byKey(const ValueKey('pec-valeur-TP-A')), '600');
      await t.pump();
      await t.tap(find.byKey(const ValueKey('pec-enregistrer')));
      await t.pumpAndSettle();
      await captureApercu(t, _base, 'panier_sous_ligne_$lettre');
    });
  }

  testWidgets('fenêtre « Modifier » avec « Prise en charge », panneau, saisie, refus, confirmation, premier', (t) async {
    if (!_actif) return;
    tailleApercu(t, const Size(360, 760));
    await ouvrirApercuAssurance(t, GwApercuPec(), ListPresentation.dashboard);
    await t.tap(find.byTooltip('Modifier').first);
    await t.pumpAndSettle();
    await captureApercu(t, _base, 'modifier_prise_en_charge');
    await t.tap(find.byKey(const ValueKey('ligne-supplement')));
    await t.pumpAndSettle();
    await captureApercu(t, _base, 'panneau_defaut');
    await t.enterText(find.byKey(const ValueKey('pec-taux-TP-B')), '30');
    await t.pump();
    await captureApercu(t, _base, 'panneau_saisie');
    await t.enterText(find.byKey(const ValueKey('pec-valeur-TP-A')), '4');
    await t.pump();
    await t.tap(find.byKey(const ValueKey('pec-enregistrer')));
    await t.pumpAndSettle();
    await captureApercu(t, _base, 'panneau_refus');
    await t.enterText(find.byKey(const ValueKey('pec-valeur-TP-A')), '1000');
    await t.enterText(find.byKey(const ValueKey('pec-taux-TP-B')), '100');
    await t.pump();
    await t.tap(find.byKey(const ValueKey('pec-enregistrer')));
    await t.pump();
    await captureApercu(t, _base, 'panneau_confirmer_inactif');
    await t.pump(const Duration(milliseconds: 800));
    await captureApercu(t, _base, 'panneau_confirmer');
    await t.tap(find.byKey(const ValueKey('pec-confirmer')));
    await t.pumpAndSettle();
    await captureApercu(t, _base, 'panier_passe_en_premier');
  });

  testWidgets('hors ligne : « Connexion nécessaire »', (t) async {
    if (!_actif) return;
    tailleApercu(t, const Size(360, 760));
    await ouvrirApercuAssurance(t, GwApercuPec(), ListPresentation.dashboard);
    HorsLigne.instance.monitor.goOffline();
    await t.pump();
    await t.tap(find.byTooltip('Modifier').first);
    await t.pumpAndSettle();
    await captureApercu(t, _base, 'modifier_hors_ligne');
  });

  for (final (nom, taille, texte) in [('panneau_clavier_320x568', const Size(320, 568), 1.0), ('panneau_nom_long_texte13', const Size(360, 640), 1.3)]) {
    testWidgets('panneau clavier ouvert — $nom', (t) async {
      if (!_actif) return;
      tailleApercu(t, const Size(360, 760));
      final gw = GwApercuPec()..longNom = 'MUTUELLE GENERALE DES AGENTS DES ETABLISSEMENTS FICTIFS';
      await ouvrirApercuAssurance(t, gw, ListPresentation.dashboard);
      await _panneau(t);
      t.view.physicalSize = taille * 2;
      t.platformDispatcher.textScaleFactorTestValue = texte;
      t.view.viewInsets = FakeViewPadding(bottom: taille.height * 0.42 * 2);
      final avant = FlutterError.onError;
      FlutterError.onError = (_) {}; // écran de vente derrière le panneau : débordement d'avant la 5.20.0 (voir les tests)
      try {
        await t.pumpAndSettle();
        await t.enterText(find.byKey(const ValueKey('pec-taux-TP-B')), '4');
        await t.pump();
        await t.tap(find.byKey(const ValueKey('pec-enregistrer')));
        await t.pumpAndSettle();
        await t.ensureVisible(find.byKey(const ValueKey('pec-taux-TP-B')));
        await t.pumpAndSettle();
        await captureApercu(t, _base, nom);
      } finally {
        FlutterError.onError = avant;
      }
    });
  }

  test('PDF : commentaire « Expliquer l\'écart » de 200 caractères', () async {
    if (!_actif) return;
    BonLivraisonItem it(String id, String nom) => BonLivraisonItem(
        id: id, produitId: 'P$id', nomProduit: nom, cip: '9100$id', qteCommandee: 5, qteRecue: 5, stockFinal: 10, stockInitialReel: 5,
        freeQty: 0, isChecked: false, checkedQuantity: 0, prixAchat: 1000, prixVente: 1500, zoneGeoName: 'RAYON A1');
    final items = [it('1', 'ALPHA FICTIF 500MG CPR'), it('2', 'BETA FICTIF SIROP'), it('3', 'GAMMA FICTIF GEL 30G')];
    final o = await PdfService().construireRapportBl(
        bl: blFictif, items: items, checkedQuantities: const {'1': 9, '2': 10, '3': 12}, filterTitle: 'Tous - Tout', comparisonMode: 'theorique',
        officine: 'PHARMACIE FICTIVE', utilisateur: 'Agent Essai', edition: DateTime(2026, 12, 22, 11, 5), compress: false,
        explications: {
          '1': ExplicationEcart(detailId: '1', motif: MotifEcart.autre, commentaire: commentaireFictif(200), auteur: 'Agent Essai', le: DateTime(2026, 12, 22, 10, 42)),
          '3': ExplicationEcart(detailId: '3', motif: MotifEcart.confusion, detailConfonduId: '1', commentaire: 'court', auteur: 'Agent Essai', le: DateTime(2026, 12, 22, 10, 50)),
        },
        lignesBl: items);
    File('$_base/pdf_commentaire_200.pdf').writeAsBytesSync(o);
  });
}
