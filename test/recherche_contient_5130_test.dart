// 5.13.0 — Demande 2 et ajout du pharmacien du 18/12 : recherche « contient » (partie du code ou du nom, n'importe
// où, sans casse ni accents, plusieurs mots tous présents) dans les listes chargées : Pointage BL (liste des BL),
// Contrôle Livraison (commandes et produits d'une commande), Réception BL (commandes / BL, lignes d'un BL) ; scan
// inchangé ; réponse ancienne jamais affichée. Données fictives.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/models/bon_livraison.dart';
import 'package:prestige_vente_app/api/models/commande.dart';
import 'package:prestige_vente_app/api/models/commande_item.dart';
import 'package:prestige_vente_app/providers/bl_control_provider.dart';
import 'package:prestige_vente_app/providers/delivery_control_provider.dart';
import 'package:prestige_vente_app/providers/settings_provider.dart';
import 'package:prestige_vente_app/reception/reception_gateway.dart';
import 'package:prestige_vente_app/reception/reception_logic.dart';
import 'package:prestige_vente_app/reception/reception_models.dart';
import 'package:prestige_vente_app/screens/bl_control/bl_list_screen.dart';
import 'package:prestige_vente_app/screens/delivery_control/delivery_detail_screen.dart';
import 'package:prestige_vente_app/screens/delivery_control/delivery_list_screen.dart';
import 'package:prestige_vente_app/screens/reception_bl/reception_home_screen.dart';
import 'package:prestige_vente_app/services/recherche_contient.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

BonLivraison _bl(String id, String ref, String grossiste, {String commande = '', String statut = 'A_FAIRE'}) => BonLivraison(
      id: id,
      ref: ref,
      grossiste: grossiste,
      date: '10/12/2026',
      nbreLignes: 1,
      montantTotal: 1000,
      statutTraitement: statut,
      strStatut: 'is_Closed',
      refCommande: commande,
    );

final _bls = [
  _bl('b1', 'FX-2026-8842', 'GROSSISTE ÉTOILE FICTIF', commande: 'CMD-FICT-01'),
  _bl('b2', 'FX-2026-0001', 'DÉPÔT LUNE FICTIF', commande: 'CMD-FICT-02'),
  _bl('b3', '8842', 'COMPTOIR SOLEIL FICTIF', commande: 'CMD-FICT-03'),
];

class _ApiBl extends ApiService {
  _ApiBl() : super(baseUrl: 'http://localhost');
  final requetes = <String>[];

  /// Réponse retenue (tests de réponse périmée), par période demandée.
  final retenues = <String, Completer<List<BonLivraison>>>{};

  @override
  Future<List<BonLivraison>> getBonsLivraison({String query = '', String? dtStart, String? dtEnd}) {
    requetes.add(query);
    final r = retenues['$dtStart'];
    if (r != null) return r.future;
    // Serveur actuel : « commence par » sur le n° de BL seulement (OrderServiceImpl.getListBonsPredicats).
    return Future.value(_bls.where((b) => b.ref.startsWith(query)).toList());
  }
}

class _ApiLivraison extends ApiService {
  _ApiLivraison() : super(baseUrl: 'http://localhost');

  @override
  Future<List<Commande>> getCommandes() async => [
        for (final (id, ref, g) in [
          ('c1', 'CMD-FICT-7731', 'GROSSISTE ÉTOILE FICTIF'),
          ('c2', 'CMD-FICT-0002', 'DÉPÔT LUNE FICTIF'),
        ])
          Commande(
              id: id,
              ref: ref,
              grossiste: g,
              date: DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.now()),
              nbreProduit: 1,
              prixAchatTotal: 1000,
              statut: 'is_Process',
              statutTraitement: 'A_FAIRE'),
      ];

  @override
  Future<List<CommandeItem>> getCommandeItems(String orderId) async => [
        CommandeItem(id: 'd1', produitId: 'p1', nomProduit: 'CRÈME FICTIVE HYDRATANTE 50ML', cip: '9990001', qteCommandee: 2, prixAchat: 100, isChecked: false, checkedQuantity: 0),
        CommandeItem(id: 'd2', produitId: 'p2', nomProduit: 'SIROP FICTIF TOUX 125ML', cip: '9990002', qteCommandee: 1, prixAchat: 100, isChecked: false, checkedQuantity: 0),
      ];
}

