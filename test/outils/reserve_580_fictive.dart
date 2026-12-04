// 5.8.0 — Contrôle d'une suggestion de réserve PAR POINTAGE : simulation FICTIVE du serveur, écrite d'après son code
// (branche plan/03122026, b8898d03 : SuggestionReserveServiceImpl.pointage / controler, PointageControle) :
//  - lignes à pointer : TRAITÉES avec quantité déplacée > 0 ;
//  - théorique = stock de la DESTINATION maintenant (rayon pour RAYON « réserve → rayon », réserve pour RESERVE),
//    relu à la validation et figé ; réel saisi ; écart = réel − théorique ; AUCUN stock ajusté ;
//  - refus HTTP 200 {success:false, message} avec les textes exacts du serveur ;
//  - `int_STOCK_REEL` en texte (« 9 ») : non lu, comme le serveur (refus « Stock réel non saisi. ») ;
//  - sans `lignes` : ancien contrôle (observation seule).
import 'dart:convert';

import 'package:prestige_vente_app/reserve/reserve_models.dart';
import 'package:prestige_vente_app/reserve/reserve_pointage.dart';
import 'package:prestige_vente_app/serveur/client_prestige.dart';

import 'reserve_560_fictive.dart';
import 'serveur_json_local.dart';

class LigneSimulee {
  final String id;
  final String famille;
  final String cip;
  final String nom;
  final String etat;
  final int deplacee;
  int? theoFige;
  int? reelFige;
  LigneSimulee(this.id, this.famille, this.cip, this.nom, {this.etat = 'TRAITEE', this.deplacee = 4});
}

class SuggestionSimulee {
  final String id;
  final String ref;
  final String categorie;
  String statut;
  String? controleur;
  String? date;
  String? observation;
  final List<LigneSimulee> lignes;
  SuggestionSimulee(this.id, this.ref, this.categorie, this.lignes, {this.statut = 'TRAITEE'});
}

/// Serveur simulé : suggestions, stocks rayon et réserve par produit.
class SimulationPointage {
  final Map<String, SuggestionSimulee> suggestions = {};
  final Map<String, int> rayon = {};
  final Map<String, int> reserve = {};
  String controleurCourant = 'Contrôleur Fictif';
  String horodatage = '03/12/2026 17:42';

  /// Mouvements de stock créés (le contrôle n'en crée jamais).
  int mouvements = 0;

  SimulationPointage() {
    // Réserve → rayon (RAYON) : 3 produits, dont une ligne supprimée et une en échec (non listées).
    suggestions['S-PT-1'] = SuggestionSimulee('S-PT-1', 'SR-RAY-261203-090000', 'RAYON', [
      LigneSimulee('D1', 'FA', '3400930000014', 'DOLIPRANE FICTIF 1000 MG', deplacee: 4),
      LigneSimulee('D2', 'FB', '3400930000021', 'SPASFON FICTIF', deplacee: 2),
      LigneSimulee('D3', 'FC', '3400930000038', 'SMECTA FICTIF', deplacee: 1),
      LigneSimulee('D4', 'FD', '3400930000045', 'LIGNE SUPPRIMEE FICTIVE', etat: 'SUPPRIMEE', deplacee: 0),
      LigneSimulee('D5', 'FE', '3400930000052', 'LIGNE EN ECHEC FICTIVE', etat: 'ECHEC', deplacee: 0),
    ]);
    // Rayon → réserve (RESERVE).
    suggestions['S-PT-2'] = SuggestionSimulee('S-PT-2', 'SR-RES-261203-100000', 'RESERVE', [
      LigneSimulee('E1', 'FA', '3400930000014', 'DOLIPRANE FICTIF 1000 MG', deplacee: 6),
    ]);
    // Contrôlée avant le 03/12 : pas de pointage (stocks figés null).
    suggestions['S-PT-3'] = SuggestionSimulee('S-PT-3', 'SR-RAY-261128-080000', 'RAYON', [
      LigneSimulee('G1', 'FB', '3400930000021', 'SPASFON FICTIF', deplacee: 3),
    ])
      ..controleur = 'Ancien Contrôleur'
      ..date = '28/11/2026 15:40'
      ..observation = 'Rien à signaler';
    // Traitée sans produit déplacé (rien à pointer).
    suggestions['S-PT-4'] = SuggestionSimulee('S-PT-4', 'SR-RAY-261203-110000', 'RAYON', [
      LigneSimulee('H1', 'FC', '3400930000038', 'SMECTA FICTIF', etat: 'ECHEC', deplacee: 0),
    ]);
    rayon.addAll({'FA': 9, 'FB': 5, 'FC': 0});
    reserve.addAll({'FA': 20, 'FB': 7, 'FC': 3});
  }

