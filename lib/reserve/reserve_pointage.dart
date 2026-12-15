// lib/reserve/reserve_pointage.dart
// 5.8.0 — Contrôle d'une suggestion de réserve PAR POINTAGE (plan du serveur du 03/12/2026, point 2 ; notice
// NOTICE_SERVEUR_2026-12-03_MOBILE_CONTROLE_SUGGESTION_RESERVE.md, code lu sur la branche plan/03122026 : b8898d03,
// ecdcbfd1 — SuggestionReserveRessource.pointage / controler, SuggestionReserveServiceImpl, PointageControle).
//
//   GET v1/suggestion-reserve/{id}/pointage → {success, entete, lignes, bilan?}
//       entete : lg_SUGGESTION_RESERVE_ID, str_REF, str_CATEGORIE (RAYON = réserve → rayon, RESERVE = rayon → réserve),
//                str_DESTINATION (« rayon » / « réserve »), str_STATUT, bl_CONTROLEE, bl_POINTAGE, str_USER_CONTROLE,
//                dt_CONTROLE, str_OBSERVATION_CONTROLE ;
//       lignes : lignes TRAITÉES dont la quantité déplacée est > 0 (lg_SUGGESTION_RESERVE_DETAIL_ID, lg_FAMILLE_ID,
//                int_CIP, str_NAME, int_QTE_SORTIE, int_STOCK_THEORIQUE, int_STOCK_REEL, et une fois contrôlée avec
//                pointage : int_ECART, str_VERDICT « Conforme » / « Écart ») ;
//       avant le contrôle, le théorique est le stock Prestige de la destination MAINTENANT (relu à chaque ouverture) ;
//       après, celui figé à la validation ; bilan seulement si bl_POINTAGE (contrôle par pointage).
//   PUT v1/suggestion-reserve/{id}/controler {observation, lignes:[{lg_SUGGESTION_RESERVE_DETAIL_ID, int_STOCK_REEL}]}
//       → {success, str_USER_CONTROLE, dt_CONTROLE, message, bilan{lignes, conformes, ecarts, total_ecart}} ;
//       refus HTTP 200 {success:false, message} affiché tel quel.
// Code serveur ≠ notice (suivi ici) : un stock réel envoyé en TEXTE (« 9 ») n'est pas lu (refus « Stock réel non
// saisi ») : l'application envoie des NOMBRES ; avec `lignes` et aucune ligne à pointer, refus « Aucun produit deplace :
// rien a pointer. » : l'application garde alors l'ancien contrôle (observation seule, sans `lignes`).
// Aucun stock n'est ajusté : un écart reste au rapport. Aucun texte saisi n'est journalisé.
// 5.10.0 (demande 81) : entête `mouvements: true` et `dt_LECTURE` (heure du serveur où le théorique a été lu) : la
// route GET v1/suggestion-reserve/{id}/mouvements donne les quantités vendue et entrée du stock de la destination
// depuis cette heure (lib/reception/mouvements_pointage.dart) ; absents (serveur actuel) : rien ne change.
import 'package:prestige_vente_app/reserve/reserve_models.dart';
import 'package:prestige_vente_app/serveur/json_tolerant.dart';
import 'package:prestige_vente_app/services/datamatrix_parser.dart';

/// Borne du stock réel (PointageControle.REEL_MAX du serveur).
const int reelMax = 999999;

/// Ligne de l'écran de pointage (ou du rapport).
class LignePointage {
  final String detailId;
  final String familleId;
  final String cip;
  final String nom;
  final int qteSortie;

  /// Stock théorique de la destination (maintenant avant le contrôle, figé après) ; null : ancien contrôle.
  final int? theorique;

  /// Stock réel compté (null avant le contrôle et pour un ancien contrôle).
  final int? reel;

  /// Écart du rapport (réel − théorique), donné par le serveur une fois contrôlée.
  final int? ecart;

  /// « Conforme » / « Écart » (rapport).
  final String verdict;

  const LignePointage({
    required this.detailId,
    this.familleId = '',
    this.cip = '',
    this.nom = '',
    this.qteSortie = 0,
    this.theorique,
    this.reel,
    this.ecart,
    this.verdict = '',
  });

  factory LignePointage.fromJson(Map<String, dynamic> j) => LignePointage(
        detailId: txt(j['lg_SUGGESTION_RESERVE_DETAIL_ID']),
        familleId: txt(j['lg_FAMILLE_ID']),
        cip: txt(j['int_CIP']),
        nom: txt(j['str_NAME']),
        qteSortie: entier0(j['int_QTE_SORTIE']),
        theorique: entier(j['int_STOCK_THEORIQUE']),
        reel: entier(j['int_STOCK_REEL']),
        ecart: entier(j['int_ECART']),
        verdict: txt(j['str_VERDICT']),
      );

