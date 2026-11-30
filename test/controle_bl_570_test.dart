// UNITAIRES + INTÉGRATION + ÉCRANS — 5.7.0 : contrôle des BL, réglages communs à tous les terminaux (retour du
// pharmacien du 30/11, demande 75). Contrat : GET v1/reception/parametres → `controleBlCentralise: true`,
// `comparaisonStockBl: "THEORIQUE"|"MACHINE"` ; droits P_BL_MODIFIER_CONTROLE_LIVRAISON et P_BL_MODIFIER_POINTAGE
// (GET v1/user/droits) ; 403 `msg` du serveur affiché tel quel.
//  - ÉCHOUE SUR 5.6.1 : les trois réglages restaient ceux du terminal, quoi que dise le serveur ;
//  - serveur avec la capacité : le serveur s'impose, réglages en lecture seule (« Défini sur le serveur ») ;
//  - ancien serveur (route absente, champ absent), panne, droits pas encore lus : réglages du terminal INCHANGÉS ;
//    aucun droit retiré tant que le serveur n'a pas répondu. Données fictives.
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/droits/droits_vente.dart';
import 'package:prestige_vente_app/parametres/rubriques_pages.dart';
import 'package:prestige_vente_app/providers/settings_provider.dart';
import 'package:prestige_vente_app/reception/controle_bl_serveur.dart';
import 'package:prestige_vente_app/widgets/sync_status.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'outils/faux_serveur_prestige.dart';

/// Terminal réglé à l'inverse du serveur : comparaison théorique, les deux « Modifier » permis.
const _prefsTerminal = <String, Object>{'bl_stock_comparison_mode': 'theorique', 'can_edit_delivery_control': true, 'can_edit_bl_control': true};

