// UNITAIRES — Prestige Pointage 1.5.0 (et code partagé de Prestige Mobile 5.8.0) : appareil autorisé et demandes RH
// (plan du serveur du 03/12, point 21 ; code lu sur PRES-/plan0312-lot-f-facture-ca-500136) :
//  - état de l'appareil (`appareil` de v1/rh/moi : ACTIF, EN_ATTENTE, REVOQUE, null ; message null quand ACTIF) ;
//    serveur sans l'objet : rien de bloqué ;
//  - en-têtes X-Appareil (≤ 80) et X-Appareil-Nom (ASCII, ≤ 80) sur TOUS les appels v1/rh/moi*, sur la voie de la
//    session de Prestige Mobile comme de Prestige Pointage ; refus du pointage avec `appareil` reconnu ;
//  - demandes : lecture, corps (ni employeId ni id), règles avant l'envoi, refus tels quels, route absente, 401
//    (reconnexion puis même clé), coupure (même clé). Données fictives.
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/prestigepointage/employe/mes_demandes.dart';
import 'package:prestige_vente_app/rh/mobile_api.dart';
import 'package:prestige_vente_app/rh/rh_models.dart';

/// Voie de la session simulée : réponses scriptées, requêtes notées (chemin, clé, en-têtes).
class _Session implements TransportSession {
  final appels = <({String methode, String chemin, String? cle, Map<String, String> entetes, Map<String, dynamic>? corps})>[];
  Map<String, dynamic> appareil = {'enregistre': true, 'statut': 'EN_ATTENTE', 'autorise': false, 'message': 'Votre téléphone attend l\'autorisation de l\'officine.'};
  ReponseHttp? Function(String methode, String chemin)? reponse;

  @override
  Future<ReponseHttp> envoyer(String methode, String chemin, {Map<String, dynamic>? corps, String? clientRef, Map<String, String>? entetes}) async {
    appels.add((methode: methode, chemin: chemin, cle: clientRef, entetes: entetes ?? const {}, corps: corps));
    final r = reponse?.call(methode, chemin);
    if (r != null) return r;
    if (chemin == 'moi') {
      return (
        status: 200,
        body: <String, dynamic>{
          'success': true,
          'utilisateur': {'id': 'U1', 'login': 'awa.fictif', 'nom': 'Awa'},
          'employe': {'id': 'E1', 'matricule': 'E012', 'nom': 'KONE Awa (fictif)'},
          'droits': {'pointage': true, 'photos': false},
          'pointage': {'qr': false, 'gps': false},
          'appareil': appareil,
        }
      );
    }
    if (chemin == 'moi/pointages' && methode == 'POST') {
      return (status: 200, body: <String, dynamic>{'success': false, 'msg': 'Votre téléphone attend l\'autorisation : …', 'appareil': 'EN_ATTENTE'});
    }
    return (status: 200, body: <String, dynamic>{'success': true, 'data': []});
  }
}

class _SansJeton implements TransportMobile {
  @override
  Future<ReponseHttp> envoyer(String methode, String chemin, {Map<String, dynamic>? corps, String? jeton}) async => (status: 404, body: null);
}

MobileApi _api(_Session s, {String? appareil, String nom = 'Téléphone de la caisse'}) =>
    MobileApi(transport: _SansJeton(), coffre: CoffreJetonMemoire(), appareil: () => appareil ?? 'a' * 64, nomAppareil: () => nom, transportSession: s);

