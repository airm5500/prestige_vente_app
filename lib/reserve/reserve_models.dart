// lib/reserve/reserve_models.dart
// Modèles du menu « Réserve » (routes v1/reserve et v1/suggestion-reserve de Prestige).
//
// ATTENTION au vocabulaire du serveur, inversé par rapport à l'intuition :
//   catégorie RESERVE = « réappro réserve »  = RAYON → RÉSERVE (on range le surplus du rayon en réserve) ;
//   catégorie RAYON   = « réappro rayon »    = RÉSERVE → RAYON (on regarnit le rayon depuis la réserve).
// L'application n'affiche jamais « RESERVE » / « RAYON » seuls : toujours le sens physique (« Rayon → Réserve »).
import 'package:prestige_vente_app/serveur/json_tolerant.dart';

/// Sens physique d'un réappro.
enum SensReserve {
  /// Catégorie serveur RESERVE : rayon → réserve.
  versReserve,

  /// Catégorie serveur RAYON : réserve → rayon.
  versRayon;

  /// Valeur `categorie` attendue par le serveur.
  String get categorieApi => this == versReserve ? 'RESERVE' : 'RAYON';

  /// Lecture d'une catégorie serveur : comme le serveur (normaliserCategorie), tout ce qui n'est pas RESERVE est RAYON.
  static SensReserve depuisCategorie(Object? categorie) => txt(categorie).toUpperCase() == 'RESERVE' ? versReserve : versRayon;

  /// 5.11.0 : sens ANNONCÉ par le serveur (`str_CATEGORIE` exactement RESERVE ou RAYON, casse et espaces ignorés) ;
  /// null si la catégorie est absente ou inconnue (le libellé neutre « Traiter » est alors gardé).
  static SensReserve? declare(Object? categorie) => switch (txt(categorie).trim().toUpperCase()) {
        'RESERVE' => versReserve,
        'RAYON' => versRayon,
        _ => null,
      };

  /// Sens affiché partout.
  String get fleche => this == versReserve ? 'Rayon → Réserve' : 'Réserve → Rayon';

  /// Ce que fait le préparateur.
  String get action => this == versReserve ? 'Ranger le surplus du rayon en réserve' : 'Regarnir le rayon depuis la réserve';

  /// Nom de l'opération dans Prestige (pour faire le lien avec l'écran web).
  String get nomPrestige => this == versReserve ? 'Réappro RÉSERVE' : 'Réappro RAYON';

  /// D'où sortent les boîtes.
  String get source => this == versReserve ? 'rayon' : 'réserve';

  /// Où vont les boîtes.
  String get destination => this == versReserve ? 'réserve' : 'rayon';
}

/// Origine d'une suggestion.
enum OrigineSuggestion {
  manuelle,
  automatique,
  autre;

  static OrigineSuggestion lire(Object? v) => switch (txt(v).toUpperCase()) {
        'MANUELLE' => manuelle,
        'AUTOMATIQUE' => automatique,
        _ => autre,
      };

  String get libelle => switch (this) {
        manuelle => 'Manuelle',
        automatique => 'Automatique',
        autre => 'Système',
      };
}

/// Produit suivi en réserve (GET v1/reserve/articles).
class ArticleReserve {
  final String familleId;
  final String cip;
  final String nom;
  final String zone;
  final int stockRayon;
  final int stockReserve;
  final int? seuilReserve;
  final int? seuilMiniRayon;
  final int? qteSuggeree;

  /// 5.6.0 : code géographique de l'article dans la RÉSERVE (`str_CODE_GEO_ARTICLE_RESERVE`, fiche article du web,
  /// demande 74). null : le serveur n'envoie pas le champ (rien n'est affiché) ; '' : envoyé mais non renseigné.
  final String? emplacementReserve;

