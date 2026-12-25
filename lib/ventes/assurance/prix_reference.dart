// lib/ventes/assurance/prix_reference.dart
// 5.20.0 — Prix et taux de référence en vente assurance (transmission du 22/12/2026) : règles PURES et contrat serveur.
//
// Règle d'or : le téléphone ne calcule AUCUNE part. Il contrôle la saisie (bornes du § 4.2), décide quelles routes
// appeler et dans quel ordre (§ 3.3, 3.4, 5.3), puis affiche ce que le serveur rend (net, références, `parts`).
//
// Routes (serveur integration/recette-2026-10-29, PrixReferenceRessource, lues le 22/12/2026) :
//  - GET  v1/app-params/value/{clé} → {success, data:"1"|"0"|""} : KEY_PRIX_REF_CAISSE, KEY_PRISE_EN_CHARGE_TOTALE,
//    KEY_PRIX_REF_BASE_PAR_TP. Lus seulement quand une ligne porte `referencesTp` (le serveur ne l'envoie que si
//    KEY_PRIX_REF_CAISSE = 1 et vente assurance) : avec la fonction inactive, AUCUN appel de plus (§ 6.10, § 8).
//  - références : `referencesTp` des lignes de GET v1/vente/deatails (aucun appel de plus) ;
//  - PUT v1/prix-reference/vente/{venteId}/ligne/{detailId} {tiersPayantId, valeur, taux, remiseId, tierspayants}
//    → 200 {success, reference, net} | {success, reference, msgNet} | 400 {msg} | 403 (inactive) | 401 ;
//  - PUT …/ligne/{detailId}/premier (même corps) → 200 {success, net} | 400 (autre assurance déjà en premier) | 403 ;
//  - § 7, en essai (branche serveur non livrée) : `parts` dans la réponse du PUT, POST …/ligne/{detailId}/parts
//    (lecture seule) → {avant, parts}. Absents ou 404 : affichage simple, sans erreur.
//  - 5.21.0 : § 7 livré dans la version commune (integration, commit 3032e0de8, relu le 22/12/2026). `parts`
//    [{tiersPayantId, demande, part, plafonne}] du PUT de saisie affiché par assurance (sous la ligne et dans le
//    panneau) ; POST …/parts appelé à la confirmation « passe en premier » pour montrer « avant → après ». Le serveur
//    ne lit dans ce POST que `tiersPayantId`, `tierspayants` et `remiseId` (ni `valeur`, ni `taux`) : il n'est donc
//    appelé que si le prix de référence n'a pas changé (sinon l'aperçu serait faux) ; échec, 403, 404, hors ligne :
//    confirmation de la 5.20.0.
//  - 5.28.0 : réponse du serveur du 25/12/2026, en attendant ses corrections 1, 3 et 5 (proposées, pas encore livrées) :
//    autre assurance déjà en premier → ni POST …/parts ni question (refus local « X passe déjà en premier sur cette
//    ligne. ») ; 400 sur …/parts (correction 1) → motif affiché tel quel, sans montants ; prix ou taux modifié non
//    enregistré → question sans montants (pas de POST …/parts) ; après …/premier sans `parts` → un POST …/parts
//    (même corps, lecture seule) et `avant` affiché en « Répartition enregistrée » (`parts` de …/premier utilisé s'il
//    arrive un jour) ; `plafonne` est un indicateur de VENTE (« avant son plafond »).
// Journaux : ni nom de patient, ni numéro de bon, ni montant (rien n'est journalisé ici).
import 'package:prestige_vente_app/api/models/assurance_sale_summary.dart';
import 'package:prestige_vente_app/api/models/reference_tp.dart';
import 'package:prestige_vente_app/utils/constants.dart';
import 'package:prestige_vente_app/ventes/core/vente_gateway.dart';
import 'package:prestige_vente_app/ventes/core/vente_result.dart';

/// Clés des paramètres de l'officine (§ 3.1).
abstract final class ClesPrixReference {
  static const caisse = 'KEY_PRIX_REF_CAISSE';
  static const priseEnChargeTotale = 'KEY_PRISE_EN_CHARGE_TOTALE';
  static const baseParTp = 'KEY_PRIX_REF_BASE_PAR_TP';
}

/// Bornes du § 4.2 (les mêmes que le serveur, ReferenceCaisse).
abstract final class BornesPrixReference {
  static const valeurMini = 5;
  static const tauxMini = 5;
  static const tauxMaxi = 100;
}

