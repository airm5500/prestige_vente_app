// Aperçus RÉELS (polices Roboto) de Prestige Mobile V3 5.22.0, données FICTIVES, SERVEUR avec les demandes 87 et 88 :
// Pointage BL réservé (refus avec le message du serveur, session précédente de CE terminal, écriture refusée → fenêtre
// puis lecture seule, BL libre) et messagerie (E1 avec l'extrait du dernier message, E3 « part à 2 personnes » /
// « aucun destinataire »). Outil hors CI :
//   CAPTURES=/dossier flutter test test/outils/captures_5220_test.dart --update-goldens
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/models/bon_livraison.dart';
import 'package:prestige_vente_app/api/models/bon_livraison_item.dart';
import 'package:prestige_vente_app/messagerie/messagerie_ecrans.dart';
import 'package:prestige_vente_app/messagerie/messagerie_service.dart';
import 'package:prestige_vente_app/providers/bl_control_provider.dart';
import 'package:prestige_vente_app/providers/settings_provider.dart';
import 'package:prestige_vente_app/reception/controle_bl_serveur.dart';
import 'package:prestige_vente_app/reception/mouvements_pointage.dart';
import 'package:prestige_vente_app/reception/presence_bl.dart';
import 'package:prestige_vente_app/screens/bl_control/bl_detail_screen.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'faux_serveur_messagerie.dart';
import 'messagerie_memoire.dart';
import 'presence_bl_fictive.dart';
import 'captures_store_v3_test.dart' show chargerPolicesReelles, capturerFidele;

final _base = Platform.environment['CAPTURES'] ?? '/tmp/apercus_5220';
final _actif = Platform.environment['CAPTURES'] != null;

BonLivraisonItem _l(String id, String nom, {int? compte, String cip = '3400930000000'}) => BonLivraisonItem(
    id: id, produitId: 'P$id', nomProduit: nom, cip: cip, qteCommandee: 5, qteRecue: 5, stockFinal: 10, stockInitialReel: 5,
    freeQty: 0, isChecked: compte != null, checkedQuantity: compte ?? 0, prixAchat: 1000, prixVente: 1500, zoneGeoName: 'RAYON A1');

class _Api extends ApiService {
  _Api() : super(baseUrl: 'http://srv-fictif.local');
  @override
  Future<List<BonLivraison>> getBonsLivraison({String query = '', String? dtStart, String? dtEnd}) async => [
        BonLivraison(
            id: 'bl1', ref: 'BL-2026/0101', grossiste: 'GROSSISTE FICTIF SA', date: '23/12/2026', nbreLignes: 3, montantTotal: 0, statutTraitement: 'EN_COURS', strStatut: 'is_Closed'),
      ];
  @override
  Future<List<BonLivraisonItem>> getBonLivraisonItems(String blId) async => [
        _l('d1', 'DOLIFICTIF 500MG CPR B/16', compte: 5, cip: '3400930000011'),
        _l('d2', 'BETA FICTIF SACHET B/20', cip: '3400930000028'),
        _l('d3', 'KAPPA FICTIF GEL 50G', cip: '3400930000035'),
      ];
  @override
  Future<bool> postBonItemCheckedQuantity({required String detailId, required int quantity}) async => true;

  /// Écriture refusée : un autre terminal a pris le BL (409 BL_OCCUPE du serveur).
  bool refuser = false;
  @override
  Future<ReponseReservation?> postBonItemCheckedQuantityReserve({required String detailId, required int quantity, required String appareil}) async {
    if (!refuser) return null;
    const msg = 'Ce BL est déjà ouvert par AGENT FICTIF DEUX sur l\'appareil Comptoir fictif 2 depuis 10:12.';
    RefusControleBl.noter(msg);
    return ReponseReservation.occupeDe(409, {
      'success': false,
      'code': 'BL_OCCUPE',
      'utilisateurId': 'U-FICTIF-2',
      'utilisateur': 'AGENT FICTIF DEUX',
      'appareil': empreinteFictiveB,
      'nomAppareil': 'Comptoir fictif 2',
      'depuis': '2026-12-23T10:12:00',
      'msg': msg,
    });
  }
  @override
  Future<Map<String, MouvementsLigne>?> getMouvementsPointageBl(String blId, {required String comparaison, DateTime? lignesLuesLe, String? detailId}) async =>
      null;
}