  const ArticleReserve({
    required this.familleId,
    required this.cip,
    required this.nom,
    this.zone = '',
    required this.stockRayon,
    required this.stockReserve,
    this.seuilReserve,
    this.seuilMiniRayon,
    this.qteSuggeree,
    this.emplacementReserve,
  });

  factory ArticleReserve.fromJson(Map<String, dynamic> j) => ArticleReserve(
        familleId: txt(j['lg_FAMILLE_ID']),
        cip: txt(j['int_CIP']),
        nom: txtOuNull(j['str_NAME']) ?? txt(j['str_DESCRIPTION']),
        zone: txt(j['lg_ZONE_GEO_ID']),
        stockRayon: entier0(j['int_STOCK_RAYON']),
        stockReserve: entier0(j['int_STOCK_RESERVE']),
        seuilReserve: entier(j['int_SEUIL_RESERVE']),
        seuilMiniRayon: entier(j['int_SEUIL_MINI_RAYON']),
        qteSuggeree: entier(j['int_QTE_SUGGEREE']),
        emplacementReserve: emplacementReserveDe(j),
      );

  /// Stock d'où partent les boîtes.
  int disponible(SensReserve sens) => sens == SensReserve.versReserve ? stockRayon : stockReserve;
}

/// 5.6.0 (demande 74) : noms acceptés pour le code géographique de la réserve (le premier est celui demandé au serveur :
/// la colonne `t_famille.str_CODE_GEO_ARTICLE_RESERVE`, migration V6.9.78). 5.6.1 : livré sous ce premier nom
/// (integration 936be80, GET v1/reserve/articles et lignes des suggestions ; trim, "" si vide).
const clesEmplacementReserve = ['str_CODE_GEO_ARTICLE_RESERVE', 'str_CODE_GEO_RESERVE', 'code_geo_reserve'];

/// Code géographique de la réserve d'une ligne JSON ; null si aucun des champs n'est présent (serveur sans la demande
/// 74), '' si présent mais vide.
String? emplacementReserveDe(Map<String, dynamic> j) {
  for (final k in clesEmplacementReserve) {
    if (j.containsKey(k)) return txt(j[k]);
  }
  return null;
}

/// 5.6.0 : emplacement rayon d'une ligne de suggestion (`lg_ZONE_GEO_ID` : libellé de la zone, comme les articles) ;
/// null si absent (serveur sans la demande 74). 5.6.1 : demande 74 livrée (integration 936be80) : les lignes de
/// GET {id}, PUT {id}/ouvrir, GET {id}/compte-rendu, PUT {id}/traiter et PUT {id}/reessayer portent `lg_ZONE_GEO_ID`
/// ("" : pas de zone rayon, rien d'affiché) et `str_CODE_GEO_ARTICLE_RESERVE` ("" : « Réserve : non renseigné ») ;
/// GET {id}/compte-rendu n'est pas lue par l'application (même forme que la réponse de traiter / reessayer).
String? emplacementRayonDe(Map<String, dynamic> j) => j.containsKey('lg_ZONE_GEO_ID') ? txt(j['lg_ZONE_GEO_ID']) : null;

/// Page d'articles (`{total, results}`).
class PageArticles {
  final List<ArticleReserve> articles;
  final int total;
  const PageArticles(this.articles, this.total);

  factory PageArticles.fromJson(Map<String, dynamic> j) {
    final l = [for (final o in objets(j['results'] ?? j['data'])) ArticleReserve.fromJson(o)]..removeWhere((a) => a.familleId.isEmpty);
    return PageArticles(l, entier(j['total']) ?? l.length);
  }
}

/// Motif d'une suggestion (obligatoire à la création).
class MotifReserve {
  final int id;
  final String libelle;
  final String categorie;
  const MotifReserve({required this.id, required this.libelle, this.categorie = ''});

  static MotifReserve? fromJson(Map<String, dynamic> j) {
    final id = entier(j['id']);
    if (id == null) return null;
    return MotifReserve(id: id, libelle: txtOuNull(j['libelle']) ?? 'Motif $id', categorie: txt(j['categorie']));
  }
}

