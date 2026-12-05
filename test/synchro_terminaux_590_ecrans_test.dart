// 5.9.0 — Synchronisations des terminaux, écrans (faux services) :
//  - « Ventes hors ligne » : ventes saisies dans une autre officine signalées (gardées, envoyées à la connexion à cette
//    officine) avec le message du serveur ; jamais proposées à l'envoi ; vente « Non enregistrée » visible ;
//  - lien « opération(s) non enregistrée(s) : à reprendre à la main » → liste (type, référence, heure de saisie,
//    officine, motif) → « Reprise à la main » ; `memeOfficine:false` du serveur signalé discrètement ;
//  - ergonomie : téléphone 360 × 640, texte × 1,3 : aucun débordement, cibles ≥ 48 dp.
// Données fictives uniquement.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:prestige_vente_app/horsligne/catalogue_sync.dart';
import 'package:prestige_vente_app/horsligne/horsligne.dart';
import 'package:prestige_vente_app/horsligne/journal/journal_terminal.dart';
import 'package:prestige_vente_app/horsligne/local_store.dart';
import 'package:prestige_vente_app/horsligne/non_enregistrees_screen.dart';
import 'package:prestige_vente_app/horsligne/server_monitor.dart';
import 'package:prestige_vente_app/horsligne/synchro_officine.dart';
import 'package:prestige_vente_app/horsligne/vente_hors_ligne.dart';
import 'package:prestige_vente_app/horsligne/ventes_hors_ligne_screen.dart';
import 'package:prestige_vente_app/horsligne/ventes_sync.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _idA = '0a1b2c3d4e5f60718293a4b5c6d7e8f9';
const _idB = 'f9e8d7c6b5a4938271605f4e3d2c1b0a';

Map<String, dynamic> _capacites(String id, String nom) =>
    {'success': true, 'synchronisation': true, 'synchronisationVersion': 1, 'officine': {'id': id, 'nom': nom}};

VenteHorsLigne _vente(int n, {String? officine, String? nom, StatutVenteHL statut = StatutVenteHL.enAttente, String? motif, String? avis}) =>
    VenteHorsLigne(
      id: 'v$n',
      numero: n,
      type: TypeVenteHL.comptant,
      lignes: [LigneHL(cle: 'l$n', produitId: 'P$n', nom: 'PRODUIT FICTIF $n', qte: 2, prix: 750)],
      fin: FinVenteHL.especes,
      totalEstime: 1500,
      netEstime: 1500,
      statut: statut,
      motif: motif,
      createdAt: DateTime(2026, 12, 5, 8, n),
      updatedAt: DateTime(2026, 12, 5, 8, n),
      officineId: officine,
      officineNom: nom,
      avisOfficine: avis,
    );

Future<(HorsLigne, FileVentesHL)> _prepare() async {
  final store = MemoryLocalStore();
  final f = FileVentesHL(store: MemoryVentesHLStore(), clock: () => DateTime(2026, 12, 5, 10));
  final hl = HorsLigne(monitor: ServerMonitor(), store: store, sync: CatalogueSync(store: store, occupee: () => false), ventes: f);
  final prev = HorsLigne.instance;
  HorsLigne.instance = hl;
  addTearDown(() => HorsLigne.instance = prev);
  SynchroOfficine.instance.inscrire(f);
  SynchroOfficine.instance.noterCapacites('http://srv', _capacites(_idB, 'Pharmacie Fictive B'));
  await f.ajouter(_vente(1, officine: _idA, nom: 'Pharmacie Fictive A', avis: 'Opération saisie dans une autre officine : gardez-la (fictif).'));
  await f.ajouter(_vente(2, officine: _idB, nom: 'Pharmacie Fictive B'));
  await f.ajouter(_vente(3, officine: _idB, nom: 'Pharmacie Fictive B', statut: StatutVenteHL.nonEnregistree, motif: 'Trop ancienne : à reprendre (fictif).'));
  return (hl, f);
}