Future<SettingsProvider> _settings() async {
  final s = SettingsProvider();
  await s.loadSettings();
  return s;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({..._prefsTerminal});
    ControleBlServeur.instance.oublier();
    DroitsVente.instance.oublier();
  });
  tearDown(() {
    ControleBlServeur.instance.oublier();
    DroitsVente.instance.oublier();
  });

  group('règles (sans serveur)', () {
    test('capacité + droits connus : le serveur s\'impose (comparaison MACHINE, contrôle livraison retiré au profil)', () async {
      final s = await _settings();
      ControleBlServeur.instance.fixer(centralise: true, comparaison: 'MACHINE');
      DroitsVente.instance.fixer({'P_SM_VENTE', ControleBlServeur.droitPointageBl});
      expect(s.blStockComparisonMode, 'machine');
      expect(s.canEditBlControl, isTrue);
      expect(s.canEditDeliveryControl, isFalse);
      expect(s.comparaisonBlServeur && s.pointageBlServeur && s.controleLivraisonServeur, isTrue);
      s.dispose();
    });

    test('ancien serveur (pas de capacité) : réglages du terminal inchangés', () async {
      final s = await _settings();
      DroitsVente.instance.fixer({'P_SM_VENTE'});
      expect(s.blStockComparisonMode, 'theorique');
      expect(s.canEditDeliveryControl, isTrue);
      expect(s.canEditBlControl, isTrue);
      expect(s.comparaisonBlServeur || s.pointageBlServeur || s.controleLivraisonServeur, isFalse);
      s.dispose();
    });

    test('capacité mais droits pas encore lus : aucun droit retiré (réglage du terminal) ; comparaison du serveur', () async {
      final s = await _settings();
      ControleBlServeur.instance.fixer(centralise: true, comparaison: 'MACHINE');
      expect(DroitsVente.instance.connus, isFalse);
      expect(s.canEditDeliveryControl, isTrue);
      expect(s.canEditBlControl, isTrue);
      expect(s.blStockComparisonMode, 'machine');
      s.dispose();
    });

    test('comparaison : toute valeur autre que MACHINE vaut Théorique', () async {
      final s = await _settings();
      await s.setBlStockComparisonMode('machine');
      for (final v in ['THEORIQUE', '', 'x', '0']) {
        ControleBlServeur.instance.fixer(centralise: true, comparaison: v);
        expect(s.blStockComparisonMode, 'theorique', reason: v);
      }
      s.dispose();
    });

    test('changement de serveur : la capacité est oubliée', () async {
      ControleBlServeur.instance.fixer(centralise: true);
      ControleBlServeur.instance.oublier();
      expect(ControleBlServeur.instance.centralise, isFalse);
    });
  });

  group('intégration (vrai HTTP)', () {
    late FauxServeurPrestige srv;
    late ApiService api;
    setUp(() => avecVraiHttp(() async {
          srv = FauxServeurPrestige();
          await srv.demarrer();
          await DioClient.cookieJar.deleteAll();
          api = ApiService(baseUrl: srv.base);
          expect(await api.login(DonneesFictives.login, DonneesFictives.motDePasse), isNotNull);
        }));
    tearDown(() => avecVraiHttp(() async {
          await srv.arreter();
          await DioClient.cookieJar.deleteAll();
        }));

    test('GET v1/reception/parametres + GET v1/user/droits : réglages du serveur', () => avecVraiHttp(() async {
          srv.routes['GET /reception/parametres'] =
              (_) => FauxServeurPrestige.ok({'peremptionObligatoire': false, 'controleBlCentralise': true, 'comparaisonStockBl': 'MACHINE'});
          srv.droitsComptes = {DonneesFictives.login: ['P_SM_VENTE', ControleBlServeur.droitControleLivraison]};
          final c = ControleBlServeur();
          final s = await _settings();
          await DroitsVente.instance.actualiser(api.dio, utilisateur: 'U1');
          await ControleBlServeur.instance.actualiser(api.dio);
          await c.actualiser(api.dio);
          expect(c.centralise, isTrue);
          expect(s.blStockComparisonMode, 'machine');
          expect(s.canEditDeliveryControl, isTrue);
          expect(s.canEditBlControl, isFalse, reason: 'P_BL_MODIFIER_POINTAGE absent du profil');
          s.dispose();
        }));

    test('ancien serveur : route absente (404) ou champ absent → réglages du terminal', () => avecVraiHttp(() async {
          final s = await _settings();
          srv.routes['GET /reception/parametres'] = (_) => FauxServeurPrestige.ok({'peremptionObligatoire': false, 'retourManquants': true});
          await DroitsVente.instance.actualiser(api.dio, utilisateur: 'U1');
          await ControleBlServeur.instance.actualiser(api.dio);
          expect(s.blStockComparisonMode, 'theorique');
          expect(s.canEditDeliveryControl && s.canEditBlControl, isTrue);
          srv.routes.remove('GET /reception/parametres');
          srv.routes['GET /reception/parametres'] = (_) => const ReponseLocale('<html>404</html>', statut: 404);
          await ControleBlServeur.instance.actualiser(api.dio);
          expect(ControleBlServeur.instance.centralise, isFalse);
          s.dispose();
        }));

    test('panne (500 / serveur coupé) : dernière lecture gardée, jamais d\'exception', () => avecVraiHttp(() async {
          srv.routes['GET /reception/parametres'] = (_) => FauxServeurPrestige.ok({'controleBlCentralise': true, 'comparaisonStockBl': 'MACHINE'});
          await ControleBlServeur.instance.actualiser(api.dio);
          srv.routes['GET /reception/parametres'] = (_) => FauxServeurPrestige.erreurServeur();
          await ControleBlServeur.instance.actualiser(api.dio);
          expect(ControleBlServeur.instance.comparaison, 'machine');
          await srv.arreter();
          await ControleBlServeur.instance.actualiser(Dio(BaseOptions(baseUrl: srv.base, connectTimeout: const Duration(seconds: 2))));
          expect(ControleBlServeur.instance.comparaison, 'machine');
          await srv.demarrer();
        }));

    test('avec le droit : 202 sans corps = quantité enregistrée (contrôle livraison ET pointage BL) — ÉCHOUE SUR 5.6.1 pour le contrôle livraison',
        () => avecVraiHttp(() async {
              srv.routes['POST /commande/item/checked-quantities'] = (_) => const ReponseLocale('', statut: 202);
              srv.routes['POST /commande/bon/items/checked-quantities'] = (_) => const ReponseLocale('', statut: 202);
              expect(await api.postCheckedQuantity(detailId: 'D1', quantity: 3), isTrue);
              expect(await api.postBonItemCheckedQuantity(detailId: 'D1', quantity: 3), isTrue);
              expect(RefusControleBl.prendre(), isNull);
            }));

    test('sans session : 401 (avant 403), pas de message de droit', () => avecVraiHttp(() async {
          await DioClient.cookieJar.deleteAll();
          srv.exigerSession = true;
          srv.expirerSessions();
          expect(await api.postCheckedQuantity(detailId: 'D1', quantity: 3), isFalse);
          expect(RefusControleBl.prendre(), isNull);
        }));

    test('403 du serveur sur une écriture du contrôle : son msg est affiché tel quel (une fois)', () => avecVraiHttp(() async {
          srv.routes['POST /commande/bon/items/checked-quantities'] = (_) =>
              const ReponseLocale({'success': false, 'interdit': true, 'msg': 'Vous n\'avez pas le droit de modifier le pointage BL.'}, statut: 403);
          expect(await api.postBonItemCheckedQuantity(detailId: 'D1', quantity: 3), isFalse);
          expect(RefusControleBl.prendre(), 'Vous n\'avez pas le droit de modifier le pointage BL.');
          expect(RefusControleBl.prendre(), isNull);
          srv.routes['POST /commande/item/checked-quantities'] =
              (_) => const ReponseLocale({'success': false, 'interdit': true, 'msg': 'Vous n\'avez pas le droit de modifier le contrôle livraison.'}, statut: 403);
          expect(await api.postCheckedQuantity(detailId: 'D1', quantity: 3), isFalse);
          expect(RefusControleBl.prendre(), contains('contrôle livraison'));
        }));
  });

  group('écrans (Paramètres › Stock & contrôles)', () {
    Future<SettingsProvider> ouvrir(WidgetTester t, {Size taille = const Size(360, 780)}) async {
      t.view.physicalSize = taille * 2;
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      final s = await _settings();
      await t.pumpWidget(ChangeNotifierProvider<SettingsProvider>.value(value: s, child: const MaterialApp(home: StockPage())));
      await t.pumpAndSettle();
      return s;
    }

    Switch interrupteur(WidgetTester t, String cle) => t.widget<Switch>(find.descendant(of: find.byKey(Key(cle)), matching: find.byType(Switch)));

    testWidgets('serveur avec la capacité : « Défini sur le serveur », interrupteurs et comparaison en lecture seule', (t) async {
      ControleBlServeur.instance.fixer(centralise: true, comparaison: 'MACHINE');
      DroitsVente.instance.fixer({ControleBlServeur.droitPointageBl});
      final s = await ouvrir(t);
      expect(find.textContaining('Défini sur le serveur'), findsNWidgets(3));
      expect(interrupteur(t, 'bl_modifier_controle_livraison').onChanged, isNull);
      expect(interrupteur(t, 'bl_modifier_pointage').onChanged, isNull);
      expect(interrupteur(t, 'bl_modifier_controle_livraison').value, isFalse);
      expect(interrupteur(t, 'bl_modifier_pointage').value, isTrue);
      expect(find.byKey(const Key('bl_comparaison_serveur')), findsOneWidget);
      // Toucher « Théorique » ne change rien.
      await t.tap(find.text('Théorique'), warnIfMissed: false);
      await t.pumpAndSettle();
      expect(s.blStockComparisonMode, 'machine');
      expect(t.takeException(), isNull);
    });

    testWidgets('ancien serveur : réglages du terminal modifiables, comme avant', (t) async {
      DroitsVente.instance.fixer({'P_SM_VENTE'});
      ControleBlServeur.instance.fixer(centralise: false);
      final s = await ouvrir(t);
      expect(find.textContaining('Défini sur le serveur'), findsNothing);
      expect(interrupteur(t, 'bl_modifier_pointage').onChanged, isNotNull);
      await t.tap(find.text('Machine'));
      await t.pumpAndSettle();
      expect(s.blStockComparisonMode, 'machine');
    });

    testWidgets('la capacité arrive pendant que l\'écran est ouvert : il se met à jour', (t) async {
      ControleBlServeur.instance.fixer(centralise: false);
      await ouvrir(t, taille: const Size(1280, 800));
      expect(find.textContaining('Défini sur le serveur'), findsNothing);
      ControleBlServeur.instance.fixer(centralise: true, comparaison: 'MACHINE');
      await t.pumpAndSettle();
      expect(find.byKey(const Key('bl_comparaison_serveur')), findsOneWidget);
    });

    testWidgets('quantité refusée (403) : message du serveur dans l\'avertissement', (t) async {
      await t.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (c) => TextButton(onPressed: () => showUnsyncedSnack(c), child: const Text('x'))))));
      RefusControleBl.noter('Vous n\'avez pas le droit de modifier le pointage BL.');
      await t.tap(find.text('x'));
      await t.pump();
      expect(find.text('Vous n\'avez pas le droit de modifier le pointage BL.'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (c) => TextButton(onPressed: () => showUnsyncedSnack(c), child: const Text('x'))))));
      await t.tap(find.text('x'));
      await t.pump();
      expect(find.textContaining('réseau ou serveur indisponible'), findsOneWidget, reason: 'sans refus : message d\'origine');
    });
  });
}