/// Statuts d'une suggestion.
class StatutSuggestion {
  StatutSuggestion._();
  static const aTraiter = 'A_TRAITER';
  static const enCours = 'EN_COURS';
  static const traitee = 'TRAITEE';
  static const supprimee = 'SUPPRIMEE';
  static const annulee = 'ANNULEE';

  static String libelle(String s) => switch (s) {
        aTraiter => 'À traiter',
        enCours => 'En cours',
        traitee => 'Traitée',
        supprimee => 'Supprimée',
        annulee => 'Annulée',
        _ => s.isEmpty ? 'Inconnu' : s,
      };
}

/// En-tête d'une suggestion.
class EnteteSuggestion {
  final String id;
  final String ref;
  final SensReserve sens;
  final OrigineSuggestion origine;
  final String statut;
  final String commentaire;
  final int? motifId;
  final String motifLibelle;
  final String createur;
  final String traitant;
  final String dateCreation;
  final String dateTraitement;
  final int nbProduits;

  /// 5.6.0 : contrôle d'une suggestion TRAITÉE (onglet Suggestions du web, migration V6.5.17) : qui, quand,
  /// observation facultative.
  final String controleur;
  final String dateControle;
  final String observationControle;
  final bool controlee;

  /// 5.11.0 : sens lu tel quel dans `str_CATEGORIE` (null : absent ou inconnu) ; [sens] garde la lecture du serveur
  /// (tout ce qui n'est pas RESERVE est RAYON) pour le mouvement, [sensDeclare] décide seulement des libellés.
  final SensReserve? sensDeclare;

  const EnteteSuggestion({
    required this.id,
    required this.ref,
    required this.sens,
    required this.origine,
    required this.statut,
    this.commentaire = '',
    this.motifId,
    this.motifLibelle = '',
    this.createur = '',
    this.traitant = '',
    this.dateCreation = '',
    this.dateTraitement = '',
    this.nbProduits = 0,
    this.controleur = '',
    this.dateControle = '',
    this.observationControle = '',
    this.controlee = false,
    this.sensDeclare,
  });

  factory EnteteSuggestion.fromJson(Map<String, dynamic> j) => EnteteSuggestion(
        id: txt(j['lg_SUGGESTION_RESERVE_ID']),
        ref: txt(j['str_REF']),
        sens: SensReserve.depuisCategorie(j['str_CATEGORIE']),
        origine: OrigineSuggestion.lire(j['str_ORIGINE']),
        statut: txt(j['str_STATUT']).toUpperCase(),
        commentaire: txt(j['str_COMMENTAIRE']),
        motifId: entier(j['motif_id']),
        motifLibelle: txt(j['motif_libelle']),
        createur: txt(j['str_USER_CREATEUR']),
        traitant: txt(j['str_USER_TRAITANT']),
        dateCreation: txt(j['dt_CREATED']),
        dateTraitement: txt(j['dt_TRAITEE']),
        nbProduits: entier0(j['nb_produits']),
        controleur: txt(j['str_USER_CONTROLE']),
        dateControle: txt(j['dt_CONTROLE']),
        observationControle: txt(j['str_OBSERVATION_CONTROLE']),
        // Comme le serveur (bl_CONTROLEE = dt_CONTROLE non nul) ; une date seule suffit (champ absent).
        controlee: booleen(j['bl_CONTROLEE']) || txt(j['dt_CONTROLE']).isNotEmpty,
        sensDeclare: SensReserve.declare(j['str_CATEGORIE']),
      );

  /// Encore à traiter (A_TRAITER ou EN_COURS).
  bool get ouverte => statut == StatutSuggestion.aTraiter || statut == StatutSuggestion.enCours;

  /// 5.6.0 : contrôle possible, comme l'icône du web : suggestion TRAITÉE pas encore contrôlée (le premier contrôleur
  /// n'est jamais remplacé).
  bool get aControler => statut == StatutSuggestion.traitee && !controlee;