void _ecran(WidgetTester t, Size s) {
  t.view.physicalSize = s * 2;
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
}

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final prev = JournalTerminal.instance;
    JournalTerminal.instance = JournalTerminal(store: MemoryJournalStore());
    addTearDown(() => JournalTerminal.instance = prev);
  });

  testWidgets('Ventes hors ligne : autre officine signalée avec le message du serveur, lien vers les non enregistrées', (t) async {
    _ecran(t, const Size(720, 1400));
    final (hl, f) = await _prepare();
    await t.pumpWidget(MaterialApp(home: VentesHorsLigneScreen(horsLigne: hl)));
    await t.pumpAndSettle();
    final autre = find.byKey(const Key('ventes_hl_autre_officine'));
    expect(autre, findsOneWidget);
    final texte = t.widget<Text>(autre).data!;
    expect(texte, contains('1 vente(s) saisie(s) à « Pharmacie Fictive A »'));
    expect(texte, contains('gardez-la (fictif)'), reason: 'msgAppli du serveur affiché');
    expect(find.text('Non enregistrée'), findsWidgets, reason: 'statut de la vente sortie de la file');
    expect(find.byKey(const Key('lien_non_enregistrees')), findsOneWidget);
    expect(f.enAttente, 2);
    await t.tap(find.byKey(const Key('lien_non_enregistrees')));
    await t.pumpAndSettle();
    expect(find.byType(NonEnregistreesScreen), findsOneWidget);
    expect(find.byKey(const Key('non_enregistree_vente:v3')), findsOneWidget);
    expect(find.textContaining('HL-0003'), findsOneWidget);
    expect(find.textContaining('Saisie le 05/12/2026 08:03 · Pharmacie Fictive B'), findsOneWidget);
    expect(find.text('Trop ancienne : à reprendre (fictif).'), findsOneWidget);
    expect(find.textContaining('PRODUIT FICTIF'), findsNothing, reason: 'contenu minimal');
    await t.tap(find.byKey(const Key('reprise_vente:v3')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('aucune_non_enregistree')), findsOneWidget);
    expect(f.byId('v3')!.statut, StatutVenteHL.traitee);
  });

  testWidgets('confirmation d\'envoi : seules les ventes de cette officine sont proposées', (t) async {
    _ecran(t, const Size(720, 1400));
    final (hl, f) = await _prepare();
    await t.pumpWidget(MaterialApp(home: Builder(builder: (c) => TextButton(onPressed: () => confirmerEnvoiVentes(c, horsLigne: hl), child: const Text('go')))));
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    expect(find.textContaining('HL-0002'), findsWidgets);
    expect(find.textContaining('HL-0001'), findsNothing, reason: 'vente de l\'officine A jamais proposée à B');
  });

  testWidgets('memeOfficine:false du serveur : signalé discrètement ; rien sans opération ni signal', (t) async {
    _ecran(t, const Size(720, 1400));
    final so = SynchroOfficine.instance;
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: BandeauSynchroOfficine())));
    expect(find.byKey(const Key('synchro_autre_officine_serveur')), findsNothing);
    expect(find.byKey(const Key('lien_non_enregistrees')), findsNothing);
    so.noterCapacites('http://srv', _capacites(_idA, 'Pharmacie Fictive A'));
    await so.annoncer((_, __) async => (status: 200, body: {'success': true, 'memeOfficine': false}));
    await t.pump();
    expect(find.byKey(const Key('synchro_autre_officine_serveur')), findsOneWidget);
  });

  for (final echelle in [1.0, 1.3]) {
    testWidgets('ergonomie 360 × 640, texte × $echelle : liste et lien sans débordement, cibles ≥ 48 dp', (t) async {
      _ecran(t, const Size(360, 640));
      final (hl, _) = await _prepare();
      await t.pumpWidget(MaterialApp(
          builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(echelle)), child: w!),
          home: VentesHorsLigneScreen(horsLigne: hl)));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      final lien = find.byKey(const Key('lien_non_enregistrees'));
      await t.ensureVisible(lien);
      expect(t.getSize(lien).height, greaterThanOrEqualTo(48));
      await t.tap(lien);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(t.getSize(find.byKey(const Key('reprise_vente:v3'))).height, greaterThanOrEqualTo(48));
    });
  }
}
