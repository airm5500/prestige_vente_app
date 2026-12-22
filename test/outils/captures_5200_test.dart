// Aperçus RÉELS (polices Roboto, rapport de pixels 2) de la vente assurance et du panier comptant, données FICTIVES,
// pour prouver qu'une vente SANS prix de référence est identique avant / après Prestige Mobile V3 5.20.0.
// Ce fichier n'utilise que des API présentes AVANT la 5.20.0 : il est exécuté tel quel sur 5.19.0+73 (« avant ») et
// sur 5.20.0+74 (« apres »), puis les images sont comparées pixel par pixel. Outil hors CI :
//   CAPTURES=/dossier/avant flutter test test/outils/captures_5200_test.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/models/assurance_sale_summary.dart';
import 'package:prestige_vente_app/api/models/ayant_droit.dart';
import 'package:prestige_vente_app/api/models/client_assurance.dart';
import 'package:prestige_vente_app/api/models/officine.dart';
import 'package:prestige_vente_app/api/models/payment_method_qr.dart';
import 'package:prestige_vente_app/api/models/product.dart';
import 'package:prestige_vente_app/api/models/sale.dart';
import 'package:prestige_vente_app/api/models/user.dart';
import 'package:prestige_vente_app/providers/auth_provider.dart';
import 'package:prestige_vente_app/providers/settings_provider.dart';
import 'package:prestige_vente_app/ventes/assurance/vente_assurance_screen.dart';
import 'package:prestige_vente_app/ventes/common/vente_dialogs.dart';
import 'package:prestige_vente_app/ventes/core/product_lookup.dart';
import 'package:prestige_vente_app/ventes/core/vente_gateway.dart';
import 'package:prestige_vente_app/ventes/core/vente_result.dart';
import 'package:prestige_vente_app/ventes/prevente/vente_cart.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'captures_store_v3_test.dart' show chargerPolicesReelles, capturerFidele;

final _base = Platform.environment['CAPTURES'] ?? '/tmp/apercus_5200';
final _actif = Platform.environment['CAPTURES'] != null;

/// Assurances fictives du client (identifiant, compte, nom, taux).
const tpsApercu = [('TP-A', 'CPT-A', 'ASSUREUR A', 80), ('TP-B', 'CPT-B', 'MUTUELLE B', 20)];

ProductSearchResult _p(String id, String nom, int prix) =>
    ProductSearchResult(lgFAMILLEID: id, strNAME: nom, intCIP: '99900$id', intPRICE: prix, intNUMBERAVAILABLE: 40, strLIBELLEE: '', intPAF: 0);
final produitsApercu = [_p('1', 'PRODUIT FICTIF 1000 CPR B/8', 1000), _p('2', 'SIROP FICTIF 125ML', 2500)];

ClientAssurance clientApercu() => ClientAssurance(
      lgCLIENTID: 'CL-FICT-1',
      fullName: 'CLIENT FICTIF',
      strFIRSTNAME: 'CLIENT',
      strLASTNAME: 'FICTIF',
      strNUMEROSECURITESOCIAL: 'MAT-FICT',
      tiersPayants: [
        for (final (i, t) in tpsApercu.indexed)
          ClientTiersPayant(lgTIERSPAYANTID: t.$1, tpFullName: t.$3, taux: t.$4, numSecurity: 'MAT-${t.$2}', compteTp: t.$2, order: i + 1, principal: i == 0),
      ],
      ayantDroits: [
        AyantDroit(lgAYANTSDROITSID: 'CL-FICT-1', lgCLIENTID: 'CL-FICT-1', fullName: 'CLIENT FICTIF', strFIRSTNAME: 'CLIENT', strLASTNAME: 'FICTIF', strNUMEROSECURITESOCIAL: 'MAT-FICT', strSEXE: ''),
      ],
    );

/// Passerelle d'aperçu (API d'avant la 5.20.0 seulement). Les lignes portent `referencesTp` aux valeurs par défaut,
/// comme le serveur quand KEY_PRIX_REF_CAISSE = 1 : l'application d'avant les ignore.
class GwApercu5200 implements VenteGateway {
  final List<Map<String, dynamic>> lignes = [];
  List<VenteTp> tps = const [];

