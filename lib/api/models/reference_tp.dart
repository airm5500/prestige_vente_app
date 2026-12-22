// lib/api/models/reference_tp.dart
// 5.20.0 — Prix et taux de référence d'UNE ligne de vente assurance pour UNE assurance (transmission du 22/12/2026,
// § 3.2) : élément de `referencesTp` (lignes de GET v1/vente/deatails) et de GET v1/prix-reference/vente/{venteId}.
// Lecture tolérante (§ 6.2) : champ inconnu ignoré, champ absent jamais une erreur. Aucune donnée de patient.

int _entier(Object? v) => v is num ? v.round() : (num.tryParse('${v ?? ''}'.trim())?.round() ?? 0);
String _texte(Object? v) => v == null || '$v' == 'null' ? '' : '$v'.trim();
bool _vrai(Object? v) => v == true || '$v'.toLowerCase() == 'true';

class ReferenceTp {
  /// Ligne (`lgPREENREGISTREMENTDETAILID`).
  final String detailId;

  /// Assurance : c'est lui qu'on renvoie dans `tiersPayantId`.
  final String tpId;

  /// Compte du client chez cette assurance (= `compteTp` des tiers payants de la vente).
  final String compteTpId;

  /// Nom affiché.
  final String libelle;

  /// Prix de référence et taux à afficher (rendus par le serveur, jamais calculés ici).
  final int valeur;
  final int taux;

  /// Aucune référence : valeurs par défaut (prix de vente de la ligne, taux du client). Affichées, jamais envoyées.
  final bool defaut;

  /// Cette assurance passe en premier sur la ligne (`taux` vaut alors 100).
  final bool premier;

  /// Informatifs.
  final String? type;
  final String? prixReferenceId;

  const ReferenceTp({
    required this.detailId,
    required this.tpId,
    this.compteTpId = '',
    this.libelle = '',
    required this.valeur,
    required this.taux,
    this.defaut = true,
    this.premier = false,
    this.type,
    this.prixReferenceId,
  });

  /// Élément lu ; null sans assurance (`tpId`) : il ne pourrait pas être renvoyé.
  static ReferenceTp? depuisJson(Object? j, {String detailId = ''}) {
    if (j is! Map) return null;
    final tp = _texte(j['tpId']);
    if (tp.isEmpty) return null;
    final type = _texte(j['type']);
    final pr = _texte(j['prixReferenceId']);
    return ReferenceTp(
      detailId: _texte(j['detailId']).isNotEmpty ? _texte(j['detailId']) : detailId,
      tpId: tp,
      compteTpId: _texte(j['compteTpId']),
      libelle: _texte(j['libelle']),
      valeur: _entier(j['valeur']),
      taux: _entier(j['taux']),
      // `defaut` absent : on ne sait pas qu'une référence existe → affichée comme une valeur par défaut.
      defaut: j.containsKey('defaut') ? _vrai(j['defaut']) : true,
      premier: _vrai(j['premier']),
      type: type.isEmpty ? null : type,
      prixReferenceId: pr.isEmpty ? null : pr,
    );
  }

  /// `referencesTp` d'une ligne : null si le champ est absent ou illisible (serveur ancien, fonction inactive).
  static List<ReferenceTp>? listeDepuis(Object? v, {String detailId = ''}) {
    if (v is! List) return null;
    try {
      return [for (final e in v) depuisJson(e, detailId: detailId)].whereType<ReferenceTp>().toList();
    } catch (_) {
      return null;
    }
  }

  /// Nom à afficher (repli : l'identifiant du compte, jamais vide).
  String get nom => libelle.isNotEmpty ? libelle : (compteTpId.isNotEmpty ? compteTpId : tpId);

  /// Vraie référence ou « passe en premier » : quelque chose à signaler sous la ligne.
  bool get particuliere => !defaut || premier;

  /// Jamais de contenu dans un journal par erreur.
  @override
  String toString() => 'ReferenceTp(…)';
}

/// § 7 (en essai côté serveur) : part d'une assurance sur la ligne — montant demandé (base × taux) et obtenu.
class PartLigneTp {
  final String tiersPayantId;
  final int demande;
  final int part;
  final bool plafonne;
  const PartLigneTp({required this.tiersPayantId, required this.demande, required this.part, this.plafonne = false});

  static PartLigneTp? depuisJson(Object? j) {
    if (j is! Map) return null;
    final tp = _texte(j['tiersPayantId']);
    if (tp.isEmpty || !j.containsKey('part')) return null;
    return PartLigneTp(tiersPayantId: tp, demande: _entier(j['demande']), part: _entier(j['part']), plafonne: _vrai(j['plafonne']));
  }

  /// `parts` d'une réponse : null si absent ou illisible (garder l'affichage simple, § 7).
  static List<PartLigneTp>? listeDepuis(Object? v) {
    if (v is! List) return null;
    return [for (final e in v) depuisJson(e)].whereType<PartLigneTp>().toList();
  }

  @override
  String toString() => 'PartLigneTp(…)';
}
