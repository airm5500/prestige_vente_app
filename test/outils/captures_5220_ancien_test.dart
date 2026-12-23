// Aperçus RÉELS (polices Roboto), données FICTIVES, avec un SERVEUR ANCIEN (sans `reservationBl`, sans `extrait` ni
// `destinataires`) : Pointage BL (BL libre, refus 5.17, lecture seule, vérification impossible) et messagerie (E1, E2,
// E3). N'emploie que l'API de la 5.21.0 : exécuté sur 5.21.0+75 et sur 5.22.0+76, puis comparé pixel par pixel
// (les deux séries doivent être identiques). Outil hors CI :
//   CAPTURES=/dossier flutter test test/outils/captures_5220_ancien_test.dart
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

final _base = Platform.environment['CAPTURES'] ?? '/tmp/apercus_5220_ancien';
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

Future<void> _ouvrirBl(WidgetTester t) async {
  final p = BlControlProvider(_Api());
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
}

Future<BancMessagerie> _banc(WidgetTester t) async {
  final b = BancMessagerie();
  b.m.groupe('G1', 'Caisse', [FauxServeurMessagerie.moi, BancMessagerie.koffi, BancMessagerie.ines]);
  b.m.deposer(BancMessagerie.koffi, 'u:${FauxServeurMessagerie.moi}', 'Il reste du sirop fictif ?', quand: DateTime(2026, 12, 20, 9, 0));
  b.m.deposer(FauxServeurMessagerie.moi, 'u:${BancMessagerie.koffi}', 'Oui, deux cartons en réserve.', quand: DateTime(2026, 12, 20, 9, 1));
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
    ControleBlServeur.instance.fixer(centralise: false);
    _table = TablePresenceFictive();
    _moi = FauxPresenceApi(_table);
    _autre = FauxPresenceApi(_table, utilisateurId: 'U-FICTIF-2', utilisateur: 'AGENT FICTIF DEUX');
    _moi.noms[empreinteFictiveB] = 'Comptoir fictif 2';
    PresencePointageBl.api = () => _moi;
    PresencePointageBl.appareil = () async => empreinteFictiveA;
    PresencePointageBl.horsLigne = () => false;
  });
  tearDown(() {
    PresencePointageBl.reinitialiser();
    ControleBlServeur.instance.oublier();
  });

  testWidgets('BL libre', (t) async {
    _taille(t);
    await _ouvrirBl(t);
    await _capture(t, 'bl_1_libre');
  });

  for (final texte in [1.0, 1.3]) {
    testWidgets('refus 5.17 (texte × $texte)', (t) async {
      _taille(t, texte: texte);
      await _autre.signaler('bl1', appareil: empreinteFictiveB);
      _table.avancer(const Duration(seconds: 15));
      await _ouvrirBl(t);
      await _capture(t, 'bl_2_refus_texte_$texte');
    });
  }

  testWidgets('lecture seule (course)', (t) async {
    _taille(t);
    await _ouvrirBl(t);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await t.pump(const Duration(minutes: 3));
    _table.avancer(const Duration(minutes: 3));
    await _autre.signaler('bl1', appareil: empreinteFictiveB);
    _table.avancer(const Duration(seconds: 10));
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    await _capture(t, 'bl_3_course_fenetre');
    await t.tap(find.text('Compris'));
    await t.pumpAndSettle();
    await _capture(t, 'bl_4_lecture_seule');
  });

  testWidgets('vérification impossible (routes absentes)', (t) async {
    _taille(t);
    _moi.force = IssuePresence.routeAbsente;
    await _ouvrirBl(t);
    await _capture(t, 'bl_5_verification_impossible');
  });

  testWidgets('messagerie E1, E3, E2', (t) async {
    _taille(t);
    await _banc(t);
    await t.pumpWidget(const MaterialApp(debugShowCheckedModeBanner: false, home: ConversationsScreen()));
    await t.pumpAndSettle();
    await _capture(t, 'msg_1_conversations');
    await t.tap(find.byKey(const ValueKey('msg-nouveau')));
    await t.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pumpAndSettle();
    await _capture(t, 'msg_2_nouveau_message');
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(const MaterialApp(debugShowCheckedModeBanner: false, home: FilScreen(cle: 'u:${BancMessagerie.koffi}', nom: 'Koffi Exemple')));
    await t.pumpAndSettle();
    await t.pump(const Duration(milliseconds: 500));
    await t.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pumpAndSettle();
    await _capture(t, 'msg_3_fil');
  });
}
