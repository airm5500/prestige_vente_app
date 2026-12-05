// 5.9.0 — Synchronisations des terminaux : vrais clients HTTP de l'application (DioVenteGateway, DioRhServeur, HorsLigne)
// contre le faux serveur Prestige en vrai HTTP, qui joue le filtre du serveur (SynchronisationTerminalFilter) :
//  1. serveur compatible, vente et pointage mis en file à l'officine A : chaque ÉCRITURE de l'envoi porte X-Officine,
//     X-Saisie-Le (heure de saisie, UTC), X-Officine-Nom, X-Appareil, X-Poste et X-Client-Ref ; les lectures et une
//     vente faite en ligne n'en portent aucun ;
//  2. téléphone connecté à l'officine B : la vente de A est gardée (jamais envoyée à B) et ne bloque pas celle de B ;
//     retour à A : envoyée ;
//  3. 409 AUTRE_OFFICINE (le serveur dit non) : gardée, message du serveur, la suivante part, pas de relance ;
//  4. 409 TROP_ANCIENNE : sortie de la file (vente et pointage), dans la liste « non enregistrées » ;
//  5. ancien serveur (capacités sans `synchronisation`) : aucun des nouveaux en-têtes, comportement d'avant ;
//  6. annonce à la connexion (HorsLigne.annoncerSynchro) : POST v1/app-vente/synchronisation/etat, 0 compris ; 404
//     d'un serveur sans la route : silencieux ; ancien serveur : aucune annonce.
// Données fictives uniquement (aucun vrai patient, aucune vraie pharmacie).
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/api/utilisateur_session.dart';
import 'package:prestige_vente_app/droits/droits_vente.dart';
import 'package:prestige_vente_app/horsligne/catalogue_sync.dart';
import 'package:prestige_vente_app/horsligne/client_ref.dart';
import 'package:prestige_vente_app/horsligne/horsligne.dart';
import 'package:prestige_vente_app/horsligne/journal/journal_terminal.dart';
import 'package:prestige_vente_app/horsligne/local_store.dart';
import 'package:prestige_vente_app/horsligne/routes_app_vente.dart';
import 'package:prestige_vente_app/horsligne/server_monitor.dart';
import 'package:prestige_vente_app/horsligne/synchro_officine.dart';
import 'package:prestige_vente_app/horsligne/vente_hors_ligne.dart';
import 'package:prestige_vente_app/horsligne/ventes_sync.dart';
import 'package:prestige_vente_app/rh/pointage_rh.dart';
import 'package:prestige_vente_app/rh/rh_api.dart';
import 'package:prestige_vente_app/rh/rh_models.dart';
import 'package:prestige_vente_app/rh/rh_store.dart';
import 'package:prestige_vente_app/serveur/horloge_serveur.dart';
import 'package:prestige_vente_app/ventes/core/vente_gateway.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'outils/faux_serveur_prestige.dart';

const _idA = '0a1b2c3d4e5f60718293a4b5c6d7e8f9';
const _idB = 'f9e8d7c6b5a4938271605f4e3d2c1b0a';
const _empreinte = 'abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789';
const _nouveaux = ['x-officine', 'x-saisie-le', 'x-officine-nom', 'x-appareil'];

/// Faux serveur qui annonce [officine] (null : ancien serveur) et applique la règle du filtre du serveur.
class _Officine {
  String? id = _idA;
  String nom = 'Pharmacie Fictive A';

  /// Code de refus forcé sur les écritures portant X-Officine (« TROP_ANCIENNE » : âge maximal dépassé).
  String? refusForce;
  final annonces = <RequeteRecue>[];
  bool routeAnnonce = true;
}

/// Faux serveur Prestige précédé du filtre des synchronisations (SynchronisationTerminalFilter, avant la route).
class _FauxSynchro extends FauxServeurPrestige {
  final _Officine o;
  _FauxSynchro(this.o);
  @override
  Future<ReponseLocale> repondre(RequeteRecue r) async => _filtre(r, o) ?? await super.repondre(r);
}

