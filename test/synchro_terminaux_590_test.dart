// 5.9.0 — Synchronisations des terminaux (transmission du serveur du 05/12/2026, protocole synchronisationVersion 1),
// règles sans serveur réel :
//  - capacités : officine retenue seulement si `synchronisation: true` en version 1 avec un identifiant valable ; ancien
//    serveur (champ absent, false, 404) : aucune ; adresse du serveur vérifiée ; gardée sur l'appareil ;
//  - en-têtes : X-Officine, X-Saisie-Le (ISO UTC), X-Officine-Nom (encodé URL), X-Appareil posés par l'intercepteur sur
//    les ÉCRITURES lancées depuis la file d'un serveur compatible ; jamais sur une lecture, une opération faite en ligne,
//    un ancien serveur, ni une opération mise en file sans officine (éléments anciens) ;
//  - refus 409 AUTRE_OFFICINE / TROP_ANCIENNE (msgAppli d'abord) ; corps de l'annonce (0 compris) ; 400 / 404 silencieux ;
//  - file du stock : officine et heure gardées à la mise en file, AUTRE_OFFICINE gardée sans bloquer la suivante,
//    TROP_ANCIENNE sortie de la file vers la liste « non enregistrées », opération d'une autre officine non envoyée.
// Données fictives uniquement (identifiants d'officine tirés au hasard pour le test, aucune vraie pharmacie).
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/horsligne/journal/journal_terminal.dart';
import 'package:prestige_vente_app/horsligne/routes_app_vente.dart';
import 'package:prestige_vente_app/horsligne/stock/stock_models.dart';
import 'package:prestige_vente_app/horsligne/stock/stock_queue.dart';
import 'package:prestige_vente_app/horsligne/stock/stock_sender.dart';
import 'package:prestige_vente_app/horsligne/stock/stock_store.dart';
import 'package:prestige_vente_app/horsligne/synchro_officine.dart';
import 'package:prestige_vente_app/horsligne/vente_hors_ligne.dart';
import 'package:prestige_vente_app/rh/rh_models.dart';
import 'package:prestige_vente_app/serveur/panne_serveur.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _idA = '0a1b2c3d4e5f60718293a4b5c6d7e8f9';
const _idB = 'f9e8d7c6b5a4938271605f4e3d2c1b0a';
const _empreinte = 'abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789';

Map<String, dynamic> _capacites(String id, {String nom = 'Pharmacie Fictive A', int version = 1, bool synchro = true}) =>
    {'success': true, 'clientRef': true, 'synchronisation': synchro, 'synchronisationVersion': version, 'officine': {'id': id, 'nom': nom}};

/// Adaptateur HTTP qui note chaque requête (en-têtes) et répond 200.
class _Capture implements HttpClientAdapter {
  final requetes = <RequestOptions>[];
  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<List<int>>? requestStream, Future<void>? cancelFuture) async {
    requetes.add(options);
    return ResponseBody.fromString('{"success":true}', 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType]
    });
  }

  @override
  void close({bool force = false}) {}
}