  /// Écart du rapport : celui du serveur, sinon réel − théorique.
  int? get ecartRapport => ecart ?? (reel != null && theorique != null ? reel! - theorique! : null);
}

/// Bilan du rapport (ou de la réponse de la validation).
class BilanPointage {
  final int lignes;
  final int conformes;
  final int ecarts;
  final int totalSorti;
  final int totalTheorique;
  final int totalReel;
  final int totalEcart;
  const BilanPointage(
      {this.lignes = 0, this.conformes = 0, this.ecarts = 0, this.totalSorti = 0, this.totalTheorique = 0, this.totalReel = 0, this.totalEcart = 0});

  static BilanPointage? lire(Object? v) {
    if (v is! Map) return null;
    final j = Map<String, dynamic>.from(v);
    return BilanPointage(
      lignes: entier0(j['lignes']),
      conformes: entier0(j['conformes']),
      ecarts: entier0(j['ecarts']),
      totalSorti: entier0(j['total_sorti']),
      totalTheorique: entier0(j['total_theorique']),
      totalReel: entier0(j['total_reel']),
      totalEcart: entier0(j['total_ecart']),
    );
  }

  /// « 5 produits : 3 conformes, 2 en écart, total −2 » (notice § 4.2).
  String get texte =>
      '${pluriel(lignes, 'produit')} : ${pluriel(conformes, 'conforme')}, $ecarts en écart, total ${texteSigne(totalEcart)}';
}

/// Réponse de GET {id}/pointage.
class PointageSuggestion {
  final String id;
  final String ref;
  final SensReserve sens;

  /// « rayon » / « réserve » (où compter).
  final String destination;
  final String statut;
  final bool controlee;

  /// Contrôle fait par pointage (rapport produit par produit) ; faux pour un contrôle d'avant le 03/12.
  final bool pointage;
  final String controleur;
  final String dateControle;
  final String observation;
  final List<LignePointage> lignes;
  final BilanPointage? bilan;

  /// 5.10.0 (demande 81) : le serveur donne les quantités vendue et entrée depuis la lecture du théorique.
  final bool mouvements;

  /// 5.10.0 : heure du serveur où le théorique a été lu (`dt_LECTURE`), départ de la période ; vide : inconnue.
  final String lecture;

  const PointageSuggestion({
    required this.id,
    this.ref = '',
    this.sens = SensReserve.versRayon,
    this.destination = 'rayon',
    this.statut = StatutSuggestion.traitee,
    this.controlee = false,
    this.pointage = false,
    this.controleur = '',
    this.dateControle = '',
    this.observation = '',
    this.lignes = const [],
    this.bilan,
    this.mouvements = false,
    this.lecture = '',
  });

  factory PointageSuggestion.fromJson(Map<String, dynamic> j) {
    final e = objet(j['entete']);
    final sens = SensReserve.depuisCategorie(e['str_CATEGORIE']);
    final dest = txt(e['str_DESTINATION']);
    return PointageSuggestion(
      id: txt(e['lg_SUGGESTION_RESERVE_ID']),
      ref: txt(e['str_REF']),
      sens: sens,
      destination: dest.isEmpty ? sens.destination : dest,
      statut: txt(e['str_STATUT']).toUpperCase(),
      controlee: booleen(e['bl_CONTROLEE']) || txt(e['dt_CONTROLE']).isNotEmpty,
      pointage: booleen(e['bl_POINTAGE']),
      controleur: txt(e['str_USER_CONTROLE']),
      dateControle: txt(e['dt_CONTROLE']),
      observation: txt(e['str_OBSERVATION_CONTROLE']),
      lignes: [for (final o in objets(j['lignes'])) LignePointage.fromJson(o)]..removeWhere((l) => l.detailId.isEmpty),
      bilan: BilanPointage.lire(j['bilan']),
      mouvements: booleen(e['mouvements']),
      lecture: txt(e['dt_LECTURE']),
    );
  }

  /// Pointage à faire : suggestion TRAITÉE, pas encore contrôlée, avec au moins un produit déplacé.
  bool get aPointer => !controlee && statut == StatutSuggestion.traitee && lignes.isNotEmpty;

  /// « Contrôlée par X le Y ».
  String get texteControleur =>
      'Contrôlée par ${controleur.isEmpty ? '—' : controleur}${dateControle.isEmpty ? '' : ' le $dateControle'}';
}