/// Réglages lus à l'ouverture de l'écran de vente (aucun cache durable). Lecture impossible = fonction inactive.
class ReglagesPrixReference {
  final bool caisse;
  final bool priseEnChargeTotale;

  /// Chaque assurance calculée sur sa propre base : n'influe que sur les montants rendus, jamais utilisé pour calculer.
  final bool baseParTp;
  const ReglagesPrixReference({this.caisse = false, this.priseEnChargeTotale = false, this.baseParTp = false});

  static const inactifs = ReglagesPrixReference();
}

/// Réponse 200 d'une écriture (§ 3.3 / 3.4).
class ReponseSaisieReference {
  /// Net rendu par le serveur (même forme que net/assurance) ; null : absent.
  final AssuranceSaleSummary? net;

  /// Saisie enregistrée mais net non calculé : message à afficher, puis net redemandé par le chemin habituel.
  final String? msgNet;

  /// § 7 (en essai) : parts de chaque assurance sur la ligne ; null si le serveur ne les renvoie pas.
  final List<PartLigneTp>? parts;
  const ReponseSaisieReference({this.net, this.msgNet, this.parts});
}

/// Codes de refus propres à ces routes.
abstract final class RefusPrixReference {
  /// 403 : fonction inactive (KEY_PRIX_REF_CAISSE ou KEY_PRISE_EN_CHARGE_TOTALE à 0).
  static const inactive = 'prixRefInactive';

  /// 404 : route absente (serveur ancien).
  static const absente = 'prixRefAbsente';

  /// 401 : session absente.
  static const session = 'prixRefSession';

  static bool fonctionAbsente(VenteResult<dynamic> r) =>
      r is VenteRefused && (r.code == inactive || r.code == absente || r.code == VenteRefused.codeInterdit);
}

/// Accès serveur des prix de référence. Interface à part (comme [ClientVenteGateway]) : une passerelle qui ne
/// l'implémente pas n'affiche rien de cette fonction.
abstract class PrixReferenceGateway {
  /// GET v1/app-params/value/{clé} : true si `data` vaut "1" ; false sinon ou en cas d'échec (jamais d'exception).
  Future<bool> parametreActif(String cle);

  /// PUT v1/prix-reference/vente/{venteId}/ligne/{detailId}.
  Future<VenteResult<ReponseSaisieReference>> enregistrerReference({
    required String venteId,
    required String detailId,
    required String tiersPayantId,
    required int valeur,
    required int taux,
    required List<VenteTp> tierspayants,
  });

  /// PUT v1/prix-reference/vente/{venteId}/ligne/{detailId}/premier (même corps ; seul `tiersPayantId` compte).
  Future<VenteResult<ReponseSaisieReference>> passerEnPremier({
    required String venteId,
    required String detailId,
    required String tiersPayantId,
    required int valeur,
    required int taux,
    required List<VenteTp> tierspayants,
  });

  /// § 7 (en essai) : POST …/ligne/{detailId}/parts → (avant, parts) ; null si la route n'existe pas ou échoue.
  Future<({List<PartLigneTp> avant, List<PartLigneTp> parts})?> partsSiPremier({
    required String venteId,
    required String detailId,
    required String tiersPayantId,
    required int valeur,
    required List<VenteTp> tierspayants,
  });
}

/// 5.28.0 — réponse de POST …/ligne/{detailId}/parts : la répartition (`avant`, `parts`), ou le refus du serveur
/// (400, correction 1 proposée le 25/12/2026) dont le motif est affiché tel quel, sans montants.
class ApercuPremier {
  final ({List<PartLigneTp> avant, List<PartLigneTp> parts})? repartition;
  final String? refus;
  const ApercuPremier.repartition(({List<PartLigneTp> avant, List<PartLigneTp> parts}) this.repartition) : refus = null;
  const ApercuPremier.refus(String this.refus) : repartition = null;

  @override
  String toString() => refus != null ? 'ApercuPremier(refus)' : 'ApercuPremier(…)';
}

/// 5.28.0 — interface à part (comme [PrixReferenceGateway]) : une passerelle qui ne l'implémente pas garde la lecture
/// de la 5.21.0 ([PrixReferenceGateway.partsSiPremier], sans refus).
abstract class ApercuPremierGateway {
  /// POST …/ligne/{detailId}/parts (lecture seule) ; null si la route n'existe pas, échoue ou répond autre chose
  /// qu'un 200 lisible ou un 400.
  Future<ApercuPremier?> apercuPremier({
    required String venteId,
    required String detailId,
    required String tiersPayantId,
    required int valeur,
    required List<VenteTp> tierspayants,
  });
}