  Map<String, dynamic> ligneJson(int i, ProductSearchResult p, int qte) => {
        'lgPREENREGISTREMENTDETAILID': 'L${i + 1}',
        'lgFAMILLEID': p.lgFAMILLEID,
        'strNAME': p.strNAME,
        'intCIP': p.intCIP,
        'intQUANTITY': qte,
        'intPRICEUNITAIR': p.intPRICE,
        'intPRICE': p.intPRICE * qte,
        'strREF': 'REF-FICT-1',
        'comptant': false,
        'referencesTp': [
          for (final t in tpsApercu)
            {'detailId': 'L${i + 1}', 'tpId': t.$1, 'compteTpId': t.$2, 'libelle': t.$3, 'valeur': p.intPRICE, 'taux': t.$4, 'defaut': true, 'premier': false},
        ],
      };

  /// Parts : chaque assurance prend son taux du montant, bornée à ce qui reste (comme le serveur sans référence).
  AssuranceSaleSummary net() {
    final total = lignes.fold<int>(0, (s, l) => s + (l['intPRICE'] as int));
    var reste = total;
    final r = <TiersPayantSummary>[];
    for (final t in tps) {
      final d = total * t.taux ~/ 100;
      final part = d < reste ? d : reste;
      reste -= part;
      r.add(TiersPayantSummary(numBon: t.numBon, taux: t.taux, compteTp: t.compteTp, tpnet: part));
    }
    return AssuranceSaleSummary(montant: total, montantTp: total - reste, montantNet: reste, tierspayants: r);
  }

  @override
  Future<VenteResult<List<ClientAssurance>>> searchClients(String query, {required String typeClientId}) async => VenteOk([clientApercu()]);
  @override
  Future<VenteResult<List<AyantDroit>>> ayantDroits(String clientId) async => VenteOk(clientApercu().ayantDroits);
  @override
  Future<VenteResult<List<ProductSearchResult>>> searchProducts(String query) async =>
      VenteOk([for (final p in produitsApercu) if (p.strNAME.contains(query.toUpperCase().replaceAll('%', ''))) p]);
  @override
  Future<VenteResult<ProductPage>> searchProductsPage(String query, int start, int limit) async {
    final l = (await searchProducts(query)).valueOrNull!;
    return VenteOk(ProductPage(start == 0 ? l : const [], l.length));
  }

  @override
  Future<VenteResult<String>> addItemAssurance({
    required String produitId,
    required int qte,
    required int itemPu,
    required String clientId,
    required String ayantDroitId,
    required String natureVenteId,
    required String typeVenteId,
    required String? userVendeurId,
    required List<VenteTp> tierspayants,
    String? venteId,
  }) async {
    tps = tierspayants;
    lignes.add(ligneJson(lignes.length, produitsApercu.firstWhere((p) => p.lgFAMILLEID == produitId), qte));
    return const VenteOk('V-FICT-1');
  }

  @override
  Future<VenteResult<List<SaleItemDetail>>> saleDetails(String venteId) async => VenteOk([for (final l in lignes) SaleItemDetail.fromJson(l)]);
  @override
  Future<VenteResult<AssuranceSaleSummary>> netAssurance({required String venteId, required List<VenteTp> tierspayants}) async {
    tps = tierspayants;
    return VenteOk(net());
  }

