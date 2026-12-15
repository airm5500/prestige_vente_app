// lib/reception/mouvements_pointage.dart
// 5.10.0 — Pointage BL et contrôle réserve : quantité VENDUE et quantité ENTRÉE sur le produit, à côté de la saisie du
// stock pointé (retour du pharmacien du 15/12 : « je traite un produit, je saisis le stock du pointage qui est
// différent du théorique, j'aurai à côté -5 en rouge et +3 en vert ; - = vente, + = entrée »).
//
// Aucune route du serveur ne donnait ces quantités depuis un INSTANT précis (vérifié dans le code du serveur, branche
// synchros et suivantes) : v1/produit/monitoring, v1/fichearticle/historique/{id}, v1/stock-movements et
// v1/articlemvt travaillent à la JOURNÉE et compteraient l'entrée du BL lui-même. Demande 81 au serveur
// (docs/serveur/TRANSMISSION_SERVEUR_2026-10-15.md) :
//   GET v1/commande/bon/{blId}/mouvements?reference=THEORIQUE|MACHINE[&depuis=ISO-8601][&detailId=]
//       capacité : `mouvementsPointageBl: true` dans GET v1/reception/parametres (lu à l'ouverture du pointage) ;
//       THEORIQUE (Stock_Init + reçu + UG) : depuis l'instant où le serveur a figé Stock_Init (création de la ligne du
//       BL), l'entrée de CE BL exclue ; MACHINE (stock actuel, relu avec les lignes) : depuis `depuis`, l'heure de la
//       lecture des lignes par l'application.
//   GET v1/suggestion-reserve/{id}/mouvements?depuis=ISO-8601[&detailId=]
//       capacité : `mouvements: true` dans l'entête de GET v1/suggestion-reserve/{id}/pointage, avec `dt_LECTURE`
//       (heure du serveur où le théorique de la destination a été lu) ; mouvements du stock de la destination depuis.
//   → {success:true, lignes:[{<id de la ligne>, lg_FAMILLE_ID, depuis, qteVendue, qteEntree}]}
//
// Règles de l'application (tolérante) : indicateurs affichés seulement si la capacité est annoncée, en ligne, et si
// le mouvement est non nul ; route absente (404 / 405 / 501) : plus demandée à ce serveur ; toute autre erreur
// (réseau, 401, 5xx, réponse illisible) : indicateurs masqués, rien d'autre ne change. Le stock de référence et
// l'écart restent ceux d'avant (paramètre « Comparaison » Théorique / Machine du contrôle des BL). Lecture seule :
// aucun stock n'est modifié, rien n'est journalisé.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:prestige_vente_app/serveur/json_tolerant.dart';

/// Quantités vendue et entrée d'une ligne sur la période (toujours positives ou nulles).
class MouvementsLigne {
  final int vendu;
  final int entre;
  const MouvementsLigne({this.vendu = 0, this.entre = 0});

  /// Aucun mouvement : rien n'est affiché.
  bool get vide => vendu == 0 && entre == 0;

  factory MouvementsLigne.fromJson(Map<String, dynamic> j) =>
      MouvementsLigne(vendu: entier0(j['qteVendue']).abs(), entre: entier0(j['qteEntree']).abs());

  @override
  bool operator ==(Object other) => other is MouvementsLigne && other.vendu == vendu && other.entre == entre;

  @override
  int get hashCode => Object.hash(vendu, entre);

  @override
  String toString() => 'MouvementsLigne(-$vendu, +$entre)';
}

/// Clé de la ligne dans la réponse du pointage BL.
const String cleLigneBl = 'lg_BON_LIVRAISON_DETAIL';

/// Clé de la ligne dans la réponse du contrôle réserve.
const String cleLigneReserve = 'lg_SUGGESTION_RESERVE_DETAIL_ID';

/// Lecture de la réponse : ligne → mouvements ; null si la réponse n'est pas un succès lisible.
Map<String, MouvementsLigne>? lireMouvements(Object? corps, String cle) {
  Object? c = corps;
  if (c is String) {
    try {
      c = jsonDecode(c);
    } catch (_) {
      return null;
    }
  }
  if (c is! Map || c['success'] == false || c['lignes'] is! List) return null;
  return {
    for (final l in objets(c['lignes']))
      if (txt(l[cle]).isNotEmpty) txt(l[cle]): MouvementsLigne.fromJson(l),
  };
}

/// Référence envoyée au serveur selon le paramètre « Comparaison » du contrôle des BL ('theorique' | 'machine').
String referenceMouvements(String comparaison) => comparaison == 'machine' ? 'MACHINE' : 'THEORIQUE';

/// Heure envoyée au serveur (ISO 8601 en UTC, à la seconde).
String heureIso(DateTime d) => '${d.toUtc().toIso8601String().split('.').first}Z';

/// Paramètres de GET v1/commande/bon/{blId}/mouvements. [lignesLuesLe] : heure de la lecture des lignes (stock
/// machine) ; envoyée seulement avec la référence MACHINE (la référence THEORIQUE est connue du serveur, ligne à ligne).
Map<String, dynamic> parametresMouvementsBl({required String comparaison, DateTime? lignesLuesLe, String? detailId}) {
  final reference = referenceMouvements(comparaison);
  return {
    'reference': reference,
    if (reference == 'MACHINE' && lignesLuesLe != null) 'depuis': heureIso(lignesLuesLe),
    if (detailId != null && detailId.isNotEmpty) 'detailId': detailId,
  };
}

/// Libellés et couleurs (repris dans les tests et la documentation).
class TextesMouvements {
  TextesMouvements._();

  /// Vente : rouge, signe moins (« -5 »).
  static String vendu(int n) => '-$n';

  /// Entrée : vert, signe plus (« +3 »).
  static String entre(int n) => '+$n';

  static const Color couleurVendu = Color(0xFFB91C1C);
  static const Color couleurEntre = Color(0xFF0B6B45);

  /// Lecture d'écran.
  static String semantique(MouvementsLigne m) => [
        if (m.vendu > 0) '${m.vendu} vendu${m.vendu > 1 ? 's' : ''}',
        if (m.entre > 0) '${m.entre} entré${m.entre > 1 ? 's' : ''}',
      ].join(', ');
}

/// « -5 » rouge et « +3 » vert, l'un sous l'autre, à côté de la saisie ; rien si aucun mouvement ou si le serveur ne
/// les donne pas ([m] null).
class IndicateursMouvements extends StatelessWidget {
  /// Identifiant de la ligne (clés `mvt-vendu-<id>` et `mvt-entre-<id>`).
  final String id;
  final MouvementsLigne? m;
  final double taille;
  const IndicateursMouvements({super.key, required this.id, required this.m, this.taille = 15});

  @override
  Widget build(BuildContext context) {
    final v = m;
    if (v == null || v.vide) return const SizedBox.shrink();
    return Padding(
      key: ValueKey('mvt-$id'),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Semantics(
        label: TextesMouvements.semantique(v),
        excludeSemantics: true,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
          if (v.vendu > 0)
            Text(TextesMouvements.vendu(v.vendu),
                key: ValueKey('mvt-vendu-$id'),
                maxLines: 1,
                style: TextStyle(fontSize: taille, fontWeight: FontWeight.w800, color: TextesMouvements.couleurVendu)),
          if (v.entre > 0)
            Text(TextesMouvements.entre(v.entre),
                key: ValueKey('mvt-entre-$id'),
                maxLines: 1,
                style: TextStyle(fontSize: taille, fontWeight: FontWeight.w800, color: TextesMouvements.couleurEntre)),
        ]),
      ),
    );
  }
}
