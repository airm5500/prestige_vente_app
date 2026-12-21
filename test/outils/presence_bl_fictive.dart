// Présence fictive sur les BL (5.17.0) : imitation de t_reception_session (ReceptionMobileService, D16) pour les tests.
//  - signal (POST) : dernier_signal = maintenant ; `depuis` repart à maintenant si le signal précédent a plus de 120 s ;
//  - lecture (GET) : signaux de moins de 120 s ;
//  - clé : BL + utilisateur + appareil.
// Données fictives uniquement (utilisateurs, appareils, BL).
import 'dart:convert';

import 'package:prestige_vente_app/reception/presence_bl.dart';

import 'faux_serveur_prestige.dart';

class _Signal {
  _Signal(this.utilisateurId, this.utilisateur, this.appareil, this.depuis, this.dernier);
  final String utilisateurId;
  final String utilisateur;
  final String appareil;
  DateTime depuis;
  DateTime dernier;
  String detailId = '';
  String numLot = '';
}

class TablePresenceFictive {
  TablePresenceFictive({DateTime? debut}) : _maintenant = debut ?? DateTime(2026, 12, 21, 9, 0, 0);

  DateTime _maintenant;
  DateTime get maintenant => _maintenant;
  void avancer(Duration d) => _maintenant = _maintenant.add(d);

  /// BL connus (les autres : 404 « Ce BL n'existe pas. »).
  final Set<String> bls = {'bl1'};

  final Map<String, Map<String, _Signal>> _table = {};

  /// Signal reçu ; false si le BL est inconnu.
  bool signaler(String blId, {required String utilisateurId, required String utilisateur, required String appareil, String? detailId, String? numLot}) {
    if (!bls.contains(blId)) return false;
    final t = _table.putIfAbsent(blId, () => {});
    final cle = '$utilisateurId|$appareil';
    final s = t[cle];
    if (s == null) {
      t[cle] = _Signal(utilisateurId, utilisateur, appareil, _maintenant, _maintenant);
    } else {
      if (_maintenant.difference(s.dernier) > dureeVieSignalPresence) s.depuis = _maintenant;
      s.dernier = _maintenant;
    }
    t[cle]!
      ..detailId = detailId ?? ''
      ..numLot = numLot ?? '';
    return true;
  }

  /// Entrées vivantes (moins de 120 s), au format du serveur.
  List<Map<String, dynamic>> lire(String blId) => [
        for (final s in (_table[blId] ?? const <String, _Signal>{}).values)
          if (_maintenant.difference(s.dernier) <= dureeVieSignalPresence)
            {
              'utilisateurId': s.utilisateurId,
              'utilisateur': s.utilisateur,
              'appareil': s.appareil,
              'produitEnCours': s.detailId.isEmpty ? null : 'PRODUIT FICTIF',
              'detailId': s.detailId.isEmpty ? null : s.detailId,
              'numLot': s.numLot.isEmpty ? null : s.numLot,
              'depuis': s.depuis.toIso8601String(),
            }
      ];

  /// Routes du faux serveur HTTP pour [blId] ; l'utilisateur de la session est [utilisateurId] / [utilisateur].
  void installer(FauxServeurPrestige srv, String blId, {String utilisateurId = 'U-FICTIF-1', String utilisateur = 'AGENT FICTIF UN'}) {
    srv.routes['POST /reception/$blId/presence'] = (r) {
      final j = r.corps.isNotEmpty ? jsonDecode(r.corps) as Map : const {};
      final ok = signaler(blId,
          utilisateurId: utilisateurId,
          utilisateur: utilisateur,
          appareil: '${j['appareil'] ?? ''}',
          detailId: j['detailId'] as String?,
          numLot: j['numLot'] as String?);
      if (!ok) return const ReponseLocale({'success': false, 'msg': 'Ce BL n\'existe pas.'}, statut: 404);
      return const ReponseLocale({'verrou': false});
    };
    srv.routes['GET /reception/$blId/presence'] = (_) => ReponseLocale({'success': true, 'data': lire(blId)});
  }
}

/// Client en mémoire sur une [TablePresenceFictive], pour l'utilisateur [utilisateurId] de cet appareil.
class FauxPresenceApi implements PresenceBlApi {
  FauxPresenceApi(this.table, {this.utilisateurId = 'U-FICTIF-1', this.utilisateur = 'AGENT FICTIF UN'});
  final TablePresenceFictive table;
  final String utilisateurId;
  final String utilisateur;

  /// Issue forcée des appels (null : réponse normale de la table).
  IssuePresence? force;

  /// Noms des appareils (v1/appareil/nom).
  final Map<String, String> noms = {};

  final List<({String bl, String appareil, String? detailId})> signaux = [];
  int lectures = 0;

  @override
  Future<IssuePresence> signaler(String blId, {required String appareil, String? detailId, String? numLot}) async {
    signaux.add((bl: blId, appareil: appareil, detailId: detailId));
    if (force != null) return force!;
    return table.signaler(blId, utilisateurId: utilisateurId, utilisateur: utilisateur, appareil: appareil, detailId: detailId, numLot: numLot)
        ? IssuePresence.ok
        : IssuePresence.blInconnu;
  }

  @override
  Future<({IssuePresence issue, List<PresenceTerminal> presents})> lire(String blId) async {
    lectures++;
    if (force != null) return (issue: force!, presents: const <PresenceTerminal>[]);
    return (issue: IssuePresence.ok, presents: table.lire(blId).map(PresenceTerminal.lire).whereType<PresenceTerminal>().toList());
  }

  @override
  Future<String?> nomAppareil(String appareil) async => noms[appareil];
}

/// Empreintes fictives (64 hexadécimaux).
final String empreinteFictiveA = 'a' * 60 + '0a01';
final String empreinteFictiveB = 'b' * 60 + '0b02';
