// 5.6.0 — Réserve : emplacements (code géographique du rayon ET de la réserve, demande 74) et contrôle des suggestions
// traitées (comme l'onglet Suggestions du web). Données FICTIVES communes aux tests.
import 'dart:async';

import 'package:prestige_vente_app/reserve/reserve_api.dart';
import 'package:prestige_vente_app/reserve/reserve_models.dart';
import 'package:prestige_vente_app/reserve/reserve_pointage.dart';
import 'package:prestige_vente_app/serveur/client_prestige.dart';

/// En-tête de suggestion (champs du serveur : SuggestionReserveServiceImpl.enteteJson).
Map<String, dynamic> enteteFictif({
  String id = 'S-CTL-1',
  String ref = 'SR-RAY-261128-101500',
  String cat = 'RAYON',
  String statut = 'TRAITEE',
  bool controlee = false,
  String observation = '',
}) =>
    {
      'lg_SUGGESTION_RESERVE_ID': id,
      'str_REF': ref,
      'str_CATEGORIE': cat,
      'str_ORIGINE': 'AUTOMATIQUE',
      'str_STATUT': statut,
      'motif_id': 1,
      'motif_libelle': 'Reappro rayon journalier',
      'str_USER_CREATEUR': 'Préparateur Fictif',
      'str_USER_TRAITANT': 'Magasinier Fictif',
      'dt_CREATED': '28/11/2026 10:15',
      'dt_TRAITEE': '28/11/2026 11:02',
      'str_USER_CONTROLE': controlee ? 'Contrôleur Fictif' : '',
      'dt_CONTROLE': controlee ? '28/11/2026 15:40' : '',
      'str_OBSERVATION_CONTROLE': observation,
      'bl_CONTROLEE': controlee,
      'nb_produits': 2,
    };

/// Ligne de suggestion ; [emplacements] : avec les champs de la demande 74 (lg_ZONE_GEO_ID, str_CODE_GEO_ARTICLE_RESERVE).
Map<String, dynamic> ligneFictive(String id, {String etat = 'TRAITEE', int deplacee = 4, bool emplacements = true, String rayon = 'A12', String reserve = 'R-03'}) => {
      'lg_SUGGESTION_RESERVE_DETAIL_ID': id,
      'lg_FAMILLE_ID': 'F$id',
      'int_CIP': '100$id',
      'str_NAME': 'PRODUIT FICTIF $id',
      'int_QTE_PROPOSEE': 4,
      'int_QTE_RETENUE': null,
      'int_QTE_DEPLACEE': deplacee,
      'int_STOCK_RAYON': 2,
      'int_STOCK_RESERVE': 10,
      'int_STOCK_RAYON_ACTUEL': 6,
      'int_STOCK_RESERVE_ACTUEL': 6,
      'str_ETAT': etat,
      if (emplacements) 'lg_ZONE_GEO_ID': rayon,
      if (emplacements) 'str_CODE_GEO_ARTICLE_RESERVE': reserve,
    };

/// Article de GET v1/reserve/articles ; [codeReserve] null : serveur actuel (champ absent).
Map<String, dynamic> articleFictif({String id = 'FA', String zone = 'A12', String? codeReserve = 'R-03'}) => {
      'lg_FAMILLE_ID': id,
      'int_CIP': '3400000000001',
      'str_NAME': 'PRODUIT A',
      'lg_ZONE_GEO_ID': zone,
      'int_STOCK_RAYON': 2,
      'int_STOCK_RESERVE': 6,
      'int_QTE_SUGGEREE': 4,
      if (codeReserve != null) 'str_CODE_GEO_ARTICLE_RESERVE': codeReserve,
    };

/// API fictive du contrôle (aucun réseau) : liste filtrée, détail, contrôle (une seule fois, comme le serveur).
class ApiControleFictive extends ReserveApi {
  ApiControleFictive() : super(ClientPrestige(() => 'http://127.0.0.1:1/prestige/api/v1'));

  final Map<String, Map<String, dynamic>> entetes = {
    'S-CTL-1': enteteFictif(),
    'S-CTL-2': enteteFictif(id: 'S-CTL-2', ref: 'SR-RES-261128-090000', cat: 'RESERVE', controlee: true, observation: 'Une boîte en trop en réserve'),
  };
  final controles = <({String id, String observation})>[];
  final listes = <({bool controlees, SensReserve? sens})>[];
  Object? refusControle;
  Completer<void>? attenteControle;

  @override
  Future<PageSuggestions> suggestionsControle({required bool controlees, SensReserve? sens, int start = 0, int limit = 30}) async {
    listes.add((controlees: controlees, sens: sens));
    final l = [
      for (final e in entetes.values)
        if (_vrai(e['bl_CONTROLEE']) == controlees && (sens == null || SensReserve.depuisCategorie(e['str_CATEGORIE']) == sens)) EnteteSuggestion.fromJson(e),
    ];
    return PageSuggestions(l, l.length);
  }

  /// 5.8.0 : serveur d'avant le plan du 03/12 (sans GET {id}/pointage, 404) : l'ancien contrôle par observation,
  /// celui que ces tests 5.6.0 vérifient, reste celui de l'écran.
  @override
  Future<PointageSuggestion> pointage(String id) async => throw const ErreurHttp(404);

  @override
  Future<SuggestionOuverte> detail(String id) async =>
      SuggestionOuverte.fromJson({'entete': entetes[id], 'lignes': [ligneFictive('1'), ligneFictive('2', deplacee: 3, emplacements: false)], 'modifiable': false});

  @override
  Future<ResultatControle> controler(String id, {String observation = ''}) async {
    controles.add((id: id, observation: observation));
    await attenteControle?.future;
    final r = refusControle;
    if (r != null) throw r;
    if (_vrai(entetes[id]!['bl_CONTROLEE'])) {
      throw const RefusMetier('Cette suggestion a deja ete controlee par Contrôleur Fictif le 28/11/2026 15:40.');
    }
    entetes[id] = enteteFictif(id: id, ref: '${entetes[id]!['str_REF']}', cat: '${entetes[id]!['str_CATEGORIE']}', controlee: true, observation: observation);
    return const ResultatControle(controleur: 'Contrôleur Fictif', date: '28/11/2026 15:40', message: 'Controle enregistre.');
  }
}

bool _vrai(Object? v) => v == true || '$v'.toLowerCase() == 'true';
