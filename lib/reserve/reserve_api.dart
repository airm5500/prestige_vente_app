// lib/reserve/reserve_api.dart
// Routes du menu « Réserve » (serveur Prestige, aucune modification côté serveur) :
//   GET  reserve/articles?search_value=&str_TYPE_TRANSACTION=&start=&limit=   produits suivis en réserve + stocks
//   GET  suggestion-reserve/motifs?categorie=RESERVE|RAYON                   motifs (tableau nu)
//   GET  suggestion-reserve/en-attente?limit=                                 suggestions A_TRAITER / EN_COURS
//        (filtrées sur l'emplacement de l'utilisateur, contrairement à « liste »)
//   POST suggestion-reserve/creer {categorie, motifId, commentaire, items}   NON idempotente (2 envois = 2 suggestions)
//   PUT  suggestion-reserve/{id}/ouvrir                                       détail + verrou (20 min)
//   PUT  suggestion-reserve/{id}/liberer                                      rend la suggestion aux autres
//   PUT  suggestion-reserve/ligne/{detailId}/quantite {int_QTE}               quantité retenue (aucun stock ne bouge)
//   DELETE suggestion-reserve/ligne/{detailId}?motif=                         retire la ligne
//   PUT  suggestion-reserve/{id}/traiter | reessayer                          DÉPLACE LE STOCK, renvoie le compte rendu
//   GET  roles/est-admin                                                      {authorize} : profil administrateur
// 5.6.0 — contrôle des suggestions traitées, comme l'onglet Suggestions du web (SuggestionsGrid.onControler) :
//   GET  suggestion-reserve/liste?statut=TRAITEE&controle=N|O&categorie=&start=&limit=   {total, results}
//   GET  suggestion-reserve/{id}                                              détail en lecture (aucun verrou)
//   PUT  suggestion-reserve/{id}/controler {observation}                      « le déplacement a bien été réalisé »
//        (TRAITEE seulement, jamais deux fois : refus {success:false, message} affiché tel quel ; droits du web :
//        P_TRAITER_RESERVE ou P_SM_RESERVE, et P_RESERVE_SUGGESTION) ; aucun stock ne bouge
// 5.8.0 — contrôle PAR POINTAGE (plan du serveur du 03/12, point 2 ; lib/reserve/reserve_pointage.dart) :
//   GET  suggestion-reserve/{id}/pointage                                     écran de pointage, puis rapport
//   PUT  suggestion-reserve/{id}/controler {observation, lignes:[{lg_SUGGESTION_RESERVE_DETAIL_ID, int_STOCK_REEL}]}
//   Serveur sans la route (404) : l'ancien contrôle par observation, inchangé.
// 5.10.0 — demande 81 (lib/reception/mouvements_pointage.dart) :
//   GET  suggestion-reserve/{id}/mouvements?depuis=&detailId=                 quantités vendue et entrée (destination)
//   Seulement si l'entête du pointage annonce `mouvements: true` ; tout échec : indicateurs masqués.
// Aucun mouvement direct (assort / reassort) : décision du pharmacien, tout passe par une suggestion.
// 4.12.0 (demande 60) : sans le droit P_RESERVE_SUGGESTION, toutes les routes ci-dessus sauf `creer` et `motifs`
// répondent 403 {interdit:true, msg:"Droit manquant : Voir les suggestions de réserve"} : message du serveur affiché,
// jamais de déconnexion, et les suggestions ne sont plus proposées (DroitsModules.suggestionsRefusees).
import 'package:prestige_vente_app/droits/droits_modules.dart';
import 'package:prestige_vente_app/reception/mouvements_pointage.dart';
import 'package:prestige_vente_app/reserve/reserve_models.dart';
import 'package:prestige_vente_app/reserve/reserve_pointage.dart';
import 'package:prestige_vente_app/reserve/reserve_regles.dart';
import 'package:prestige_vente_app/serveur/client_prestige.dart';
import 'package:prestige_vente_app/serveur/json_tolerant.dart';

/// 4.12.0 (demande 60) : refus 403 `interdit` du droit « Voir les suggestions de réserve » (et non « Traiter la
/// réserve », contrôlé avant lui sur les actions).
bool refusVoirSuggestions(Object e) =>
    e is ErreurHttp && e.droitManquant && (e.detail ?? '').toLowerCase().contains('suggestions de réserve');