void main() {
  group('état de l\'appareil', () {
    test('lecture : ACTIF, EN_ATTENTE, REVOQUE, null ; message null quand ACTIF', () {
      final a = EtatAppareil.lire({'enregistre': true, 'statut': 'ACTIF', 'autorise': true, 'message': null})!;
      expect((a.autorise, a.message), (true, ''));
      final b = EtatAppareil.lire({'enregistre': true, 'statut': 'EN_ATTENTE', 'autorise': false, 'message': 'Attente fictive.'})!;
      expect((b.autorise, b.enAttenteAutorisation, b.message), (false, true, 'Attente fictive.'));
      expect(EtatAppareil.lire({'enregistre': true, 'statut': 'REVOQUE', 'autorise': false})!.retire, isTrue);
      final c = EtatAppareil.lire({'enregistre': false, 'statut': null, 'autorise': false, 'message': 'Appareil non enregistré.'})!;
      expect((c.statut, c.autorise), ('', false));
      expect(EtatAppareil.lire(null), isNull);
    });

    test('session : bloquée seulement si le serveur dit l\'appareil non autorisé ; serveur ancien : comme avant', () {
      Map<String, dynamic> moi([Map<String, dynamic>? a]) => {
            'utilisateur': {'id': 'U1', 'login': 'awa.fictif'},
            'employe': {'id': 'E1'},
            'droits': {'pointage': true},
            if (a != null) 'appareil': a,
          };
      expect(SessionMobile.fromJson(moi(), jeton: '').appareilBloque, isFalse);
      expect(SessionMobile.fromJson(moi({'statut': 'ACTIF', 'autorise': true}), jeton: '').appareilBloque, isFalse);
      final s = SessionMobile.fromJson(moi({'statut': 'EN_ATTENTE', 'autorise': false, 'message': 'm'}), jeton: 'J');
      expect(s.appareilBloque, isTrue);
      expect(SessionMobile.fromJson(s.toJson()).appareil!.statut, 'EN_ATTENTE', reason: 'gardé avec le jeton');
    });
  });

  group('en-têtes de l\'appareil', () {
    test('nom en ASCII (le serveur lit l\'en-tête tel quel), 80 caractères au plus', () {
      expect(nomAsciiAppareil('Téléphone de la caisse « 2 »'), 'Telephone de la caisse 2');
      expect(nomAsciiAppareil('Œuvre Ça   va'), 'OEuvre Ca va');
      final e = _api(_Session(), appareil: 'x' * 100, nom: 'é' * 100).entetesAppareil();
      expect(e[enteteAppareil]!.length, 80);
      expect(e[enteteNomAppareil], 'e' * 80);
      expect(_api(_Session(), appareil: '', nom: '').entetesAppareil(), isEmpty, reason: 'aucun en-tête vide');
    });

    test('envoyés sur TOUS les appels v1/rh/moi* (moi, pointages, demandes)', () async {
      final s = _Session();
      final api = _api(s);
      expect(await api.sonderSession(), isTrue);
      await api.moi();
      await api.mesPointages();
      await api.pointer(sens: SensPointage.entree, clientRef: 'PT-1');
      await api.envoyerSession('GET', 'moi/demandes');
      expect([for (final a in s.appels) a.chemin], ['moi', 'moi', 'moi/pointages', 'moi/pointages', 'moi/demandes']);
      for (final a in s.appels) {
        expect(a.entetes, {enteteAppareil: 'a' * 64, enteteNomAppareil: 'Telephone de la caisse'});
      }
      expect(api.session!.appareilBloque, isTrue);
    });

    test('refus du pointage pour l\'appareil : message tel quel, statut reconnu (null compris)', () async {
      final s = _Session();
      final api = _api(s);
      await api.sonderSession();
      final r = await api.pointer(sens: SensPointage.entree, clientRef: 'PT-1');
      expect((r.ok, r.refus, r.refusAppareil), (false, 'Votre téléphone attend l\'autorisation : …', 'EN_ATTENTE'));
      s.reponse = (m, c) => m == 'POST' ? (status: 200, body: <String, dynamic>{'success': false, 'msg': 'Appareil non enregistré.', 'appareil': null}) : null;
      expect((await api.pointer(clientRef: 'PT-2')).refusAppareil, '');
      s.reponse = (m, c) => m == 'POST' ? (status: 200, body: <String, dynamic>{'success': false, 'msg': 'QR expiré.'}) : null;
      expect((await api.pointer(clientRef: 'PT-3')).refusAppareil, isNull, reason: 'autre refus : comme avant');
    });
  });

  group('mes demandes', () {
    DemandeRh d(Map<String, dynamic> j) => DemandeRh.fromJson(j);

    test('lecture : libellés, dates, résultat, décision', () {
      final a = d({'id': 'A1', 'type': 'PERMISSION', 'debut': '2026-12-10', 'fin': '2026-12-10', 'demiJournee': 'APRES_MIDI', 'statut': 'DEMANDE', 'resultat': 'En attente'});
      expect((libelleType(a.type), a.texteDates, libelleDemiJournee(a.demiJournee), a.enAttente), ('Permission', 'le 10/12/2026', 'Après-midi', true));
      final b = d({'id': 'A2', 'type': 'CONGE', 'debut': '2026-11-02', 'fin': '2026-11-06', 'statut': 'VALIDE', 'decidePar': 'Jean TRAORE (fictif)', 'decideLe': '2026-10-21 11:02'});
      expect((b.texteDates, b.texteResultat, b.validee), ('du 02/11/2026 au 06/11/2026', 'Validée', true));
      expect(d({'id': 'A3', 'statut': 'REFUSE'}).texteResultat, 'Refusée');
      expect(libellesTypesDemande.values, ['Congé', 'Permission', 'Repos', 'Maladie', 'Autre']);
    });

    test('nouvelle demande : règles avant l\'envoi, corps sans employeId ni id, demi-journée sur un seul jour', () {
      final j = DateTime(2026, 12, 10);
      expect(NouvelleDemande(type: '', debut: j, fin: j).erreur, 'Choisissez le type de la demande.');
      expect(NouvelleDemande(type: 'CONGE', debut: j, fin: DateTime(2026, 12, 9)).erreur, 'La date de fin est avant la date de début.');
      expect(NouvelleDemande(type: 'CONGE', debut: j, fin: DateTime(2026, 12, 11), demiJournee: 'MATIN').erreur, isNotNull);
      expect(NouvelleDemande(type: 'AUTRE', debut: j, fin: j, motif: 'x' * 251).erreur, 'Le motif ne doit pas dépasser 250 caractères.');
      final n = NouvelleDemande(type: 'PERMISSION', debut: j, fin: j, demiJournee: 'APRES_MIDI', motif: ' Rendez-vous fictif ');
      expect(n.erreur, isNull);
      expect(n.toJson(), {'type': 'PERMISSION', 'debut': '2026-12-10', 'fin': '2026-12-10', 'demiJournee': 'APRES_MIDI', 'motif': 'Rendez-vous fictif'});
      expect(NouvelleDemande(type: 'CONGE', debut: j, fin: DateTime(2026, 12, 12)).toJson(), {'type': 'CONGE', 'debut': '2026-12-10', 'fin': '2026-12-12'});
    });

    MesDemandesApi client(List<ReponseHttp Function()> reponses, List<({String m, String c, String? cle})> appels, {bool reouvre = true, List<int>? reouvertures}) {
      var i = 0;
      return MesDemandesApi(
        envoyer: (m, c, {corps, clientRef}) async {
          appels.add((m: m, c: c, cle: clientRef));
          return reponses[i++ % reponses.length]();
        },
        horsReseau: (e) async => 'Hors du réseau (fictif).',
        reouvrir: () async {
          reouvertures?.add(1);
          return reouvre;
        },
        surLecture: (_) {},
      );
    }

    test('lecture : listes, route absente, refus tel quel', () async {
      final appels = <({String m, String c, String? cle})>[];
      final ok = await client([
        () => (
              status: 200,
              body: <String, dynamic>{
                'success': true,
                'enCours': [
                  {'id': 'A1', 'type': 'PERMISSION', 'debut': '2026-12-10', 'fin': '2026-12-10', 'statut': 'DEMANDE'}
                ],
                'traitees': [
                  {'id': 'A2', 'type': 'CONGE', 'debut': '2026-11-02', 'fin': '2026-11-06', 'statut': 'VALIDE'},
                  {'type': 'sans identifiant'},
                ],
                'types': ['CONGE', 'PERMISSION', 'REPOS', 'MALADIE', 'AUTRE'],
              }
            )
      ], appels)
          .lire();
      expect((ok.enCours.length, ok.traitees.length, ok.types.length), (1, 1, 5));
      expect(appels.single, (m: 'GET', c: 'moi/demandes', cle: null));
      expect((await client([() => (status: 404, body: null)], []).lire()).message,
          'Les demandes RH ne sont pas encore activées sur le serveur de l\'officine (mise à jour du serveur nécessaire).', reason: '1.5.1');
      final refus = await client([
        () => (status: 200, body: <String, dynamic>{'success': false, 'msg': 'Votre compte n\'est rattaché à aucun employé actif : voyez le responsable RH.'})
      ], []).lire();
      expect(refus.message, 'Votre compte n\'est rattaché à aucun employé actif : voyez le responsable RH.');
    });

    test('envoi : X-Client-Ref ; 401 → reconnexion puis MÊME clé ; refus tel quel ; coupure signalée', () async {
      final appels = <({String m, String c, String? cle})>[];
      final reouvertures = <int>[];
      final n = NouvelleDemande(type: 'REPOS', debut: DateTime(2026, 12, 20), fin: DateTime(2026, 12, 20));
      final r = await client([
        () => (status: 401, body: null),
        () => (status: 200, body: <String, dynamic>{'success': true, 'id': 'A9', 'message': 'Demande enregistrée : elle attend d\'être validée.'}),
      ], appels, reouvertures: reouvertures)
          .demander(n, 'DM-1');
      expect((r.ok, r.message), (true, 'Demande enregistrée : elle attend d\'être validée.'));
      expect([for (final a in appels) a.cle], ['DM-1', 'DM-1']);
      expect(reouvertures, hasLength(1));
      final non = await client([
        () => (status: 200, body: <String, dynamic>{'success': false, 'message': 'Chevauche une absence déjà saisie : CONGE du 20/12/2026 au 22/12/2026.'})
      ], []).demander(n, 'DM-2');
      expect(non.message, 'Chevauche une absence déjà saisie : CONGE du 20/12/2026 au 22/12/2026.');
      final coupe = await MesDemandesApi(
        envoyer: (m, c, {corps, clientRef}) async => throw const MobileHorsLigne(),
        horsReseau: (e) async => 'Hors du réseau (fictif).',
        reouvrir: () async => false,
        surLecture: (_) {},
      ).demander(n, 'DM-3');
      expect((coupe.ok, coupe.horsReseau), (false, true));
      expect(coupe.message, startsWith('Hors du réseau (fictif). La demande n\'est peut-être pas partie'));
      final invalide = await client([() => (status: 500, body: null)], appels).demander(NouvelleDemande(type: 'X', debut: DateTime(2026), fin: DateTime(2026)), 'DM-4');
      expect(invalide.message, 'Choisissez le type de la demande.', reason: 'rien envoyé');
    });

    test('retrait : DELETE moi/demandes/{id}, refus tel quel', () async {
      final appels = <({String m, String c, String? cle})>[];
      final r = await client([() => (status: 200, body: <String, dynamic>{'success': true, 'message': 'Demande retirée.'})], appels).retirer('A 1');
      expect((r.ok, r.message), (true, 'Demande retirée.'));
      expect(appels.single.c, 'moi/demandes/A%201');
      final non = await client([
        () => (status: 200, body: <String, dynamic>{'success': false, 'msg': 'Seule une de vos demandes non encore décidée peut être retirée.'})
      ], []).retirer('A2');
      expect(non.message, 'Seule une de vos demandes non encore décidée peut être retirée.');
    });
  });
}