  /// Vente au comptoir : le stock rayon baisse (le théorique relu change).
  void vendre(String famille, int n) => rayon[famille] = (rayon[famille] ?? 0) - n;

  static bool _aPointer(LigneSimulee l) => l.etat == 'TRAITEE' && l.deplacee > 0;

  int _destination(SuggestionSimulee s, String famille) => (s.categorie == 'RAYON' ? rayon : reserve)[famille] ?? 0;

  Map<String, dynamic> pointage(String id) {
    final s = suggestions[id];
    if (s == null) return {'success': false, 'message': 'Suggestion introuvable.'};
    final controlee = s.date != null;
    var pointage = false;
    final lignes = <Map<String, dynamic>>[];
    final pointees = <(int, int, int)>[];
    for (final l in s.lignes.where(_aPointer)) {
      final theo = controlee ? l.theoFige : _destination(s, l.famille);
      final reel = controlee ? l.reelFige : null;
      final o = <String, dynamic>{
        'lg_SUGGESTION_RESERVE_DETAIL_ID': l.id,
        'lg_FAMILLE_ID': l.famille,
        'int_CIP': l.cip,
        'str_NAME': l.nom,
        'int_QTE_SORTIE': l.deplacee,
        'int_STOCK_THEORIQUE': theo,
        'int_STOCK_REEL': reel,
      };
      if (theo != null && reel != null) {
        o['int_ECART'] = reel - theo;
        o['str_VERDICT'] = reel == theo ? 'Conforme' : 'Écart';
        pointees.add((l.deplacee, theo, reel));
        pointage = true;
      }
      lignes.add(o);
    }
    final j = <String, dynamic>{
      'success': true,
      'entete': {
        'lg_SUGGESTION_RESERVE_ID': s.id,
        'str_REF': s.ref,
        'str_CATEGORIE': s.categorie,
        'str_STATUT': s.statut,
        'str_DESTINATION': s.categorie == 'RAYON' ? 'rayon' : 'réserve',
        'bl_CONTROLEE': controlee,
        'bl_POINTAGE': pointage,
        'str_USER_CONTROLE': controlee ? s.controleur : '',
        'dt_CONTROLE': controlee ? s.date : '',
        'str_OBSERVATION_CONTROLE': s.observation ?? '',
      },
      'lignes': lignes,
    };
    if (pointage) j['bilan'] = _bilan(pointees, complet: true);
    return j;
  }

  Map<String, dynamic> _bilan(List<(int, int, int)> l, {bool complet = false}) {
    final conformes = l.where((x) => x.$3 == x.$2).length;
    final theo = l.fold<int>(0, (t, x) => t + x.$2), reel = l.fold<int>(0, (t, x) => t + x.$3);
    return {
      'lignes': l.length,
      'conformes': conformes,
      'ecarts': l.length - conformes,
      if (complet) 'total_sorti': l.fold<int>(0, (t, x) => t + x.$1),
      if (complet) 'total_theorique': theo,
      if (complet) 'total_reel': reel,
      'total_ecart': reel - theo,
    };
  }