/// Faux serveur du stock : réponses scriptées, en-têtes de la zone notés à chaque appel.
class _Stock implements StockServer {
  final appels = <({String methode, String chemin, Map<String, String>? synchro})>[];
  StockHttp Function(String methode, String chemin)? reponse;
  @override
  Future<StockHttp> call(String method, String path, {Map<String, dynamic>? query, Object? data, Map<String, String>? headers}) async {
    appels.add((methode: method, chemin: path, synchro: SynchroOfficine.entetesDeLaZone()));
    return reponse?.call(method, path) ?? const StockHttp(200, {'success': true});
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final prev = JournalTerminal.instance;
    JournalTerminal.instance = JournalTerminal(store: MemoryJournalStore());
    addTearDown(() => JournalTerminal.instance = prev);
    RoutesAppVente.vider();
  });

  group('capacités du serveur', () {
    test('serveur compatible : officine retenue ; ancien serveur (absent, false, version 0, 404) : aucune', () async {
      final so = SynchroOfficine.instance;
      so.noterCapacites('http://srv/api/v1', _capacites(_idA));
      expect(so.compatible, isTrue);
      expect(so.courante, const OfficineSaisie(id: _idA, nom: 'Pharmacie Fictive A'));
      for (final ancien in <Map<String, dynamic>>[
        {'success': true, 'clientRef': true},
        _capacites(_idA, synchro: false),
        _capacites(_idA, version: 0),
        _capacites('identifiant invalide !'),
        {'success': true, 'synchronisation': true, 'synchronisationVersion': 1},
      ]) {
        so.noterCapacites('http://srv/api/v1', ancien);
        expect(so.courante, isNull, reason: '$ancien');
        expect(so.marqueMiseEnFile(), isNull);
      }
      // Route des capacités absente (404 sur les deux préfixes) : ancien serveur, l'officine connue est oubliée.
      so.noterCapacites('http://srv/api/v1', _capacites(_idA));
      final r = await RoutesAppVente.lireCapacites('http://srv/api/v1', (_) async => (status: 404, body: null));
      expect(r.status, 404);
      expect(so.courante, isNull);
      // Réseau / session (401) : indéterminé, rien ne change.
      so.noterCapacites('http://srv/api/v1', _capacites(_idB, nom: ''));
      await RoutesAppVente.lireCapacites('http://srv/api/v1', (_) async => (status: 401, body: {'success': false}));
      expect(so.courante?.id, _idB);
      expect(so.courante?.nom, '', reason: 'nom null accepté (le serveur peut l\'envoyer null)');
    });

    test('lecture par RoutesAppVente : 200 du nouveau préfixe → officine ; ancien préfixe → ancien serveur', () async {
      final so = SynchroOfficine.instance;
      await RoutesAppVente.lireCapacites('http://a', (c) async => (status: 200, body: _capacites(_idA)));
      expect(so.courante?.id, _idA);
      await RoutesAppVente.lireCapacites('http://a',
          (c) async => c.startsWith('/app-vente') ? (status: 404, body: null) : (status: 200, body: _capacites(_idA)));
      expect(so.courante, isNull, reason: 'les premières versions des patchs (v1/mobile/) n\'ont pas les synchronisations');
    });

    test('adresse : officine d\'un autre serveur jamais attribuée ; gardée sur l\'appareil (redémarrage hors ligne)', () async {
      var adresse = 'http://officine-a/api/v1/';
      final so = SynchroOfficine.instance..serveur = () => adresse;
      so.noterCapacites('http://officine-a/api/v1', _capacites(_idA));
      expect(so.courante?.id, _idA, reason: 'barre finale ignorée');
      adresse = 'http://officine-b/api/v1';
      expect(so.courante, isNull, reason: 'adresse changée sans lecture des capacités : ne jamais deviner');
      expect(so.marqueMiseEnFile(), isNull);
      adresse = 'http://officine-a/api/v1';
      await Future<void>.delayed(Duration.zero);
      final p = await SharedPreferences.getInstance();
      final garde = jsonDecode(p.getString(SynchroOfficine.pref)!) as Map;
      expect(garde['officine'], {'id': _idA, 'nom': 'Pharmacie Fictive A'});
      expect(garde.keys, unorderedEquals(['serveur', 'compatible', 'officine']), reason: 'aucune autre donnée');
      SynchroOfficine.reinitialiser();
      final apres = SynchroOfficine.instance..serveur = () => adresse;
      expect(apres.courante, isNull);
      await apres.charger();
      expect(apres.courante?.id, _idA);
    });
  });

  group('en-têtes des envois depuis la file', () {
    test('format : X-Saisie-Le en ISO UTC à la seconde, X-Officine-Nom encodé en URL, X-Appareil facultatif', () {
      final e = SynchroOfficine.entetes(const OfficineSaisie(id: _idA, nom: 'Pharmacie Fictive Été'), DateTime.utc(2026, 12, 5, 8, 15, 30, 123),
          appareil: _empreinte);
      expect(e, {
        'X-Officine': _idA,
        'X-Saisie-Le': '2026-12-05T08:15:30Z',
        'X-Officine-Nom': 'Pharmacie%20Fictive%20%C3%89t%C3%A9',
        'X-Appareil': _empreinte,
      });
      expect(SynchroOfficine.isoUtc(DateTime(2026, 12, 5, 9)), '${DateTime(2026, 12, 5, 9).toUtc().toIso8601String().substring(0, 19)}Z');
      final sans = SynchroOfficine.entetes(const OfficineSaisie(id: _idA), DateTime.utc(2026), appareil: null);
      expect(sans.keys, unorderedEquals(['X-Officine', 'X-Saisie-Le']));
    });

    test('intercepteur : écritures de la file seulement ; jamais une lecture ni une opération en ligne', () async {
      final cap = _Capture();
      final dio = avecDeploiement(Dio(BaseOptions(baseUrl: 'http://srv/api/v1')))..httpClientAdapter = cap;
      final so = SynchroOfficine.instance..empreinte = () async => _empreinte;
      so.noterCapacites('http://srv/api/v1', _capacites(_idA));
      const a = OfficineSaisie(id: _idA, nom: 'Pharmacie Fictive A');
      await dio.post('/vente/add/vno', data: {});
      await so.depuisFile(a, DateTime.utc(2026, 12, 5, 7, 10), () async {
        await dio.get('/vente/search');
        await dio.post('/vente/add/vno', data: {});
        await dio.put('/vente/terminerprevente/V1');
      });
      await dio.post('/vente/add/vno', data: {});
      final h = [for (final r in cap.requetes) r.headers];
      expect(h[0].containsKey('X-Officine'), isFalse, reason: 'en ligne');
      expect(h[1].containsKey('X-Officine'), isFalse, reason: 'lecture');
      for (final x in [h[2], h[3]]) {
        expect(x['X-Officine'], _idA);
        expect(x['X-Saisie-Le'], '2026-12-05T07:10:00Z');
        expect(x['X-Officine-Nom'], 'Pharmacie%20Fictive%20A');
        expect(x['X-Appareil'], _empreinte);
        expect(x['X-Poste'], isNotNull, reason: 'X-Poste déjà posé à chaque requête');
      }
      expect(h[4].containsKey('X-Officine'), isFalse, reason: 'après la file');
      expect(h[4].containsKey('X-Saisie-Le'), isFalse);
    });

    test('ancien serveur, opération sans officine (élément ancien), autre officine : aucun en-tête de plus', () async {
      final cap = _Capture();
      final dio = avecDeploiement(Dio(BaseOptions(baseUrl: 'http://srv/api/v1')))..httpClientAdapter = cap;
      final so = SynchroOfficine.instance..empreinte = () async => _empreinte;
      const a = OfficineSaisie(id: _idA, nom: 'Pharmacie Fictive A');
      // Ancien serveur.
      so.noterCapacites('http://srv/api/v1', {'success': true, 'clientRef': true});
      expect(so.decision(_idA), DecisionEnvoi.commeAvant);
      await so.depuisFile(a, DateTime.utc(2026), () => dio.post('/vente/add/vno'));
      // Serveur compatible, élément mis en file par une version précédente (aucune officine) : comme avant.
      so.noterCapacites('http://srv/api/v1', _capacites(_idA));
      expect(so.decision(null), DecisionEnvoi.commeAvant);
      await so.depuisFile(null, DateTime.utc(2026), () => dio.post('/vente/add/vno'));
      // Officine différente : refusée par la décision (jamais envoyée par les files).
      expect(so.decision(_idB), DecisionEnvoi.autreOfficine);
      expect(so.envoyable(_idB), isFalse);
      expect(so.envoyable(_idA.toUpperCase()), isTrue, reason: 'le serveur compare en minuscules');
      expect(so.envoyable(_idA, refuseePar: _idA), isFalse, reason: 'déjà refusée par ce serveur : pas de relance');
      for (final r in cap.requetes) {
        for (final k in ['X-Officine', 'X-Saisie-Le', 'X-Officine-Nom', 'X-Appareil']) {
          expect(r.headers.containsKey(k), isFalse, reason: k);
        }
      }
    });
  });

  test('refus 409 : AUTRE_OFFICINE / TROP_ANCIENNE (msgAppli, puis msg) ; autres 409 ignorés', () {
    const m = 'Opération saisie dans une autre officine : gardez-la.';
    final r = SynchroOfficine.refusDe(409, {'success': false, 'code': 'AUTRE_OFFICINE', 'garder': true, 'msg': 'x', 'msgAppli': m, 'synchronisation': true});
    expect(r?.autreOfficine, isTrue);
    expect(r?.message, m);
    final t = SynchroOfficine.refusDe(409, jsonEncode({'success': false, 'code': 'TROP_ANCIENNE', 'garder': false, 'msg': 'Trop ancienne.'}));
    expect(t?.tropAncienne, isTrue);
    expect(t?.message, 'Trop ancienne.');
    expect(SynchroOfficine.refusDe(409, utf8.encode('{"code":"TROP_ANCIENNE"}'))?.message, SynchroOfficine.messageTropAncienneParDefaut);
    expect(SynchroOfficine.refusDe(409, {'sessionChangee': true}), isNull);
    expect(SynchroOfficine.refusDe(200, {'code': 'AUTRE_OFFICINE'}), isNull);
    expect(SynchroOfficine.refusDe(423, {'horlogeBloquee': true}), isNull);
  });

  group('annonce de la file', () {
    test('corps : enAttente (0 compris), plus ancienne en UTC, nombre par type ; jamais le contenu', () {
      expect(SynchroOfficine.corpsAnnonce(const []), {'enAttente': 0});
      final c = SynchroOfficine.corpsAnnonce([
        (type: 'VENTE', saisieLe: DateTime.utc(2026, 12, 5, 8), officineId: _idA),
        (type: 'VENTE', saisieLe: DateTime.utc(2026, 12, 5, 7, 10), officineId: null),
        (type: 'RETOUR_FRS', saisieLe: DateTime.utc(2026, 12, 5, 9), officineId: _idA),
      ]);
      expect(c, {
        'enAttente': 3,
        'plusAncienne': '2026-12-05T07:10:00Z',
        'parType': {'VENTE': 2, 'RETOUR_FRS': 1}
      });
    });

    test('serveur compatible : POST avec X-Officine et X-Appareil ; 400 / 404 / réseau silencieux ; ancien serveur : rien', () async {
      final so = SynchroOfficine.instance..empreinte = () async => _empreinte;
      final envois = <(Map<String, dynamic>, Map<String, String>)>[];
      var reponse = (status: 200, body: <String, dynamic>{'success': true, 'officine': {'id': _idA}, 'memeOfficine': true} as Object?);
      Future<({int status, Object? body})> poster(Map<String, dynamic> c, Map<String, String> e) async {
        envois.add((c, e));
        return reponse;
      }

      expect(await so.annoncer(poster), isFalse, reason: 'serveur inconnu : aucune annonce');
      so.noterCapacites('http://srv', {'success': true});
      expect(await so.annoncer(poster), isFalse, reason: 'ancien serveur : aucune annonce');
      expect(envois, isEmpty);
      so.noterCapacites('http://srv', _capacites(_idA));
      expect(await so.annoncer(poster), isTrue);
      expect(envois.single.$1, {'enAttente': 0}, reason: 'file vide : 0 annoncé');
      expect(envois.single.$2, {'X-Officine': _idA, 'X-Appareil': _empreinte});
      reponse = (status: 200, body: {'success': true, 'officine': {'id': _idA}, 'memeOfficine': false});
      expect(await so.annoncer(poster), isTrue);
      expect(so.autreOfficineSignalee, isTrue);
      for (final x in [(status: 400, body: {'code': 'REQUETE_INVALIDE'} as Object?), (status: 404, body: {'code': 'INDISPONIBLE'} as Object?)]) {
        reponse = x;
        expect(await so.annoncer(poster), isFalse);
      }
      expect(await so.annoncer((_, __) async => throw DioException(requestOptions: RequestOptions())), isFalse);
    });
  });

  group('modèles : officine gardée, éléments anciens lisibles', () {
    test('vente, opération de stock, pointage : JSON d\'une version précédente = sans officine', () {
      final ancienne = {
        'id': 'v1',
        'numero': 1,
        'type': 'comptant',
        'lignes': [],
        'fin': 'prevente',
        'totalEstime': 0,
        'netEstime': 0,
        'statut': 'enAttente',
        'createdAt': '2026-12-01T08:00:00.000'
      };
      final v = VenteHorsLigne.fromJson(ancienne);
      expect(v.officineId, isNull);
      expect(v.toJson().containsKey('officineId'), isFalse, reason: 'rien ajouté au JSON d\'une vente sans officine');
      final w = VenteHorsLigne.fromJson(v.copyWith(officineId: _idA, officineNom: 'Pharmacie Fictive A').toJson());
      expect((w.officineId, w.officineNom), (_idA, 'Pharmacie Fictive A'));
      final op = StockOp.fromJson({'id': 'HL3-1', 'type': 'emplacement', 'createdAt': '2026-12-01T08:00:00.000', 'refId': 'emplacements'});
      expect(op.officineId, isNull);
      final p = PointageBadge.fromJson({'id': 'p1', 'employeId': 'E1', 'lu': '2026-12-01T08:00:00.000', 'sens': 'ENTREE', 'motif': 'm'});
      expect(p.officineId, isNull);
      expect(PointageBadge.fromJson({...p.toJson(), 'officineId': _idA}).copie(message: 'x').officineId, _idA);
    });
  });

  group('file du stock', () {
    late StockQueue q;
    late _Stock srv;
    late DateTime horloge;
    setUp(() {
      horloge = DateTime(2026, 12, 5, 8);
      srv = _Stock();
      q = StockQueue(store: MemoryStockStore(), server: srv, clock: () => horloge);
    });

    test('mise en file : officine et heure gardées ; sans officine connue : comme avant (rien deviné)', () async {
      final a = await q.setEmplacement(produitId: 'P1', produit: 'Produit fictif 1', rayonId: 'R1', rayon: 'Rayon 1');
      expect(a.officineId, isNull);
      SynchroOfficine.instance.noterCapacites('http://srv', _capacites(_idA));
      horloge = DateTime(2026, 12, 5, 9);
      final b = await q.addPerime(produitId: 'P2', produit: 'Produit fictif 2', lot: 'L1', date: '2027-01-01', qty: 1);
      expect((b.officineId, b.officineNom, b.createdAt), (_idA, 'Pharmacie Fictive A', DateTime(2026, 12, 5, 9)));
      final c = await q.setEmplacement(produitId: 'P3', produit: 'Produit fictif 3', rayonId: 'R1');
      expect(c.id, isNot(a.id), reason: 'jamais ajoutée à l\'opération d\'une autre officine (ici : inconnue)');
      expect(c.officineId, _idA);
      final enAttente = await q.elementsEnAttente();
      expect(enAttente.map((e) => e.type), unorderedEquals(['AUTRE', 'AUTRE', 'AUTRE']));
    });

    test('envoi : en-têtes dans la zone ; AUTRE_OFFICINE gardée sans bloquer la suivante ; plus relancée', () async {
      final so = SynchroOfficine.instance;
      so.noterCapacites('http://srv', _capacites(_idA));
      final a = await q.setEmplacement(produitId: 'P1', produit: 'Produit fictif 1', rayonId: 'R1');
      final b = await q.addPeremption(produitId: 'P2', produit: 'Produit fictif 2', numLot: 'L1', date: DateTime(2027), qty: 1);
      srv.reponse = (m, c) => c == '/fichearticle/produit/update-lite-info'
          ? const StockHttp(409, {'success': false, 'code': 'AUTRE_OFFICINE', 'garder': true, 'msgAppli': 'Saisie ailleurs (fictif).', 'synchronisation': true})
          : const StockHttp(200, {'success': true});
      final r = await q.envoyer(selection: {a.id, b.id});
      expect(r.envoyees, 1, reason: 'la suivante est partie');
      expect(r.interruption, isNull);
      expect(q.byId(a.id)!.pending, isTrue, reason: 'gardée');
      expect(q.byId(a.id)!.avisOfficine, 'Saisie ailleurs (fictif).');
      expect(q.byId(a.id)!.refuseePar, _idA);
      expect(q.byId(a.id)!.lines.single.etat, isNot(StockLineEtat.rejected));
      expect(q.byId(b.id)!.statut, StockOpStatut.envoyee);
      final ecritures = srv.appels.where((x) => x.methode == 'POST');
      expect(ecritures.every((x) => x.synchro?['X-Officine'] == _idA), isTrue);
      expect(ecritures.every((x) => x.synchro?['X-Saisie-Le'] == SynchroOfficine.isoUtc(DateTime(2026, 12, 5, 8))), isTrue);
      final n = srv.appels.length;
      await q.envoyer(selection: {a.id});
      expect(srv.appels.length, n, reason: 'pas de relance vers ce serveur');
      expect(q.pendingAutreOfficine.map((o) => o.id), [a.id]);
    });

    test('opération d\'une autre officine : jamais envoyée ici, envoyée une fois connecté à la bonne officine', () async {
      final so = SynchroOfficine.instance;
      so.noterCapacites('http://srv', _capacites(_idA));
      final a = await q.setEmplacement(produitId: 'P1', produit: 'Produit fictif 1', rayonId: 'R1');
      so.noterCapacites('http://srv', _capacites(_idB, nom: 'Pharmacie Fictive B'));
      final r = await q.envoyer(selection: {a.id});
      expect(srv.appels, isEmpty);
      expect(r.restantes, 1);
      expect(q.pendingAutreOfficine, hasLength(1));
      so.noterCapacites('http://srv', _capacites(_idA));
      await q.envoyer(selection: {a.id});
      expect(q.byId(a.id)!.statut, StockOpStatut.envoyee);
      expect(srv.appels.single.synchro?['X-Officine'], _idA);
    });

    test('TROP_ANCIENNE : sortie de la file, dans la liste « non enregistrées » ; reprise à la main', () async {
      final so = SynchroOfficine.instance..inscrire(q);
      so.noterCapacites('http://srv', _capacites(_idA));
      final a = await q.setEmplacement(produitId: 'P1', produit: 'Produit fictif 1', rayonId: 'R1');
      final b = await q.addPerime(produitId: 'P2', produit: 'Produit fictif 2', lot: 'L1', date: '2027-01-01', qty: 1);
      srv.reponse = (m, c) => c == '/fichearticle/produit/update-lite-info'
          ? const StockHttp(409, {'success': false, 'code': 'TROP_ANCIENNE', 'garder': false, 'msgAppli': 'Trop ancienne (fictif).'})
          : c == '/gestionperime/saisie-encours'
              ? const StockHttp(200, {'data': []})
              : const StockHttp(200, {'success': true});
      final r = await q.envoyer(selection: {a.id, b.id});
      expect(q.byId(a.id)!.statut, StockOpStatut.nonEnregistree);
      expect(q.byId(a.id)!.pending, isFalse, reason: 'sortie de la file');
      expect(q.byId(b.id)!.statut, StockOpStatut.envoyee, reason: 'la suivante est partie');
      expect(r.restantes, 0);
      final l = so.nonEnregistrees;
      expect(l.single.id, 'stock:${a.id}');
      expect(l.single.motif, 'Trop ancienne (fictif).');
      expect(l.single.officine, 'Pharmacie Fictive A');
      expect(q.anomaliesList, isEmpty, reason: 'pas une anomalie : une opération à reprendre');
      await so.marquerReprise('stock:${a.id}');
      expect(so.nonEnregistrees, isEmpty);
      expect(q.byId(a.id)!.statut, StockOpStatut.ressaisie);
    });

    test('ancien serveur : envoi strictement comme avant (aucune zone, aucun en-tête)', () async {
      SynchroOfficine.instance.noterCapacites('http://srv', _capacites(_idA));
      final a = await q.setEmplacement(produitId: 'P1', produit: 'Produit fictif 1', rayonId: 'R1');
      SynchroOfficine.instance.noterCapacites('http://srv', {'success': true, 'clientRef': true});
      await q.envoyer(selection: {a.id});
      expect(q.byId(a.id)!.statut, StockOpStatut.envoyee);
      expect(srv.appels.single.synchro, isNull);
    });
  });
}