  /// « Contrôlée par X le Y — observation », comme la bulle du web.
  String get texteControle => controlee
      ? 'Contrôlée par ${controleur.isEmpty ? '—' : controleur}${dateControle.isEmpty ? '' : ' le $dateControle'}'
          '${observationControle.isEmpty ? '' : ' — $observationControle'}'
      : (statut == StatutSuggestion.traitee ? 'À contrôler' : '');
}

/// États d'une ligne.
class EtatLigne {
  EtatLigne._();
  static const proposee = 'PROPOSEE';
  static const modifiee = 'MODIFIEE';
  static const traitee = 'TRAITEE';
  static const echec = 'ECHEC';
  static const supprimee = 'SUPPRIMEE';
  static const annulee = 'ANNULEE';

  static String libelle(String e) => switch (e) {
        proposee => 'Proposée',
        modifiee => 'Vérifiée',
        traitee => 'Déplacée',
        echec => 'En échec',
        supprimee => 'Retirée',
        annulee => 'Annulée',
        _ => e.isEmpty ? '—' : e,
      };
}

/// Ligne d'une suggestion.
class LigneSuggestion {
  final String detailId;
  final String familleId;
  final String cip;
  final String nom;
  final int qteProposee;
  final int? qteRetenue;
  final int qteDeplacee;
  final int stockRayonCreation;
  final int stockReserveCreation;
  final int? stockRayonActuel;
  final int? stockReserveActuel;
  final int? propositionActuelle;
  final String formule;
  final String etat;
  final String codeEchec;
  final String motifLigne;

  /// Raison de non-traitement (compte rendu seulement).
  final String raison;

  /// 5.6.0 : emplacements (null : non envoyés par le serveur, rien d'affiché).
  final String? emplacementRayon;
  final String? emplacementReserve;

  const LigneSuggestion({
    required this.detailId,
    required this.familleId,
    required this.cip,
    required this.nom,
    required this.qteProposee,
    this.qteRetenue,
    this.qteDeplacee = 0,
    this.stockRayonCreation = 0,
    this.stockReserveCreation = 0,
    this.stockRayonActuel,
    this.stockReserveActuel,
    this.propositionActuelle,
    this.formule = '',
    this.etat = '',
    this.codeEchec = '',
    this.motifLigne = '',
    this.raison = '',
    this.emplacementRayon,
    this.emplacementReserve,
  });

  factory LigneSuggestion.fromJson(Map<String, dynamic> j) => LigneSuggestion(
        detailId: txt(j['lg_SUGGESTION_RESERVE_DETAIL_ID']),
        familleId: txt(j['lg_FAMILLE_ID']),
        cip: txt(j['int_CIP']),
        nom: txt(j['str_NAME']),
        qteProposee: entier0(j['int_QTE_PROPOSEE']),
        qteRetenue: entier(j['int_QTE_RETENUE']),
        qteDeplacee: entier0(j['int_QTE_DEPLACEE']),
        stockRayonCreation: entier0(j['int_STOCK_RAYON']),
        stockReserveCreation: entier0(j['int_STOCK_RESERVE']),
        stockRayonActuel: entier(j['int_STOCK_RAYON_ACTUEL']),
        stockReserveActuel: entier(j['int_STOCK_RESERVE_ACTUEL']),
        propositionActuelle: entier(j['int_PROPOSITION_ACTUELLE']),
        formule: txt(j['str_FORMULE']),
        etat: txt(j['str_ETAT']).toUpperCase(),
        codeEchec: txt(j['str_CODE_ECHEC']),
        motifLigne: txt(j['str_MOTIF_LIGNE']),
        raison: txt(j['str_RAISON']),
        emplacementRayon: emplacementRayonDe(j),
        emplacementReserve: emplacementReserveDe(j),
      );

