// Explications des écarts du pointage BL fictives, CONTRAT DÉFINITIF de la demande 89 (serveur du 23/12, recette
// 1410420ca : ReceptionMobileRessource / ReceptionMobileService / ExplicationEcart / ExplicationsBl), pour les tests de
// la 5.23.0 :
//  - GET v1/reception/{blId}/explications → 200 {success, data:[…]} ; 404 BL_INCONNU ; lecture avec la seule session ;
//  - PUT …/{detailId} + X-Client-Ref, corps {motif, detailConfonduId?, commentaire?, appareil?} → 200 {success, blId,
//    data:{detailId, motif, detailConfonduId|null, commentaire, auteur, le}} ; auteur = utilisateur de la session, le =
//    heure du serveur « 2026-12-22T21:05:09 » (sans zone) ; auteur / le envoyés : ignorés ;
//  - DELETE …/{detailId}?appareil=… + X-Client-Ref, sans corps → 200 {success, blId, detailId}, aussi sans explication ;
//  - refus {success:false, code, msg} : 401 SESSION (sans msg), 403 {interdit:true, msg} (droit P_BL_MODIFIER_POINTAGE),
//    404 BL_INCONNU / LIGNE_INCONNUE, 400 MOTIF / LIGNE_CONFONDUE / COMMENTAIRE / JSON / CLIENT_REF (clé > 64),
//    409 BL_OCCUPE (champs de la demande 88), 409 CLIENT_REF (clé déjà prise : autre BL, autre ligne, autre opération),
//    500 ECHEC (rien enregistré) ;
//  - commentaire : contrôles et retours à la ligne → espace, espaces réduites, émojis retirés ; 200 points de code au
//    plus APRÈS nettoyage (au-delà : 400, rien tronqué) ; seulement des émojis : 400 ; "" s'il est vide ;
//  - même clé, même ligne, même opération : première réponse rendue à l'identique, rien rejoué ; un refus ne
//    consomme pas la clé.
// Données fictives uniquement (BL, lignes, utilisateurs, appareils).
import 'dart:convert';

import 'package:prestige_vente_app/reception/explications_ecarts.dart';

import 'faux_serveur_prestige.dart';

class ServeurExplicationsV2 {
  ServeurExplicationsV2({this.auteur = 'AGENT FICTIF UN'});

  /// Prénom et nom de l'utilisateur de la session (auteur des écritures).
  String auteur;

  /// Heure du serveur (format DATE_FORMAT '%Y-%m-%dT%H:%i:%s', sans zone).
  String le = '2026-12-22T21:05:09';

  /// BL → lignes connues.
  final Map<String, Set<String>> bls = {
    'bl1': {'d1', 'd2', 'd3'},
  };

  /// Ligne → explication enregistrée (forme mobile du contrat).
  final Map<String, Map<String, dynamic>> table = {};

  /// Pilotage : session absente, droit manquant, BL tenu ailleurs, échec du serveur.
  bool sansSession = false;
  bool sansDroit = false;
  final Set<String> occupes = {};
  int echecs = 0;

  /// Clés déjà consommées : clé → (opération, BL, ligne, réponse).
  final Map<String, ({String op, String bl, String ligne, Map<String, dynamic> reponse})> cles = {};

  /// Écritures réellement appliquées, requêtes reçues (méthode chemin clé), appareils reçus.
  int appliquees = 0;
  final List<String> recues = [];
  final List<String?> appareils = [];

  static const Map<String, String> _motifs = {
    'CONFUSION': 'Confusion avec un autre produit',
    'ERREUR_VENTE': 'Erreur à la vente',
    'ERREUR_LIVRAISON': 'Erreur de livraison / réception',
    'CASSE_PERIME': 'Casse ou périmé',
    'AUTRE': 'Autre',
  };

  static (int, Map<String, dynamic>) _statut(int s, String code, String msg) => (s, {'success': false, 'code': code, 'msg': msg});