void _taille(WidgetTester t, {double texte = 1}) {
  t.view.physicalSize = const Size(360, 640) * 2;
  t.view.devicePixelRatio = 2;
  t.view.padding = const FakeViewPadding(top: 48);
  t.view.viewPadding = const FakeViewPadding(top: 48);
  t.platformDispatcher.textScaleFactorTestValue = texte;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<void> _capture(WidgetTester t, String nom) => capturerFidele(t, find.byType(MaterialApp).first, Uri.file('$_base/$nom.png'));

late TablePresenceFictive _table;
late FauxPresenceApi _moi;
late FauxPresenceApi _autre;

Future<_Api> _ouvrirBl(WidgetTester t) async {
  final api = _Api();
  final p = BlControlProvider(api);
  await p.fetchBonsLivraison();
  await p.selectBonLivraison(p.bonsLivraison.first);
  SharedPreferences.setMockInitialValues({'can_edit_bl_control': true});
  final s = SettingsProvider();
  await s.loadSettings();
  await t.pumpWidget(MultiProvider(
    providers: [ChangeNotifierProvider.value(value: s), ChangeNotifierProvider.value(value: p)],
    child: const MaterialApp(debugShowCheckedModeBanner: false, home: BlDetailScreen(presentation: ListPresentation.dashboard)),
  ));
  await t.pumpAndSettle();
  return api;
}

Future<BancMessagerie> _banc(WidgetTester t) async {
  final b = BancMessagerie();
  b.m.demande87 = true;
  b.m.groupe('G2', 'Inventaire', [FauxServeurMessagerie.moi]);
  b.m.groupe('G1', 'Caisse', [FauxServeurMessagerie.moi, BancMessagerie.koffi, BancMessagerie.ines]);
  b.m.deposer(BancMessagerie.koffi, 'u:${FauxServeurMessagerie.moi}', 'Il reste du sirop fictif ?', quand: DateTime(2026, 12, 20, 9, 0));
  b.m.deposer(FauxServeurMessagerie.moi, 'u:${BancMessagerie.koffi}', 'Oui, deux cartons au fond de la réserve, à droite après les étagères de parapharmacie, sous les sachets.', quand: DateTime(2026, 12, 20, 9, 1));
  b.m.deposer(BancMessagerie.ines, 'u:${FauxServeurMessagerie.moi}', 'Réunion fictive à 14 h', quand: DateTime(2026, 12, 20, 8, 30));
  final avant = MessagerieService.instance;
  MessagerieService.instance = b.service;
  MessagerieService.intervalle = const Duration(hours: 1);
  addTearDown(() {
    b.service.reinitialiserPourTests();
    MessagerieService.instance = avant;
    MessagerieService.intervalle = const Duration(seconds: 15);
  });
  await t.runAsync(b.demarrer);
  return b;
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('fr_FR');
    if (_actif) await chargerPolicesReelles();
    Directory(_base).createSync(recursive: true);
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ControleBlServeur.instance.fixer(centralise: false, reservation: true);
    _table = TablePresenceFictive();
    _table.nomsAppareils[empreinteFictiveB] = 'Comptoir fictif 2';
    _table.nomsAppareils[empreinteFictiveA] = 'Comptoir fictif 1';
    _moi = FauxPresenceApi(_table);
    _autre = FauxPresenceApi(_table, utilisateurId: 'U-FICTIF-2', utilisateur: 'AGENT FICTIF DEUX');
    PresencePointageBl.api = () => _moi;
    PresencePointageBl.appareil = () async => empreinteFictiveA;
    PresencePointageBl.horsLigne = () => false;
  });
  tearDown(() {
    PresencePointageBl.reinitialiser();
    ControleBlServeur.instance.oublier();
  });

  for (final texte in [1.0, 1.3]) {
    testWidgets('BL réservé ailleurs : message du serveur (texte × $texte)', (t) async {
      _taille(t, texte: texte);
      await _autre.reserver('bl1', appareil: empreinteFictiveB);
      await _ouvrirBl(t);
      await _capture(t, 'bl_1_reserve_ailleurs_texte_$texte');
    });
    testWidgets('session précédente sur ce terminal (texte × $texte)', (t) async {
      _taille(t, texte: texte);
      await _autre.reserver('bl1', appareil: empreinteFictiveA);
      await _ouvrirBl(t);
      await _capture(t, 'bl_2_session_precedente_ce_terminal_texte_$texte');
    });
  }

  testWidgets('écriture refusée (409) : fenêtre puis lecture seule', (t) async {
    _taille(t);
    final api = await _ouvrirBl(t);
    api.refuser = true;
    await t.enterText(find.ancestor(of: find.text('Qté'), matching: find.byType(TextField)).first, '4');
    await t.testTextInput.receiveAction(TextInputAction.next);
    await t.pumpAndSettle();
    await _capture(t, 'bl_3_ecriture_refusee_fenetre');
    await t.tap(find.text('Compris'));
    await t.pumpAndSettle();
    await _capture(t, 'bl_4_ecriture_refusee_lecture_seule');
  });

  testWidgets('BL libre (réservation accordée)', (t) async {
    _taille(t);
    await _ouvrirBl(t);
    await _capture(t, 'bl_5_libre_reservation_accordee');
  });

  testWidgets('messagerie E1 avec extrait, E3 avec destinataires', (t) async {
    _taille(t);
    await _banc(t);
    await t.pumpWidget(const MaterialApp(debugShowCheckedModeBanner: false, home: ConversationsScreen()));
    await t.pumpAndSettle();
    await _capture(t, 'msg_1_conversations_extrait');
    await t.tap(find.byKey(const ValueKey('msg-nouveau')));
    await t.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pumpAndSettle();
    await _capture(t, 'msg_2_nouveau_message_destinataires');
  });
}