  @override
  Future<VenteResult<List<PaymentMethodQr>>> paymentMethodsWithQr() async => const VenteOk([]);
  @override
  Future<VenteResult<Map<String, dynamic>>> fullSale(String venteId) async => const VenteOk({'strSTATUT': 'pending'});

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

class _Auth extends AuthProvider {
  _Auth() : super(ApiService(baseUrl: 'http://srv-fictif.local'));
  @override
  bool get isAdmin => false;
  @override
  User? get user => User(userId: 'U-FICT', login: 'caisse.demo', firstName: 'Caisse', lastName: 'Démo', officineName: 'PHARMACIE DE DEMONSTRATION');
  @override
  Officine? get officine => Officine(fullName: 'DR DEMO', nomComplet: 'PHARMACIE DE DEMONSTRATION');
}

void tailleApercu(WidgetTester t, Size dp, {double texte = 1}) {
  t.view.physicalSize = dp * 2; // deviceScaleFactor 2
  t.view.devicePixelRatio = 2;
  t.view.padding = const FakeViewPadding(top: 48);
  t.view.viewPadding = const FakeViewPadding(top: 48);
  t.platformDispatcher.textScaleFactorTestValue = texte;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<void> captureApercu(WidgetTester t, String dossier, String nom) =>
    capturerFidele(t, find.byType(MaterialApp).first, Uri.file('$dossier/$nom.png'));

/// Vente assurance jusqu'au panier : client fictif, deux assurances, bons, deux produits.
Future<void> ouvrirApercuAssurance(WidgetTester t, VenteGateway gw, ListPresentation style) async {
  final settings = SettingsProvider();
  await settings.loadSettings();
  await t.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>(create: (_) => _Auth()),
      ChangeNotifierProvider<SettingsProvider>.value(value: settings),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Builder(
        builder: (ctx) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => Navigator.of(ctx).push(MaterialPageRoute(builder: (_) => VenteAssuranceScreen(gateway: gw, presentation: style))),
              child: const Text('Ouvrir'),
            ),
          ),
        ),
      ),
    ),
  ));
  await t.tap(find.text('Ouvrir'));
  await t.pumpAndSettle();
  await t.enterText(find.byKey(const ValueKey('assurance-client-recherche')), 'client');
  await t.pump(const Duration(milliseconds: 700));
  await t.pumpAndSettle();
  await t.tap(find.text('CLIENT FICTIF').first);
  await t.pumpAndSettle();
  for (final (i, tp) in tpsApercu.indexed) {
    await t.enterText(find.byKey(ValueKey('assurance-bon-${tp.$2}')), 'BON-FICT-${i + 1}');
  }
  await t.pump();
  await t.tap(find.byKey(const ValueKey('assurance-continuer')));
  await t.pumpAndSettle();
  for (final (q, n) in [('PRODUIT FICTIF', '2'), ('SIROP FICTIF', '1')]) {
    await t.enterText(find.byKey(const ValueKey('vente-recherche')), q);
    await t.pump(const Duration(milliseconds: 700));
    await t.pumpAndSettle();
    await t.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextFormField)), n);
    await t.tap(find.text('Ajouter'));
    await t.pumpAndSettle();
  }
  FocusManager.instance.primaryFocus?.unfocus();
  await t.pumpAndSettle();
}

final _lignesComptant = [
  SaleItemDetail(lgPREENREGISTREMENTDETAILID: 'C1', lgFAMILLEID: '1', strNAME: 'PRODUIT FICTIF 1000 CPR B/8', intCIP: '999001', intQUANTITY: 2, intPRICEUNITAIR: 1000, intPRICE: 2000, strREF: 'REF-FICT-2'),
  SaleItemDetail(lgPREENREGISTREMENTDETAILID: 'C2', lgFAMILLEID: '2', strNAME: 'SIROP FICTIF 125ML', intCIP: '999002', intQUANTITY: 1, intPRICEUNITAIR: 2500, intPRICE: 2500, strREF: 'REF-FICT-2'),
];

void main() {
  setUpAll(() async {
    await initializeDateFormatting('fr_FR');
    if (_actif) await chargerPolicesReelles();
  });
  setUp(() => SharedPreferences.setMockInitialValues({'enabled_payment_method_ids': ['1']}));

  for (final style in ListPresentation.values) {
    final lettre = style.name.substring(0, 1);
    testWidgets('assurance sans prix de référence — panier ${style.label}', (t) async {
      if (!_actif) return;
      tailleApercu(t, const Size(360, 760));
      await ouvrirApercuAssurance(t, GwApercu5200(), style);
      await captureApercu(t, _base, 'assurance_panier_$lettre');
      await t.tap(find.byTooltip('Modifier').first);
      await t.pumpAndSettle();
      await captureApercu(t, _base, 'assurance_modifier_$lettre');
    });

    testWidgets('comptant (panier commun) — ${style.label}', (t) async {
      if (!_actif) return;
      tailleApercu(t, const Size(360, 640));
      await t.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          body: VenteCartList(
            style: style,
            source: CartSource(
              items: _lignesComptant,
              cartError: null,
              hasVente: true,
              busy: false,
              locked: false,
              reload: () async {},
              updateLine: (_, __, ___) async => const VenteOk(null),
              removeLine: (_) async => const VenteOk(null),
            ),
          ),
        ),
      ));
      await t.pumpAndSettle();
      await captureApercu(t, _base, 'comptant_panier_$lettre');
    });
  }

  testWidgets('fenêtre « Modifier » commune (comptant, carnet)', (t) async {
    if (!_actif) return;
    tailleApercu(t, const Size(360, 640));
    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Builder(builder: (ctx) => Scaffold(body: Center(child: ElevatedButton(onPressed: () => showEditLineDialog(ctx, name: 'PRODUIT FICTIF 1000 CPR B/8', qty: 2, price: 1000), child: const Text('Ouvrir'))))),
    ));
    await t.tap(find.text('Ouvrir'));
    await t.pumpAndSettle();
    await captureApercu(t, _base, 'dialogue_modifier');
  });
}
