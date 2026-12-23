// Faux serveur de la MESSAGERIE ENTRE COLLÈGUES (v1/messages-internes), greffé sur le faux serveur Prestige (sessions
// JSESSIONID, filtre 401, 409 « session changée »). Il reproduit fidèlement le code serveur lu le 21/12/2026 (branche
// recette, fusion 14295e191) :
//  - MessagesInternesRessource.java : session absente = 200 {success:false, deconnecte:true, message} ; `de` d'un autre
//    sans voitTout = {success:false, interdit:true, message} ; fil sans `avec` = « Choisissez un collègue. » ; corps
//    illisible = « Demande illisible. » ; `lus` avec plus de 500 ids = « Demande illisible. » ;
//  - MessageInterneService.java : destinataires (50 groupes « Groupe … », 100 collègues actifs sans soi ni « 00 »),
//    envoi (texte refusé, clé « u: » / « g: », groupe supprimé, membres actifs sans l'expéditeur, sans doublon),
//    conversations (500 au plus, du plus récent), fil (500 derniers, du plus ancien au plus récent, dates à la seconde),
//    lus (seulement les ids donnés, `nonLus` rendu), a-signaler (marque `signale_le` : vole le toast du poste) ;
//  - MessagesInternes.java : texte (CRLF → LF, trim de Java), 1 000 points de code, durée 0 à 600 (45 sinon).
// Évolutions du lot serveur S1 (cahier § 6), actives seulement avec [version] ≥ 1 : `version` dans le profil, fil
// `limite` / `avant`, anti-doublon X-Client-Ref sur `envoyer`, `a-signaler?canal=mobile` (signale_mobile_le), `non-lus`.
// Données FICTIVES uniquement (noms inventés).
import 'dart:async';

import 'faux_serveur_prestige.dart';

class UtilisateurFictif {
  final String id;
  final String nom;
  final String login;
  bool actif;
  UtilisateurFictif(this.id, this.nom, this.login, {this.actif = true});
}

class GroupeFictif {
  final String id;
  String nom;
  final List<String> membres;
  final String creePar;
  GroupeFictif(this.id, this.nom, this.membres, this.creePar);
}

class MessageFictif {
  final String id;
  final String expediteur;
  final String? groupeId;
  final String? groupeNom;
  final String texte;
  final DateTime creeLe;
  MessageFictif(this.id, this.expediteur, this.groupeId, this.groupeNom, this.texte, this.creeLe);
}

class DestFictif {
  final String messageId;
  final String destinataire;
  DateTime? signaleLe;
  DateTime? signaleMobileLe;
  DateTime? luLe;
  DestFictif(this.messageId, this.destinataire);
}

class FauxServeurMessagerie {
  final FauxServeurPrestige serveur;

  /// Compte de l'application (caisse.demo) : identifiant « U-caisse.demo » (DonneesFictives.utilisateur).
  static const moi = 'U-${DonneesFictives.login}';
  static const admin = 'U-${DonneesFictives.admin}';

  final Map<String, UtilisateurFictif> utilisateurs = {};
  final Map<String, GroupeFictif> groupes = {};
  final List<MessageFictif> messages = [];
  final List<DestFictif> dest = [];

  /// Durée des toasts (KEY_NOTIFICATION_DUREE_TOAST) telle qu'en base (texte) ; null = paramètre absent.
  String? dureeBrute = '45';

  /// Évolutions du lot S1 (0 = serveur actuel).
  int version = 0;

  /// 5.22.0 : demande 87 du serveur (contrat du 22/12/2026, MessageInterneService) : `extrait` dans `conversations`
  /// (80 premiers points de code du dernier message, envoyé ou reçu, « … » si plus long, retours à la ligne gardés ;
  /// toujours présent) et `destinataires` (membres actifs sans soi) sur les groupes de `destinataires`. Sans capacité
  /// annoncée : faux = serveur d'avant (champs absents).
  bool demande87 = false;

  /// MessagesInternes.extraitConversation.
  static String extraitConversation(String? texte) {
    if (texte == null) return '';
    final r = texte.runes.toList();
    if (r.length <= 80) return texte;
    return '${String.fromCharCodes(r.take(80))}…';
  }

  /// Serveur sans messagerie : 404 de Payara sur toutes les routes.
  bool absente = false;