  /// Quantité qui sera déplacée au traitement (retenue, sinon proposée) — comme le serveur.
  int get qteATraiter => qteRetenue ?? qteProposee;

  /// Stock rayon à afficher (actuel si connu).
  int get stockRayon => stockRayonActuel ?? stockRayonCreation;

  /// Stock réserve à afficher (actuel si connu).
  int get stockReserve => stockReserveActuel ?? stockReserveCreation;

  /// Stock d'où partent les boîtes.
  int disponible(SensReserve sens) => sens == SensReserve.versReserve ? stockRayon : stockReserve;

  /// La quantité peut encore être changée (ni déplacée, ni annulée, ni retirée).
  bool get modifiable => etat != EtatLigne.traitee && etat != EtatLigne.annulee && etat != EtatLigne.supprimee;

  /// Sera prise par « Traiter » (même règle que le serveur : estTraitable).
  bool get traitable => modifiable && qteATraiter > 0;

  LigneSuggestion avecQuantite(int qte) => LigneSuggestion(
        detailId: detailId,
        familleId: familleId,
        cip: cip,
        nom: nom,
        qteProposee: qteProposee,
        qteRetenue: qte,
        qteDeplacee: qteDeplacee,
        stockRayonCreation: stockRayonCreation,
        stockReserveCreation: stockReserveCreation,
        stockRayonActuel: stockRayonActuel,
        stockReserveActuel: stockReserveActuel,
        propositionActuelle: propositionActuelle,
        formule: formule,
        etat: EtatLigne.modifiee,
        codeEchec: codeEchec,
        motifLigne: motifLigne,
        emplacementRayon: emplacementRayon,
        emplacementReserve: emplacementReserve,
      );

  /// 5.6.0 : emplacements connus par l'article (GET v1/reserve/articles) quand la ligne ne les porte pas.
  LigneSuggestion avecEmplacements({String? rayon, String? reserve}) => LigneSuggestion(
        detailId: detailId,
        familleId: familleId,
        cip: cip,
        nom: nom,
        qteProposee: qteProposee,
        qteRetenue: qteRetenue,
        qteDeplacee: qteDeplacee,
        stockRayonCreation: stockRayonCreation,
        stockReserveCreation: stockReserveCreation,
        stockRayonActuel: stockRayonActuel,
        stockReserveActuel: stockReserveActuel,
        propositionActuelle: propositionActuelle,
        formule: formule,
        etat: etat,
        codeEchec: codeEchec,
        motifLigne: motifLigne,
        raison: raison,
        emplacementRayon: emplacementRayon ?? rayon,
        emplacementReserve: emplacementReserve ?? reserve,
      );
}

/// Suggestion ouverte pour traitement (PUT {id}/ouvrir) : prend le verrou si personne ne l'occupe.
class SuggestionOuverte {
  final EnteteSuggestion entete;
  final List<LigneSuggestion> lignes;

  /// Saisie et traitement possibles (verrou détenu, suggestion non close).
  final bool modifiable;
  final String verrouPar;
  final String verrouDepuis;
  final String motifLectureSeule;

  const SuggestionOuverte({
    required this.entete,
    required this.lignes,
    required this.modifiable,
    this.verrouPar = '',
    this.verrouDepuis = '',
    this.motifLectureSeule = '',
  });

  factory SuggestionOuverte.fromJson(Map<String, dynamic> j) => SuggestionOuverte(
        entete: EnteteSuggestion.fromJson(objet(j['entete'])),
        lignes: [for (final o in objets(j['lignes'])) LigneSuggestion.fromJson(o)],
        // Absent (ancienne réponse « détail ») : prudence, lecture seule.
        modifiable: booleen(j['modifiable']),
        verrouPar: txt(j['verrou_par']),
        verrouDepuis: txt(j['verrou_depuis']),
        motifLectureSeule: txt(j['motif_lecture_seule']),
      );