  /// Nettoyage de CommentairesInventaire.nettoyer (Java) : liants invisibles retirés, hors BMP (émojis) → espace,
  /// contrôles → espace, espaces réduites ; null si vide.
  static String? nettoyer(String? t) {
    if (t == null) return null;
    final s = t
        .replaceAll(RegExp('[\u200B-\u200F\u2060-\u2064\uFEFF\uFE00-\uFE0F\u20E3]'), '')
        .replaceAll(RegExp(r'[\u{10000}-\u{10FFFF}]', unicode: true), ' ')
        .replaceAll(RegExp('[\\x00-\\x1F\\x7F\u2028\u2029]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return s.isEmpty ? null : s;
  }

  (int, Map<String, dynamic>)? _refusCommun(String bl, String ligne, String ref) {
    if (sansSession) return (401, {'success': false, 'code': 'SESSION'});
    if (sansDroit) return (403, {'success': false, 'interdit': true, 'msg': 'Vous n\'avez pas le droit de modifier le pointage des BL.'});
    if (ref.trim().length > 64) return _statut(400, 'CLIENT_REF', 'Clé client trop longue.');
    return null;
  }

  (int, Map<String, dynamic>)? _ligne(String bl, String ligne) {
    final l = bls[bl];
    if (l == null) return _statut(404, 'BL_INCONNU', 'Ce BL n\'existe pas.');
    if (!l.contains(ligne)) return _statut(404, 'LIGNE_INCONNUE', 'Cette ligne de BL n\'existe pas.');
    return null;
  }

  /// Opération faite une fois par clé (MobileClientRefService.uneFois + repondreUneFois).
  (int, Map<String, dynamic>) _uneFois(String ref, String op, String bl, String ligne, (int, Map<String, dynamic>) Function() f) {
    final k = ref.trim();
    if (k.isNotEmpty && cles.containsKey(k)) {
      final d = cles[k]!;
      if (d.op != op) return _statut(409, 'CLIENT_REF', 'Clé client déjà utilisée pour une autre opération ($op).');
      if (d.bl != bl || d.ligne != ligne) return _statut(409, 'CLIENT_REF', 'Clé client déjà utilisée pour une autre ligne.');
      return (200, d.reponse);
    }
    if (echecs > 0) {
      echecs--;
      return _statut(500, 'ECHEC', 'L\'explication n\'a pas été enregistrée. Réessayez.');
    }
    final r = f();
    if (r.$1 == 200 && k.isNotEmpty) cles[k] = (op: op, bl: bl, ligne: ligne, reponse: r.$2);
    return r;
  }

  (int, Map<String, dynamic>) lire(String bl) {
    if (sansSession) return (401, {'success': false, 'code': 'SESSION'});
    if (!bls.containsKey(bl)) return _statut(404, 'BL_INCONNU', 'Ce BL n\'existe pas.');
    final lignes = bls[bl]!.toList()..sort();
    return (200, {'success': true, 'data': [for (final l in lignes) if (table[l] != null) table[l]]});
  }

  (int, Map<String, dynamic>) ecrire(String bl, String ligne, String corpsBrut, String ref) {
    final c = _refusCommun(bl, ligne, ref);
    if (c != null) return c;
    Map<String, dynamic> corps;
    try {
      final d = corpsBrut.trim().isEmpty ? <String, dynamic>{} : jsonDecode(corpsBrut);
      if (d is! Map) return _statut(400, 'JSON', 'Demande illisible.');
      corps = Map<String, dynamic>.from(d);
    } catch (_) {
      return _statut(400, 'JSON', 'Demande illisible.');
    }
    return _uneFois(ref, 'EXPLICATION_ECART', bl, ligne, () {
      final absente = _ligne(bl, ligne);
      if (absente != null) return absente;
      final m = corps['motif'];
      if (m is! String || !_motifs.containsKey(m)) return _statut(400, 'MOTIF', 'Motif de l\'écart inconnu.');
      String? confondu;
      if (m == 'CONFUSION') {
        final d = corps['detailConfonduId'];
        if (d != null && d is! String) return _statut(400, 'LIGNE_CONFONDUE', 'Le produit confondu doit être une autre ligne de ce BL.');
        confondu = d is String && d.trim().isNotEmpty ? d.trim() : null;
        if (confondu != null && (confondu == ligne || !bls[bl]!.contains(confondu))) {
          return _statut(400, 'LIGNE_CONFONDUE', 'Le produit confondu doit être une autre ligne de ce BL.');
        }
      }
      final cm = corps['commentaire'];
      if (cm != null && cm is! String) return _statut(400, 'COMMENTAIRE', 'Commentaire invalide.');
      final brut = cm as String?;
      final texte = nettoyer(brut);
      if (brut != null && texte == null && brut.replaceAll(RegExp(r'[\x00-\x1F\x7F\u2028\u2029\s]'), '').isNotEmpty) {
        return _statut(400, 'COMMENTAIRE', 'Les émojis et symboles spéciaux ne sont pas acceptés dans le commentaire.');
      }
      if (texte != null && texte.runes.length > 200) return _statut(400, 'COMMENTAIRE', 'Commentaire trop long : 200 caractères au plus.');
      appareils.add(corps['appareil'] as String?);
      if (occupes.contains(bl)) return _occupe();
      appliquees++;
      final e = {'detailId': ligne, 'motif': m, 'detailConfonduId': confondu, 'commentaire': texte ?? '', 'auteur': auteur, 'le': le};
      table[ligne] = e;
      return (200, {'success': true, 'blId': bl, 'data': e});
    });
  }

  (int, Map<String, dynamic>) supprimer(String bl, String ligne, String? appareil, String ref) {
    final c = _refusCommun(bl, ligne, ref);
    if (c != null) return c;
    return _uneFois(ref, 'EXPLICATION_EFFACE', bl, ligne, () {
      final absente = _ligne(bl, ligne);
      if (absente != null) return absente;
      appareils.add(appareil);
      if (occupes.contains(bl)) return _occupe();
      appliquees++;
      table.remove(ligne);
      return (200, {'success': true, 'blId': bl, 'detailId': ligne});
    });
  }

  static (int, Map<String, dynamic>) _occupe() => (409, {
        'success': false,
        'code': 'BL_OCCUPE',
        'msg': 'BL ouvert par AGENT FICTIF DEUX sur TERMINAL FICTIF 2 depuis 10:00.',
        'utilisateurId': 'U-FICT-2',
        'utilisateur': 'AGENT FICTIF DEUX',
        'appareil': 'empreinte-fictive-2',
        'nomAppareil': 'TERMINAL FICTIF 2',
        'depuis': '2026-12-22T10:00:00',
      });

  /// Routes du faux serveur HTTP pour les BL connus (paramètres annoncés par [parametres] : null = route inchangée).
  void installer(FauxServeurPrestige srv, {Map<String, dynamic>? parametres}) {
    if (parametres != null) srv.routes['GET /reception/parametres'] = (_) => ReponseLocale(parametres);
    for (final bl in [...bls.keys, 'bl9']) {
      srv.routes['GET /reception/$bl/explications'] = (r) {
        recues.add('GET $bl');
        final (s, c) = lire(bl);
        return ReponseLocale(c, statut: s);
      };
      for (final d in [...(bls[bl] ?? const <String>{}), 'dX']) {
        for (final m in ['PUT', 'DELETE']) {
          srv.routes['$m /reception/$bl/explications/$d'] = (r) {
            recues.add('$m $bl/$d ${r.clientRef}');
            if (m == 'DELETE' && r.corps.isNotEmpty) {
              return const ReponseLocale({'success': false, 'msg': 'DELETE avec corps refusé.'}, statut: 400);
            }
            final (s, c) = m == 'PUT' ? ecrire(bl, d, r.corps, r.clientRef) : supprimer(bl, d, r.query['appareil'], r.clientRef);
            return ReponseLocale(c, statut: s);
          };
        }
      }
    }
  }
}

/// Client en mémoire sur le faux serveur du contrat : mêmes statuts et corps que le HTTP, lus par DioExplicationsEcartsApi.
class ClientExplicationsV2 implements ExplicationsEcartsApi {
  ClientExplicationsV2(this.srv);
  final ServeurExplicationsV2 srv;
  final List<String> appels = [];
  bool reseauCoupe = false;

  ReponseExplications _rep((int, Map<String, dynamic>) r) {
    final issue = DioExplicationsEcartsApi.issueDe(r.$1, r.$2);
    final d = r.$2['data'];
    final liste = issue != IssueExplication.ok
        ? const <ExplicationEcart>[]
        : d is List
            ? d.map((o) => ExplicationEcart.lire(o, serveur: true)).whereType<ExplicationEcart>().toList()
            : [if (ExplicationEcart.lire(d, serveur: true) case final e?) e];
    final msg = r.$2['msg'] as String?;
    return (issue: issue, explications: liste, message: msg ?? (issue == IssueExplication.blOccupe ? messageBlOccupe(r.$2) : null));
  }

  static const _coupe = (issue: IssueExplication.erreur, explications: <ExplicationEcart>[], message: null);

  @override
  Future<ReponseExplications> lire(String blId) async {
    appels.add('GET $blId');
    return reseauCoupe ? _coupe : _rep(srv.lire(blId));
  }

  @override
  Future<ReponseExplications> ecrire(String blId, ExplicationEcart e, {required String clientRef, String? appareil}) async {
    appels.add('PUT $blId/${e.detailId} $clientRef');
    if (reseauCoupe) return _coupe;
    final corps = jsonEncode({
      'motif': e.motif.code,
      if (e.detailConfonduId != null) 'detailConfonduId': e.detailConfonduId,
      'commentaire': e.commentaire,
      if (appareil != null) 'appareil': appareil,
    });
    return _rep(srv.ecrire(blId, e.detailId, corps, clientRef));
  }

  @override
  Future<ReponseExplications> supprimer(String blId, String detailId, {required String clientRef, String? appareil}) async {
    appels.add('DELETE $blId/$detailId $clientRef');
    return reseauCoupe ? _coupe : _rep(srv.supprimer(blId, detailId, appareil, clientRef));
  }
}