Future<(FauxServeurPrestige, ApiService, _Officine)> _serveur() async {
  final o = _Officine();
  final s = _FauxSynchro(o)
    ..droitsRh[DonneesFictives.login] = (pointer: true, gerer: false)
    ..activerTerminalRh();
  s.routes['GET /app-vente/capacites'] = (_) => FauxServeurPrestige.ok({
        'success': true,
        'clientRef': true,
        if (o.id != null) ...{'synchronisation': true, 'synchronisationVersion': 1, 'officine': {'id': o.id, 'nom': o.nom}},
      });
  s.routes['GET /app-vente/client-ref'] = (_) => const ReponseLocale({'success': false}, statut: 404);
  s.routes['POST /app-vente/synchronisation/etat'] = (r) {
    if (!o.routeAnnonce) return const ReponseLocale({'success': false, 'code': 'INDISPONIBLE'}, statut: 404);
    o.annonces.add(r);
    final x = r.entete('x-officine');
    return FauxServeurPrestige.ok({'success': true, 'officine': {'id': o.id}, 'memeOfficine': x == null ? null : x == o.id});
  };
  s.routes['POST /vente/cloturer/vno'] = (r) {
    s.statutVentes['${r.json['venteId']}'] = 'is_Closed';
    return FauxServeurPrestige.ok({'success': true});
  };
  await s.demarrer();
  addTearDown(s.arreter);
  await DioClient.cookieJar.deleteAll();
  addTearDown(DioClient.cookieJar.deleteAll);
  final api = ApiService(baseUrl: s.base);
  expect(await api.login(DonneesFictives.login, DonneesFictives.motDePasse), isNotNull);
  return (s, api, o);
}

/// Règle du serveur (SynchroTerminalRegles.refus) : écriture « depuis la file » d'une autre officine → 409, rien
/// d'écrit ; âge maximal dépassé ([_Officine.refusForce]) → 409 TROP_ANCIENNE ; l'annonce n'est jamais filtrée.
ReponseLocale? _filtre(RequeteRecue r, _Officine o) {
  if (r.methode == 'GET' || r.chemin.contains('/app-vente/synchronisation/')) return null;
  final x = r.entete('x-officine');
  if (x == null && r.entete('x-saisie-le') == null) return null;
  if (x != null && o.id != null && x.toLowerCase() != o.id) {
    return const ReponseLocale({
      'success': false,
      'code': 'AUTRE_OFFICINE',
      'garder': true,
      'msg': 'Opération saisie dans une autre officine (fictif).',
      'msgAppli': 'Opération saisie dans une autre officine : gardez-la (fictif).',
      'synchronisation': true
    }, statut: 409);
  }
  if (o.refusForce != null) {
    return ReponseLocale(
        {'success': false, 'code': o.refusForce, 'garder': false, 'msg': 'Trop ancienne (fictif).', 'msgAppli': 'Trop ancienne : à reprendre (fictif).'},
        statut: 409);
  }
  return null;
}

VenteHorsLigne _vente(String id, int numero, {DateTime? le}) {
  final p = DonneesFictives.produitRecherche();
  final at = le ?? DateTime(2026, 12, 5, 8);
  return VenteHorsLigne(
    id: id,
    numero: numero,
    type: TypeVenteHL.comptant,
    lignes: [LigneHL(cle: 'l1', produitId: '${p['lgFAMILLEID']}', nom: '${p['strNAME']}', cip: '${p['intCIP']}', qte: 1, prix: p['intPRICE'] as int, stockConnu: 18)],
    fin: FinVenteHL.especes,
    totalEstime: p['intPRICE'] as int,
    netEstime: p['intPRICE'] as int,
    montantRecu: p['intPRICE'] as int,
    createdAt: at,
    updatedAt: at,
    userId: 'U-awa',
  );
}