/// Passerelle de réception fictive : seules les lectures servent ici.
class _Reception implements ReceptionGateway {
  final lectures = <String>[];
  @override
  Future<List<ReceptionBl>> bls({String query = ''}) async => const [];
  @override
  Future<List<ReceptionOrder>> orders() async => const [
        ReceptionOrder(id: 'o1', ref: 'CMD-FICT-5501', grossiste: 'GROSSISTE ÉTOILE FICTIF', date: '10/12/2026', products: 1),
        ReceptionOrder(id: 'o2', ref: 'CMD-FICT-5502', grossiste: 'DÉPÔT LUNE FICTIF', date: '10/12/2026', products: 1),
      ];

  static const _lignes = [
    ReceptionLine(detailId: 'l1', produitId: 'p1', name: 'PARA FICTIF DOLI 500MG', code: '9991234', ordered: 1),
    ReceptionLine(detailId: 'l2', produitId: 'p2', name: 'DOLI FICTIF 1000MG', code: '9995678', ordered: 1),
    ReceptionLine(detailId: 'l3', produitId: 'p3', name: 'SIROP FICTIF', code: '9991299', ordered: 1),
  ];

  @override
  Future<List<ReceptionLine>> lines(String blId, {String query = ''}) async {
    lectures.add(query);
    // Serveur actuel : début du CIP ou du nom (OrderServiceImpl.fetchListBonsDetails, LIKE 'x%').
    final q = query.toUpperCase();
    return [for (final l in _lignes) if (l.code.startsWith(q) || l.name.startsWith(q)) l];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void _telephone(WidgetTester tester) {
  tester.view.physicalSize = const Size(720, 1400);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
}

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('règle commune (unitaires)', () {
    test('casse, accents, plusieurs mots dans n\'importe quel ordre, partie du code', () {
      expect(plierRecherche('  Crème  BRÛLÉE Œuf '), 'creme brulee oeuf');
      expect(contientTousLesMots('etoile', ['GROSSISTE ÉTOILE FICTIF']), isTrue);
      expect(contientTousLesMots('fictif étoile', ['GROSSISTE ÉTOILE FICTIF']), isTrue);
      expect(contientTousLesMots('etoile lune', ['GROSSISTE ÉTOILE FICTIF']), isFalse);
      expect(contientTousLesMots('884', ['FX-2026-8842']), isTrue);
      expect(contientTousLesMots('doli%500', ['PARA FICTIF DOLI 500MG']), isTrue);
      expect(contientTousLesMots('   ', ['x']), isTrue);
    });

    test('n° identique en tête, puis ceux qui commencent par la saisie ; ordre gardé sinon', () {
      expect([for (final b in rechercherBl(_bls, '8842')) b.id], ['b3', 'b1']);
      expect([for (final b in rechercherBl(_bls, 'FX-2026')) b.id], ['b1', 'b2']);
      expect([for (final b in rechercherBl(_bls, 'fictif')) b.id], ['b1', 'b2', 'b3']);
      expect([for (final b in rechercherBl(_bls, 'cmd-fict-02')) b.id], ['b2'], reason: 'n° de commande cherché');
      expect([for (final b in rechercherBl(_bls, 'lune depot')) b.id], ['b2']);
      expect(rechercherBl(_bls, ''), same(_bls));
    });
  });

  group('Pointage BL (liste des BL)', () {
    Widget app(_ApiBl api, BlControlProvider p) => MultiProvider(
          providers: [ChangeNotifierProvider(create: (_) => SettingsProvider()), ChangeNotifierProvider.value(value: p)],
          child: const MaterialApp(home: BlListScreen(presentation: ListPresentation.compact)),
        );

    testWidgets('partie du nom du grossiste, sans accents, plusieurs mots : le BL est trouvé ; la période est lue sans texte',
        (tester) async {
      _telephone(tester);
      final api = _ApiBl();
      await tester.pumpWidget(app(api, BlControlProvider(api)));
      await tester.pumpAndSettle();
      expect(find.textContaining('FX-2026-8842'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'etoile fictif');
      await tester.pumpAndSettle();
      expect(find.textContaining('FX-2026-8842'), findsOneWidget);
      expect(find.textContaining('FX-2026-0001'), findsNothing);
      expect(find.textContaining('COMPTOIR SOLEIL'), findsNothing);

      // Entrée (ou douchette) : la période est relue SANS texte (le serveur ne cherche que le début du n°), le
      // filtre « contient » reste appliqué.
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(api.requetes, everyElement(''));
      expect(find.textContaining('FX-2026-8842'), findsOneWidget);
      expect(find.textContaining('FX-2026-0001'), findsNothing);

      // Partie du n° au milieu : « 0001 ».
      await tester.enterText(find.byType(TextField).first, '0001');
      await tester.pumpAndSettle();
      expect(find.textContaining('FX-2026-0001'), findsOneWidget);
      expect(find.textContaining('FX-2026-8842'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    test('une réponse ancienne n\'écrase jamais la liste demandée en dernier', () async {
      final api = _ApiBl();
      final ancienne = Completer<List<BonLivraison>>();
      api.retenues['2026-12-01'] = ancienne;
      final p = BlControlProvider(api);
      final f1 = p.fetchBonsLivraison(query: '', dtStart: '2026-12-01', dtEnd: '2026-12-01');
      await p.fetchBonsLivraison(query: '', dtStart: '2026-12-10', dtEnd: '2026-12-10');
      expect(p.bonsLivraison, hasLength(3));
      ancienne.complete([_bls.first]);
      await f1;
      expect(p.bonsLivraison, hasLength(3), reason: 'la réponse de la première période arrive après : ignorée');
      expect(p.isLoading, isFalse);
    });
  });

  group('Contrôle Livraison', () {
    Widget app(_ApiLivraison api, DeliveryControlProvider p, Widget home) => MultiProvider(
          providers: [ChangeNotifierProvider(create: (_) => SettingsProvider()), ChangeNotifierProvider.value(value: p)],
          child: MaterialApp(home: home),
        );

    testWidgets('commandes : grossiste sans accents et partie du n°, plusieurs mots', (tester) async {
      _telephone(tester);
      final api = _ApiLivraison();
      await tester.pumpWidget(app(api, DeliveryControlProvider(api), const DeliveryListScreen(presentation: ListPresentation.compact)));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'depot 0002');
      await tester.pumpAndSettle();
      expect(find.textContaining('CMD-FICT-0002'), findsOneWidget);
      expect(find.textContaining('CMD-FICT-7731'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('produits d\'une commande : « creme 50 » trouve « CRÈME … 50ML » ; scan du CIP inchangé', (tester) async {
      _telephone(tester);
      final api = _ApiLivraison();
      final p = DeliveryControlProvider(api);
      final c = (await api.getCommandes()).first;
      await p.selectCommande(c);
      await tester.pumpWidget(app(api, p, const DeliveryDetailScreen(presentation: ListPresentation.compact)));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'creme 50');
      await tester.pumpAndSettle();
      expect(find.textContaining('CRÈME FICTIVE'), findsWidgets);
      expect(find.textContaining('SIROP FICTIF'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('Réception BL', () {
    testWidgets('commandes : grossiste sans accents et partie du n°', (tester) async {
      _telephone(tester);
      await tester.pumpWidget(MaterialApp(
        home: ReceptionHomeScreen(gateway: _Reception(), settings: const ReceptionSettings(), clock: () => DateTime(2026, 12, 10), presentation: ListPresentation.compact),
      ));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'etoile 5501');
      await tester.pumpAndSettle();
      expect(find.textContaining('CMD-FICT-5501'), findsWidgets);
      expect(find.textContaining('CMD-FICT-5502'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    test('lignes d\'un BL : nom tapé cherché « contient » ; code scanné comme avant ; partie de code courte', () async {
      final g = _Reception();
      Future<List<ReceptionLine>> lire(String q) => g.lines('bl', query: q);

      // Nom tapé : « doli » trouve aussi « PARA FICTIF DOLI » (le serveur ne trouvait que le début du nom).
      expect([for (final l in await chercherLignesBl(lire, ['doli'])) l.detailId], ['l1', 'l2']);
      expect(g.lectures.last, '', reason: 'toutes les lignes du BL, filtrées sur l\'appareil');
      expect([for (final l in await chercherLignesBl(lire, ['500 doli'])) l.detailId], ['l1']);

      // Code scanné (CIP complet) : une seule lecture du serveur avec le code, comme avant.
      g.lectures.clear();
      expect([for (final l in await chercherLignesBl(lire, ['9995678'])) l.detailId], ['l2']);
      expect(g.lectures, ['9995678']);
      // DataMatrix : codes candidats essayés dans l'ordre, jamais de recherche « contient ».
      g.lectures.clear();
      expect(await chercherLignesBl(lire, ['3400000000000', '0000000'], dataMatrix: true), isEmpty);
      expect(g.lectures, ['3400000000000', '0000000']);
      // Code complet absent : rien (pas de « contient » sur un code long).
      g.lectures.clear();
      expect(await chercherLignesBl(lire, ['1234567']), isEmpty);
      expect(g.lectures, ['1234567']);
      // Partie de code courte au milieu : « 12 » trouve l1 (…1234) et l3 (…1299).
      expect([for (final l in await chercherLignesBl(lire, ['12'])) l.detailId], ['l1', 'l3']);
    });
  });
}
