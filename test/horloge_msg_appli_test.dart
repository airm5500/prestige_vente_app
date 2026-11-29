// UNITAIRES — 5.6.1 : demande 73 livrée par le serveur (integration 936be80) : le 423 « heure du serveur fausse »
// porte `msgAppli`, texte propre aux applications, À CÔTÉ du `msg` (écrit pour le poste Windows : « Mettre à jour »,
// heure de Windows). Forme exacte du serveur :
//   {"success":false,"horlogeBloquee":true,"msg":"…Faites « Mettre à jour »…","msgAppli":"…serveur Prestige…"}
// Règle : `msgAppli` s'il est présent et non vide, sinon `msg` comme en 5.5.0 (champ "" ou absent : serveur antérieur).
// Rien d'autre ne change : refus (jamais une panne), file gardée, aucune relance, journal par catégorie seulement
// (ni le `msg` ni le `msgAppli`). Lecteurs : horlogeBloqueeDe / messageHorlogeDuCorps, état de l'application
// (intercepteur), photos des produits, stock, messages des routes RH (messageRh : terminal, borne, enrôlement),
// lecture avancée de l'ordonnance. Données fictives (textes du serveur repris tels quels, aucune donnée de pharmacie).
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/horsligne/journal/journal_interceptor.dart';
import 'package:prestige_vente_app/horsligne/journal/journal_terminal.dart';
import 'package:prestige_vente_app/horsligne/stock/stock_models.dart';
import 'package:prestige_vente_app/horsligne/stock/stock_sender.dart';
import 'package:prestige_vente_app/images/produit_images.dart';
import 'package:prestige_vente_app/ordonnances/o5/lecture_avancee.dart';
import 'package:prestige_vente_app/rh/rh_api.dart';
import 'package:prestige_vente_app/serveur/horloge_serveur.dart';
import 'package:prestige_vente_app/serveur/panne_serveur.dart';
import 'package:prestige_vente_app/ventes/core/vente_result.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// `msg` du serveur (poste Windows).
const msgServeur =
    'Opération refusée : l\'heure du serveur est fausse. Faites « Mettre à jour » ou appelez l\'administrateur pour remettre l\'heure dans Windows.';

/// `msgAppli` du serveur (applications).
const msgAppli = 'Opération refusée : l\'heure du serveur Prestige est fausse. Demandez à l\'administrateur de la remettre à l\'heure.';

/// Corps du 423 ; [appli] null : champ absent (serveur antérieur à 936be80).
Map<String, dynamic> corps423(String? appli) =>
    {'success': false, 'horlogeBloquee': true, 'msg': msgServeur, if (appli != null) 'msgAppli': appli};

/// (nom, msgAppli envoyé, message attendu).
const variantes = [('présent', msgAppli, msgAppli), ('vide', '', msgServeur), ('absent', null, msgServeur)];

class _Transport implements HttpClientAdapter {
  final ({int statut, Object corps}) Function(RequestOptions o) repondre;
  _Transport(this.repondre);

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final r = repondre(o);
    return ResponseBody.fromString(r.corps is String ? r.corps as String : jsonEncode(r.corps), r.statut,
        headers: {'content-type': ['application/json; charset=utf-8']});
  }

  @override
  void close({bool force = false}) {}
}

class _StockSrv implements StockServer {
  final StockHttp Function(String method, String path) f;
  _StockSrv(this.f);
  @override
  Future<StockHttp> call(String method, String path, {Map<String, dynamic>? query, Object? data, Map<String, String>? headers}) async =>
      f(method, path);
}

class _LectureSrv implements ServeurLectureAvancee {
  ({int status, Object? body}) reponse = (status: 200, body: const {'success': true, 'lignes': []});
  @override
  String get adresse => 'http://serveur-fictif/api/v1';
  @override
  Future<({int status, Object? body})> capacites() async => (status: 200, body: {'success': true, 'lectureAvancee': true});
  @override
  Future<({int status, Object? body})> lire(Uint8List jpeg) async => reponse;
}

