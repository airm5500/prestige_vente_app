// INTÉGRATION — 5.6.1 : demande 73 livrée (serveur integration 936be80) : le 423 « heure du serveur fausse » porte
// `msgAppli` (texte propre aux applications) à côté du `msg`. Vrai HTTP vers le faux serveur Prestige, pour chaque
// écriture déjà couverte en 5.5.0 et chaque forme du champ (présent → `msgAppli` affiché ; "" ou absent → `msg`, comme
// avant) : réception (lot du BL, retour des manquants), modules (ClientPrestige), paiement mobile money, panier,
// suppression d'une vente, retour fournisseur, vente hors ligne en file et clôture (vente GARDÉE, une tentative),
// pointage du terminal (gardé en file), téléphone (v1/mobile/connexion, pointage de la session). Rien d'autre ne
// change : aucune relance, jamais une panne, journal par catégorie seulement. Données fictives.
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/api/utilisateur_session.dart';
import 'package:prestige_vente_app/droits/droits_vente.dart';
import 'package:prestige_vente_app/horsligne/client_ref.dart';
import 'package:prestige_vente_app/horsligne/journal/journal_terminal.dart';
import 'package:prestige_vente_app/horsligne/vente_hors_ligne.dart';
import 'package:prestige_vente_app/horsligne/ventes_sync.dart';
import 'package:prestige_vente_app/paiements/paiements_mobile.dart';
import 'package:prestige_vente_app/reception/reception_gateway.dart';
import 'package:prestige_vente_app/retour/retour_gateway.dart';
import 'package:prestige_vente_app/rh/mobile_api.dart';
import 'package:prestige_vente_app/rh/pointage_rh.dart';
import 'package:prestige_vente_app/rh/rh_api.dart';
import 'package:prestige_vente_app/rh/rh_models.dart';
import 'package:prestige_vente_app/rh/rh_store.dart';
import 'package:prestige_vente_app/serveur/client_prestige.dart';
import 'package:prestige_vente_app/serveur/horloge_serveur.dart';
import 'package:prestige_vente_app/ventes/core/vente_gateway.dart';
import 'package:prestige_vente_app/ventes/core/vente_result.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'outils/faux_serveur_prestige.dart';

/// `msgAppli` FICTIF (le vrai serveur donne le sien, affiché tel quel).
const _appli = 'Opération refusée : l\'heure du serveur Prestige est fausse (texte fictif des applications).';
const _msg = FauxServeurPrestige.messageHorloge;

/// (nom, msgAppli envoyé, message attendu).
const _variantes = [('présent', _appli, _appli), ('vide', '', _msg), ('absent', null, _msg)];

VenteHorsLigne _especes(String id) {
  final p = DonneesFictives.produitRecherche();
  return VenteHorsLigne(
    id: id,
    numero: 1,
    type: TypeVenteHL.comptant,
    lignes: [LigneHL(cle: 'l1', produitId: '${p['lgFAMILLEID']}', nom: '${p['strNAME']}', cip: '${p['intCIP']}', qte: 1, prix: p['intPRICE'] as int, stockConnu: 18)],
    fin: FinVenteHL.especes,
    totalEstime: p['intPRICE'] as int,
    netEstime: p['intPRICE'] as int,
    montantRecu: p['intPRICE'] as int,
    createdAt: DateTime(2026, 11, 29, 9),
    updatedAt: DateTime(2026, 11, 29, 9),
    userId: 'U-awa',
  );
}

Future<(FauxServeurPrestige, FileVentesHL)> _file(String? appli) async {
  final s = FauxServeurPrestige(exigerSession: false)..msgAppliHorloge = appli;
  s.routes['GET /app-vente/capacites'] = (_) => FauxServeurPrestige.ok({'success': true, 'clientRef': true});
  s.routes['GET /app-vente/client-ref'] = (_) => const ReponseLocale({'success': false}, statut: 404);
  await s.demarrer();
  addTearDown(s.arreter);
  CapaciteClientRef.vider();
  final f = FileVentesHL(store: MemoryVentesHLStore(), gateway: DioVenteGateway(ApiService(baseUrl: s.base)));
  f.compteCourant = () => 'U-awa';
  return (s, f);
}

