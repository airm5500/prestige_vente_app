// UNITAIRES — Prestige Mobile V3 5.19.0 : « Expliquer l'écart » du pointage BL (lib/reception/explications_ecarts.dart).
//  - modèle : motifs (liste fermée), commentaire nettoyé (200 caractères depuis 5.20.0, sans retour à la ligne), lecture tolérante ;
//  - terminal (serveur sans la demande 89) : clé = serveur + officine + BL + ligne (empreintes), chiffrement par le
//    coffre (flutter_secure_storage), effacement : BL clos, 60 jours, autre serveur / officine, changement de serveur ;
//  - serveur avec la demande 89 (faux serveur en mémoire) : lecture / écriture / suppression sur le serveur ; hors
//    ligne ou réseau : terminal en secours puis envoi avec la MÊME clé X-Client-Ref (rien n'est rejoué) ; route absente :
//    retour au terminal ; BL clos : refus et effacement ;
//  - sécurité : le commentaire n'est jamais journalisé (debugPrint, journal du terminal, toString).
// Données fictives.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/horsligne/journal/journal_terminal.dart';
import 'package:prestige_vente_app/reception/controle_bl_serveur.dart';
import 'package:prestige_vente_app/reception/explications_ecarts.dart';

import 'outils/explications_ecarts_fictives.dart';

const ContexteExplications _ctx = (serveur: 'http://srv-fictif:8080/prestige/api/v1', officine: 'OFF-FICTIVE-1');

ExplicationEcart _e(String id, {MotifEcart motif = MotifEcart.erreurVente, String? confondu, String commentaire = ''}) =>
    ExplicationEcart(detailId: id, motif: motif, detailConfonduId: confondu, commentaire: commentaire, auteur: 'Agent Essai', le: DateTime(2026, 12, 22));

