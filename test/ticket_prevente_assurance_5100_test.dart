// ÉCRANS (impression Sunmi simulée et aperçu) — 5.10.0 : TOTAL de la vente sur le ticket de PRÉVENTE ASSURANCE
// (retour du pharmacien du 15/12 : « on n'a pas le total de la vente, on en a besoin sur le ticket »).
// Le dessin du serveur (route image `prevente`, ConversionTicket.prevente) ne garde que la part client et la part de
// l'organisme : tant que le serveur n'annonce pas `ticketPreventeTotal: true` (GET v1/app-vente/capacites, demande 81
// point B), le ticket de prévente assurance / carnet est composé par le gabarit local, qui imprime le total brut, la
// part assurance et la part client, en 58 et 80 mm (Sunmi). Serveur qui l'annonce : image du serveur. Prévente
// comptant : image du serveur, inchangée. Données fictives.
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/services/impression_ticket.dart';
import 'package:prestige_vente_app/services/receipt_service.dart';
import 'package:prestige_vente_app/services/ticket_serveur.dart';
import 'package:prestige_vente_app/utils/constants.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'outils/demande63_fictive.dart';
import 'outils/ticket_capture.dart';

class _Adaptateur implements HttpClientAdapter {
  final chemins = <String>[];
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? s, Future<void>? c) async {
    chemins.add(o.path);
    final p = o.queryParameters['largeur'] == 58 ? 384 : 576;
    return ResponseBody.fromString(
        jsonEncode({
          'success': true,
          'largeur': p == 384 ? 58 : 80,
          'dpi': 203,
          'tickets': [
            {'modele': 'PREVENTE', 'png': base64Encode(Demande63Fictive.ticketGris(p)), 'largeurPoints': p, 'hauteurPoints': 274}
          ],
        }),
        200,
        headers: {Headers.contentTypeHeader: ['application/json']});
  }

  @override
  void close({bool force = false}) {}
}

/// Montants attendus (séparateur des milliers de l'application).
final _attendus = ['Total Brut: ${Constants.formatNumber(6650)}', 'Part Assurance: ${Constants.formatNumber(5320)}', 'PART CLIENT: ${Constants.formatNumber(1330)}'];

/// Montants du ticket, dans l'ordre.
List<String> _montants(List<String> lignes) =>
    [for (final l in lignes) if (RegExp(r'^(Total Brut|Part Assurance|PART CLIENT|NET A PAYER)').hasMatch(l.trim())) l.trim()];

void main() {
  late _Adaptateur adaptateur;
  late Dio dio;
  late int images;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TicketServeur.oublier();
    ImpressionTicket.reinitialiser();
    ImpressionTicket.delaiPreparation = const Duration(days: 1);
    adaptateur = _Adaptateur();
    dio = Dio(BaseOptions(baseUrl: 'http://10.0.0.9:8080/prestige/api/v1'))..httpClientAdapter = adaptateur;
    images = 0;
    ImpressionTicket.dioDe = (_) => dio;
    ImpressionTicket.imprimeur = (tickets) async {
      images += tickets.length;
      return null;
    };
  });
  tearDown(() {
    TicketServeur.oublier();
    ImpressionTicket.reinitialiser();
  });

  final r = ReceiptService();

  for (final largeur in [58, 80]) {
    for (final carnet in [false, true]) {
      testWidgets('prévente ${carnet ? 'carnet' : 'assurance'} $largeur mm, serveur actuel : total brut, part assurance, part client (Sunmi)', (t) async {
        final ctx = await contexteTicket(t);
        final p = ImprimanteSimulee()..installer(t);
        await r.printAssurancePreventeTicket(
            context: ctx, officine: officineFictive, saleSummary: resumeAssuranceFictif, items: articlesFictifs, client: clientFictif,
            ayantDroit: ayantDroitFictif, currentUser: userFictif, isTestMode: false, paperWidth: largeur, ticketCodeType: 'QR_CODE',
            carnet: carnet, reference: '20261014000043', confirmEachCopy: false);
        p.retirer(t);
        expect(adaptateur.chemins, isEmpty, reason: 'image du serveur sans total : pas demandée');
        expect(images, 0);
        expect(_montants(p.textes), _attendus);
        expect(p.textes, contains(carnet ? 'PRE-VENTE CARNET' : 'PRE-VENTE ASSURANCE'));
        final cols = largeur == 58 ? 32 : 48;
        expect(p.textes.where((l) => l.startsWith('-')).every((l) => l.trim().length == cols), isTrue, reason: 'largeur $largeur mm respectée');
        expect(p.appels.where((a) => a.startsWith('PRINT_QRCODE')), hasLength(1));
      });
    }
  }

  testWidgets('aperçu (mode test) : le total figure aussi, avant les parts', (t) async {
    final l = await apercu(t, (c) => r.printAssurancePreventeTicket(
        context: c, officine: officineFictive, saleSummary: resumeAssuranceFictif, items: articlesFictifs, client: clientFictif,
        ayantDroit: ayantDroitFictif, currentUser: userFictif, isTestMode: true, paperWidth: 58, ticketCodeType: 'QR_CODE',
        reference: '20261014000043'));
    expect(adaptateur.chemins, isEmpty);
    expect(_montants(l), _attendus);
  });

  testWidgets('serveur qui annonce le total (ticketPreventeTotal) : image du serveur, comme avant', (t) async {
    TicketServeur.noterCapacites(dio.options.baseUrl, {'ticketPreventeTotal': true});
    final ctx = await contexteTicket(t);
    final p = ImprimanteSimulee()..installer(t);
    // Vrai client HTTP (adaptateur en mémoire) : hors de l'horloge simulée du test.
    await t.runAsync(() => r.printAssurancePreventeTicket(
        context: ctx, officine: officineFictive, saleSummary: resumeAssuranceFictif, items: articlesFictifs, client: clientFictif,
        ayantDroit: ayantDroitFictif, currentUser: userFictif, isTestMode: false, paperWidth: 58, ticketCodeType: 'QR_CODE',
        reference: '20261014000043', confirmEachCopy: false));
    p.retirer(t);
    expect(adaptateur.chemins, ['/vente/ticket/prevente/V43/image']);
    expect(images, 1);
    expect(p.textes, isNot(contains('PRE-VENTE ASSURANCE')));
  });

  testWidgets('prévente comptant : image du serveur, inchangée', (t) async {
    final ctx = await contexteTicket(t);
    final p = ImprimanteSimulee()..installer(t);
    await t.runAsync(() => r.printPreventeTicket(
        context: ctx, officine: officineFictive, saleSummary: resumeFictif, currentUser: userFictif, isTestMode: false, paperWidth: 58,
        ticketCodeType: 'QR_CODE', items: articlesFictifs));
    p.retirer(t);
    expect(adaptateur.chemins, ['/vente/ticket/prevente/V42/image']);
    expect(images, 1);
  });
}
