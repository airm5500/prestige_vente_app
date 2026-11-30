// 5.6.0 — QR statique des modes de règlement (retour du pharmacien du 29/11 : « on ne voit plus le QR code après
// avoir sélectionné un mobile money »). Données FICTIVES communes aux tests : image PNG 1×1 (QR factice), modes d'une
// officine (8 modes : 4 rangées de tuiles sur un téléphone 360 dp), réponse de GET v1/modereglement/all telle que le
// serveur la produit (ModeReglementServiceImpl.fetchAll + org.json : octets SIGNÉS), passerelle de vente minimale.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/models/payment_method_qr.dart';
import 'package:prestige_vente_app/api/models/sale.dart';
import 'package:prestige_vente_app/paiements/paiements_mobile.dart';
import 'package:prestige_vente_app/providers/settings_provider.dart';
import 'package:prestige_vente_app/ventes/core/vente_gateway.dart';
import 'package:prestige_vente_app/ventes/core/vente_result.dart';
import 'package:prestige_vente_app/ventes/prevente/encaissement_page.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:provider/provider.dart';

/// PNG 1×1 valide (QR factice : jamais une vraie image de QR).
final pngQrFictif = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, //
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00, //
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

/// Octets tels qu'org.json les écrit pour un `byte[]` Java (signés, -128..127).
List<int> octetsSignes(Uint8List b) => [for (final x in b) x > 127 ? x - 256 : x];

/// Modes de /common/reglement d'une officine fictive (lgTYPEREGLEMENTID, strNAME).
const modesOfficineFictive = <String, String>{
  '1': 'Espèces',
  '2': 'CHEQUE',
  '3': 'CARTE BANCAIRE',
  '7': 'ORANGE MONEY',
  '8': 'MOOV MONEY',
  '9': 'MTN MONEY',
  '10': 'WAVE',
  '19': 'DJAMO',
};

List<PaymentMethod> get modesFictifs => [for (final e in modesOfficineFictive.entries) PaymentMethod(id: e.key, name: e.value)];

/// Ligne de GET v1/modereglement/all (ModeReglementTDO) : id du mode (≠ type), type, nom, QR des mobile money.
Map<String, dynamic> modeReglementJson(String type, String nom, {String? modeId, Object? qr = _sans, bool mobileMoney = false}) => {
      'id': modeId ?? 'MR-$type',
      'typeReglementId': type,
      'name': nom,
      if (!identical(qr, _sans)) 'qrCode': qr,
      'mobileMoney': mobileMoney,
      'clientRequis': false,
    };
const Object _sans = Object();

/// Réponse complète de GET v1/modereglement/all : les mobile money (7, 8, 9, 10, 19) ont un QR configuré.
Map<String, dynamic> modereglementAllFictif({bool avecQr = true}) {
  final data = [
    for (final e in modesOfficineFictive.entries)
      modeReglementJson(e.key, e.value,
          mobileMoney: int.parse(e.key) >= 7, qr: avecQr && int.parse(e.key) >= 7 ? octetsSignes(pngQrFictif) : _sans),
  ];
  return {'total': data.length, 'data': data};
}

/// Préférences : tous les modes de l'officine activés sur l'appareil.
const prefsModesFictifs = <String, Object>{
  'enabled_payment_method_ids': ['1', '2', '3', '7', '8', '9', '10', '19'],
};

/// Passerelle minimale : modes, QR (réponse ou échec), clôture acceptée.
class GatewayQrFictive implements VenteGateway {
  List<PaymentMethod> modes = modesFictifs;
  VenteResult<List<PaymentMethodQr>> Function() qr = () => VenteOk([
        for (final e in modesOfficineFictive.entries)
          if (int.parse(e.key) >= 7) PaymentMethodQr(id: e.key, name: e.value, qrCode: pngQrFictif, modeId: 'MR-${e.key}'),
      ]);
  int lecturesQr = 0;

  @override
  Future<VenteResult<List<PaymentMethod>>> paymentMethods() async => VenteOk(modes);