  /// Session sans utilisateur (le filtre laisse passer, la ressource répond `deconnecte:true`) : toutes les sessions.
  bool deconnecte = false;

  /// Sessions (JSESSIONID) sans utilisateur : `deconnecte:true` pour elles seulement (une nouvelle connexion répond).
  final Set<String> sessionsDeconnectees = {};

  /// Coupure de la route `envoyer` seulement (réponse jamais rendue : socket fermé avant la réponse).
  bool envoiCoupe = false;

  /// Heure du serveur (pilotable).
  DateTime Function() maintenant = DateTime.now;

  /// Anti-doublon (version ≥ 1) : clé → réponse.
  final Map<String, Map<String, dynamic>> clientRefs = {};

  /// Requêtes reçues par la messagerie (« MÉTHODE route »).
  final List<String> appels = [];

  int _seq = 0;

  FauxServeurMessagerie(this.serveur) {
    utilisateurs[moi] = UtilisateurFictif(moi, 'Awa Test', DonneesFictives.login);
    utilisateurs[admin] = UtilisateurFictif(admin, 'Admin Démo', DonneesFictives.admin);
    _brancher();
  }

  /// Ajoute un collègue fictif.
  UtilisateurFictif collegue(String id, String nom, {bool actif = true}) =>
      utilisateurs[id] = UtilisateurFictif(id, nom, nom.toLowerCase().replaceAll(' ', '.'), actif: actif);

  GroupeFictif groupe(String id, String nom, List<String> membres, {String creePar = moi}) => groupes[id] = GroupeFictif(id, nom, membres, creePar);

  /// Message déposé directement (comme écrit depuis le web), à [quand] si donné.
  String deposer(String expediteur, String cle, String texte, {DateTime? quand}) {
    final r = envoyer(expediteur, cle, texte, quand: quand);
    if (r['success'] != true) throw StateError('dépôt refusé : ${r['message']}');
    return r['id'] as String;
  }

  int nonLusDe(String u) => dest.where((d) => d.destinataire == u && d.luLe == null).length;

  // ---------------------------------------------------------------------------
  // Règles (MessagesInternes.java)
  // ---------------------------------------------------------------------------

  static String trimJava(String s) {
    var a = 0, b = s.length;
    while (a < b && s.codeUnitAt(a) <= 0x20) {
      a++;
    }
    while (b > a && s.codeUnitAt(b - 1) <= 0x20) {
      b--;
    }
    return s.substring(a, b);
  }

  static String? texte(String? brut) {
    if (brut == null) return null;
    final t = trimJava(brut.replaceAll('\r\n', '\n'));
    return t.isEmpty ? null : t;
  }

  static String? refusTexte(String? brut) {
    final t = texte(brut);
    if (t == null) return 'Le message est vide : rien n\'est envoyé.';
    if (t.runes.length > 1000) return 'Le message dépasse 1000 caractères : rien n\'est envoyé.';
    return null;
  }

  int get duree {
    final b = dureeBrute?.trim();
    if (b == null || !RegExp(r'^\d{1,4}$').hasMatch(b)) return 45;
    final n = int.parse(b);
    return n >= 0 && n <= 600 ? n : 45;
  }

  static List<String>? clef(String? brut) {
    if (brut == null || brut.length < 3 || brut[1] != ':') return null;
    final t = brut[0];
    final id = trimJava(brut.substring(2));
    if ((t != 'u' && t != 'g') || id.isEmpty || id.length > 40) return null;
    return [t, id];
  }