/// 5.28.0 — phrase ajoutée à la question « passe en premier » quand un prix ou un taux de référence vient d'être
/// modifié sans avoir été enregistré : le serveur établit l'aperçu avec les références ENREGISTRÉES, il n'est donc pas
/// demandé (aucun montant affiché).
const String montantsApresEnregistrement = 'Les montants seront affichés une fois le prix enregistré.';

/// 5.28.0 — refus local quand une AUTRE assurance passe déjà en premier sur la ligne (nom de l'organisme, `libelle`).
String dejaEnPremier(ReferenceTp autre) => '${autre.nom} passe déjà en premier sur cette ligne.';

/// Corps commun des écritures (§ 3.3) : `tierspayants` = TOUTES les assurances de la vente, comme net/assurance
/// (taux DE LA VENTE). `remiseId` null : comme le calcul habituel du net de l'application (POST net/assurance), le
/// serveur lit alors la remise posée sur la vente — mêmes montants que le chemin habituel.
Map<String, dynamic> corpsSaisieReference({
  required String tiersPayantId,
  required int valeur,
  required int taux,
  required List<VenteTp> tierspayants,
}) =>
    {
      'tiersPayantId': tiersPayantId,
      'valeur': valeur,
      'taux': taux,
      'remiseId': null,
      'tierspayants': [for (final tp in tierspayants) {'cmu': 'false', 'compteTp': tp.compteTp, 'numBon': tp.numBon, 'taux': tp.taux}],
    };

// ---------------------------------------------------------------------------------------------------------------
// Saisie : contrôle et plan d'envoi (pur)
// ---------------------------------------------------------------------------------------------------------------

/// Saisie d'une assurance dans le panneau (texte brut des deux champs).
typedef SaisieTp = ({String valeur, String taux});

int? _entier(String s) {
  final t = s.trim();
  if (t.isEmpty || !RegExp(r'^\d{1,9}$').hasMatch(t)) return null;
  return int.parse(t);
}

/// La saisie diffère-t-elle de ce qui est affiché par le serveur ? (champ vide = changé).
bool saisieModifiee(ReferenceTp ref, SaisieTp s) => s.valeur.trim() != '${ref.valeur}' || s.taux.trim() != '${ref.taux}';

/// Motif de refus d'une saisie modifiée (§ 4.2, mêmes textes que le serveur), ou null.
String? motifSaisie(SaisieTp s, {required int prixVente}) {
  final v = _entier(s.valeur), t = _entier(s.taux);
  if (v == null || t == null) {
    if (s.valeur.trim().isEmpty || s.taux.trim().isEmpty) return 'Le prix de référence et le taux sont obligatoires.';
    return 'Le prix de référence et le taux doivent être des nombres entiers.';
  }
  if (v < BornesPrixReference.valeurMini) {
    return 'Le prix de référence ($v) doit être d\'au moins ${BornesPrixReference.valeurMini}.';
  }
  if (prixVente > 0 && v > prixVente) {
    return 'Le prix de référence (${Constants.formatNumber(v)}) dépasse le prix de vente (${Constants.formatNumber(prixVente)}).';
  }
  if (t < BornesPrixReference.tauxMini || t > BornesPrixReference.tauxMaxi) {
    return 'Le taux ($t) doit être compris entre ${BornesPrixReference.tauxMini} et ${BornesPrixReference.tauxMaxi}.';
  }
  return null;
}

/// Une étape d'envoi : saisie (§ 3.3) ou « passe en premier » (§ 3.4).
class EtapeReference {
  final ReferenceTp ref;
  final bool premier;
  final int valeur;
  final int taux;
  const EtapeReference.saisie(this.ref, {required this.valeur, required this.taux}) : premier = false;
  const EtapeReference.premier(this.ref, {required this.valeur}) : premier = true, taux = 100;

  @override
  String toString() => premier ? 'premier(${ref.tpId})' : 'saisie(${ref.tpId}, $valeur, $taux)';
}

/// Plan d'envoi des assurances MODIFIÉES, dans l'ordre affiché, l'une après l'autre.
class PlanReference {
  final List<EtapeReference> etapes;