/// 5.8.0 : serveur sans GET {id}/pointage (antérieur au plan du 03/12) : l'ancien contrôle par observation est gardé.
bool routePointageAbsente(Object? e) => e is ErreurHttp && (e.status == 404 || e.status == 405);

/// Refus d'un droit (403 `interdit`) : « Réessayer » n'y changerait rien.
bool estDroitManquant(Object? e) => e is ErreurHttp && e.droitManquant;

class ReserveApi {
  final ClientPrestige client;
  ReserveApi(this.client);

  /// Route des suggestions soumise au droit « Voir les suggestions de réserve » : un refus de ce droit est constaté
  /// (les suggestions ne sont plus proposées), puis relancé tel quel pour l'affichage.
  Future<T> _voir<T>(Future<T> Function() appel) async {
    try {
      return await appel();
    } catch (e) {
      if (refusVoirSuggestions(e)) DroitsModules.instance.suggestionsRefusees();
      rethrow;
    }
  }

  /// Produits suivis en réserve. [type] : '' (tous), 'REAPPRO' (rayon au-dessus du seuil réserve),
  /// 'REASSORT_RAYON' (rayon sous le seuil mini et réserve > 0).
  Future<PageArticles> articles(String recherche, {String type = '', int start = 0, int limit = 30}) async =>
      PageArticles.fromJson(await client.get('/reserve/articles', {
        'search_value': recherche.trim(),
        'str_TYPE_TRANSACTION': type,
        'start': start,
        'limit': limit,
      }));

  /// Produits que le serveur propose pour ce sens (onglets REAPPRO / REASSORT RAYON du web).
  Future<PageArticles> articlesProposes(SensReserve sens, {int limit = 100}) =>
      articles('', type: sens == SensReserve.versReserve ? 'REAPPRO' : 'REASSORT_RAYON', limit: limit);

  /// Article suivi en réserve correspondant exactement à un produit choisi dans la recherche de l'application.
  /// Null : le produit n'est pas suivi en réserve sur cet emplacement.
  Future<ArticleReserve?> articleDuProduit({required String familleId, required String cip}) async {
    final p = await articles(cip.isNotEmpty ? cip : familleId, limit: 50);
    for (final a in p.articles) {
      if (a.familleId == familleId) return a;
    }
    return null;
  }

  Future<List<MotifReserve>> motifs(SensReserve sens) async {
    final l = await client.getListe('/suggestion-reserve/motifs', {'categorie': sens.categorieApi});
    return [
      for (final o in objets(l))
        if (MotifReserve.fromJson(o) case final m?) m,
    ];
  }

  /// Suggestions encore à traiter sur l'emplacement de l'utilisateur.
  Future<List<EnteteSuggestion>> enAttente({int limit = 200}) async {
    final j = await _voir(() => client.get('/suggestion-reserve/en-attente', {'limit': limit}));
    return [for (final o in objets(j['results'])) EnteteSuggestion.fromJson(o)]..removeWhere((s) => s.id.isEmpty);
  }

  /// Création (NON idempotente) : à n'appeler qu'une fois par panier ; un délai dépassé après l'envoi lève
  /// [ServeurInjoignable] avec `resultatIncertain` (ne pas renvoyer : relire [enAttente]).
  Future<ResultatCreation> creer(SensReserve sens, int motifId, String commentaire, List<LignePanier> panier) async {
    final r = ResultatCreation.fromJson(
        await client.post('/suggestion-reserve/creer', corpsCreation(sens, motifId, commentaire, panier), idempotent: false));
    if (r.id.isEmpty) throw const ReponseIllisible();
    return r;
  }

  Future<SuggestionOuverte> ouvrir(String id) async =>
      SuggestionOuverte.fromJson(await _voir(() => client.put('/suggestion-reserve/${Uri.encodeComponent(id)}/ouvrir')));

  /// Libère le verrou (sans erreur : appelé en quittant l'écran).
  Future<void> liberer(String id) async {
    try {
      await client.put('/suggestion-reserve/${Uri.encodeComponent(id)}/liberer');
    } catch (_) {
      // Le verrou expire seul au bout de 20 minutes.
    }
  }