  Map<String, dynamic> controler(String id, Map<String, dynamic> corps) {
    Map<String, dynamic> echec(String m) => {'success': false, 'message': m};
    final s = suggestions[id];
    if (s == null) return echec('Suggestion introuvable.');
    if (s.statut != 'TRAITEE') return echec('Seule une suggestion traitee peut etre controlee.');
    if (s.date != null) return echec('Cette suggestion a deja ete controlee par ${s.controleur} le ${s.date}.');
    final obs = '${corps['observation'] ?? ''}'.trim();
    if (obs.length > 500) return echec('L\'observation ne doit pas depasser 500 caracteres.');
    Map<String, dynamic>? bilan;
    final lignes = corps['lignes'];
    if (lignes is List) {
      final saisis = <String, int?>{};
      for (final l in lignes) {
        if (l is! Map) continue;
        final v = l['int_STOCK_REEL'];
        int? reel;
        if (v is num) {
          if (v != v.roundToDouble()) return echec('Stock reel non entier : $v.');
          reel = v.toInt();
        }
        saisis['${l['lg_SUGGESTION_RESERVE_DETAIL_ID'] ?? ''}'] = reel;
      }
      final details = s.lignes.where(_aPointer).toList();
      if (details.isEmpty) return echec('Aucun produit deplace : rien a pointer.');
      for (final d in details) {
        final r = saisis[d.id];
        final refus = r == null
            ? 'Stock réel non saisi.'
            : r < 0
                ? 'Le stock réel ne peut pas être négatif.'
                : r > reelMax
                    ? 'Stock réel démesuré ($r).'
                    : null;
        if (refus != null) return {...echec('$refus Produit ${d.cip} ${d.nom}.'), 'lg_SUGGESTION_RESERVE_DETAIL_ID': d.id};
      }
      final pointees = <(int, int, int)>[];
      for (final d in details) {
        d.theoFige = _destination(s, d.famille);
        d.reelFige = saisis[d.id];
        pointees.add((d.deplacee, d.theoFige!, d.reelFige!));
      }
      bilan = _bilan(pointees);
    }
    s.controleur = controleurCourant;
    s.date = horodatage;
    s.observation = obs.isEmpty ? null : obs;
    final j = <String, dynamic>{'success': true, 'str_USER_CONTROLE': s.controleur, 'dt_CONTROLE': s.date};
    if (bilan == null) return j..['message'] = 'Controle enregistre.';
    final e = bilan['ecarts'] as int, t = bilan['total_ecart'] as int;
    return j
      ..['message'] = 'Contrôle enregistré : ${bilan['lignes']} produit(s), ${bilan['conformes']} conforme(s), $e en écart'
          '${e > 0 ? ' (écart total ${t > 0 ? '+$t' : '$t'}, stock non ajusté)' : ''}.'
      ..['bilan'] = bilan;
  }

  /// Routes du serveur local (vrai HTTP) pour chaque suggestion.
  void brancher(ServeurJsonLocal srv) {
    for (final id in suggestions.keys) {
      srv.routes['GET /suggestion-reserve/$id/pointage'] = (_) => ReponseLocale(pointage(id));
      srv.routes['PUT /suggestion-reserve/$id/controler'] = (r) {
        final o = r.corps.trim().isEmpty ? <String, dynamic>{} : Map<String, dynamic>.from(jsonDecode(r.corps) as Map);
        return ReponseLocale(controler(id, o));
      };
    }
  }
}

/// API fictive (sans réseau) qui passe par la simulation, réponses relues comme celles du serveur.
class ApiPointageFictive extends ApiControleFictive {
  final SimulationPointage sim;
  ApiPointageFictive([SimulationPointage? s]) : sim = s ?? SimulationPointage();

  /// Faux : serveur d'avant le 03/12 (GET {id}/pointage 404).
  bool routePointage = true;
  final lectures = <String>[];
  final envois = <({String id, Map<String, dynamic> corps})>[];

  /// Envoi retenu (double appui, attente de l'écran).
  Future<void>? attenteEnvoi;

  /// Avant de répondre à la validation (vente pendant le pointage, autre poste…).
  void Function()? avantValidation;

  @override
  Future<PointageSuggestion> pointage(String id) async {
    lectures.add(id);
    if (!routePointage) throw const ErreurHttp(404);
    final j = sim.pointage(id);
    if (j['success'] != true) throw RefusMetier('${j['message']}');
    return PointageSuggestion.fromJson(jsonDecode(jsonEncode(j)) as Map<String, dynamic>);
  }

  @override
  Future<ResultatPointage> controlerPointage(String id, Map<String, int> reels, {String observation = ''}) async {
    final corps = corpsControlePointage(reels, observation: observation);
    envois.add((id: id, corps: corps));
    await attenteEnvoi;
    avantValidation?.call();
    final j = sim.controler(id, jsonDecode(jsonEncode(corps)) as Map<String, dynamic>);
    if (j['success'] != true) throw RefusMetier('${j['message']}');
    return ResultatPointage.fromJson(j);
  }

  @override
  Future<PageSuggestions> suggestionsControle({required bool controlees, SensReserve? sens, int start = 0, int limit = 30}) async {
    final l = [
      for (final s in sim.suggestions.values)
        if ((s.date != null) == controlees && (sens == null || SensReserve.depuisCategorie(s.categorie) == sens))
          EnteteSuggestion.fromJson(enteteFictif(id: s.id, ref: s.ref, cat: s.categorie, controlee: s.date != null, observation: s.observation ?? '')),
    ];
    return PageSuggestions(l, l.length);
  }
}