  @override
  Future<VenteResult<List<PaymentMethodQr>>> paymentMethodsWithQr() async {
    lecturesQr++;
    return qr();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

/// Ouvre [page] (route poussée, comme l'application) avec les modes de l'officine activés.
Future<void> ouvrirEncaissement(WidgetTester t, Widget Function() page, {List<String>? actives}) async {
  final settings = SettingsProvider();
  await settings.loadSettings();
  for (final id in actives ?? modesOfficineFictive.keys) {
    if (!settings.enabledPaymentMethodIds.contains(id)) settings.togglePaymentMethod(id, true);
  }
  await t.pumpWidget(ChangeNotifierProvider<SettingsProvider>.value(
    value: settings,
    child: MaterialApp(
      home: Builder(
        builder: (ctx) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => Navigator.of(ctx).push(MaterialPageRoute(builder: (_) => page())),
              child: const Text('Ouvrir'),
            ),
          ),
        ),
      ),
    ),
  ));
  await t.tap(find.text('Ouvrir'));
  await t.pumpAndSettle();
}

/// Taille logique (dp) et échelle de texte.
void tailleEcran(WidgetTester t, Size dp, {double dpr = 2.0, double texte = 1.0, EdgeInsets? systeme}) {
  t.view.physicalSize = dp * dpr;
  t.view.devicePixelRatio = dpr;
  t.platformDispatcher.textScaleFactorTestValue = texte;
  if (systeme != null) {
    t.view.padding = FakeViewPadding(top: systeme.top * dpr, bottom: systeme.bottom * dpr);
    t.view.viewPadding = FakeViewPadding(top: systeme.top * dpr, bottom: systeme.bottom * dpr);
  }
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
}

/// Le widget [f] est-il ENTIÈREMENT visible : dans l'écran, au-dessus de la barre « VALIDER » ?
bool entierementVisible(WidgetTester t, Finder f) {
  if (f.evaluate().isEmpty) return false;
  final r = t.getRect(f);
  final ecran = t.view.physicalSize / t.view.devicePixelRatio;
  final bas = t.view.padding.bottom / t.view.devicePixelRatio;
  var limite = ecran.height - bas;
  final barre = find.byKey(const ValueKey('encaissement-valider'));
  if (barre.evaluate().isNotEmpty) limite = t.getRect(barre).top - 8;
  return r.top >= 0 && r.bottom <= limite && r.left >= 0 && r.right <= ecran.width;
}

/// Page d'encaissement d'une vente fictive de 4 125 F (comptant, ou part client assurance si [assurance]).
EncaissementPage pageEncaissementFictive({
  required EncaissementActions actions,
  ListPresentation style = ListPresentation.dashboard,
  bool assurance = false,
  PaiementsMobile? paiementsMobile,
}) =>
    EncaissementPage(
      paiementsMobile: paiementsMobile,
      actions: actions,
      expectedChanges: 1,
      summary: SaleSummary(montant: 4125, montantNet: 4125, reference: 'REF-FICT-1', venteId: 'V-FICT-1'),
      itemCount: 2,
      presentation: style,
      initialCopies: 1,
      totalLabel: assurance ? 'Part client à payer' : 'Total à payer',
    );

/// Agrégateur mobile money (B3) fictif : opérateurs annoncés par GET v1/paiements-mobile/capacites.
class AgregateurFictif implements PaiementsMobileApi {
  final List<String> operateurs;
  AgregateurFictif(this.operateurs);

  @override
  Future<VenteResult<CapacitesPM>> capacites() async => VenteOk(CapacitesPM(operateurs: operateurs));

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

// ---------------------------------------------------------------------------------------------------------------------
// 5.7.0 — serveur du 26/11 (journal support J26-7, commit serveur 56e0e1c) : la liste ne porte plus les octets mais
// `qrCodeUrl` = « ../api/v1/modereglement/{id du mode}/qrcode?v=<taille> » ; l'image est servie par
// GET v1/modereglement/{id}/qrcode (image/png ; 404 sans image ; 401 sans session).
// ---------------------------------------------------------------------------------------------------------------------

/// Réponse de GET v1/modereglement/all du serveur du 26/11 : aucun octet, adresse de l'image des mobile money.
Map<String, dynamic> modereglementAllAdresses({Set<String> sansQr = const {}}) {
  final data = [
    for (final e in modesOfficineFictive.entries)
      {
        'id': 'MR-${e.key}',
        'typeReglementId': e.key,
        'name': e.value,
        'mobileMoney': int.parse(e.key) >= 7,
        'clientRequis': false,
        'qrCodeUrl': int.parse(e.key) >= 7 && !sansQr.contains(e.key) ? '../api/v1/modereglement/MR-${e.key}/qrcode?v=${pngQrFictif.length}' : null,
      },
  ];
  return {'total': data.length, 'data': data};
}