  /// Enregistre la quantité retenue d'une ligne (> 0 ; pour retirer une ligne : [retirerLigne]).
  Future<int> majQuantite(String detailId, int quantite) async {
    if (quantite <= 0) throw const RefusMetier('La quantité doit être supérieure à 0.');
    final j = await _voir(() => client.put('/suggestion-reserve/ligne/${Uri.encodeComponent(detailId)}/quantite', {'int_QTE': quantite}));
    return entier(j['int_QTE_RETENUE']) ?? quantite;
  }

  Future<void> retirerLigne(String detailId, {String motif = 'Retirée depuis le mobile'}) async {
    await _voir(() => client.delete('/suggestion-reserve/ligne/${Uri.encodeComponent(detailId)}', {'motif': motif}));
  }

  /// Traitement : déplace réellement le stock (sûr en cas de double envoi côté serveur : les lignes déjà
  /// traitées sont exclues).
  Future<CompteRendu> traiter(String id) async =>
      CompteRendu.fromJson(await _voir(() => client.put('/suggestion-reserve/${Uri.encodeComponent(id)}/traiter')));

  /// 5.6.0 : suggestions TRAITÉES à contrôler ([controlees] faux, filtre « À contrôler » du web) ou déjà contrôlées
  /// (vrai, « Contrôlées »), plus récentes d'abord ; [sens] null : les deux sens.
  Future<PageSuggestions> suggestionsControle({required bool controlees, SensReserve? sens, int start = 0, int limit = 30}) async =>
      PageSuggestions.fromJson(await _voir(() => client.get('/suggestion-reserve/liste', {
            'statut': StatutSuggestion.traitee,
            'controle': controlees ? 'O' : 'N',
            'categorie': sens?.categorieApi ?? '',
            'start': start,
            'limit': limit,
          })));

  /// 5.6.0 : détail d'une suggestion en LECTURE (GET {id}) : ni verrou ni écriture.
  Future<SuggestionOuverte> detail(String id) async {
    final j = await _voir(() => client.get('/suggestion-reserve/${Uri.encodeComponent(id)}'));
    return SuggestionOuverte.fromJson({...j, 'modifiable': false});
  }

  /// 5.6.0 : contrôle d'une suggestion traitée (observation facultative, 500 caractères comme la colonne).
  Future<ResultatControle> controler(String id, {String observation = ''}) async {
    final o = observation.trim();
    return ResultatControle.fromJson(await _voir(() => client.put(
        '/suggestion-reserve/${Uri.encodeComponent(id)}/controler', {'observation': o.length > 500 ? o.substring(0, 500) : o})));
  }

  /// 5.8.0 : écran de pointage du contrôle (avant le contrôle : stock théorique de la destination MAINTENANT) ou
  /// rapport (après). Serveur sans la route : [ErreurHttp] 404 ([routePointageAbsente]).
  Future<PointageSuggestion> pointage(String id) async =>
      PointageSuggestion.fromJson(await _voir(() => client.get('/suggestion-reserve/${Uri.encodeComponent(id)}/pointage')));

  /// 5.8.0 : validation du contrôle par pointage : un stock réel par ligne ([reels] : détail → réel compté), observation
  /// facultative. Le stock théorique n'est pas envoyé (le serveur le relit et le fige) ; aucun stock n'est ajusté.
  Future<ResultatPointage> controlerPointage(String id, Map<String, int> reels, {String observation = ''}) async =>
      ResultatPointage.fromJson(await _voir(() => client.put(
          '/suggestion-reserve/${Uri.encodeComponent(id)}/controler', corpsControlePointage(reels, observation: observation))));

  /// 5.10.0 (demande 81) : quantités vendue et entrée du stock de la destination depuis [depuis] (heure de la lecture
  /// du théorique) ; [detailId] : une seule ligne. null en cas d'échec (jamais d'exception, aucun droit constaté).
  Future<Map<String, MouvementsLigne>?> mouvements(String id, {required String depuis, String? detailId}) async {
    try {
      return lireMouvements(
          await client.get('/suggestion-reserve/${Uri.encodeComponent(id)}/mouvements', {
            if (depuis.isNotEmpty) 'depuis': depuis,
            if (detailId != null && detailId.isNotEmpty) 'detailId': detailId,
          }),
          cleLigneReserve);
    } catch (_) {
      return null;
    }
  }

  /// Rejoue seulement les lignes en échec.
  Future<CompteRendu> reessayer(String id) async =>
      CompteRendu.fromJson(await _voir(() => client.put('/suggestion-reserve/${Uri.encodeComponent(id)}/reessayer')));
}