Future<void> _lireCapacites(ApiService api) => DioVenteGateway(api).clientRefSupporte().then((_) {});

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    DroitsVente.instance.oublier();
    UtilisateurSession.id = null;
    HorlogeServeur.instance.reinitialiser();
    CapaciteClientRef.vider();
    RoutesAppVente.vider();
    SynchroOfficine.instance.empreinte = () async => _empreinte;
    final prev = JournalTerminal.instance;
    JournalTerminal.instance = JournalTerminal(store: MemoryJournalStore());
    addTearDown(() => JournalTerminal.instance = prev);
  });

  test('même officine : écritures de la file avec les en-têtes ; lectures et vente en ligne sans', () async {
    await avecVraiHttp(() async {
      final (s, api, _) = await _serveur();
      await _lireCapacites(api);
      expect(SynchroOfficine.instance.courante?.id, _idA);
      final ventes = FileVentesHL(store: MemoryVentesHLStore(), gateway: DioVenteGateway(api))..compteCourant = () => 'U-awa';
      final v = await ventes.ajouter(_vente('S1', 1));
      expect((v.officineId, v.officineNom), (_idA, 'Pharmacie Fictive A'), reason: 'officine gardée à la mise en file');
      await ventes.envoyer();
      expect(ventes.byId('S1')!.statut, StatutVenteHL.envoyee);
      final ecritures = s.recues.where((r) => r.methode != 'GET' && r.chemin.contains('/vente/')).toList();
      expect(ecritures, isNotEmpty);
      for (final r in ecritures) {
        expect(r.entete('x-officine'), _idA, reason: '$r');
        expect(r.entete('x-saisie-le'), SynchroOfficine.isoUtc(DateTime(2026, 12, 5, 8)));
        expect(r.entete('x-officine-nom'), 'Pharmacie%20Fictive%20A');
        expect(r.entete('x-appareil'), _empreinte);
        expect(r.poste, isNotEmpty, reason: 'X-Poste');
      }
      expect(s.recuesSur('/vente/add/vno').single.clientRef, cleClientVente('S1'));
      for (final r in s.recues.where((r) => r.methode == 'GET')) {
        for (final k in _nouveaux) {
          expect(r.entete(k), isNull, reason: '$k sur $r');
        }
      }
      // Vente faite en ligne (même client HTTP, hors de la file) : aucun en-tête de synchronisation.
      final n = s.recues.length;
      final p = DonneesFictives.produitRecherche();
      await DioVenteGateway(api).addItemVno(produitId: '${p['lgFAMILLEID']}', qte: 1, itemPu: p['intPRICE'] as int, prevente: true);
      final enLigne = s.recues.sublist(n).where((r) => r.methode == 'POST').single;
      for (final k in _nouveaux) {
        expect(enLigne.entete(k), isNull, reason: k);
      }
    });
  });

  test('autre officine : gardée sans bloquer la suivante ; envoyée une fois connecté à son officine', () async {
    await avecVraiHttp(() async {
      final (s, api, o) = await _serveur();
      await _lireCapacites(api);
      final ventes = FileVentesHL(store: MemoryVentesHLStore(), gateway: DioVenteGateway(api))..compteCourant = () => 'U-awa';
      await ventes.ajouter(_vente('A1', 1));
      // Le téléphone se déplace : officine B (même adresse ici, autre base).
      o
        ..id = _idB
        ..nom = 'Pharmacie Fictive B';
      CapaciteClientRef.vider();
      await _lireCapacites(api);
      await ventes.ajouter(_vente('B1', 2));
      await ventes.demanderConfirmation();
      expect(ventes.confirmationDemandee, isTrue, reason: 'la vente de B est proposée');
      ventes.confirmationVue();
      await ventes.envoyer();
      expect(ventes.byId('A1')!.statut, StatutVenteHL.enAttente, reason: 'gardée pour A');
      expect(ventes.byId('B1')!.statut, StatutVenteHL.envoyee, reason: 'pas bloquée par celle de A');
      expect(ventes.enAttenteAutreOfficine.map((v) => v.id), ['A1']);
      expect(s.recues.where((r) => r.entete('x-officine') == _idA), isEmpty, reason: 'jamais envoyée à B');
      expect(s.ventes, hasLength(1));
      // Retour à A.
      o
        ..id = _idA
        ..nom = 'Pharmacie Fictive A';
      CapaciteClientRef.vider();
      await _lireCapacites(api);
      await ventes.envoyer();
      expect(ventes.byId('A1')!.statut, StatutVenteHL.envoyee);
      expect(s.ventes, hasLength(2));
    });
  });

  test('409 AUTRE_OFFICINE du serveur : gardée avec son message, la suivante part, pas de relance', () async {
    await avecVraiHttp(() async {
      final (s, api, o) = await _serveur();
      await _lireCapacites(api);
      final ventes = FileVentesHL(store: MemoryVentesHLStore(), gateway: DioVenteGateway(api))..compteCourant = () => 'U-awa';
      // Vente saisie à A ; le serveur (base restaurée, identifiant changé) ne la reconnaît plus.
      await ventes.ajouter(_vente('R1', 1));
      o.id = _idB;
      await ventes.ajouter(_vente('R2', 2).copyWith(officineId: null));
      await ventes.envoyer();
      final r1 = ventes.byId('R1')!;
      expect(r1.aFaire, isTrue, reason: 'gardée');
      expect(r1.statut, isNot(StatutVenteHL.aVerifier), reason: 'jamais une anomalie');
      expect(r1.avisOfficine, 'Opération saisie dans une autre officine : gardez-la (fictif).');
      expect(r1.refuseePar, _idA);
      expect(ventes.anomalies, isEmpty);
      expect(ventes.panne, isNull, reason: 'la file n\'est pas arrêtée');
      expect(s.ventes, isEmpty, reason: 'rien d\'écrit');
      final n = s.recuesSur('/vente/add/vno').length;
      await ventes.envoyer(ids: ['R1']);
      expect(s.recuesSur('/vente/add/vno').length, n, reason: 'pas de relance vers ce serveur');
      expect(ventes.enAttenteAutreOfficine.map((v) => v.id), contains('R1'));
    });
  });

  test('409 TROP_ANCIENNE : vente et pointage sortis de la file, liste « non enregistrées », reprise', () async {
    await avecVraiHttp(() async {
      final (s, api, o) = await _serveur();
      await _lireCapacites(api);
      final store = MemoryLocalStore();
      final ventes = FileVentesHL(store: MemoryVentesHLStore(), gateway: DioVenteGateway(api))..compteCourant = () => 'U-awa';
      final hl = HorsLigne(monitor: ServerMonitor(), store: store, sync: CatalogueSync(store: store, occupee: () => false), ventes: ventes);
      final rh = PointageRh(
          store: MemoryRhStore(), serveur: DioRhServeur(() => s.base), clock: () => DateTime(2026, 12, 2, 8, 2), horsLigne: () => true, nomTerminal: () => 'Accueil')
        ..attach(hl);
      await ventes.ajouter(_vente('T1', 1, le: DateTime(2026, 12, 2, 8)));
      const e = EmployeRh(id: 'E1', nom: 'KOUASSI', prenoms: 'Awa', badge: 'B001');
      final pt = await rh.enregistrer(BadgeAConfirmer(e, SensPointage.entree, DateTime(2026, 12, 2, 8, 2)), SensPointage.entree);
      expect(pt.issue, IssueBadge.enFile);
      expect(pt.pointage.officineId, _idA);
      o.refusForce = 'TROP_ANCIENNE';
      await ventes.envoyer();
      rh.horsLigne = () => false;
      final b = await rh.envoyer();
      expect(ventes.byId('T1')!.statut, StatutVenteHL.nonEnregistree);
      expect(ventes.enAttente, 0, reason: 'sortie de la file');
      expect(rh.enAttente, 0);
      expect(b.interrompu, isFalse);
      expect(s.ventes, isEmpty);
      expect(s.pointagesTerminal, isEmpty);
      final pts = s.recuesSur('/rh/pointages');
      expect(pts.single.entete('x-saisie-le'), SynchroOfficine.isoUtc(DateTime(2026, 12, 2, 8, 2)), reason: 'heure de lecture du badge');
      final l = SynchroOfficine.instance.nonEnregistrees;
      expect(l.map((x) => x.id), unorderedEquals(['vente:T1', 'rh:${pt.pointage.id}']));
      expect(l.firstWhere((x) => x.id == 'vente:T1').motif, 'Trop ancienne : à reprendre (fictif).');
      expect(l.firstWhere((x) => x.id == 'vente:T1').reference, 'HL-0001');
      // Contenu minimal : jamais de nom de client dans la liste.
      expect(l.firstWhere((x) => x.id == 'vente:T1').resume, isNot(contains('KOUASSI')));
      await SynchroOfficine.instance.marquerReprise('vente:T1');
      await SynchroOfficine.instance.marquerReprise('rh:${pt.pointage.id}');
      expect(SynchroOfficine.instance.nonEnregistrees, isEmpty);
      expect(ventes.byId('T1')!.statut, StatutVenteHL.traitee);
      // Journal du terminal : catégorie seulement, jamais le message du serveur.
      final j = await JournalTerminal.instance.lire();
      expect(j.map((x) => '${x.action} ${x.motif}').join('\n'), isNot(contains('fictif)')));
    });
  });

  test('ancien serveur : aucun nouvel en-tête, envoi comme avant (vente et pointage), aucune annonce', () async {
    await avecVraiHttp(() async {
      final (s, api, o) = await _serveur();
      await _lireCapacites(api);
      final ventes = FileVentesHL(store: MemoryVentesHLStore(), gateway: DioVenteGateway(api))..compteCourant = () => 'U-awa';
      await ventes.ajouter(_vente('O1', 1));
      o.id = null; // mise à jour annulée : ancien serveur
      CapaciteClientRef.vider();
      await _lireCapacites(api);
      expect(SynchroOfficine.instance.courante, isNull);
      await ventes.ajouter(_vente('O2', 2));
      expect(ventes.byId('O2')!.officineId, isNull);
      await ventes.envoyer();
      expect(ventes.byId('O1')!.statut, StatutVenteHL.envoyee);
      expect(ventes.byId('O2')!.statut, StatutVenteHL.envoyee);
      for (final r in s.recues) {
        for (final k in _nouveaux) {
          expect(r.entete(k), isNull, reason: '$k sur $r');
        }
      }
      expect(s.recuesSur('/vente/add/vno').map((r) => r.clientRef), [cleClientVente('O1'), cleClientVente('O2')], reason: 'X-Client-Ref comme avant');
      final store = MemoryLocalStore();
      final hl = HorsLigne(monitor: ServerMonitor(), store: store, sync: CatalogueSync(store: store, occupee: () => false), ventes: ventes)..bind(api);
      expect(await hl.annoncerSynchro(), isFalse);
      expect(o.annonces, isEmpty);
    });
  });

  test('annonce à la connexion : 0 compris, puis la file (types, plus ancienne) ; route absente : silencieux', () async {
    await avecVraiHttp(() async {
      final (s, api, o) = await _serveur();
      final store = MemoryLocalStore();
      final ventes = FileVentesHL(store: MemoryVentesHLStore(), gateway: DioVenteGateway(api))..compteCourant = () => 'U-awa';
      final hl = HorsLigne(monitor: ServerMonitor(), store: store, sync: CatalogueSync(store: store, occupee: () => false), ventes: ventes)..bind(api);
      expect(await hl.annoncerSynchro(), isTrue);
      final a0 = o.annonces.single;
      expect(a0.json, {'enAttente': 0});
      expect(a0.entete('x-officine'), _idA);
      expect(a0.entete('x-appareil'), _empreinte);
      expect(a0.poste, isNotEmpty);
      await ventes.ajouter(_vente('N1', 1, le: DateTime.utc(2026, 12, 5, 7, 10)));
      await ventes.ajouter(_vente('N2', 2, le: DateTime.utc(2026, 12, 5, 8)));
      expect(await hl.annoncerSynchro(), isTrue);
      expect(o.annonces.last.json, {
        'enAttente': 2,
        'plusAncienne': '2026-12-05T07:10:00Z',
        'parType': {'VENTE': 2}
      });
      expect(o.annonces.last.corps, isNot(contains('PRODUIT')), reason: 'jamais le contenu des opérations');
      expect(SynchroOfficine.instance.autreOfficineSignalee, isFalse);
      o.routeAnnonce = false;
      expect(await hl.annoncerSynchro(), isFalse, reason: '404 INDISPONIBLE : silencieux');
      expect(s.recuesSur('/synchronisation/etat'), hasLength(3));
    });
  });
}