  /// Occupée par un autre utilisateur (verrou de 20 min côté serveur).
  bool get occupeeParAutre => !modifiable && verrouPar.isNotEmpty;

  SuggestionOuverte avecLignes(List<LigneSuggestion> l) => SuggestionOuverte(
      entete: entete, lignes: l, modifiable: modifiable, verrouPar: verrouPar, verrouDepuis: verrouDepuis, motifLectureSeule: motifLectureSeule);
}

/// Compte rendu d'un traitement (PUT {id}/traiter, {id}/reessayer).
class CompteRendu {
  final EnteteSuggestion entete;
  final int totalDemande;
  final int totalReussi;
  final int totalEchoue;
  final int totalSupprime;
  final int totalIgnore;
  final List<LigneSuggestion> traites;
  final List<LigneSuggestion> nonTraites;
  final bool relancable;

  const CompteRendu({
    required this.entete,
    this.totalDemande = 0,
    this.totalReussi = 0,
    this.totalEchoue = 0,
    this.totalSupprime = 0,
    this.totalIgnore = 0,
    this.traites = const [],
    this.nonTraites = const [],
    this.relancable = false,
  });

  factory CompteRendu.fromJson(Map<String, dynamic> j) => CompteRendu(
        entete: EnteteSuggestion.fromJson(objet(j['entete'])),
        totalDemande: entier0(j['total_demande']),
        totalReussi: entier0(j['total_reussi']),
        totalEchoue: entier0(j['total_echoue']),
        totalSupprime: entier0(j['total_supprime']),
        totalIgnore: entier0(j['total_ignore']),
        traites: [for (final o in objets(j['articles_traites'])) LigneSuggestion.fromJson(o)],
        nonTraites: [for (final o in objets(j['articles_non_traites'])) LigneSuggestion.fromJson(o)],
        relancable: booleen(j['relancable']),
      );

  /// Boîtes réellement déplacées.
  int get boitesDeplacees => traites.fold(0, (s, l) => s + l.qteDeplacee);
}

/// Réponse de POST creer.
class ResultatCreation {
  final String id;
  final String ref;
  final int lignes;
  final int ignorees;
  final String message;
  const ResultatCreation({required this.id, this.ref = '', this.lignes = 0, this.ignorees = 0, this.message = ''});

  factory ResultatCreation.fromJson(Map<String, dynamic> j) => ResultatCreation(
        id: txt(j['lg_SUGGESTION_RESERVE_ID']),
        ref: txt(j['str_REF']),
        lignes: entier0(j['lignes']),
        ignorees: entier0(j['ignorees']),
        message: txt(j['message']),
      );
}

/// Ligne du panier d'un réappro manuel (avant création de la suggestion).
class LignePanier {
  final ArticleReserve article;
  final int quantite;
  const LignePanier(this.article, this.quantite);
}

/// 5.6.0 : page de suggestions (GET v1/suggestion-reserve/liste : `{total, results}`).
class PageSuggestions {
  final List<EnteteSuggestion> suggestions;
  final int total;
  const PageSuggestions(this.suggestions, this.total);

  factory PageSuggestions.fromJson(Map<String, dynamic> j) {
    final l = [for (final o in objets(j['results'])) EnteteSuggestion.fromJson(o)]..removeWhere((s) => s.id.isEmpty);
    return PageSuggestions(l, entier(j['total']) ?? l.length);
  }
}

/// 5.6.0 : réponse de PUT v1/suggestion-reserve/{id}/controler (`{success, str_USER_CONTROLE, dt_CONTROLE, message}`).
class ResultatControle {
  final String controleur;
  final String date;
  final String message;
  const ResultatControle({this.controleur = '', this.date = '', this.message = ''});

  factory ResultatControle.fromJson(Map<String, dynamic> j) =>
      ResultatControle(controleur: txt(j['str_USER_CONTROLE']), date: txt(j['dt_CONTROLE']), message: txt(j['message']));
}