/// Réponse de PUT {id}/controler (pointage).
class ResultatPointage {
  final String controleur;
  final String date;
  final String message;
  final BilanPointage? bilan;
  const ResultatPointage({this.controleur = '', this.date = '', this.message = '', this.bilan});

  factory ResultatPointage.fromJson(Map<String, dynamic> j) => ResultatPointage(
      controleur: txt(j['str_USER_CONTROLE']), date: txt(j['dt_CONTROLE']), message: txt(j['message']), bilan: BilanPointage.lire(j['bilan']));
}

/// Corps de PUT {id}/controler avec le pointage : stocks réels en NOMBRES (le serveur ignore un texte), observation
/// bornée à 500 caractères (colonne du serveur).
Map<String, dynamic> corpsControlePointage(Map<String, int> reels, {String observation = ''}) {
  final o = observation.trim();
  return {
    'observation': o.length > 500 ? o.substring(0, 500) : o,
    'lignes': [
      for (final e in reels.entries) {'lg_SUGGESTION_RESERVE_DETAIL_ID': e.key, 'int_STOCK_REEL': e.value}
    ],
  };
}

/// Lecture d'un « Réel compté » : (valeur, erreur). Vide : (null, null) ; entier de 0 à 999 999 ; sinon erreur.
(int?, String?) lireReel(String texte) {
  final t = texte.trim();
  if (t.isEmpty) return (null, null);
  if (!RegExp(r'^\d+$').hasMatch(t)) return (null, 'Nombre entier attendu');
  if (t.length > 6) return (null, 'Au plus 999 999');
  final v = int.parse(t);
  return v > reelMax ? (null, 'Au plus 999 999') : (v, null);
}

/// « 0 ✓ », « +3 », « −2 » (signe moins typographique).
String texteEcart(int ecart) => ecart == 0 ? '0 ✓' : texteSigne(ecart);

/// « +3 », « −2 », « 0 ».
String texteSigne(int v) => v > 0 ? '+$v' : (v < 0 ? '−${-v}' : '0');

String pluriel(int n, String mot) => '$n $mot${n > 1 ? 's' : ''}';

/// Codes possibles d'une saisie au scanner (code tel quel, GTIN / CIP d'un DataMatrix).
Set<String> _codesScannes(String brut) {
  final t = brut.trim();
  final dm = t.length >= 14 ? DataMatrixParser.parse(t) : null;
  return {t, ...?dm?.productSearchQueries};
}

/// Le code [code] désigne-t-il le CIP [cip] ? CIP 7 dans un EAN 13 « 34009xxxxxxxc » et inversement.
bool memeProduit(String code, String cip) {
  final c = code.trim(), p = cip.trim();
  if (c.isEmpty || p.isEmpty) return false;
  if (c == p) return true;
  if (c.length == 13 && c.startsWith('34009') && p.length == 7) return c.substring(5, 12) == p;
  if (p.length == 13 && p.startsWith('34009') && c.length == 7) return p.substring(5, 12) == c;
  return false;
}

/// Ligne désignée par un code scanné ou tapé (CIP, EAN 13, DataMatrix) ; null si aucun produit de la suggestion.
int? indexDuCode(String brut, List<LignePointage> lignes) => indexDuCodeCip(brut, [for (final l in lignes) l.cip]);

/// 5.11.0 : rang du CIP désigné par un code scanné ou tapé parmi [cips] (collecte d'une suggestion à traiter).
int? indexDuCodeCip(String brut, List<String> cips) {
  final codes = _codesScannes(brut);
  for (var i = 0; i < cips.length; i++) {
    if (codes.any((c) => memeProduit(c, cips[i]))) return i;
  }
  return null;
}

/// Douchette Sunmi : le code scanné s'ajoute à ce qui est déjà dans le champ « Réel compté » (ex. « 9 » + EAN 13).
/// Rend (ligne, saisie d'avant) si la fin de [texte] est le code d'un produit de la suggestion, sinon null.
(int, String)? scanDansSaisie(String texte, List<LignePointage> lignes) {
  final t = texte.trim();
  if (t.length < 7) return null;
  for (final n in const [14, 13, 7]) {
    if (t.length < n) continue;
    final fin = t.substring(t.length - n);
    final i = indexDuCode(fin, lignes);
    if (i != null) return (i, t.substring(0, t.length - n));
  }
  // DataMatrix (lettres, séparateurs) : tout le texte.
  final i = indexDuCode(t, lignes);
  return i == null ? null : (i, '');
}