  /// Premier motif de refus local (rien n'est envoyé), préfixé du nom de l'assurance.
  final String? refus;

  /// Assurance à confirmer (taux mis à 100 avec KEY_PRISE_EN_CHARGE_TOTALE = 1) : rien n'est envoyé avant.
  final ReferenceTp? aConfirmer;
  const PlanReference({this.etapes = const [], this.refus, this.aConfirmer});

  bool get vide => etapes.isEmpty && refus == null;

  /// 5.28.0 (point 2) : un prix ou un taux modifié doit d'abord être enregistré (étape de saisie dans le plan) ; le
  /// serveur établit l'aperçu de POST …/parts avec les références ENREGISTRÉES : la question est posée sans montants.
  bool get referenceAEnregistrer => etapes.any((e) => !e.premier);
}

/// Construit le plan (§ 4, § 5.2, § 5.3) :
///  - valeur ET taux inchangés : rien (une valeur par défaut ne devient jamais une vraie référence) ;
///  - sinon `valeur` et `taux` partent ensemble par § 3.3 ;
///  - taux mis à 100 avec [priseEnChargeTotale] sur une assurance qui ne passe pas déjà en premier : confirmation ;
///    puis, si le prix a changé, § 3.3 avec le taux D'AVANT, et enfin `premier` (100 jamais envoyé par § 3.3) ;
///  - sans [priseEnChargeTotale], 100 est un taux comme un autre (§ 3.3).
PlanReference planReference(List<ReferenceTp> refs, Map<String, SaisieTp> saisies, {required int prixVente, required bool priseEnChargeTotale}) {
  final etapes = <EtapeReference>[];
  ReferenceTp? aConfirmer;
  for (final ref in refs) {
    final s = saisies[ref.tpId];
    if (s == null || !saisieModifiee(ref, s)) continue;
    final motif = motifSaisie(s, prixVente: prixVente);
    if (motif != null) return PlanReference(refus: refs.length > 1 ? '${ref.nom} : $motif' : motif);
    final v = _entier(s.valeur)!, t = _entier(s.taux)!;
    if (priseEnChargeTotale && t == 100 && !ref.premier && ref.taux != 100) {
      // 5.28.0 (réponse du serveur du 25/12/2026, point 1) : une autre assurance passe déjà en premier sur la ligne →
      // …/premier refusera ; ni question, ni aperçu, rien n'est envoyé.
      if (refs.where((x) => x.premier && x.tpId != ref.tpId).firstOrNull case final autre?) return PlanReference(refus: dejaEnPremier(autre));
      aConfirmer ??= ref;
      if (v != ref.valeur) etapes.add(EtapeReference.saisie(ref, valeur: v, taux: ref.taux));
      etapes.add(EtapeReference.premier(ref, valeur: v));
    } else {
      etapes.add(EtapeReference.saisie(ref, valeur: v, taux: t));
    }
  }
  return PlanReference(etapes: etapes, aConfirmer: aConfirmer);
}

// ---------------------------------------------------------------------------------------------------------------
// Textes
// ---------------------------------------------------------------------------------------------------------------