void main() {
  late MemoryJournalStore store;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    HorlogeServeur.instance.reinitialiser();
    store = MemoryJournalStore();
    final prev = JournalTerminal.instance;
    JournalTerminal.instance = JournalTerminal(store: store);
    addTearDown(() => JournalTerminal.instance = prev);
  });

  Future<String> journal() async {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    return (await store.lire(const JournalFiltre())).map((e) => '${e.action} ${e.motif}').join('\n');
  }

  void sansMessageDuServeur(String lignes) {
    expect(lignes, isNot(contains('Mettre à jour')), reason: 'le msg du serveur n\'est jamais journalisé');
    expect(lignes, isNot(contains('serveur Prestige est fausse')), reason: 'le msgAppli n\'est jamais journalisé');
  }

  group('lecture du 423 (forme exacte du serveur)', () {
    for (final (nom, appli, attendu) in variantes) {
      test('msgAppli $nom : objet, texte et octets', () {
        final c = corps423(appli);
        expect(horlogeBloqueeDe(423, c), attendu);
        expect(horlogeBloqueeDe(423, jsonEncode(c)), attendu);
        expect(horlogeBloqueeDe(423, utf8.encode(jsonEncode(c))), attendu);
        expect(messageHorlogeDuCorps(c), attendu, reason: 'lecteurs sans le code HTTP');
      });
    }

    test('msgAppli blanc ou null JSON : msg ; espaces retirés ; msgAppli seul : msgAppli ; aucun des deux : texte par défaut', () {
      expect(horlogeBloqueeDe(423, corps423('   ')), msgServeur);
      expect(horlogeBloqueeDe(423, {...corps423(null), 'msgAppli': null}), msgServeur);
      expect(horlogeBloqueeDe(423, corps423('  $msgAppli  ')), msgAppli);
      expect(horlogeBloqueeDe(423, {'success': false, 'horlogeBloquee': true, 'msgAppli': msgAppli}), msgAppli);
      expect(horlogeBloqueeDe(423, {'success': false, 'horlogeBloquee': true, 'msgAppli': ''}), messageHorlogeParDefaut);
      expect(horlogeBloqueeDe(423, {'success': false, 'horlogeBloquee': true, 'message': 'Autre texte', 'msgAppli': ''}), 'Autre texte');
    });

    test('jamais pris pour un refus horloge sans le marqueur ou hors 423 (même avec msgAppli)', () {
      expect(horlogeBloqueeDe(200, corps423(msgAppli)), isNull);
      expect(horlogeBloqueeDe(409, corps423(msgAppli)), isNull);
      expect(horlogeBloqueeDe(423, {'success': false, 'msg': 'Verrouillé', 'msgAppli': msgAppli}), isNull);
      expect(messageHorlogeDuCorps({'success': false, 'msg': 'Autre refus', 'msgAppli': msgAppli}), isNull);
      expect(messageHorlogeDuCorps(null), isNull);
      expect(messageHorlogeDuCorps('<html>Locked</html>'), isNull);
    });
  });

  group('couches de l\'application', () {
    for (final (nom, appli, attendu) in variantes) {
      test('msgAppli $nom : état de l\'application (intercepteur) et journal par catégorie', () async {
        final d = avecDeploiement(Dio(BaseOptions(baseUrl: 'http://serveur-fictif:8080/prestige/api/v1'))
          ..httpClientAdapter = _Transport((o) => (statut: 423, corps: corps423(appli))))
          ..interceptors.add(JournalInterceptor(fileEnCours: () => false));
        await expectLater(d.post('/vente/add/vno', data: {'produitId': 'P1'}), throwsA(isA<DioException>()));
        expect(HorlogeServeur.instance.bloquee, isTrue);
        expect(HorlogeServeur.instance.message, attendu);
        final l = await journal();
        expect(l, contains(motifJournalHorloge));
        sansMessageDuServeur(l);
      });

      test('msgAppli $nom : photo d\'un produit, refus « horloge »', () {
        final r = ajoutDepuis(423, jsonEncode(corps423(appli)));
        expect(r, isA<VenteRefused<String>>().having((x) => x.horlogeBloquee, 'horloge', isTrue));
        expect(r.message, attendu);
      });

      test('msgAppli $nom : stock (retour fournisseur en file) : envoi interrompu, ligne gardée « à envoyer »', () async {
        final srv = _StockSrv((m, p) {
          if (m == 'GET' && p.contains('capacites')) return const StockHttp(200, {'success': true, 'clientRef': true});
          if (m == 'GET' && p.contains('client-ref')) return const StockHttp(404, {'success': false});
          return StockHttp(423, corps423(appli));
        });
        final op = StockOp(
          id: 'HL3-fictif-561',
          type: StockOpType.retour,
          refId: 'BL-1',
          meta: {'marker': '[HL:fictif]', 'blRef': 'BL-1'},
          lines: [StockOpLine(key: 'k1', label: 'PRODUIT FICTIF', data: {'produitId': 'P1', 'motifId': 'M1', 'qty': 1})],
          createdAt: DateTime(2026, 11, 29, 9),
        );
        await expectLater(StockSender(srv, persist: (_) async {}).apply(op), throwsA(isA<StockHorlogeBloquee>().having((e) => e.message, 'message', attendu)));
        expect(op.lines.single.etat, StockLineEtat.pending);
      });

      test('msgAppli $nom : réponses RH (terminal, borne, enrôlement) : messageRh', () {
        expect(messageRh(corps423(appli), 'défaut'), attendu);
      });

      test('msgAppli $nom : lecture avancée de l\'ordonnance : refus affiché, journal par catégorie', () async {
        final s = _LectureSrv()..reponse = (status: 423, body: corps423(appli));
        final la = LectureAvancee(serveur: s, enLigne: () => true);
        await la.definir(true);
        await la.verifierCapacite();
        final r = await la.lire(Uint8List.fromList(List.filled(2048, 1)));
        expect(r.ok, isFalse);
        expect(r.erreur, attendu);
        final l = await journal();
        expect(l, contains(motifJournalHorloge));
        sansMessageDuServeur(l);
      });
    }

    test('réponses RH hors refus horloge : inchangées (`message`, sinon `msg`)', () {
      expect(messageRh({'success': false, 'message': 'Badge inconnu', 'msg': 'x', 'msgAppli': 'y'}, 'défaut'), 'Badge inconnu');
      expect(messageRh({'success': false, 'msg': 'Refus fictif'}, 'défaut'), 'Refus fictif');
      expect(messageRh(null, 'défaut'), 'défaut');
    });

    test('lecture avancée hors refus horloge : msg du serveur comme avant', () async {
      final s = _LectureSrv()..reponse = (status: 429, body: const {'success': false, 'msg': 'Quota du jour atteint (fictif).'});
      final la = LectureAvancee(serveur: s, enLigne: () => true);
      await la.definir(true);
      await la.verifierCapacite();
      expect((await la.lire(Uint8List.fromList(List.filled(2048, 1)))).erreur, 'Quota du jour atteint (fictif).');
    });
  });
}