  static String date(DateTime? d) {
    if (d == null) return '';
    String p(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${p(d.month)}-${p(d.day)} ${p(d.hour)}:${p(d.minute)}:${p(d.second)}';
  }

  String nomDe(String id) => utilisateurs[id]?.nom ?? '';

  static Map<String, dynamic> echec(String m) => {'success': false, 'message': m};

  // ---------------------------------------------------------------------------
  // Service (MessageInterneService.java)
  // ---------------------------------------------------------------------------

  Map<String, dynamic> envoyer(String moi, String? cle, String? brut, {DateTime? quand}) {
    final refus = refusTexte(brut);
    if (refus != null) return echec(refus);
    final c = clef(cle);
    if (c == null) return echec('Choisissez un destinataire dans la liste.');
    final actifs = <String>{};
    final membres = <String>[];
    String? gid, gnom;
    if (c[0] == 'g') {
      final g = groupes[c[1]];
      if (g == null) return echec('Ce groupe n\'existe plus.');
      gid = g.id;
      gnom = g.nom;
      for (final m in [...g.membres]..sort()) {
        membres.add(m);
        if (utilisateurs[m]?.actif == true) actifs.add(m);
      }
    } else {
      membres.add(c[1]);
      if (utilisateurs[c[1]]?.actif == true && c[1] != '00') actifs.add(c[1]);
    }
    final vus = <String>{};
    for (final m in membres) {
      if (m != moi && actifs.contains(m)) vus.add(m);
    }
    if (vus.isEmpty) {
      return echec(gid != null ? 'Ce groupe n\'a aucun autre membre actif : rien n\'est envoyé.' : 'Ce destinataire n\'est pas un collègue actif : rien n\'est envoyé.');
    }
    final id = 'M${(++_seq).toString().padLeft(6, '0')}';
    messages.add(MessageFictif(id, moi, gid, gnom, texte(brut)!, quand ?? maintenant()));
    for (final d in vus) {
      dest.add(DestFictif(id, d));
    }
    return {'success': true, 'id': id, 'destinataires': vus.length, 'groupe': gnom ?? ''};
  }

  MessageFictif _message(String id) => messages.firstWhere((m) => m.id == id);

  Map<String, dynamic> conversations(String de) {
    final lignes = <({String autre, DateTime cree, int nonLu})>[];
    for (final d in dest) {
      final m = _message(d.messageId);
      if (m.expediteur == de) lignes.add((autre: d.destinataire, cree: m.creeLe, nonLu: 0));
      if (d.destinataire == de) lignes.add((autre: m.expediteur, cree: m.creeLe, nonLu: d.luLe == null ? 1 : 0));
    }
    final parAutre = <String, ({DateTime dernier, int total, int nonLus})>{};
    // Demande 87 : dernier message de chaque conversation, celui que `fil` rend en dernier (date puis identifiant).
    final derniers = <String, MessageFictif>{};
    for (final d in dest) {
      final m = _message(d.messageId);
      final autre = m.expediteur == de ? d.destinataire : (d.destinataire == de ? m.expediteur : null);
      if (autre == null) continue;
      final p = derniers[autre];
      if (p == null || m.creeLe.isAfter(p.creeLe) || (m.creeLe == p.creeLe && m.id.compareTo(p.id) > 0)) derniers[autre] = m;
    }
    for (final l in lignes) {
      final p = parAutre[l.autre];
      parAutre[l.autre] = p == null
          ? (dernier: l.cree, total: 1, nonLus: l.nonLu)
          : (dernier: l.cree.isAfter(p.dernier) ? l.cree : p.dernier, total: p.total + 1, nonLus: p.nonLus + l.nonLu);
    }
    final tri = parAutre.entries.toList()..sort((a, b) => b.value.dernier.compareTo(a.value.dernier));
    final data = [
      for (final e in tri.take(500))
        {
          'avec': e.key,
          'nom': nomDe(e.key),
          'dernier': date(e.value.dernier),
          'total': e.value.total,
          'nonLus': e.value.nonLus,
          if (demande87) 'extrait': extraitConversation(derniers[e.key]?.texte),
        }
    ];
    return {'success': true, 'data': data, 'total': data.length};
  }

  static int _ordre(({MessageFictif m, DestFictif d}) a, ({MessageFictif m, DestFictif d}) b) {
    final c = a.m.creeLe.compareTo(b.m.creeLe);
    return c != 0 ? c : a.m.id.compareTo(b.m.id);
  }

  Map<String, dynamic> fil(String de, String avec, {int? limite, String? avant}) {
    final lignes = <({MessageFictif m, DestFictif d})>[];
    for (final d in dest) {
      final m = _message(d.messageId);
      if ((m.expediteur == de && d.destinataire == avec) || (m.expediteur == avec && d.destinataire == de)) lignes.add((m: m, d: d));
    }
    lignes.sort(_ordre);
    List<({MessageFictif m, DestFictif d})> retenues;
    if (version >= 1 && (limite != null || avant != null)) {
      final l = (limite ?? 50).clamp(1, 200);
      var avantLes = lignes;
      if (avant != null) {
        final i = lignes.indexWhere((x) => x.m.id == avant);
        avantLes = i < 0 ? lignes : lignes.sublist(0, i);
      }
      retenues = avantLes.length <= l ? avantLes : avantLes.sublist(avantLes.length - l);
    } else {
      retenues = lignes.length <= 500 ? lignes : lignes.sublist(lignes.length - 500);
    }
    final data = [
      for (final x in retenues)
        {
          'id': x.m.id,
          'expediteur': x.m.expediteur,
          'destinataire': x.d.destinataire,
          'de': nomDe(x.m.expediteur),
          'a': nomDe(x.d.destinataire),
          'groupe': x.m.groupeNom ?? '',
          'texte': x.m.texte,
          'creeLe': date(x.m.creeLe),
          'luLe': date(x.d.luLe),
          'lu': x.d.luLe != null,
          'sens': de == x.m.expediteur ? 'envoye' : 'recu',
        }
    ];
    return {'success': true, 'data': data, 'total': data.length, 'nomAvec': nomDe(avec), 'nomDe': nomDe(de)};
  }

  Map<String, dynamic> lus(String moi, String avec, List<String>? ids) {
    if (ids != null && ids.isEmpty) return {'success': true, 'marques': 0, 'nonLus': nonLusDe(moi)};
    var n = 0;
    for (final d in dest) {
      final m = _message(d.messageId);
      if (d.destinataire == moi && m.expediteur == avec && d.luLe == null && (ids == null || ids.contains(m.id))) {
        d.luLe = maintenant();
        d.signaleLe ??= d.luLe;
        n++;
      }
    }
    return {'success': true, 'marques': n, 'nonLus': nonLusDe(moi)};
  }

  /// a-signaler du serveur ACTUEL : marque `signale_le` (le toast du poste n'apparaîtra plus).
  List<Map<String, dynamic>> messagesASignaler(String moi, {bool mobile = false}) {
    final out = <Map<String, dynamic>>[];
    final lignes = [
      for (final d in dest)
        if (d.destinataire == moi && d.luLe == null && (mobile ? d.signaleMobileLe == null : d.signaleLe == null)) (m: _message(d.messageId), d: d)
    ]..sort(_ordre);
    for (final x in lignes.take(20)) {
      if (mobile) {
        x.d.signaleMobileLe = maintenant();
      } else {
        x.d.signaleLe = maintenant();
      }
      final t = x.m.texte;
      out.add({
        'id': x.m.id,
        'de': x.m.expediteur,
        'deNom': nomDe(x.m.expediteur),
        'groupe': x.m.groupeNom ?? '',
        'texte': t.runes.length <= 200 ? t : '${String.fromCharCodes(t.runes.take(199))}…',
        'creeLe': date(x.m.creeLe),
      });
    }
    return out;
  }

  Map<String, dynamic> destinataires(String moi, String? recherche) {
    final q = (recherche ?? '').trim().toLowerCase();
    final data = <Map<String, dynamic>>[];
    final gs = groupes.values.where((g) => g.nom.toLowerCase().contains(q)).toList()..sort((a, b) => a.nom.compareTo(b.nom));
    for (final g in gs.take(50)) {
      final actifs = g.membres.where((m) => utilisateurs[m]?.actif == true);
      data.add({
        'cle': 'g:${g.id}',
        'nom': 'Groupe ${g.nom}',
        'type': 'groupe',
        'membres': actifs.length,
        if (demande87) 'destinataires': actifs.where((m) => m != moi).length,
      });
    }
    final us = utilisateurs.values
        .where((u) => u.actif && u.id != moi && u.id != '00' && (u.nom.toLowerCase().contains(q) || u.login.toLowerCase().contains(q)))
        .toList()
      ..sort((a, b) => a.nom.compareTo(b.nom));
    for (final u in us.take(100)) {
      data.add({'cle': 'u:${u.id}', 'nom': u.nom, 'type': 'collegue'});
    }
    return {'success': true, 'data': data, 'total': data.length};
  }

  // ---------------------------------------------------------------------------
  // Ressource (MessagesInternesRessource.java)
  // ---------------------------------------------------------------------------

  static const _deconnecte = {'success': false, 'deconnecte': true, 'message': 'Vous êtes déconnecté. Veuillez vous reconnecter.'};

  String? _compte(RequeteRecue r) {
    final login = r.jsessionid == null ? null : serveur.compteSession[r.jsessionid];
    if (login == null || deconnecte || sessionsDeconnectees.contains(r.jsessionid)) return null;
    return 'U-$login';
  }

  bool _voitTout(String u) => u == admin;

  static bool _peutVoir(String moi, String? de, bool voitTout) => de == null || de.isEmpty || de == moi || voitTout;

  void _route(String methode, String chemin, FutureOr<ReponseLocale> Function(RequeteRecue r, String moi) f) {
    serveur.routesParDefaut['$methode /messages-internes/$chemin'] = (r) async {
      appels.add('$methode $chemin');
      if (absente) return FauxServeurPrestige.payara404;
      final u = _compte(r);
      if (u == null) return const ReponseLocale(_deconnecte);
      return f(r, u);
    };
  }

  void _brancher() {
    _route('GET', 'profil', (r, u) => ReponseLocale({
          'success': true,
          'moi': u,
          'nom': nomDe(u),
          'voitTout': _voitTout(u),
          'tachesDroit': false,
          'duree': duree,
          if (version >= 1) 'version': version,
        }));
    _route('GET', 'destinataires', (r, u) => ReponseLocale(destinataires(u, r.query['query'])));
    _route('GET', 'conversations', (r, u) {
      final de = r.query['de'];
      if (!_peutVoir(u, de, _voitTout(u))) {
        return const ReponseLocale({'success': false, 'interdit': true, 'message': 'Seuls le pharmacien et l\'administrateur voient les échanges des autres.'});
      }
      return ReponseLocale(conversations(de == null || de.isEmpty ? u : de));
    });
    _route('GET', 'fil', (r, u) {
      final de = r.query['de'];
      if (!_peutVoir(u, de, _voitTout(u))) {
        return const ReponseLocale({'success': false, 'interdit': true, 'message': 'Seuls le pharmacien et l\'administrateur voient les échanges des autres.'});
      }
      final avec = r.query['avec'];
      if (avec == null || avec.isEmpty) return ReponseLocale(echec('Choisissez un collègue.'));
      return ReponseLocale(fil(de == null || de.isEmpty ? u : de, avec,
          limite: int.tryParse(r.query['limite'] ?? ''), avant: (r.query['avant'] ?? '').isEmpty ? null : r.query['avant']));
    });
    _route('POST', 'envoyer', (r, u) {
      if (envoiCoupe) return FauxServeurPrestige.coupeeEnCours({'success': true}, part: 0);
      Map<String, dynamic> j;
      try {
        j = r.json;
      } catch (_) {
        return ReponseLocale(echec('Demande illisible.'));
      }
      final ref = r.clientRef;
      if (version >= 1 && ref.isNotEmpty && clientRefs.containsKey(ref)) return ReponseLocale(clientRefs[ref]);
      final rep = envoyer(u, j['destinataire'] as String?, j['texte'] as String?);
      if (version >= 1 && ref.isNotEmpty && rep['success'] == true) clientRefs[ref] = rep;
      return ReponseLocale(rep);
    });
    _route('POST', 'lus', (r, u) {
      Map<String, dynamic> j;
      try {
        j = r.json;
      } catch (_) {
        return ReponseLocale(echec('Demande illisible.'));
      }
      if ('${j['avec'] ?? ''}'.isEmpty) return ReponseLocale(echec('Demande illisible.'));
      List<String>? ids;
      final a = j['ids'];
      if (a is List) {
        if (a.length > 500) return ReponseLocale(echec('Demande illisible.'));
        ids = [for (final x in a) if ('$x'.isNotEmpty) '$x'];
      }
      return ReponseLocale(lus(u, '${j['avec']}', ids));
    });
    _route('GET', 'a-signaler', (r, u) => ReponseLocale({
          'success': true,
          'duree': duree,
          'messages': messagesASignaler(u, mobile: version >= 1 && r.query['canal'] == 'mobile'),
          'taches': const [],
          'tachesDroit': false,
          'nonLus': nonLusDe(u),
        }));
    _route('GET', 'non-lus', (r, u) => version >= 1 ? ReponseLocale({'success': true, 'nonLus': nonLusDe(u)}) : FauxServeurPrestige.payara404);
  }
}