void main() {
  late CoffreExplicationsMemoire coffre;
  late DateTime maintenant;
  late List<String> console;
  late DebugPrintCallback avant;

  ExplicationsEcarts service({bool capacite = false, bool horsLigne = false, ExplicationsEcartsApi? api}) =>
      ExplicationsEcarts(
          coffre: coffre, horloge: () => maintenant, capacite: () => capacite, horsLigne: () => horsLigne, appareil: () async => 'empreinte-fictive-1')
        ..api = api == null ? null : () => api;

  setUp(() {
    coffre = CoffreExplicationsMemoire();
    maintenant = DateTime(2026, 12, 22, 10, 0);
    console = [];
    avant = debugPrint;
    debugPrint = (String? m, {int? wrapWidth}) => console.add(m ?? '');
    JournalTerminal.instance = JournalTerminal();
    ControleBlServeur.instance.oublier();
  });
  tearDown(() {
    debugPrint = avant;
    ControleBlServeur.instance.oublier();
  });

  Future<void> rienJournalise() async {
    await JournalTerminal.instance.idle;
    expect(JournalTerminal.instance.ajouts, 0, reason: 'rien dans le journal du terminal');
    for (final l in console) {
      expect(l, isNot(contains('FICTIF-7Q2')));
    }
  }

  group('modèle', () {
    test('motifs : liste fermée, codes, libellés complets et courts', () {
      expect(MotifEcart.values.map((m) => m.code), ['CONFUSION', 'ERREUR_VENTE', 'ERREUR_LIVRAISON', 'CASSE_PERIME', 'AUTRE']);
      expect(MotifEcart.values.map((m) => m.libelle),
          ['Confusion avec un autre produit', 'Erreur à la vente', 'Erreur de livraison / réception', 'Casse ou périmé', 'Autre']);
      expect(MotifEcart.values.map((m) => m.court), ['Confusion', 'Vente', 'Livraison', 'Casse/pér.', 'Autre']);
      expect(MotifEcart.deCode(' casse_perime '), MotifEcart.cassePerime);
      expect(MotifEcart.deCode('INCONNU'), isNull);
    });

    test('commentaire : retours à la ligne et contrôles retirés, espaces réduites, 200 caractères au plus (5.20.0)', () {
      expect(normaliserCommentaireEcart('  carton\n\tabîmé  '), 'carton abîmé');
      expect(normaliserCommentaireEcart('é' * 230).runes.length, 200);
      // 5.20.0 — cas limites : 200 gardés tels quels, 201 tronqués à 200 (comportement d'avant : troncature).
      expect(normaliserCommentaireEcart('a' * 200), 'a' * 200);
      expect(normaliserCommentaireEcart('a' * 201), 'a' * 200);
      expect(normaliserCommentaireEcart(''), '');
    });

    test('lecture tolérante ; confusion seulement avec un produit ; toString sans commentaire', () {
      final e = ExplicationEcart.lire({'detailId': 'd1', 'motif': 'CONFUSION', 'detailConfonduId': 'd2', 'commentaire': commentaireFictifSecret, 'le': '2026-12-22T10:30:00Z'})!;
      expect(e.motif, MotifEcart.confusion);
      expect(e.detailConfonduId, 'd2');
      expect(e.le, DateTime.utc(2026, 12, 22, 10, 30).toLocal());
      expect(ExplicationEcart.lire({'detailId': 'd1', 'motif': 'AUTRE', 'detailConfonduId': 'd2'})!.detailConfonduId, isNull);
      expect(ExplicationEcart.lire({'detailId': 'd1', 'motif': 'XX'}), isNull);
      expect(ExplicationEcart.lire({'motif': 'AUTRE'}), isNull);
      expect(ExplicationEcart.lire('texte'), isNull);
      expect('$e', isNot(contains('FICTIF-7Q2')));
      expect(ExplicationEcart.lire(e.versJson()), e);
    });
  });

  group('terminal (serveur sans la demande 89)', () {
    test('clé = serveur + officine + BL + ligne, sans identifiant lisible ; valeur dans le coffre seulement', () async {
      final s = service();
      final r = await s.enregistrer(_ctx, 'bl1', _e('d1', commentaire: commentaireFictifSecret));
      expect(r.issue, IssueEnregistrement.terminal);
      expect(r.explication!.aEnvoyer, isFalse);
      final cle = cleExplication(_ctx.serveur, _ctx.officine, 'bl1', 'd1');
      expect(coffre.entrees.keys, [cle]);
      expect(cle, startsWith(prefixeExplications));
      for (final x in ['srv-fictif', 'OFF-FICTIVE', 'bl1', 'd1']) {
        expect(cle, isNot(contains(x)));
      }
      expect(cleExplication(_ctx.serveur, _ctx.officine, 'bl1', 'd2'), isNot(cle));
      expect(cleExplication(_ctx.serveur, 'OFF-2', 'bl1', 'd1'), isNot(cle));
      expect(cleExplication('http://autre', _ctx.officine, 'bl1', 'd1'), isNot(cle));
      expect(cleExplication(_ctx.serveur, _ctx.officine, 'bl2', 'd1'), isNot(cle));
      final j = jsonDecode(coffre.entrees[cle]!) as Map;
      expect(j['explication']['commentaire'], commentaireFictifSecret);
      final lues = await s.charger(_ctx, 'bl1');
      expect(lues.keys, ['d1']);
      expect(lues['d1']!.commentaire, commentaireFictifSecret);
      expect(lues['d1']!.auteur, 'Agent Essai');
      expect(lues['d1']!.le, maintenant);
      await rienJournalise();
    });

    test('modifier remplace ; supprimer efface ; autre BL non touché', () async {
      final s = service();
      await s.enregistrer(_ctx, 'bl1', _e('d1'));
      await s.enregistrer(_ctx, 'bl2', _e('d1', motif: MotifEcart.autre));
      await s.enregistrer(_ctx, 'bl1', _e('d1', motif: MotifEcart.confusion, confondu: 'd2'));
      var lues = await s.charger(_ctx, 'bl1');
      expect(lues['d1']!.motif, MotifEcart.confusion);
      expect(lues['d1']!.detailConfonduId, 'd2');
      expect(coffre.entrees, hasLength(2));
      await s.supprimer(_ctx, 'bl1', 'd1', existante: lues['d1']);
      lues = await s.charger(_ctx, 'bl1');
      expect(lues, isEmpty);
      expect((await s.charger(_ctx, 'bl2')).keys, ['d1']);
    });

    test('motif autre que confusion : pas de produit confondu gardé ; commentaire nettoyé', () async {
      final s = service();
      final r = await s.enregistrer(_ctx, 'bl1', _e('d1', motif: MotifEcart.autre, confondu: 'd2', commentaire: 'a\nb ${'x' * 300}'));
      expect(r.explication!.detailConfonduId, isNull);
      expect(r.explication!.commentaire.runes.length, 200);
      expect(r.explication!.commentaire, startsWith('a b x'));
    });

    test('effacée après 60 jours ; gardée avant', () async {
      final s = service();
      await s.enregistrer(_ctx, 'bl1', _e('d1'));
      maintenant = maintenant.add(const Duration(days: 59));
      expect(await s.charger(_ctx, 'bl1'), hasLength(1));
      maintenant = maintenant.add(const Duration(days: 2));
      expect(await s.charger(_ctx, 'bl1'), isEmpty);
      expect(coffre.entrees, isEmpty, reason: 'effacée du coffre, pas seulement masquée');
    });

    test('autre serveur ou autre officine : jamais montrée, effacée à la lecture suivante', () async {
      final s = service();
      await s.enregistrer(_ctx, 'bl1', _e('d1'));
      expect(await s.charger((serveur: 'http://autre-fictif/api/v1', officine: _ctx.officine), 'bl1'), isEmpty);
      expect(coffre.entrees, isEmpty);
      await s.enregistrer(_ctx, 'bl1', _e('d1'));
      expect(await s.charger((serveur: _ctx.serveur, officine: 'OFF-FICTIVE-2'), 'bl1'), isEmpty);
      expect(coffre.entrees, isEmpty);
    });

    test('BL clos : effacées ; changement de serveur : tout effacé', () async {
      final s = service();
      await s.enregistrer(_ctx, 'bl1', _e('d1'));
      await s.enregistrer(_ctx, 'bl1', _e('d2'));
      await s.enregistrer(_ctx, 'bl2', _e('d1'));
      await s.effacerBl(_ctx, 'bl1');
      expect(await s.charger(_ctx, 'bl1'), isEmpty);
      expect(await s.charger(_ctx, 'bl2'), hasLength(1));
      coffre.entrees['autre_cle'] = 'x';
      await s.toutEffacer();
      expect(coffre.entrees.keys, ['autre_cle'], reason: 'seules les entrées des explications sont effacées');
      expect(blClosPourExplications(statutTraitement: 'TERMINE'), isFalse, reason: 'TERMINE = toutes les lignes pointées, encore modifiables');
      expect(blClosPourExplications(statutTraitement: 'CLOTURE'), isTrue);
      expect(blClosPourExplications(statutTraitement: 'EN_COURS', pointageClos: true), isTrue);
    });

    test('coffre en panne (Keystore) : gardées en mémoire pour la session, aucune exception', () async {
      final s = ExplicationsEcarts(coffre: _CoffreEnPanne(), horloge: () => maintenant, capacite: () => false, horsLigne: () => false);
      final r = await s.enregistrer(_ctx, 'bl1', _e('d1'));
      expect(r.issue, IssueEnregistrement.terminal);
      expect(s.coffreEnPanne, isTrue);
      expect(await s.charger(_ctx, 'bl1'), hasLength(1));
    });
  });

  group('serveur avec la demande 89', () {
    late TableExplicationsFictive table;
    late FauxExplicationsApi api;
    setUp(() {
      table = TableExplicationsFictive();
      api = FauxExplicationsApi(table);
    });

    test('écriture et lecture sur le serveur ; rien sur le terminal ; auteur et date du serveur', () async {
      final s = service(capacite: true, api: api);
      final r = await s.enregistrer(_ctx, 'bl1', _e('d1', motif: MotifEcart.confusion, confondu: 'd2', commentaire: commentaireFictifSecret));
      expect(r.issue, IssueEnregistrement.serveur);
      expect(r.explication!.auteur, 'AGENT FICTIF UN');
      expect(coffre.entrees, isEmpty);
      expect(api.appels.single, startsWith('PUT bl1/d1 BLE-'));
      final lues = await s.charger(_ctx, 'bl1');
      expect(lues['d1']!.detailConfonduId, 'd2');
      expect(lues['d1']!.commentaire, commentaireFictifSecret);
      final sup = await s.supprimer(_ctx, 'bl1', 'd1', existante: lues['d1']);
      expect(sup.issue, IssueEnregistrement.serveur);
      expect(table.table['bl1'], isEmpty);
      await rienJournalise();
    });

    test('hors ligne : gardée sur le terminal « à envoyer », puis envoyée avec la MÊME clé ; un nouvel essai ne rejoue rien', () async {
      var horsLigne = true;
      final s = ExplicationsEcarts(coffre: coffre, horloge: () => maintenant, capacite: () => true, horsLigne: () => horsLigne)..api = () => api;
      final r = await s.enregistrer(_ctx, 'bl1', _e('d1', commentaire: commentaireFictifSecret));
      expect(r.issue, IssueEnregistrement.enAttente);
      expect(r.explication!.aEnvoyer, isTrue);
      expect(api.appels, isEmpty);
      final ref = r.explication!.clientRef;
      expect(ref, startsWith('BLE-'));
      expect(coffre.entrees, hasLength(1));
      // Retour en ligne mais réponse perdue (réseau) : l'entrée reste, même clé au prochain essai.
      horsLigne = false;
      api.force = IssueExplication.erreur;
      expect(await s.envoyerEnAttente(_ctx, 'bl1'), 1);
      api.force = null;
      table.ecrire('bl1', 'd1', {'motif': 'ERREUR_VENTE', 'commentaire': commentaireFictifSecret}, ref); // le serveur l'avait reçue
      expect(table.appliquees, 1);
      final lues = await s.charger(_ctx, 'bl1');
      expect(api.appels.where((a) => a.startsWith('PUT')).map((a) => a.split(' ').last).toSet(), {ref}, reason: 'toujours la même clé');
      expect(table.appliquees, 1, reason: 'même X-Client-Ref : rien n\'est rejoué');
      expect(coffre.entrees, isEmpty, reason: 'envoyée : effacée du terminal');
      expect(lues['d1']!.aEnvoyer, isFalse);
      await rienJournalise();
    });

    test('réseau en panne à l\'écriture : en attente, envoyée à l\'ouverture suivante du BL', () async {
      final s = service(capacite: true, api: api);
      api.force = IssueExplication.erreur;
      final r = await s.enregistrer(_ctx, 'bl1', _e('d2'));
      expect(r.issue, IssueEnregistrement.enAttente);
      api.force = null;
      final lues = await s.charger(_ctx, 'bl1');
      expect(lues.keys, ['d2']);
      expect(table.table['bl1']!.keys, ['d2']);
      expect(coffre.entrees, isEmpty);
    });

    test('suppression hors ligne d\'une explication du serveur : envoyée plus tard (DELETE, même clé)', () async {
      var horsLigne = false;
      final s = ExplicationsEcarts(coffre: coffre, horloge: () => maintenant, capacite: () => true, horsLigne: () => horsLigne)..api = () => api;
      await s.enregistrer(_ctx, 'bl1', _e('d1'));
      final lue = (await s.charger(_ctx, 'bl1'))['d1'];
      horsLigne = true;
      final r = await s.supprimer(_ctx, 'bl1', 'd1', existante: lue);
      expect(r.issue, IssueEnregistrement.enAttente);
      expect(await s.charger(_ctx, 'bl1'), isEmpty, reason: 'masquée tout de suite');
      horsLigne = false;
      expect(await s.charger(_ctx, 'bl1'), isEmpty);
      expect(api.appels.last, startsWith('GET'));
      expect(api.appels.where((a) => a.startsWith('DELETE')), hasLength(1));
      expect(table.table['bl1'], isEmpty);
    });

    test('explications gardées sur le terminal avant la demande 89 : envoyées quand le serveur l\'annonce', () async {
      await service().enregistrer(_ctx, 'bl1', _e('d3', motif: MotifEcart.cassePerime));
      final s = service(capacite: true, api: api);
      final lues = await s.charger(_ctx, 'bl1');
      expect(lues['d3']!.motif, MotifEcart.cassePerime);
      expect(table.table['bl1']!.keys, ['d3']);
      expect(coffre.entrees, isEmpty);
    });

    test('BL clos (409) : refus avec message, explications du terminal effacées', () async {
      await service().enregistrer(_ctx, 'bl1', _e('d3'));
      table.clos.add('bl1');
      final s = service(capacite: true, api: api);
      final r = await s.enregistrer(_ctx, 'bl1', _e('d1'));
      expect(r.issue, IssueEnregistrement.refusee);
      expect(r.message, 'Ce BL est clos.');
      expect(coffre.entrees, isEmpty);
    });

    test('route absente (404 / 405 / 501) : terminal, capacité retirée jusqu\'à la prochaine lecture', () async {
      ControleBlServeur.instance.fixer(centralise: false, explications: true);
      api.force = IssueExplication.routeAbsente;
      final s = ExplicationsEcarts(coffre: coffre, horloge: () => maintenant, horsLigne: () => false)..api = () => api;
      final r = await s.enregistrer(_ctx, 'bl1', _e('d1'));
      expect(ControleBlServeur.instance.explicationsEcarts, isFalse);
      expect(r.issue, IssueEnregistrement.terminal);
      expect(coffre.entrees, hasLength(1));
    });

    test('saisie refusée (400) ou droit manquant (403) : rien n\'est gardé, message du serveur', () async {
      final s = service(capacite: true, api: api);
      api.force = IssueExplication.interdit;
      final r = await s.enregistrer(_ctx, 'bl1', _e('d1'));
      expect(r.issue, IssueEnregistrement.refusee);
      expect(r.message, isNotEmpty);
      expect(coffre.entrees, isEmpty);
    });

    test('issues des réponses : 404 JSON du service ≠ 404 de route', () {
      expect(DioExplicationsEcartsApi.issueDe(200, {'success': true}), IssueExplication.ok);
      expect(DioExplicationsEcartsApi.issueDe(200, {'success': false}), IssueExplication.erreur);
      expect(DioExplicationsEcartsApi.issueDe(404, {'success': false, 'msg': 'Ce BL n\'existe pas.'}), IssueExplication.refusee);
      expect(DioExplicationsEcartsApi.issueDe(404, '<html>Not Found</html>'), IssueExplication.routeAbsente);
      expect(DioExplicationsEcartsApi.issueDe(404, {'success': false, 'message': 'route inconnue'}), IssueExplication.routeAbsente);
      expect(DioExplicationsEcartsApi.issueDe(405, null), IssueExplication.routeAbsente);
      expect(DioExplicationsEcartsApi.issueDe(501, null), IssueExplication.routeAbsente);
      expect(DioExplicationsEcartsApi.issueDe(409, {'code': 'BL_CLOS'}), IssueExplication.blClos);
      expect(DioExplicationsEcartsApi.issueDe(403, {'interdit': true}), IssueExplication.interdit);
      expect(DioExplicationsEcartsApi.issueDe(400, {}), IssueExplication.refusee);
      expect(DioExplicationsEcartsApi.issueDe(401, {}), IssueExplication.session);
      expect(DioExplicationsEcartsApi.issueDe(503, {}), IssueExplication.erreur);
      expect(DioExplicationsEcartsApi.chemin('bl 1', 'd/2'), '/reception/bl%201/explications/d%2F2');
    });
  });

  test('capacité lue dans GET v1/reception/parametres (`explicationsEcarts`), oubliée au changement de serveur', () {
    final c = ControleBlServeur();
    expect(c.explicationsEcarts, isFalse);
    c.fixer(centralise: true, explications: true);
    expect(c.explicationsEcarts, isTrue);
    c.explicationsAbsentes();
    expect(c.explicationsEcarts, isFalse);
    c.fixer(centralise: true, explications: true);
    c.oublier();
    expect(c.explicationsEcarts, isFalse);
  });
}

class _CoffreEnPanne implements CoffreExplications {
  @override
  Future<Map<String, String>> toutLire() => Future.error(StateError('Keystore indisponible'));
  @override
  Future<void> ecrire(String cle, String valeur) => Future.error(StateError('Keystore indisponible'));
  @override
  Future<void> effacer(String cle) => Future.error(StateError('Keystore indisponible'));
}