/// Petite ligne sous le produit (§ 5.1) ; null si toutes les assurances sont aux valeurs par défaut.
String? resumeReferences(List<ReferenceTp> refs) {
  final premier = refs.where((r) => r.premier).firstOrNull;
  final parts = <String>[
    if (premier != null) '${premier.nom} passe en premier',
    for (final r in refs)
      if (!r.defaut && !r.premier) '${r.nom} ${r.taux} % sur ${Constants.formatNumber(r.valeur)}',
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

/// § 7 : avertissement quand l'assurance saisie demande plus que ce qui reste de la ligne (montants du serveur).
String? avertissementParts(List<PartLigneTp>? parts, ReferenceTp ref, int taux, {bool avecNom = false}) {
  final p = parts?.where((x) => x.tiersPayantId == ref.tpId).firstOrNull;
  if (p == null || p.demande <= p.part) return null;
  final nom = avecNom ? '${ref.nom} : ' : '';
  final plafond = p.plafonne ? ' avant son plafond' : '';
  return '$nom$taux % demandé, soit ${Constants.formatNumber(p.demande)}, mais il ne reste que '
      '${Constants.formatNumber(p.part)} à payer sur cette ligne$plafond.';
}

/// § 7 : ce que la confirmation peut annoncer (« MUGEFCI ne paiera plus rien (800 avant) ») ; vide sans `parts`.
/// 5.21.0 : la confirmation affiche désormais [avantApresPremier] (toutes les assurances) ; gardée pour la 5.20.0.
List<String> effetsPremier(({List<PartLigneTp> avant, List<PartLigneTp> parts})? p, ReferenceTp choisie, List<ReferenceTp> refs) {
  if (p == null) return const [];
  final lignes = <String>[];
  for (final r in refs) {
    if (r.tpId == choisie.tpId) continue;
    final a = p.avant.where((x) => x.tiersPayantId == r.tpId).firstOrNull;
    final n = p.parts.where((x) => x.tiersPayantId == r.tpId).firstOrNull;
    if (a == null || n == null || n.part >= a.part) continue;
    lignes.add(n.part == 0
        ? '${r.nom} ne paiera plus rien (${Constants.formatNumber(a.part)} avant)'
        : '${r.nom} paiera ${Constants.formatNumber(n.part)} (${Constants.formatNumber(a.part)} avant)');
  }
  return lignes;
}

// ---------------------------------------------------------------------------------------------------------------
// 5.21.0 — répartition entre assurances (§ 7 livré dans la version commune du serveur, commit 3032e0de8)
// ---------------------------------------------------------------------------------------------------------------
//
// Le téléphone n'affiche QUE les montants rendus par le serveur : aucune soustraction, aucune somme, aucun
// pourcentage. Les fonctions ci-dessous ne font que ranger les éléments de `parts` / `avant` dans l'ordre des
// assurances affichées (appariement par `tiersPayantId` = `tpId`) et mettre les montants en forme.

/// Une assurance de la répartition rendue par le PUT de saisie (`parts`).
class LigneRepartition {
  final String tpId;
  final String nom;

  /// Montant demandé (sa base × son taux) et part obtenue, tels que rendus par le serveur.
  final int demande;
  final int part;

  /// Un plafond de l'assurance réduira encore sa part sur la vente.
  final bool plafonne;
  const LigneRepartition({required this.tpId, required this.nom, required this.demande, required this.part, this.plafonne = false});

  /// « 800 demandé, 200 pris en charge » (montants du serveur, sans calcul).
  String get montants => '${Constants.formatNumber(demande)} demandé, ${Constants.formatNumber(part)} pris en charge';

  @override
  String toString() => 'LigneRepartition(…)';
}

/// Répartition à afficher, dans l'ordre de [refs] ; vide si `parts` est absent, vide, ou ne cite aucune assurance de
/// la ligne (affichage simple de la 5.20.0).
List<LigneRepartition> repartitionAffichee(List<PartLigneTp>? parts, List<ReferenceTp> refs) {
  if (parts == null || parts.isEmpty) return const [];
  return [
    for (final r in refs)
      if (parts.where((p) => p.tiersPayantId == r.tpId).firstOrNull case final p?)
        LigneRepartition(tpId: r.tpId, nom: r.nom, demande: p.demande, part: p.part, plafonne: p.plafonne),
  ];
}

/// Une assurance dans la confirmation « passe en premier » : ce qu'elle paie aujourd'hui (`avant`) et ce qu'elle
/// paierait (`parts`), tels que rendus par POST …/parts.
class LigneAvantApres {
  final String tpId;
  final String nom;
  final int avant;
  final int apres;
  const LigneAvantApres({required this.tpId, required this.nom, required this.avant, required this.apres});

  @override
  String toString() => 'LigneAvantApres(…)';
}

/// « Avant → après » de chaque assurance de la ligne, dans l'ordre de [refs] ; vide sans réponse exploitable (la
/// confirmation reste alors exactement celle de la 5.20.0). Une assurance absente de `avant` OU de `parts` est omise ;
/// si aucune n'est dans les deux, rien n'est affiché.
List<LigneAvantApres> avantApresPremier(({List<PartLigneTp> avant, List<PartLigneTp> parts})? p, List<ReferenceTp> refs) {
  if (p == null || p.avant.isEmpty || p.parts.isEmpty) return const [];
  return [
    for (final r in refs)
      if ((p.avant.where((x) => x.tiersPayantId == r.tpId).firstOrNull, p.parts.where((x) => x.tiersPayantId == r.tpId).firstOrNull)
          case (final a?, final n?))
        LigneAvantApres(tpId: r.tpId, nom: r.nom, avant: a.part, apres: n.part),
  ];
}