Future<(FauxServeurPrestige, ApiService)> _connecte(String? appli, [void Function(FauxServeurPrestige s)? preparer]) async {
  final s = FauxServeurPrestige()..msgAppliHorloge = appli;
  preparer?.call(s);
  await s.demarrer();
  addTearDown(s.arreter);
  await DioClient.cookieJar.deleteAll();
  addTearDown(DioClient.cookieJar.deleteAll);
  final api = ApiService(baseUrl: s.base);
  expect(await api.login(DonneesFictives.login, DonneesFictives.motDePasse), isNotNull);
  return (s, api);
}

void main() {
  late MemoryJournalStore store;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    DroitsVente.instance.oublier();
    UtilisateurSession.id = null;
    HorlogeServeur.instance.reinitialiser();
    store = MemoryJournalStore();
    final prev = JournalTerminal.instance;
    JournalTerminal.instance = JournalTerminal(store: store);
    addTearDown(() => JournalTerminal.instance = prev);
  });

  Future<void> journalSansMessage() async {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final l = (await store.lire(const JournalFiltre())).map((e) => '${e.action} ${e.motif}').join('\n');
    expect(l, isNot(contains('texte fictif des applications')), reason: 'msgAppli jamais journalisé');
    expect(l, isNot(contains('administrateur doit')), reason: 'msg jamais journalisé');
  }

  for (final (nom, appli, attendu) in _variantes) {
    group('msgAppli $nom', () {
      test('réception, retour des manquants, modules, paiement mobile money, panier, suppression, retour fournisseur', () async {
        await avecVraiHttp(() async {
          final (s, api) = await _connecte(appli, (s) => s.horlogeBloquee = true);
          final g = DioReceptionGateway(api.dio);
          final lot = await g.addLot(detailId: 'D1', quantity: 1, freeQty: 0, numLot: 'LOT-FICTIF');
          expect((lot.success, lot.message), (false, attendu));
          final rm = await g.creerRetourManquants('BL-1', clientRef: 'RM-fictif-1');
          expect((rm.success, rm.texte), (false, attendu));
          Object? e;
          try {
            await ClientPrestige(() => s.base).post('/reserve/mouvement', {'quantite': 1});
          } catch (x) {
            e = x;
          }
          expect(e, isA<HorlogeBloquee>().having((x) => x.message, 'message', attendu));
          final pm = await DioPaiementsMobileApi(() => api.dio).creer(venteId: 'V-1', operateur: 'WAVE', cle: 'PM-fictif');
          expect(pm, isA<VenteRefused<PaiementMobile>>().having((x) => x.horlogeBloquee, 'horloge', isTrue));
          expect(pm.message, attendu);
          expect(await api.addItemToSale(produitId: 'P1', qte: 1, itemPu: 1000, venteId: 'V-1'), isNull);
          expect(api.prendreRefusPanier(), attendu);
          expect(await api.deleteSale('V-9'), isFalse);
          expect(api.prendreRefusSuppression(), attendu);
          final rf = await DioRetourGateway(api.dio).create(blRef: 'BL-1', produitId: 'P1', motifId: 'M1', quantity: 1);
          expect((rf.success, rf.message), (false, attendu));
          expect(HorlogeServeur.instance.bloquee, isTrue);
          expect(HorlogeServeur.instance.message, attendu);
          expect(s.refusHorloge, hasLength(7), reason: 'une requête par écriture, aucune relance');
          await journalSansMessage();
        });
      });

      test('vente hors ligne en file puis clôture : vente gardée, message affiché, une tentative', () async {
        await avecVraiHttp(() async {
          final (s, f) = await _file(appli);
          s.horlogeBloquee = true;
          await f.ajouter(_especes('A'));
          await f.envoyer();
          expect(f.byId('A')!.aFaire, isTrue);
          expect(f.anomalies, isEmpty);
          expect(f.panne, attendu);
          expect(s.refusHorloge, ['POST /prestige/api/v1/vente/add/vno HL2-A']);
          s.horlogeBloquee = false;
          s.routes['POST /vente/cloturer/vno'] = (_) => ReponseLocale(s.corpsHorloge, statut: 423);
          await f.envoyer();
          expect(f.byId('A')!.aFaire, isTrue);
          expect(f.anomalies, isEmpty);
          expect(f.panne, attendu);
          expect(s.ventes, hasLength(1));
          s.routes['POST /vente/cloturer/vno'] = (r) {
            s.statutVentes['${r.json['venteId']}'] = 'is_Closed';
            return FauxServeurPrestige.ok({'success': true});
          };
          await f.envoyer();
          expect(f.byId('A')!.statut, StatutVenteHL.envoyee);
          expect(s.ventes, hasLength(1), reason: 'aucun doublon');
          await journalSansMessage();
        });
      });

      test('pointage du terminal : gardé en file avec le message, envoi interrompu', () async {
        await avecVraiHttp(() async {
          final (s, api) = await _connecte(appli, (s) {
            s.droitsRh[DonneesFictives.login] = (pointer: true, gerer: false);
            s.activerTerminalRh();
          });
          final rh = PointageRh(
            store: MemoryRhStore(),
            serveur: DioRhServeur(() => api.dio.options.baseUrl),
            clock: () => DateTime(2026, 11, 29, 8, 2),
            horsLigne: () => false,
            nomTerminal: () => 'Accueil',
          );
          s.horlogeBloquee = true;
          const e = EmployeRh(id: 'E1', nom: 'KOUASSI', prenoms: 'Awa', badge: 'B001');
          final r = await rh.enregistrer(BadgeAConfirmer(e, SensPointage.entree, DateTime(2026, 11, 29, 8, 2)), SensPointage.entree);
          expect(r.issue, IssueBadge.enFile);
          expect(r.horloge, isTrue);
          expect(r.message, startsWith(attendu));
          final bilan = await rh.envoyer();
          expect(bilan.interrompu, isTrue);
          expect(bilan.horloge, attendu);
          expect(rh.enAttente, 1);
          expect(s.refusHorloge, hasLength(2));
          await journalSansMessage();
        });
      });

      test('téléphone : v1/mobile/connexion et pointage de la session refusés : message affiché, une requête', () async {
        await avecVraiHttp(() async {
          final (s, _) = await _connecte(appli, (s) => s.activerPointageMobile({DonneesFictives.login: 'TEST Awa'}));
          final m = MobileApi(transport: DioTransportMobile(() => s.base), coffre: CoffreJetonMemoire(), appareil: () => 'test', nomAppareil: () => 'Test');
          s.horlogeBloquee = true;
          final c = await m.connexion(DonneesFictives.login, DonneesFictives.motDePasse);
          expect((c.ok, c.refus), (false, attendu));
          expect(s.refusHorloge, hasLength(1));
        });
        await avecVraiHttp(() async {
          final (s, _) = await _connecte(appli, (s) => s.activerPointageSession({DonneesFictives.login: 'TEST Awa'}));
          final rh = DioRhServeur(() => s.base);
          final m = MobileApi(
              transport: DioTransportMobile(() => s.base),
              transportSession: TransportSessionRh(() => rh),
              coffre: CoffreJetonMemoire(),
              appareil: () => 'test',
              nomAppareil: () => 'Test');
          await m.lier(DonneesFictives.login);
          s.horlogeBloquee = true;
          final p = await m.pointer(sens: SensPointage.entree);
          expect((p.ok, p.refus), (false, attendu));
          expect(s.pointagesSession, isEmpty);
          expect(s.refusHorloge, hasLength(1));
        });
      });
    });
  }
}
