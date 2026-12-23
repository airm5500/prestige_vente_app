// lib/api/api_service.dart
// 10/11/2025 09:00 (Ajout updateClientAssurance)
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart';
import 'package:prestige_vente_app/serveur/horloge_serveur.dart';
import 'package:prestige_vente_app/ventes/core/gs1_vente.dart';
import 'package:prestige_vente_app/utils/journal_debug.dart';
import 'package:prestige_vente_app/api/message_serveur.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/api/utilisateur_session.dart';
import 'package:prestige_vente_app/serveur/adresse_serveur.dart';
import 'package:prestige_vente_app/serveur/panne_serveur.dart';
import 'package:prestige_vente_app/api/models/article_analysis_model.dart';
import 'package:prestige_vente_app/api/models/officine.dart';
import 'package:prestige_vente_app/api/models/proforma_models.dart';
import 'package:prestige_vente_app/api/models/user.dart';
import 'package:prestige_vente_app/api/models/product.dart';
import 'package:prestige_vente_app/api/models/sale.dart';
import 'package:prestige_vente_app/api/models/product_stats.dart';
import 'package:prestige_vente_app/api/models/product_search_result.dart';
import 'package:prestige_vente_app/api/models/commande.dart';
import 'package:prestige_vente_app/api/models/commande_item.dart';
import 'package:prestige_vente_app/api/models/bon_livraison.dart';
import 'package:prestige_vente_app/api/models/bon_livraison_item.dart';
import 'package:prestige_vente_app/api/models/rayon.dart';
import 'package:prestige_vente_app/api/models/payment_method_qr.dart';
import 'package:prestige_vente_app/api/qr_images_modes.dart';
import 'package:prestige_vente_app/reception/controle_bl_serveur.dart';
import 'package:prestige_vente_app/api/session_expiree.dart';
import 'package:prestige_vente_app/reception/mouvements_pointage.dart';
import 'package:prestige_vente_app/reception/presence_bl.dart';
import 'package:prestige_vente_app/api/models/product_info.dart';
import 'package:prestige_vente_app/services/classement_code.dart';

import 'package:prestige_vente_app/api/models/nature_vente.dart';
import 'package:prestige_vente_app/api/models/type_vente.dart';
import 'package:prestige_vente_app/api/models/tiers_payant_assurance.dart';
import 'package:prestige_vente_app/api/models/client_assurance.dart';
import 'package:prestige_vente_app/api/models/ayant_droit.dart';
import 'package:prestige_vente_app/api/models/assurance_sale_summary.dart';
import 'package:prestige_vente_app/api/models/caisse_models.dart';
import 'package:prestige_vente_app/api/models/perime_models.dart';

import 'package:prestige_vente_app/api/models/stock_report_models.dart';
import 'package:prestige_vente_app/api/models/reception_model.dart';

import 'package:prestige_vente_app/api/models/licence_model.dart';
import 'package:prestige_vente_app/api/models/licence_lookup.dart';
import 'package:prestige_vente_app/api/models/depot_model.dart'; // Pour DepotSaleListItem
import 'package:prestige_vente_app/api/models/ajustement.dart';
import 'package:prestige_vente_app/ventes/core/product_lookup.dart' show ProductPage;

/// Cause d'un échec de connexion ([ApiService.login]).
class EchecConnexion {
  static const refusee = 'refusee';
  static const reseau = 'reseau';

  /// 4.3.2 / 4.3.3 : le serveur répond mais Prestige n'est pas déployé (404 de Payara, 502 / 503 / 504) : ce n'est
  /// jamais un mot de passe faux. [reseau] : aucune réponse (PC serveur éteint, Payara arrêté, Wi-Fi, délai).
  static const indisponible = 'indisponible';

  /// Message affiché pendant un démarrage / redéploiement de Prestige (les deux interfaces, la borne).
  static const messageIndisponible = MessagesServeur.indisponible;

  /// Message affiché quand le serveur ne répond pas du tout.
  static const messageInjoignable = MessagesServeur.injoignable;

  /// Panne de disponibilité (null : refus des identifiants ou autre réponse du serveur).
  PanneServeur? get panne => switch (type) {
        indisponible => PanneServeur.indisponible,
        reseau => PanneServeur.injoignable,
        _ => null,
      };

  final String type;
  final String message;
  const EchecConnexion(this.type, this.message);
  bool get estRefus => type == refusee;

  /// Codes HTTP d'un serveur Prestige indisponible (application non déployée ou en redémarrage, proxy) : 404 sur
  /// une route de connexion, 502, 503, 504.
  static bool codeIndisponible(int? code) => code == 404 || code == 502 || code == 503 || code == 504;

  /// Échec de connexion qui vient du serveur (aucune réponse, ou Prestige non déployé) — jamais des identifiants.
  static bool serveurIndisponible(DioException e) {
    final code = e.response?.statusCode;
    if (code != null) return codeIndisponible(code) || reponseIndisponible(e.response);
    return panneDe(e) != null;
  }

  /// Échec d'une requête de connexion (POST /user/auth) : null si le serveur Prestige a répondu autre chose.
  static EchecConnexion? depuisPanne(DioException e) {
    final tls = ErreurTls.de(e);
    if (tls != null) return EchecConnexion(reseau, tls.message);
    final code = e.response?.statusCode;
    // /user/auth existe sur tout serveur Prestige : son 404 prouve que Prestige n'est pas déployé.
    if (code != null && (codeIndisponible(code) || reponseIndisponible(e.response))) return const EchecConnexion(indisponible, messageIndisponible);
    return switch (panneDe(e)) {
      PanneServeur.injoignable => const EchecConnexion(reseau, messageInjoignable),
      PanneServeur.indisponible => const EchecConnexion(indisponible, messageIndisponible),
      null => null,
    };
  }
}

/// Échec de chargement d'une liste (à distinguer d'une liste vide).
class ApiLoadException implements Exception {
  final String message;
  const ApiLoadException(this.message);

  @override
  String toString() => message;
}

class ApiService {
  late Dio _dio;

  ApiService({required String baseUrl}) {
    _dio = DioClient.getClient(baseUrl);
  }

  /// Client HTTP partagé (utilisé par la passerelle des ventes, qui gère ses propres erreurs).
  Dio get dio => _dio;

  // ... (Toutes les méthodes existantes restent inchangées) ...
  /// Connexion. Le serveur renouvelle l'identifiant de session (JSESSIONID) à chaque connexion : on repart d'un
  /// pot à cookies vide pour que seul le cookie de la RÉPONSE de connexion soit envoyé ensuite (un ancien cookie,
  /// par ex. reçu à la lecture de la licence, provoquerait des 401 sur toutes les routes de données).
  Future<User?> login(String login, String password) async {
    dernierEchecConnexion = null;
    try {
      await DioClient.cookieJar.deleteAll();
      final response = await _dio.post('/user/auth', data: {'login': login, 'password': password});
      if (response.statusCode == 200 && response.data is Map && response.data['success'] == true) {
        return User.fromJson(response.data);
      }
      final msg = response.data is Map ? '${response.data['msg'] ?? ''}'.trim() : '';
      dernierEchecConnexion = EchecConnexion(EchecConnexion.refusee, msg.isEmpty ? 'Identifiants refusés par le serveur.' : msg);
      return null;
    } on DioException catch (e) {
      journalErreur('Error logging in', e);
      final code = e.response?.statusCode;
      // 4.3.3 : serveur injoignable (aucune réponse) ≠ Prestige indisponible (démarrage / redéploiement : 404 de
      // Payara, 502/503/504) ≠ identifiants refusés ; jamais « mot de passe incorrect » ni « erreur 404 ».
      dernierEchecConnexion = EchecConnexion.depuisPanne(e) ??
          (code != null
              ? EchecConnexion(EchecConnexion.refusee, 'Le serveur a répondu HTTP $code.')
              : const EchecConnexion(EchecConnexion.reseau, EchecConnexion.messageInjoignable));
      return null;
    }
  }

  /// 4.5.1 : message du dernier refus de sécurité d'une écriture (403 `interdit` : droit manquant ; 409
  /// `sessionChangee`) : rien n'a été enregistré, la vente reste telle quelle, pas de déconnexion.
  String? dernierRefusSecurite;

  /// 4.5.1 : échec d'une clôture (ancienne interface) : refus de sécurité avec le message du serveur, sinon erreur de
  /// connexion comme avant.
  Map<String, dynamic> _echecEcriture(Object e) {
    if (e is DioException) {
      final code = e.response?.statusCode;
      final interdit = refusDeDroit(code, e.response?.data);
      if (interdit != null) return {'success': false, 'msg': interdit, 'interdit': true};
      final change = sessionChangeeDe(code, e.response?.data);
      if (change != null) return {'success': false, 'msg': change, 'sessionChangee': true};
      // 5.5.0 : heure du serveur fausse (423) : message du serveur tel quel, rien n'a été enregistré.
      final horloge = horlogeBloqueeDe(code, e.response?.data);
      if (horloge != null) return {'success': false, 'msg': horloge, 'horlogeBloquee': true};
    }
    return {'success': false, 'msg': 'Erreur de connexion: $e'};
  }

  /// Cause du dernier échec de [login] (null : réussi ou jamais tenté) — borne (4.1.2) : « connexion refusée »
  /// ≠ « serveur injoignable ».
  EchecConnexion? dernierEchecConnexion;

  /// 4.15.2 (demande 64) : message du dernier REFUS du serveur sur un ajout, une modification ou un retrait de ligne
  /// (ancienne interface : `{success:false, msg}`, ex. panier verrouillé par un paiement mobile money). Lu une fois
  /// par [prendreRefusPanier] ; jamais journalisé (peut nommer un produit).
  String? _refusPanier;

  /// Message du dernier refus de panier (puis oublié) ; null : aucun refus depuis la dernière lecture.
  String? prendreRefusPanier() {
    final m = _refusPanier;
    _refusPanier = null;
    return m;
  }

  /// 5.5.0 : refus « heure du serveur fausse » (423, levé en DioException par ce client) : même lecture qu'un refus.
  void _noterRefusPanierErreur(Object e) {
    final m = horlogeBloqueeDeErreur(e);
    if (m != null) _refusPanier = m;
  }

  void _noterRefusPanier(Response<dynamic> r) {
    final d = r.data;
    if (r.statusCode != 200 || d is! Map || d['success'] != false) return;
    final m = '${d['msg'] ?? d['message'] ?? ''}'.trim();
    _refusPanier = m.isEmpty ? null : m;
  }
  Future<void> logout() async { try { await _dio.post('/user/logout'); } catch (e) { journalErreur('Error logging out', e); } }
  Future<Officine?> fetchOfficineInfo() async { try { final response = await _dio.get('/officine'); if (response.statusCode == 200 && response.data is List && response.data.isNotEmpty) { return Officine.fromJson(response.data[0]); } return null; } catch (e) { journalErreur('Error fetching officine info', e); return null; } }
  Future<List<ProductSearchResult>> searchProducts(String query) async { try { final response = await _dio.get( '/vente/search', queryParameters: {'query': query, 'page': 1, 'start': 0, 'limit': 30}, ); if (response.statusCode == 200 && response.data['data'] is List) { return (response.data['data'] as List) .map((item) => ProductSearchResult.fromJson(item)) .toList(); } return []; } catch (e) { journalErreur('Error searching products', e); return []; } }
  Future<String?> addItemToSale({ required String produitId, required int qte, required int itemPu, String? venteId, bool isPrevente = false, }) async { try { const typeVenteId = "1"; const natureVenteId = "1"; final bool isFirstItem = venteId == null; final String endpoint = isFirstItem ? '/vente/add/vno' : '/vente/add/item'; final Map<String, dynamic> data = { "typeVenteId": typeVenteId, "natureVenteId": natureVenteId, "produitId": produitId, "itemPu": itemPu, "qte": qte, "qteServie": qte, "devis": false, "venteId": venteId, "prevente": isPrevente, "remiseId": null, "userVendeurId": null, ...LotScanneEnAttente.champ(produitId) }; final response = await _dio.post(endpoint, data: data); if (response.statusCode == 200 && response.data['success'] == true) { return isFirstItem ? response.data['data']['lgPREENREGISTREMENTID'] : venteId; } _noterRefusPanier(response); return null; } catch (e) { journalErreur('Error adding item to sale', e); _noterRefusPanierErreur(e); return null; } }
  Future<List<SaleItemDetail>> getSaleDetails(String venteId) async { try { final response = await _dio.get( '/vente/deatails', queryParameters: { 'venteId': venteId, 'page': 1, 'start': 0, 'limit': 100 }, ); if (response.statusCode == 200 && response.data['data'] is List) { return (response.data['data'] as List).map((item) => SaleItemDetail.fromJson(item)).toList(); } return []; } catch (e) { journalErreur('Error getting sale details', e); return []; } }
  Future<bool> removeItemFromSale(String itemId) async { try { final response = await _dio.post('/vente/remove/vno/item/$itemId'); _noterRefusPanier(response); return response.statusCode == 200 && response.data['success'] == true; } catch (e) { journalErreur('Error removing item', e); _noterRefusPanierErreur(e); return false; } }
  Future<bool> updateSaleItem({ required String itemId, required String produitId, required int qte, required int itemPu, }) async { try { final response = await _dio.post('/vente/update/item/vno', data: { "itemId": itemId, "produitId": produitId, "qte": qte, "qteServie": qte, "itemPu": itemPu, }); _noterRefusPanier(response); return response.statusCode == 200 && response.data['success'] == true; } catch (e) { journalErreur('Error updating item', e); _noterRefusPanierErreur(e); return false; } }
  Future<SaleSummary?> calculateNet(String venteId) async { try { final response = await _dio.post( '/vente/net/vno', data: {"venteId": venteId, "checkUg": false}); if (response.statusCode == 200 && response.data['success'] == true) { return SaleSummary.fromNetResponse(response.data); } return null; } catch (e) { journalErreur('Error calculating net', e); return null; } }
  Future<List<PaymentMethod>> getPaymentMethods() async { try { final response = await _dio.get('/common/reglement', queryParameters: {'page': 1, 'start': 0, 'limit': 25} ); if (response.statusCode == 200 && response.data['data'] is List) { return (response.data['data'] as List).map((e) => PaymentMethod.fromJson(e)).toList(); } return []; } catch (e) { journalErreur('Error fetching payment methods', e); return []; } }
  Future<Map<String, dynamic>> cloturerVente({ required String venteId, required SaleSummary summary, required String typeReglementId, required String clientId, required String userVendeurId, int? montantRecu, int? montantRemis, }) async { try { final response = await _dio.post('/vente/cloturer/vno', data: { "banque": "", "clientId": clientId.isEmpty ? null : clientId, "commentaire": "", "data": summary.toJson(), "devis": false, "lieux": "", "marge": summary.marge, "medecinId": null, "montantPaye": summary.montantNet, "montantRecu": montantRecu ?? summary.montantNet, "montantRemis": montantRemis ?? 0, "natureVenteId": "1", "nom": "", "partTP": 0, "reglements": [ { "montant": summary.montantNet, "montantAttentu": summary.montantNet, "typeReglement": typeReglementId } ], "remiseId": null, "totalRecap": summary.montantNet, "typeRegleId": typeReglementId, "typeVenteId": "1", "userVendeurId": userVendeurId, "venteId": venteId }); return response.data; } catch (e) { journalErreur('Error closing sale', e); return _echecEcriture(e); } }
  Future<bool> terminerPrevente(String venteId) async { try { final response = await _dio.put('/vente/terminerprevente/$venteId'); return response.statusCode == 200 && response.data['success'] == true; } catch (e) { journalErreur('Error terminating prevente', e); return false; } }
  Future<List<PreventeListItem>> getPreventes() async { try { final response = await _dio.get( '/ventestats/preventes', queryParameters: { 'statut': 'is_Process', 'limit': 9999, 'sort': '[{"property":"heure","direction":"DESC"}]', 'page': 1, 'start': 0, }); if (response.statusCode == 200 && response.data['data'] is List) { return (response.data['data'] as List).map((item) => PreventeListItem.fromJson(item)).toList(); } return []; } catch (e) { journalErreur('Error fetching preventes', e); return []; } }
  Future<List<ProductAnnualSale>> getAnnualSales(String query, int year) async { try { final response = await _dio.get('/produit/stats/vente-annuelle', queryParameters: {'search': query, 'year': year}); if (response.statusCode == 200 && response.data['data'] is List) { return (response.data['data'] as List).map((item) => ProductAnnualSale.fromJson(item)).toList(); } return []; } catch (e) { journalErreur('Error fetching annual sales', e); return []; } }
  Future<List<ProductDetails>> searchProductFiche(String query) async { try { final response = await _dio.get( '/produit-search/fiche', queryParameters: { 'search_value': query, 'page': 1, 'start': 0, 'limit': 20 }, ); if (response.statusCode == 200 && response.data['results'] is List) { return (response.data['results'] as List).map((item) => ProductDetails.fromJson(item)).toList(); } return []; } catch (e) { journalErreur('Error in searchProductFiche', e); return []; } }
  Future<List<ProductOrderHistory>> getProductOrderHistory(String productId, String dtStart, String dtEnd) async { try { final response = await _dio.get( '/commande/produit/commande/$productId', queryParameters: { 'dtStart': dtStart, 'dtEnd': dtEnd, 'page': 1, 'start': 0, 'limit': 9999 }, ); if (response.statusCode == 200 && response.data['data'] is List) { return (response.data['data'] as List).map((item) => ProductOrderHistory.fromJson(item)).toList(); } return []; } catch (e) { journalErreur('Error fetching order history', e); return []; } }
  Future<bool> updateExpirationDate(String productId, String newDate) async { debugPrint('Mise à jour de la date de péremption (simulation)'); await Future.delayed(const Duration(seconds: 1)); return true; }
  Future<ProductInfo?> getProductInfo(String codeCip) async { try { final response = await _dio.get( '/info', queryParameters: {'search': codeCip}, options: optionsInfo()); final lignes = response.statusCode == 200 ? lignesInfo(response.data) : null; if (lignes != null && lignes.isNotEmpty) { return ProductInfo.fromJson(ligneInfoDuCip(lignes, codeCip)!); } return null; } catch (e) { journalErreur('Error fetching product info', e); return null; } }
  /// Même requête que [getProductInfo], annulable (fiche produit quittée avant la réponse).
  Future<ProductInfo?> getProductInfoAnnulable(String codeCip, CancelToken cancelToken) async {
    try {
      final response = await _dio.get('/info', queryParameters: {'search': codeCip}, cancelToken: cancelToken, options: optionsInfo());
      final lignes = response.statusCode == 200 ? lignesInfo(response.data) : null;
      if (lignes != null && lignes.isNotEmpty) return ProductInfo.fromJson(ligneInfoDuCip(lignes, codeCip)!);
      return null;
    } catch (_) {
      return null;
    }
  }
  Future<bool> addLot({ required String produitId, required String datePeremption, required String numLot, required int quantity, }) async { try { final response = await _dio.post( '/fichearticle/add-lot', data: { "produitId": produitId, "datePeremption": datePeremption, "numLot": numLot, "quantity": quantity }, ); return response.statusCode == 202; } catch (e) { journalErreur('Error adding lot', e); return false; } }
  Future<List<Commande>> getCommandes() => _loadList(
        'commandes',
        () => _dio.get('/commande/list', queryParameters: {'page': 1, 'start': 0, 'limit': 100}),
        Commande.fromJson,
      );
  Future<List<CommandeItem>> getCommandeItems(String orderId) => _loadList(
        'produits de la commande',
        () => _dio.get('/commande/commande-en-cours-items', queryParameters: {'orderId': orderId, 'page': 1, 'start': 0, 'limit': 9999}),
        CommandeItem.fromJson,
      );
  /// 5.7.0 (demande 75) : refus 403 d'une écriture du contrôle des BL (droit du profil manquant) : `msg` du serveur
  /// gardé pour le message affiché (RefusControleBl).
  static void _noterRefusBl(Object e) {
    if (e is DioException && e.response?.statusCode == 403) {
      final d = e.response?.data;
      RefusControleBl.noter(d is Map ? '${d['msg'] ?? d['message'] ?? ''}' : 'Vous n\'avez pas le droit de modifier cette quantité.');
    }
    // 5.22.0 (demande 88) : 409 BL_OCCUPE (serveur avec la réservation du BL ; jamais rendu par un serveur plus ancien).
    if (e is DioException && e.response?.statusCode == 409) {
      final o = ReponseReservation.occupeDe(409, e.response?.data);
      if (o != null) RefusControleBl.noter(o.message ?? 'Ce BL est déjà ouvert sur un autre terminal.');
    }
  }
  Future<bool> postCheckedQuantity({ required String detailId, required int quantity, }) async { try { final response = await _dio.post( '/commande/item/checked-quantities', data: { "id": detailId, "checked": true, "checkedQuantity": quantity}, ); /* 5.7.0 : le serveur répond 202 sans corps (comme pour le pointage BL) : succès */ return response.statusCode == 200 || response.statusCode == 202; } catch (e) { journalErreur('Error posting checked quantity', e); _noterRefusBl(e); return false; } }
  Future<List<BonLivraison>> getBonsLivraison({String query = '', String? dtStart, String? dtEnd}) {
    final queryParameters = <String, dynamic>{
      'query': query,
      'page': 1,
      'start': 0,
      'limit': 9999,
      'sort': '[{"property":"dt_DATE_LIVRAISON","direction":"ASC"}]',
      'statut': 'is_Closed',
    };
    if (dtStart != null && dtStart.isNotEmpty) queryParameters['dtStart'] = dtStart;
    if (dtEnd != null && dtEnd.isNotEmpty) queryParameters['dtEnd'] = dtEnd;
    return _loadList('bons de livraison', () => _dio.get('/commande/list-bons', queryParameters: queryParameters), BonLivraison.fromJson);
  }
  Future<List<BonLivraisonItem>> getBonLivraisonItems(String blId) => _loadList(
        'lignes du BL',
        () => _dio.get('/commande/bon/items/$blId', queryParameters: {'page': 1, 'start': 0, 'limit': 9999}),
        BonLivraisonItem.fromJson,
      );

  /// 5.10.0 (demande 81) : quantités vendue et entrée des lignes du BL depuis la référence du stock comparé
  /// ([comparaison] : 'theorique' | 'machine' ; [lignesLuesLe] : heure de la lecture des lignes, référence machine) ;
  /// [detailId] : une seule ligne. null si la route ne répond pas (indicateurs masqués) ; 404 / 405 / 501 : plus
  /// demandée à ce serveur. Lecture d'information : jamais de reconnexion sur un 401, rien n'est journalisé.
  Future<Map<String, MouvementsLigne>?> getMouvementsPointageBl(String blId,
      {required String comparaison, DateTime? lignesLuesLe, String? detailId}) async {
    try {
      final r = await _dio.get<dynamic>('/commande/bon/${Uri.encodeComponent(blId)}/mouvements',
          queryParameters: parametresMouvementsBl(comparaison: comparaison, lignesLuesLe: lignesLuesLe, detailId: detailId),
          options: Options(
              validateStatus: (_) => true,
              receiveTimeout: const Duration(seconds: 8),
              sendTimeout: const Duration(seconds: 8),
              extra: {IntercepteurSession.cleRejouee: true}));
      final s = r.statusCode ?? 0;
      if (s == 404 || s == 405 || s == 501) {
        ControleBlServeur.instance.mouvementsAbsents();
        return null;
      }
      return s == 200 ? lireMouvements(r.data, cleLigneBl) : null;
    } catch (_) {
      return null;
    }
  }
  Future<bool> postBonItemCheckedQuantity({ required String detailId, required int quantity, }) async { try { final response = await _dio.post( '/commande/bon/items/checked-quantities', data: { "id": detailId, "checked": true, "checkedQuantity": quantity}, ); return response.statusCode == 200 || response.statusCode == 202; } catch (e) { journalErreur('Error posting BL checked quantity', e); _noterRefusBl(e); return false; } }
  /// 5.22.0 (demande 88) : quantité pointée d'une ligne de BL avec l'appareil du terminal (`appareil`, le même que celui
  /// de la réservation du BL), envoyée SEULEMENT si le serveur annonce `reservationBl` (sinon
  /// [postBonItemCheckedQuantity], corps d'avant). Rend null si la quantité est enregistrée (200 / 202), la réponse 409
  /// BL_OCCUPE si un autre terminal tient le BL (rien d'écrit), sinon [ReponseReservation] d'issue erreur (403 : message
  /// du droit noté comme avant ; réseau, 5xx). Jamais journalisé : ni corps, ni appareil.
  Future<ReponseReservation?> postBonItemCheckedQuantityReserve({required String detailId, required int quantity, required String appareil}) async {
    try {
      final r = await _dio.post<dynamic>('/commande/bon/items/checked-quantities',
          data: {"id": detailId, "checked": true, "checkedQuantity": quantity, "appareil": appareil}, options: Options(validateStatus: (_) => true));
      final s = r.statusCode ?? 0;
      if (s == 200 || s == 202) return null;
      final occupe = ReponseReservation.occupeDe(s, r.data);
      if (occupe != null) {
        RefusControleBl.noter(occupe.message ?? 'Ce BL est déjà ouvert sur un autre terminal.');
        return occupe;
      }
      if (s == 403) {
        final d = r.data;
        RefusControleBl.noter(d is Map ? '${d['msg'] ?? d['message'] ?? ''}' : 'Vous n\'avez pas le droit de modifier cette quantité.');
      }
      return const ReponseReservation(IssuePresence.erreur);
    } catch (e) {
      journalErreur('Error posting BL checked quantity', e);
      return const ReponseReservation(IssuePresence.erreur);
    }
  }
  Future<List<Rayon>> getRayons() async { try { final response = await _dio.get( '/common/rayons', queryParameters: { 'query': '', 'page': 1, 'start': 0, 'limit': 9999 }, ); if (response.statusCode == 200 && response.data['data'] is List) { return (response.data['data'] as List).map((r) => Rayon.fromJson(r)).toList(); } return []; } catch (e) { journalErreur('Error fetching rayons', e); return []; } }
  /// 5.13.0 : message du serveur du dernier échec de [updateLiteInfo] (`msg`, `message`, `errors`, `error` ou texte
  /// court : [messageServeur]) ; null après un succès ou si le serveur n'en donne pas. Lu par ProductUpdateProvider
  /// (Mise à jour Emplacement « Produit → emplacement », Mise à jour EAN) ; jamais journalisé.
  String? messageServeurLiteInfo;

  /// Session absente (401, ou 403 texte « Veuillez vous connecter » du filtre) : traitement de session existant
  /// (IntercepteurSession), le corps n'est pas lu.
  static bool _refusSessionLiteInfo(int? code, Object? d) =>
      code == 401 || (code == 403 && d is String && d.toLowerCase().contains('vous connecter'));

  /// 5.13.0 : message du serveur d'une réponse en échec de update-lite-info, null s'il n'y en a pas (ou session).
  static String? _messageLiteInfo(int? code, Object? d) => _refusSessionLiteInfo(code, d) ? null : messageServeur(d);

  Future<bool> updateLiteInfo(Map<String, dynamic> data) async {
    messageServeurLiteInfo = null;
    try {
      final response = await _dio.post('/fichearticle/produit/update-lite-info', data: data);
      if (response.statusCode == 202) return true;
      final d = response.data;
      if (response.statusCode == 200 && d is Map && d['success'] == true) return true;
      messageServeurLiteInfo = _messageLiteInfo(response.statusCode, d);
      return false;
    } on DioException catch (e) {
      if (e.response?.statusCode == 202) return true;
      journalErreur('Error in updateLiteInfo', e); // type et statut seulement, jamais le corps
      messageServeurLiteInfo = _messageLiteInfo(e.response?.statusCode, e.response?.data);
      return false;
    } catch (e) {
      journalErreur('Error in updateLiteInfo', e);
      return false;
    }
  }
  /// 5.12.0 : emplacement (zone géographique) d'UN produit, mode « Par emplacement » de Mise à jour Emplacement.
  /// Même route et même corps que [updateLiteInfo] (POST fichearticle/produit/update-lite-info, { id, rayonId } :
  /// FicheArticleRessource.updateProduit → 202), mais rend le motif d'un échec : null = enregistré.
  /// 5.13.0 : le motif est le message du serveur quand le corps en porte un (400, 403, 404, 409, 500… : demande 84),
  /// sinon le texte d'avant (« Refusé par le serveur (HTTP n). »). 401 : traitement de session, texte d'avant.
  Future<String?> majEmplacementProduit(String produitId, String rayonId) async {
    String parStatut(int? code, Object? d) =>
        _messageLiteInfo(code, d) ?? (code == null ? 'Réponse inattendue du serveur.' : 'Refusé par le serveur (HTTP $code).');
    try {
      final r = await _dio.post('/fichearticle/produit/update-lite-info', data: {'id': produitId, 'rayonId': rayonId});
      if (r.statusCode == 202) return null;
      final d = r.data;
      if (r.statusCode == 200 && d is Map) {
        if (d['success'] == true) return null;
        return messageServeur(d) ?? 'Échec de la mise à jour de l\'emplacement.';
      }
      return parStatut(r.statusCode, d);
    } on DioException catch (e) {
      if (e.response?.statusCode == 202) return null;
      journalErreur('Error in majEmplacementProduit', e); // type et statut seulement, jamais le corps
      if (e.response != null) return parStatut(e.response!.statusCode, e.response!.data);
      return 'Serveur injoignable. Vérifiez la connexion.';
    } catch (e) {
      journalErreur('Error in majEmplacementProduit', e);
      return 'Mise à jour impossible.';
    }
  }
  Future<List<PaymentMethodQr>> getPaymentMethodsWithQr() async { try { final response = await _dio.get( '/modereglement/all', queryParameters: { 'page': 1, 'start': 0, 'limit': 20 }, ); if (response.statusCode == 200 && response.data['data'] is List) { final List data = response.data['data']; final List<PaymentMethodQr> methods = []; for (var item in data) { if (item is Map<String, dynamic>) { methods.add(PaymentMethodQr.fromJson(item)); } } return QrImagesModes.completer(_dio, methods); /* 5.7.0 : images lues par leur adresse (serveur du 26/11) */ } return []; } catch (e) { journalErreur('Error fetching payment methods with QR', e); return []; } }
  Future<ProductInfo?> getProductInfoForStats(String codeCip) async { try { final response = await _dio.get('/info', queryParameters: { 'search': codeCip }, options: optionsInfo()); final lignes = response.statusCode == 200 ? lignesInfo(response.data) : null; if (lignes != null && lignes.isNotEmpty) { return ProductInfo.fromJson(ligneInfoDuCip(lignes, codeCip)!); } return null; } catch (e) { journalErreur('Error fetching product info for stats', e); return null; } }
  Future<List<ProductInfo>> searchProductInfoForSearch(String query) async { try { final response = await _dio.get( '/info', queryParameters: { 'search': query }, options: optionsInfo()); final lignes = response.statusCode == 200 ? lignesInfo(response.data) : null; if (lignes != null) { return lignes.map(ProductInfo.fromJson).toList(); } return []; } catch (e) { journalErreur('Error in searchProductInfoForSearch', e); return []; } }
  Future<ProductDetails?> getProductDetailsForSearch(String codeCip) async { try { final response = await _dio.get( '/produit-search/fiche', queryParameters: { 'search_value': codeCip, 'page': 1, 'start': 0, 'limit': 1 }, ); if (response.statusCode == 200 && response.data['results'] is List) { final results = response.data['results'] as List; if (results.isNotEmpty) { return ProductDetails.fromJson(results.first); } } return null; } catch (e) { journalErreur('Error in getProductDetailsForSearch', e); return null; } }

  // --- État de Stock : un échec de chargement lève [ApiLoadException] (≠ liste vide) ---
  Future<List<Grossiste>> getGrossistes() => _loadList(
        'grossistes',
        () => _dio.get('/common/grossiste', queryParameters: {'query': '', 'page': 1, 'start': 0, 'limit': 9999}),
        Grossiste.fromJson,
      );

  /// Emplacements pour les filtres (même requête que [getRayons], mais l'échec est signalé).
  Future<List<Rayon>> getRayonsForFilters() => _loadList(
        'emplacements',
        () => _dio.get('/common/rayons', queryParameters: {'query': '', 'page': 1, 'start': 0, 'limit': 9999}),
        Rayon.fromJson,
      );

  Future<Map<String, dynamic>> getStockReport({
    String query = '',
    String codeRayon = '',
    String codeGrossiste = '',
    String filtreStock = '', // EQUAL, GREATER, etc.
    String stockValue = '',  // La valeur numérique (ex: 10)
    int page = 1,
    int limit = 20,
  }) async {
    Response<dynamic>? raw;
    final items = await _loadList(
      'articles',
      () async => raw = await _dio.get(
        '/fichearticle/comparaison',
        queryParameters: {
          'query': query,
          'codeRayon': codeRayon,
          'codeGrossiste': codeGrossiste,
          'filtreStock': filtreStock,
          'stock': stockValue,
          'seuil': '',
          'filtreSeuil': '',
          'codeFamile': '',
          'page': page,
          'start': (page - 1) * limit,
          'limit': limit
        },
        // 4.1.2 : annulable (recherche remplacée par la frappe suivante, ApiService.avecJeton) et délai de
        // réception de 30 s au lieu des 10 s du client : le serveur relit pour CHAQUE ligne la date du dernier
        // bon, de la dernière entrée, du dernier inventaire et de la dernière vente (docs/serveur/DEMANDE_PERFORMANCE_INFO.md).
        cancelToken: jetonDeLaZone(),
        options: Options(receiveTimeout: delaiInfo),
      ),
      StockReportItem.fromJson,
    );
    final body = raw?.data;
    final total = body is Map ? body['total'] : null;
    return {
      'data': items,
      'total': total is num ? total.toInt() : (int.tryParse('${total ?? ''}') ?? items.length),
    };
  }

  // --- VENTE ASSURANCE / CARNET ---
  Future<List<NatureVente>> getNaturesVente() async { try { final response = await _dio.get( '/common/natures', queryParameters: { 'page': 1, 'start': 0, 'limit': 25 }, ); if (response.statusCode == 200 && response.data['data'] is List) { return (response.data['data'] as List) .map((e) => NatureVente.fromJson(e)) .toList(); } return []; } catch (e) { journalErreur('Error fetching natures vente', e); return []; } }
  Future<List<TypeVente>> getTypeVentes() async { try { final response = await _dio.get( '/common/typeventes', queryParameters: { 'page': 1, 'start': 0, 'limit': 25 }, ); if (response.statusCode == 200 && response.data['data'] is List) { return (response.data['data'] as List) .map((e) => TypeVente.fromJson(e)) .toList(); } return []; } catch (e) { journalErreur('Error fetching type ventes', e); return []; } }
  Future<List<ClientAssurance>> searchClientAssurance(String query) async { try { final response = await _dio.get( '/client/all', queryParameters: { 'query': query, 'typeClientId': '1', 'page': 1, 'start': 0, 'limit': 25 }, ); if (response.statusCode == 200 && response.data['data'] is List) { return (response.data['data'] as List) .map((e) => ClientAssurance.fromJson(e)) .toList(); } return []; } catch (e) { journalErreur('Error searching client assurance', e); return []; } }
  Future<List<TiersPayantAssurance>> searchTiersPayantsAssurance(String query) async { try { final response = await _dio.get( '/client/tiers-payants/assurance', queryParameters: { 'query': query, 'page': 1, 'start': 0, 'limit': 25 }, ); if (response.statusCode == 200 && response.data['data'] is List) { return (response.data['data'] as List) .map((e) => TiersPayantAssurance.fromJson(e)) .toList(); } return []; } catch (e) { journalErreur('Error searching tiers payants assurance', e); return []; } }
  Future<ClientAssurance?> createClientAssurance({ required String firstName, required String lastName, required String numSecu, required String tiersPayantId, required int pourcentage, }) async { try { final response = await _dio.post( '/client/add/assurance', data: { "bIsAbsolute": false, "compteTp": "", "dblQUOTACONSOMENSUELLE": 0, "dbPLAFONDENCOURS": 0, "dtNAISSANCE": "", "intPOURCENTAGE": pourcentage, "intPRIORITY": 1, "lgCATEGORIEAYANTDROITID": "", "lgCLIENTID": "", "lgCOMPANYID": "", "lgRISQUEID": "", "lgTIERSPAYANTID": tiersPayantId, "lgTYPECLIENTID": "1", "lgVILLEID": "", "strADRESSE": "", "strCODEPOSTAL": "", "strFIRSTNAME": firstName, "strLASTNAME": lastName, "strNUMEROSECURITESOCIAL": numSecu, "strSEXE": "", "tiersPayants": [] }, ); if (response.statusCode == 200 && response.data['success'] == true) { return ClientAssurance.fromJson(response.data['data']); } return null; } catch (e) { journalErreur('Error creating client assurance', e); return null; } }
  Future<ClientAssurance?> addTiersPayantToClient({ required ClientAssurance existingClient, required Map<String, dynamic> newTiersPayantPayload, }) async { try { final mainTp = existingClient.tiersPayants.firstWhere( (tp) => tp.principal || tp.order == 1, orElse: () => existingClient.tiersPayants.first ); final response = await _dio.post( '/client/add/assurance', data: { "bIsAbsolute": false, "compteTp": mainTp.compteTp, "dblQUOTACONSOMENSUELLE": 0, "dbPLAFONDENCOURS": 0, "dtNAISSANCE": "", "intPOURCENTAGE": mainTp.taux, "intPRIORITY": mainTp.order, "lgCATEGORIEAYANTDROITID": "", "lgCLIENTID": existingClient.lgCLIENTID, "lgCOMPANYID": "", "lgRISQUEID": "", "lgTIERSPAYANTID": mainTp.lgTIERSPAYANTID, "lgTYPECLIENTID": "1", "lgVILLEID": "", "strADRESSE": "", "strCODEPOSTAL": "", "strFIRSTNAME": existingClient.strFIRSTNAME, "strLASTNAME": existingClient.strLASTNAME, "strNUMEROSECURITESOCIAL": mainTp.numSecurity, "strSEXE": "", "tiersPayants": [ newTiersPayantPayload ] }, ); if (response.statusCode == 200 && response.data['success'] == true) { return ClientAssurance.fromJson(response.data['data']); } debugPrint('Error adding tiers payant (API) : refus du serveur'); return null; } catch (e) { journalErreur('Error adding tiers payant to client', e); return null; } }
  Future<List<AyantDroit>> getAyantDroits(String clientId) async { try { final response = await _dio.get( '/client/ayant-droits', queryParameters: { 'clientId': clientId }, ); if (response.statusCode == 200 && response.data['data'] is List) { return (response.data['data'] as List) .map((e) => AyantDroit.fromJson(e)) .toList(); } return []; } catch (e) { journalErreur('Error fetching ayant droits', e); return []; } }
  Future<AyantDroit?> createAyantDroit({ required String clientId, required String firstName, required String lastName, required String numSecu, String? dtNaissance, }) async { try { final response = await _dio.post( '/client/ayant-droits/$clientId', data: { "dtNAISSANCE": dtNaissance ?? "", "lgVILLEID": "", "strFIRSTNAME": firstName, "strLASTNAME": lastName, "strNUMEROSECURITESOCIAL": numSecu }, ); if (response.statusCode == 200 && response.data['success'] == true) { return AyantDroit.fromJson(response.data['data']); } return null; } catch (e) { journalErreur('Error creating ayant droit', e); return null; } }
  Map<String, dynamic> _buildAssuranceSalePayload({ required String produitId, required int qte, required int itemPu, required String clientId, required String ayantDroitId, required String natureVenteId, required String typeVenteId, required String? userVendeurId, required List<Map<String, dynamic>> tierspayants, String? venteId, }) { return { "ayantDroitId": ayantDroitId, "clientId": clientId, "devis": false, "itemPu": itemPu, "natureVenteId": natureVenteId, "prevente": true, "produitId": produitId, "qte": qte, "qteServie": qte, "remiseId": null, "tierspayants": tierspayants.map((tp) => { "cmu": "false", "compteTp": tp['compteTp'], "numBon": tp['numBon'], "taux": tp['taux'] }).toList(), "typeVenteId": typeVenteId, "userVendeurId": userVendeurId, "venteId": venteId, ...LotScanneEnAttente.champ(produitId) }; }
  Future<String?> addAssuranceSaleItem({ required String produitId, required int qte, required int itemPu, required String clientId, required String ayantDroitId, required String natureVenteId, required String typeVenteId, required String? userVendeurId, required List<Map<String, dynamic>> tierspayants, String? venteId, }) async { try { final bool isFirstItem = venteId == null; final String endpoint = isFirstItem ? '/vente/add/assurance' : '/vente/add/item'; final payload = _buildAssuranceSalePayload( produitId: produitId, qte: qte, itemPu: itemPu, clientId: clientId, ayantDroitId: ayantDroitId, natureVenteId: natureVenteId, typeVenteId: typeVenteId, userVendeurId: userVendeurId, tierspayants: tierspayants, venteId: venteId, ); final response = await _dio.post(endpoint, data: payload); if (response.statusCode == 200 && response.data['success'] == true) { return response.data['data']['lgPREENREGISTREMENTID'] ?? venteId; } _noterRefusPanier(response); return null; } catch (e) { journalErreur('Error adding assurance sale item', e); _noterRefusPanierErreur(e); return null; } }
  Future<AssuranceSaleSummary?> calculateNetAssurance({ required String venteId, required List<Map<String, dynamic>> tierspayants, }) async { try { final response = await _dio.post( '/vente/net/assurance', data: { "remiseId": null, "tierspayants": tierspayants.map((tp) => { "cmu": "false", "compteTp": tp['compteTp'], "numBon": tp['numBon'], "taux": tp['taux'] }).toList(), "venteId": venteId }, ); if (response.statusCode == 200 && response.data['success'] == true) { return AssuranceSaleSummary.fromNetResponse(response.data); } return null; } catch (e) { journalErreur('Error calculating net assurance', e); return null; } }
  Future<Map<String, dynamic>> cloturerVenteAssurance({ required String venteId, required String clientId, required String ayantDroitId, required String natureVenteId, required String typeVenteId, required String? userVendeurId, required AssuranceSaleSummary summary, required String typeReglementId, required List<Map<String, dynamic>> tierspayants, int? montantRecu, int? montantRemis, }) async { try { final response = await _dio.post( '/vente/cloturer/assurance', data: { "ayantDroitId": ayantDroitId, "banque": "", "clientId": clientId, "commentaire": "", "data": summary.toJson(), "devis": false, "lieux": "", "marge": summary.marge, "medecinId": null, "montantPaye": summary.montantNet, "montantRecu": montantRecu ?? summary.montantNet, "montantRemis": montantRemis ?? 0, "natureVenteId": natureVenteId, "nom": "", "partTP": summary.montantTp.toString(), "reglements": [ { "montant": summary.montantNet, "montantAttentu": summary.montantNet, "typeReglement": typeReglementId } ], "remiseId": null, "sansBon": false, "tierspayants": tierspayants.map((tp) => { "activeTiersPayant": false, "cmu": false, "compteTp": tp['compteTp'], "dblPLAFOND": 0, "dblQUOTACONSOMENSUELLE": 0, "dbPLAFONDENCOURS": 0, "discount": 0, "enabled": false, "numBon": tp['numBon'], "numSecurity": "", "order": 0, "principal": false, "taux": tp['taux'], "tpnet": summary.tierspayants.firstWhere((ts) => ts.compteTp == tp['compteTp'], orElse: () => TiersPayantSummary(numBon: '', taux: 0, compteTp: '', tpnet: 0)).tpnet }).toList(), "totalRecap": summary.montant, "typeRegleId": typeReglementId, "typeVenteId": typeVenteId, "userVendeurId": userVendeurId, "venteId": venteId }, ); return response.data; } catch (e) { journalErreur('Error closing assurance sale', e); return _echecEcriture(e); } }
  Future<OuvertureData?> getOuvertureData() async { try { final response = await _dio.get('/billetage/ouventure-data'); if (response.statusCode == 200 && response.data['data'] != null) { return OuvertureData.fromJson(response.data['data']); } return null; } catch (e) { journalErreur('Error fetching ouverture data', e); return null; } }
  Future<bool> ouvrirCaisse() async { try { final response = await _dio.post( '/caisse/ouvrir-caisse', data: { "amount": "0", "id": "" }, ); return response.statusCode == 200 && response.data['mvtId'] != null; } catch (e) { journalErreur('Error opening caisse', e); return false; } }
  Future<ClotureData?> getClotureData() async { try { final response = await _dio.get('/billetage/cloture-data'); if (response.statusCode == 200 && response.data['data'] != null) { return ClotureData.fromJson(response.data['data']); } return null; } catch (e) { journalErreur('Error fetching cloture data', e); return null; } }
  Future<bool> cloturerCaisse({ required String resumeCaisseId, required Map<String, int> billetage, }) async { try { final payload = { ...billetage, "resumeCaisseId": resumeCaisseId, }; final response = await _dio.post( '/billetage/cloture', data: payload, ); return response.statusCode == 200 && response.data['success'] == true; } catch (e) { journalErreur('Error closing caisse', e); return false; } }
  Future<Map<String, dynamic>> getProduitsPerimes(int nbreMois) async { try { final response = await _dio.get( '/fichearticle/perimes', queryParameters: { 'nbreMois': nbreMois, 'page': 1, 'start': 0, 'limit': 9999 }, ); if (response.statusCode == 200 && response.data['data'] is List) { final data = (response.data['data'] as List).map((item) => ProduitPerime.fromJson(item)).toList(); final metaData = PerimeMetaData.fromJson(response.data['metaData'] ?? {}); return { 'data': data, 'metaData': metaData }; } return { 'data': <ProduitPerime>[], 'metaData': null }; } catch (e) { journalErreur('Error fetching produits perimes', e); return { 'data': <ProduitPerime>[], 'metaData': null }; } }
  Future<List<SaisiePerimeItem>> getSaisiePerimesHistory({ String? dtStart, String? dtEnd }) async { try { final params = <String, dynamic>{ 'page': 1, 'start': 0, 'limit': 100, }; if (dtStart != null) params['dtStart'] = dtStart; if (dtEnd != null) params['dtEnd'] = dtEnd; final response = await _dio.get( '/fichearticle/saisieperimes', queryParameters: params, ); if (response.statusCode == 200 && response.data['data'] is List) { return (response.data['data'] as List).map((item) => SaisiePerimeItem.fromJson(item)).toList(); } return []; } catch (e) { journalErreur('Error fetching saisie perimes history', e); return []; } }
  Future<List<SaisieEnCoursItem>> getSaisiePerimesEnCours() async { try { final response = await _dio.get( '/gestionperime/saisie-encours', queryParameters: { 'page': 1, 'start': 0, 'limit': 20 }, ); if (response.statusCode == 200 && response.data['data'] is List) { return (response.data['data'] as List).map((item) => SaisieEnCoursItem.fromJson(item)).toList(); } return []; } catch (e) { journalErreur('Error fetching saisie en cours', e); return []; } }
  Future<Map<String, dynamic>> addPerimeItem({ required String produitId, required String datePeremption, required String lot, required int quantite, }) async { try { final response = await _dio.post( '/gestionperime/add', data: { "ref": produitId, "refParent": datePeremption, "refTwo": lot, "value": quantite }, ); return response.data; } catch (e) { journalErreur('Error adding perime item', e); return { "success": false, "message": "Erreur de connexion" }; } }
  Future<bool> deletePerimeItem(String itemId) async { try { final response = await _dio.delete('/gestionperime/$itemId'); return response.statusCode == 200 || response.statusCode == 204; } catch (e) { journalErreur('Error deleting perime item', e); return false; } }
  Future<bool> closeSaisiePerimes(String batchId) async { try { final response = await _dio.put('/gestionperime/close/$batchId'); return response.statusCode == 200 && response.data['success'] == true; } catch (e) { journalErreur('Error closing saisie perimes', e); return false; } }
  Future<List<ClientAssurance>> searchClientCarnet(String query) async { try { final response = await _dio.get( '/client/all', queryParameters: { 'query': query, 'typeClientId': '2', 'page': 1, 'start': 0, 'limit': 25 }, ); if (response.statusCode == 200 && response.data['data'] is List) { return (response.data['data'] as List).map((e) => ClientAssurance.fromJson(e)).toList(); } return []; } catch (e) { journalErreur('Error searching client carnet', e); return []; } }
  Future<List<TiersPayantAssurance>> searchTiersPayantCarnet(String query) async { try { final response = await _dio.get( '/client/tiers-payants/carnet', queryParameters: { 'query': query, 'page': 1, 'start': 0, 'limit': 25 }, ); if (response.statusCode == 200 && response.data['data'] is List) { return (response.data['data'] as List).map((e) => TiersPayantAssurance.fromJson(e)).toList(); } return []; } catch (e) { journalErreur('Error searching tiers payants carnet', e); return []; } }
  Future<ClientAssurance?> createClientCarnet({ required String firstName, required String lastName, required String numSecu, required String tiersPayantId, }) async { try { final response = await _dio.post( '/client/add/carnet', data: { "bIsAbsolute": false, "compteTp": "", "dblQUOTACONSOMENSUELLE": 0, "dbPLAFONDENCOURS": 0, "dtNAISSANCE": "", "intPOURCENTAGE": 100, "intPRIORITY": 1, "lgCATEGORIEAYANTDROITID": "", "lgCLIENTID": "", "lgCOMPANYID": "", "lgRISQUEID": "", "lgTIERSPAYANTID": tiersPayantId, "lgTYPECLIENTID": "2", "lgVILLEID": "", "remiseId": "", "strADRESSE": "", "strCODEPOSTAL": "", "strFIRSTNAME": firstName, "strLASTNAME": lastName, "strNUMEROSECURITESOCIAL": numSecu, "strSEXE": "" }, ); if (response.statusCode == 200 && response.data['success'] == true) { return ClientAssurance.fromJson(response.data['data']); } return null; } catch (e) { journalErreur('Error creating client carnet', e); return null; } }

  // MODIFICATION : Nouvelle méthode pour mettre à jour tout le client (dont la liste des TPs)
  Future<ClientAssurance?> updateClientAssurance({
    required ClientAssurance existingClient,
    required List<Map<String, dynamic>> tiersPayantsPayload,
  }) async {
    try {
      final mainTp = existingClient.tiersPayants.firstWhere(
              (tp) => tp.principal || tp.order == 1,
          orElse: () => existingClient.tiersPayants.first
      );

      final response = await _dio.post(
        '/client/add/assurance',
        data: {
          "bIsAbsolute": false,
          "compteTp": mainTp.compteTp,
          "dblQUOTACONSOMENSUELLE": 0,
          "dbPLAFONDENCOURS": 0,
          "dtNAISSANCE": "",
          "intPOURCENTAGE": mainTp.taux,
          "intPRIORITY": mainTp.order,
          "lgCATEGORIEAYANTDROITID": "",
          "lgCLIENTID": existingClient.lgCLIENTID,
          "lgCOMPANYID": "",
          "lgRISQUEID": "",
          "lgTIERSPAYANTID": mainTp.lgTIERSPAYANTID,
          "lgTYPECLIENTID": "1",
          "lgVILLEID": "",
          "strADRESSE": "",
          "strCODEPOSTAL": "",
          "strFIRSTNAME": existingClient.strFIRSTNAME,
          "strLASTNAME": existingClient.strLASTNAME,
          "strNUMEROSECURITESOCIAL": mainTp.numSecurity,
          "strSEXE": "",
          // On envoie la LISTE COMPLETE des TPs
          "tiersPayants": tiersPayantsPayload
        },
      );
      if (response.statusCode == 200 && response.data['success'] == true) {
        return ClientAssurance.fromJson(response.data['data']);
      }
      return null;
    } catch (e) {
      journalErreur('Error updating client tiers payants', e);
      return null;
    }
  }

  // DANS lib/api/api_service.dart

  /// Supprime une vente globale (Dépôt ou autre) via son ID
  ///
  /// 5.5.0 (transmission du 24/11/2026) : le serveur refuse la suppression d'une vente EN SAISIE sur un poste
  /// (`{success:false, msg}`) et toute écriture quand son heure est fausse (423) : message gardé pour l'écran
  /// ([prendreRefusSuppression]) ; rien n'est supprimé.
  Future<bool> deleteSale(String saleId) async {
    _refusSuppression = null;
    try {
      // Adaptez l'URL si besoin, c'est celle que vous m'avez donnée
      final response = await _dio.post('/ventestats/remove/$saleId');
      final d = response.data;
      if (d is Map && (d['success'] == false || d['success'] == 'false')) {
        final m = '${d['msg'] ?? d['message'] ?? ''}'.trim();
        _refusSuppression = m.isEmpty ? null : m;
        return false;
      }
      return d == true || (d is Map && d['success'] == true);
    } catch (e) {
      journalErreur('Erreur suppression vente globale', e);
      _refusSuppression = horlogeBloqueeDeErreur(e) ?? _messageRefusErreur(e);
      return false;
    }
  }

  String? _refusSuppression;

  /// Message du dernier refus de [deleteSale] (puis oublié) ; null : pas de refus lisible.
  String? prendreRefusSuppression() {
    final m = _refusSuppression;
    _refusSuppression = null;
    return m;
  }

  /// `msg` d'un refus `{success:false, msg}` reçu en erreur HTTP (400, 409…), null sinon.
  static String? _messageRefusErreur(Object e) {
    if (e is! DioException) return null;
    final d = corpsJson(e.response?.data);
    if (d == null || (d['success'] != false && d['success'] != 'false')) return null;
    final m = '${d['msg'] ?? d['message'] ?? ''}'.trim();
    return m.isEmpty ? null : m;
  }

  // NOUVEAU : Récupération des bons de réception avec détails inclus
  Future<List<ReceptionBon>> getReceptionBons({
    String query = '',
    String? dtStart,
    String? dtEnd,
  }) {
    final queryParameters = <String, dynamic>{
      'search': query,
      'grossisteId': '',
      'page': 1,
      'start': 0,
      'limit': 9999,
      // Les paramètres de tri/groupe du JSON fourni
      'group': '[{"property":"fournisseurId","direction":"ASC"}]',
      'sort': '[{"property":"fournisseurId","direction":"ASC"}]',
    };
    if (dtStart != null) queryParameters['dtStart'] = dtStart;
    if (dtEnd != null) queryParameters['dtEnd'] = dtEnd;
    return _loadList(
      'bons de réception',
      () => _dio.get('/etat-control-bon/list', queryParameters: queryParameters),
      ReceptionBon.fromJson,
    );
  }

  /// Charge une liste `{data: [...]}`. Une liste vide n'est renvoyée que si le serveur
  /// a bien répondu ; un échec (réseau, session, erreur serveur, réponse illisible)
  /// lève [ApiLoadException] avec un message clair, pour ne pas le confondre avec « aucun résultat ».
  Future<List<T>> _loadList<T>(String what, Future<Response<dynamic>> Function() request, T Function(Map<String, dynamic>) parse) async =>
      (await _loadListWithBody(what, request, parse)).$1;

  /// Comme [_loadList], mais renvoie aussi le corps de la réponse (pour lire `total`).
  Future<(List<T>, Map)> _loadListWithBody<T>(
      String what, Future<Response<dynamic>> Function() request, T Function(Map<String, dynamic>) parse) async {
    final Response<dynamic> response;
    try {
      response = await request();
    } on DioException catch (e) {
      // Requête remplacée par une plus récente (recherche à chaque frappe) : l'appelant l'ignore.
      if (e.type == DioExceptionType.cancel) rethrow;
      throw ApiLoadException(_networkMessage(e, what));
    } catch (e) {
      throw ApiLoadException('Impossible de charger les $what : $e');
    }
    final code = response.statusCode ?? 0;
    if (code != 200) throw ApiLoadException('Le serveur a refusé le chargement des $what (code $code).');
    final body = response.data;
    if (body is! Map) {
      throw ApiLoadException('Réponse inattendue du serveur pour les $what. La session a peut-être expiré : reconnectez-vous.');
    }
    final data = body['data'];
    if (data == null) return (<T>[], body);
    if (data is! List) throw ApiLoadException('Réponse inattendue du serveur pour les $what.');
    try {
      return ([for (final item in data) parse(Map<String, dynamic>.from(item as Map))], body);
    } catch (e) {
      throw ApiLoadException('Données des $what illisibles : $e');
    }
  }

  static String _networkMessage(DioException e, String what) {
    final tls = ErreurTls.de(e);
    if (tls != null) return '${tls.message} ($what non chargés)';
    if (reponseIndisponible(e.response)) return '${MessagesServeur.indisponible} ($what non chargés)';
    switch (e.type) {
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return 'Le serveur met trop de temps à répondre ($what non chargés). Vérifiez le réseau puis réessayez.';
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.connectionError:
        return '${MessagesServeur.injoignable} ($what non chargés)';
      case DioExceptionType.badResponse:
        final code = e.response?.statusCode ?? 0;
        if (code == 401 || code == 403) return 'Session expirée ou accès refusé ($what). Reconnectez-vous.';
        return 'Erreur du serveur (code $code) lors du chargement des $what.';
      default:
        if (e.error is SocketException) return '${MessagesServeur.injoignable} ($what non chargés)';
        return 'Impossible de charger les $what : ${e.message ?? e.type.name}.';
    }
  }

  // --- Ajustement de stock : un échec de chargement lève [ApiLoadException] (≠ liste vide) ---
  Future<List<TypeAjustement>> getTypesAjustement() => _loadList(
        'motifs d\'ajustement',
        () => _dio.get('/common/type-ajustements', queryParameters: {'limit': 9999}),
        TypeAjustement.fromJson,
      );

  /// Recherche produit PAR PAGES (même URL que [searchProducts]) : renvoie aussi le `total` du serveur,
  /// pour afficher « 50 sur 120 » et charger la suite. Un échec lève [ApiLoadException] (≠ produit introuvable).
  Future<ProductPage> searchProductsPageOrFail(String query, int start, int limit) async {
    final (items, body) = await _loadListWithBody(
      'produits',
      () => _dio.get('/vente/search',
          queryParameters: {'query': query, 'page': start ~/ limit + 1, 'start': start, 'limit': limit}, cancelToken: jetonDeLaZone()),
      ProductSearchResult.fromJson,
    );
    final total = int.tryParse('${body['total'] ?? ''}');
    return ProductPage(items, total ?? items.length);
  }

  /// Même recherche que [searchProducts], mais un échec lève [ApiLoadException] (≠ produit introuvable).
  Future<List<ProductSearchResult>> searchProductsOrFail(String query) => _loadList(
        'produits',
        () => _dio.get('/vente/search', queryParameters: {'query': query, 'page': 1, 'start': 0, 'limit': 30}),
        ProductSearchResult.fromJson,
      );

  Future<List<AjustementItem>> getAjustementItems(String ajustementId) => _loadList(
        'lignes d\'ajustement',
        () => _dio.get('/ajustement/items', queryParameters: {
          'ajustementId': ajustementId,
          'limit': 100,
          'start': 0,
          'page': 1,
          // Anti-cache : timestamp pour forcer une réponse fraîche
          '_dc': DateTime.now().millisecondsSinceEpoch.toString(),
        }),
        AjustementItem.fromJson,
      );

  // --- GESTION LICENCE (AJOUT) ---

  /// 4.3.0 (demande 11, option A) : enregistrement de la licence avec la cause d'un refus. `GET v1/licence/save`
  /// exige une session : sans connexion le serveur répond 401 (ou 403 « Veuillez vous connecter ») →
  /// [sessionRequise] (« Activez la licence après connexion d'un administrateur »).
  Future<({bool ok, bool sessionRequise})> enregistrerLicence(String key) async {
    try {
      final response = await _dio.get('/licence/save/$key'); // même adresse qu'avant (clé telle quelle)
      return (ok: response.statusCode == 200, sessionRequise: false);
    } on DioException catch (e) {
      final r = e.response;
      final code = r?.statusCode;
      final texte = r?.data is String ? (r!.data as String).toLowerCase() : '';
      final session = code == 401 || (code == 403 && texte.contains('vous connecter'));
      return (ok: false, sessionRequise: session);
    } catch (_) {
      return (ok: false, sessionRequise: false);
    }
  }

  Future<bool> saveLicence(String key) async {
    try {
      // L'URL demandée est /licence/save/{key}
      final response = await _dio.get('/licence/save/$key');
      // On suppose que le backend renvoie 200 OK si l'enregistrement est réussi
      // Adaptez la vérification selon le retour exact de votre API (ex: response.data['success'])
      if (response.statusCode == 200) {
        return true;
      }
      return false;
    } catch (e) {
      journalErreur('Error saving licence', e);
      return false;
    }
  }

  /// Vérification de licence qui distingue la cause d'un échec :
  /// serveur injoignable, application Prestige absente à cette adresse,
  /// erreur du serveur, ou réponse normale (licence présente / absente).
  Future<LicenceLookup> lookupLicence() async {
    try {
      final response = await _dio.get('/licence/find');
      final data = response.data;
      if (data == null || (data is String && data.trim().isEmpty)) {
        return const LicenceLookup.noLicence();
      }
      if (data is! Map) {
        return LicenceLookup.failure(LicenceIssue.unexpectedResponse, 'Réponse inattendue du serveur (${response.statusCode}).');
      }
      return LicenceLookup.found(LicenceModel.fromJson(Map<String, dynamic>.from(data)));
    } on DioException catch (e) {
      // HTTPS : certificat refusé (jamais contourné) ≠ serveur injoignable ≠ licence.
      final tls = ErreurTls.de(e);
      if (tls != null) {
        return LicenceLookup.failure(tls == ErreurTls.certificat ? LicenceIssue.certificate : LicenceIssue.notHttps, e.error?.toString() ?? e.message);
      }
      switch (e.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
        case DioExceptionType.connectionError:
          return LicenceLookup.failure(LicenceIssue.unreachable, e.message ?? e.type.name);
        case DioExceptionType.badResponse:
          final code = e.response?.statusCode ?? 0;
          if (code == 404) {
            // 404 : soit l'application Prestige n'est pas déployée à cette adresse,
            // soit elle l'est et n'a simplement pas de licence enregistrée.
            return await _prestigeAppResponds()
                ? const LicenceLookup.noLicence()
                : LicenceLookup.failure(LicenceIssue.appNotFound, 'HTTP 404 sur ${e.requestOptions.uri}');
          }
          // 502 / 503 / 504 (et 404 de Payara vérifié) : Prestige en démarrage / redéploiement → indisponible.
          if (EchecConnexion.codeIndisponible(code) || reponseIndisponible(e.response)) {
            return LicenceLookup.failure(LicenceIssue.appNotFound, 'HTTP $code');
          }
          return LicenceLookup.failure(LicenceIssue.serverError, 'HTTP $code');
        default:
          if (e.error is SocketException) {
            return LicenceLookup.failure(LicenceIssue.unreachable, e.error.toString());
          }
          return LicenceLookup.failure(LicenceIssue.unreachable, e.message ?? e.toString());
      }
    } on SocketException catch (e) {
      return LicenceLookup.failure(LicenceIssue.unreachable, e.message);
    } on TlsException catch (e) {
      return LicenceLookup.failure(ErreurTls.de(e) == ErreurTls.certificat ? LicenceIssue.certificate : LicenceIssue.notHttps, e.toString());
    } catch (e) {
      return LicenceLookup.failure(LicenceIssue.unexpectedResponse, e.toString());
    }
  }

  /// L'application Prestige est-elle déployée à cette adresse ?
  /// On interroge une route REST connue (/user/auth, sans identifiants) : si l'application
  /// est déployée elle répond (400/401/500...), sinon Payara répond 404.
  Future<bool> _prestigeAppResponds() async {
    try {
      final r = await _dio.post('/user/auth',
          data: const {}, options: Options(validateStatus: (_) => true, responseType: ResponseType.plain));
      return (r.statusCode ?? 404) != 404 && !reponseIndisponible(r);
    } catch (_) {
      return false;
    }
  }

  Future<LicenceModel?> findLicence() async {
    try {
      final response = await _dio.get('/licence/find');
      if (response.statusCode == 200 && response.data != null) {
        return LicenceModel.fromJson(response.data);
      }
      return null;
    } catch (e) {
      // Si 404 ou autre erreur, on considère qu'il n'y a pas de licence valide
      journalErreur('Error finding licence', e);
      return null;
    }
  }

  // --- GESTION VENTE DEPOT ---

  // 1. Liste des ventes dépôts (un échec lève [ApiLoadException], ≠ liste vide)
  Future<List<DepotSaleListItem>> fetchDepotSales({
    String query = '',
    String statut = 'is_Process',
    int start = 0,
    int limit = 15
  }) => _loadList(
        'ventes dépôt',
        () => _dio.get('/ventestats/preventes-depot', queryParameters: {
          'statut': statut,
          'query': query,
          'start': start,
          'limit': limit
        }),
        DepotSaleListItem.fromJson,
      );

  // 2. Charger une vente dépôt existante (Reprise)
  Future<Map<String, dynamic>?> getDepotSaleDetails(String saleId) async {
    try {
      final response = await _dio.get('/ventestats/depot/$saleId');
      if (response.statusCode == 200 && response.data['success'] == true) {
        return response.data['data'];
      }
      return null;
    } catch (e) {
      journalErreur('Erreur getDepotSaleDetails', e);
      return null;
    }
  }

  // 3. Liste des dépôts disponibles (Choix Client/Emplacement) ; un échec lève [ApiLoadException]
  Future<List<DepotModel>> fetchDepots({String query = ''}) => _loadList(
        'dépôts',
        () => _dio.get('/magasin/find-depots', queryParameters: {
          'query': query,
          'limit': 50
        }),
        DepotModel.fromJson,
      );

  // 3 bis. Recherche produit pour la vente dépôt (même appel que [searchProducts]) ;
  // un échec lève [ApiLoadException] au lieu de « produit introuvable ».
  Future<List<ProductSearchResult>> searchDepotProducts(String query) => _loadList(
        'produits',
        () => _dio.get('/vente/search', queryParameters: {'query': query, 'page': 1, 'start': 0, 'limit': 30}),
        ProductSearchResult.fromJson,
      );

  // 3 ter. Lignes d'une vente dépôt (même appel que [fetchSaleItems]) ;
  // un échec lève [ApiLoadException] au lieu d'un panier vide.
  Future<List<SaleLine>> fetchDepotSaleItems(String venteId) => _loadList(
        'lignes de la vente',
        () => _dio.get('/vente/deatails', queryParameters: {
          'venteId': venteId,
          'start': 0,
          'limit': 100
        }),
        SaleLine.fromJson,
      );

  // 4. Créer vente dépôt (Ajout 1er article)
  Future<Map<String, dynamic>?> addFirstDepotItem({
    required String clientId,
    required String emplacementId,
    required String typeDepotId,
    required String produitId,
    required int itemPu,
    required int qte,
  }) async {
    try {
      final data = {
        "clientId": clientId,
        "depot": true,
        "devis": false,
        "emplacementId": emplacementId,
        "itemPu": itemPu,
        "natureVenteId": "3", // Fixe selon vos logs
        "produitId": produitId,
        "qte": qte,
        "qteServie": qte,
        "remiseDepot": 0,
        "typeDepoId": typeDepotId,
        "userVendeurId": null,
        "venteId": null
      };

      final response = await _dio.post('/vente/add/depot', data: data);
      if (response.statusCode == 200 && response.data['success'] == true) {
        return response.data['data']; // Retourne {lgPREENREGISTREMENTID: "...", ...}
      }
      return null;
    } catch (e) {
      journalErreur('Erreur addFirstDepotItem', e);
      return null;
    }
  }

  // 5. Ajouter items suivants
  Future<bool> addNextDepotItem({
    required String venteId,
    required String clientId,
    required String emplacementId,
    required String typeDepotId,
    required String produitId,
    required int itemPu,
    required int qte,
  }) async {
    try {
      final data = {
        "clientId": clientId,
        "depot": true,
        "devis": false,
        "emplacementId": emplacementId,
        "itemPu": itemPu,
        "natureVenteId": "3",
        "produitId": produitId,
        "qte": qte,
        "qteServie": qte,
        "remiseDepot": 0,
        "typeDepoId": typeDepotId,
        "userVendeurId": null,
        "venteId": venteId
      };
      final response = await _dio.post('/vente/add/item', data: data);
      return response.statusCode == 200 && response.data['success'] == true;
    } catch (e) {
      journalErreur('Erreur addNextDepotItem', e);
      return false;
    }
  }

  // 6. Mise à jour Quantité/Prix (Endpoint spécifique VNO)
  Future<bool> updateDepotItem({
    required String itemId,
    required String produitId,
    required int itemPu,
    required int qte,
  }) async {
    try {
      final data = {
        "itemId": itemId,
        "itemPu": itemPu,
        "produitId": produitId,
        "qte": qte,
        "qteServie": qte
      };
      final response = await _dio.post('/vente/update/item/vno', data: data);
      return response.statusCode == 200 && response.data['success'] == true;
    } catch (e) {
      journalErreur('Erreur updateDepotItem', e);
      return false;
    }
  }

  // 7. Suppression Item (Endpoint spécifique VNO)
  Future<bool> removeDepotItem(String itemId) async {
    try {
      final response = await _dio.post('/vente/remove/vno/item/$itemId');
      return response.statusCode == 200 && response.data['success'] == true;
    } catch (e) {
      journalErreur('Erreur removeDepotItem', e);
      return false;
    }
  }

  // 8. Clôturer Vente Dépôt
  Future<bool> closeDepotSale({
    required String venteId,
    required String clientId,
  }) async {
    try {
      final data = {
        "banque": "",
        "clientId": clientId,
        "commentaire": "",
        "lieux": "lieux",
        "natureVenteId": "3",
        "nom": "",
        "typeRegleId": "1",
        "userVendeurId": null,
        "venteId": venteId
      };
      dernierRefusSecurite = null;
      final response = await _dio.post('/vente/clotureVenteDepot', data: data);
      return response.statusCode == 200 && response.data['success'] == true;
    } catch (e) {
      journalErreur('Erreur closeDepotSale', e);
      if (e is DioException) {
        dernierRefusSecurite = refusDeDroit(e.response?.statusCode, e.response?.data) ?? sessionChangeeDe(e.response?.statusCode, e.response?.data);
      }
      return false;
    }
  }

  // AJOUTEZ UNIQUEMENT CELLE-CI SI ELLE MANQUE (Ne touchez pas à searchProducts existant)
  Future<List<SaleLine>> fetchSaleItems(String venteId) async {
    try {
      final response = await _dio.get('/vente/deatails', queryParameters: {
        'venteId': venteId,
        'start': 0,
        'limit': 100
      });

      if (response.statusCode == 200 && response.data['data'] != null) {
        return (response.data['data'] as List)
            .map((e) => SaleLine.fromJson(e))
            .toList();
      }
      return [];
    } catch (e) {
      journalErreur('Erreur fetchSaleItems', e);
      return [];
    }
  }

// --- GESTION PROFORMA / DEVIS ---

  // Liste des proformas
  Future<List<ProformaListItem>> fetchProformas({
    String query = '',
    String dtStart = '',
    String dtEnd = ''
  }) async {
    try {
      final response = await _dio.get('/ventestats/devis', queryParameters: {
        'statut': 'devis',
        'query': query,
        'dtStart': dtStart,
        'dtEnd': dtEnd,
        'limit': 50
      });
      if (response.statusCode == 200 && response.data['data'] != null) {
        return (response.data['data'] as List).map((e) => ProformaListItem.fromJson(e)).toList();
      }
      return [];
    } catch (e) {
      journalErreur('Erreur fetchProformas', e);
      return [];
    }
  }

  // Types de devis (Comptant / Carnet)
  Future<List<TypeDevis>> fetchTypeDevis() async {
    try {
      final response = await _dio.get('/common/typedevis');
      if (response.statusCode == 200 && response.data['data'] != null) {
        return (response.data['data'] as List).map((e) => TypeDevis.fromJson(e)).toList();
      }
      return [];
    } catch (e) { return []; }
  }

  // Recherche Clients CARNET (Assurance/Carnet)
  // Endpoint : /client/all?typeClientId=2
  Future<List<ClientCarnetModel>> searchClientsCarnet(String query) async {
    try {
      final response = await _dio.get('/client/all', queryParameters: {
        'query': query,
        'typeClientId': '2', // Filtre CARNET strict
        'limit': 25
      });
      if (response.statusCode == 200 && response.data['data'] != null) {
        return (response.data['data'] as List)
            .map((e) => ClientCarnetModel.fromJson(e))
            .toList();
      }
      return [];
    } catch (e) {
      journalErreur('Erreur searchClientsCarnet', e);
      return [];
    }
  }

  // Recherche Clients COMPTANT (Lambda/Standard)
  // Endpoint : /client/lambda
  Future<List<ClientComptantModel>> searchClientsComptant(String query) async {
    try {
      final response = await _dio.get('/client/lambda', queryParameters: {
        'query': query,
        'limit': 25
      });
      if (response.statusCode == 200 && response.data['data'] != null) {
        return (response.data['data'] as List)
            .map((e) => ClientComptantModel.fromJson(e))
            .toList();
      }
      return [];
    } catch (e) {
      journalErreur('Erreur searchClientsComptant', e);
      return [];
    }
  }

  // NOTE: L'ancienne méthode searchClients générique est supprimée pour éviter les erreurs.
  // Utilisez searchClientsCarnet ou searchClientsComptant selon le contexte.

  Future<List<RemiseModel>> fetchRemises() async {
    try {
      final response = await _dio.get('/common/typeremises');

      if (response.statusCode == 200 && response.data['data'] != null) {
        final List<dynamic> allTypes = response.data['data'];

        // 1. On cherche le Type de Remise spécifique (Produit)
        final targetType = allTypes.firstWhere(
                (element) => element['lgTYPEREMISEID'] == "54291528198233221411",
            orElse: () => null
        );

        // 2. Si on l'a trouvé, on retourne sa liste interne 'remises'
        if (targetType != null && targetType['remises'] != null) {
          return (targetType['remises'] as List)
              .map((e) => RemiseModel.fromJson(e))
              .toList();
        }
      }
      return [];
    } catch (e) {
      journalErreur('Erreur fetchRemises', e);
      return [];
    }
  }

  // Appliquer Remise
  Future<bool> applyRemise({required String venteId, required String remiseId}) async {
    try {
      final response = await _dio.post('/vente/remise', data: {'venteId': venteId, 'remiseId': remiseId});
      return response.statusCode == 200 && response.data['success'] == true;
    } catch (e) { return false; }
  }

  // --- AJOUT DANS API SERVICE (SANS TOUCHER A L'EXISTANT) ---

  // On nomme la méthode différemment pour ne pas casser "calculateNet" existant
  // Endpoint : /vente/net/vno (Spécifique aux devis/proforma selon vos logs)
  Future<Map<String, dynamic>?> calculateNetProforma({required String venteId, required String remiseId}) async {
    try {
      final response = await _dio.post('/vente/net/vno', data: {
        'venteId': venteId,
        'remiseId': remiseId
      });

      if(response.statusCode == 200 && response.data['success'] == true) {
        return response.data['data'];
      }
      return null;
    } catch (e) {
      journalErreur('Erreur calculateNetProforma', e);
      return null;
    }
  }

  // 1. Pour la création initiale du devis
  Future<Map<String, dynamic>?> addFirstDevisItem({
    required String clientId,
    required String typeVenteId,
    required String produitId,
    required int itemPu,
    required int qte,
    List<Map<String, dynamic>>? tiersPayants, // Requis pour le mode carnet
  }) async {
    try {
      final response = await _dio.post('/vente/devis', data: {
        "bonRef": "",
        "clientId": clientId,
        "devis": true,
        "itemPu": itemPu,
        "natureVenteId": 1,
        "produitId": produitId,
        "qte": qte,
        "qteServie": qte,
        "remiseId": null,
        "tierspayants": tiersPayants ?? [], // Envoi des assurances
        "typeVenteId": typeVenteId,
        "userVendeurId": null,
        "venteId": null
      });
      return response.statusCode == 200 ? response.data : null;
    } catch (e) {
      journalErreur('Erreur addFirstDevisItem', e);
      return null;
    }
  }

// 2. Pour l'ajout d'articles (Proforma existante ou suite de saisie)
  Future<bool> addNextDevisItem({
    required String venteId,
    required String clientId,
    required String typeVenteId,
    required String produitId,
    required int itemPu,
    required int qte,
    List<Map<String, dynamic>>? tiersPayants,
  }) async {
    try {
      final response = await _dio.post('/vente/add/item', data: {
        "venteId": venteId,
        "clientId": clientId,
        "typeVenteId": typeVenteId,
        "produitId": produitId,
        "itemPu": itemPu,
        "qte": qte,
        "devis": true,
        "tierspayants": tiersPayants ?? [],
      });
      return response.statusCode == 200 && response.data['success'] == true;
    } catch (e) {
      journalErreur('Erreur addNextDevisItem', e);
      return false;
    }
  }

  // Récupérer le client lié à une vente spécifique (Logique rappel Proforma)
  Future<ClientModel?> getClientForSale(String clientId, String venteId) async {
    try {
      // Endpoint existant inchangé, mais on wrap le résultat dans un ClientModel générique
      // (Idéalement il faudrait savoir quel type de client c'est, mais pour la reprise de vente
      // on peut instancier un modèle simple puisque l'édition des infos client n'est pas le but premier)
      final response = await _dio.get('/client/client-assurance/$clientId/$venteId');
      if (response.statusCode == 200 && response.data['success'] == true && response.data['data'] != null) {
        // On suppose ici un format générique compatible, ou on adapte le JSON.
        // Si le JSON contient 'tiersPayants', on tente ClientCarnetModel, sinon ClientComptantModel
        final json = response.data['data'];
        if (json['tiersPayants'] != null && (json['tiersPayants'] as List).isNotEmpty) {
          return ClientCarnetModel.fromJson(json);
        } else {
          return ClientComptantModel.fromJson(json);
        }
      }
      return null;
    } catch (e) {
      journalErreur('Erreur getClientForSale', e);
      return null;
    }
  }

  // Dans lib/api/api_service.dart

  // Analyse Article
  /// Lignes de GET /info (menu Analyse article). Un échec lève [ApiLoadException] avec sa cause précise
  /// (l'ancienne version renvoyait une liste vide : l'écran n'affichait alors RIEN, sans erreur).
  /// Requête annulable par le jeton de la zone ([avecJeton]) : la recherche d'une frappe plus récente
  /// remplace celle-ci.
  Future<List<ArticleAnalysis>> fetchArticleAnalysis(String query) => fetchArticleAnalysisOrFail(query, cancelToken: jetonDeLaZone());

  /// Délai maximal d'une lecture de GET /info, quoi qu'il arrive (au-delà : erreur affichée, jamais un
  /// squelette ou une roue sans fin). Remplaçable dans les tests.
  static Duration delaiInfo = const Duration(seconds: 30);

  /// Options des lectures de GET /info : délai de réception [delaiInfo] (30 s) au lieu des 10 s du client
  /// partagé (DioClient) — le serveur calcule les ventes de 6 mois à chaque appel ; avant la 4.1.2, le client
  /// abandonnait au bout de 10 s et l'écran affichait « Délai dépassé … en 10 s » alors que [delaiInfo] annonçait
  /// 30 s. [texte] : corps lu en texte (décodé par [lignesInfo]).
  static Options optionsInfo({bool texte = false}) =>
      Options(receiveTimeout: delaiInfo, responseType: texte ? ResponseType.plain : null);

  /// Clé de zone du jeton d'annulation des recherches (voir [avecJeton]).
  static const Symbol cleJeton = #prestigeJetonAnnulation;

  /// Exécute [f] avec [jeton] : les requêtes de recherche lancées dedans ([searchProductsPageOrFail],
  /// [fetchArticleAnalysis]) sont abandonnées quand le jeton est annulé (frappe suivante).
  static Future<T> avecJeton<T>(CancelToken jeton, Future<T> Function() f) => runZoned(f, zoneValues: {cleJeton: jeton});

  /// Jeton d'annulation posé par [avecJeton] (null : requête non annulable).
  static CancelToken? jetonDeLaZone() {
    final j = Zone.current[cleJeton];
    return j is CancelToken ? j : null;
  }

  /// Ligne de GET /info?search=<CIP> du produit de ce CIP (4.0.3, F3) : le serveur cherche « commence par » et
  /// trie par nom, la 1re ligne peut être celle d'un autre produit (« 8423349D » pour « 8423349 », CIP13 qui
  /// commence par ces chiffres…) → même `codeCip`, sinon la ligne la mieux classée ([ligneDuCode]).
  static Map<String, dynamic>? ligneInfoDuCip(List<Map<String, dynamic>> lignes, String codeCip) =>
      ligneDuCode(lignes, codeCip, (l) => '${l['codeCip'] ?? ''}');

  /// Lignes de GET /info quelle que soit la forme de la réponse : liste directe (forme actuelle du serveur),
  /// objet paginé `{data: […]}` (ou `results`, `items`, `rows`, `content`), texte JSON non décodé.
  /// Les éléments qui ne sont pas des objets sont ignorés. null : réponse illisible (texte, HTML, objet sans liste).
  static List<Map<String, dynamic>>? lignesInfo(dynamic data) {
    var d = data;
    if (d == null) return const [];
    if (d is String) {
      final t = d.trim();
      if (t.isEmpty) return const [];
      try {
        d = jsonDecode(t);
      } catch (_) {
        return null;
      }
    }
    if (d is Map) {
      final liste = d['data'] ?? d['results'] ?? d['items'] ?? d['rows'] ?? d['content'];
      if (liste == null) {
        // {total: 0} / {success: true, data: null} : aucune ligne.
        final total = d['total'];
        if ((total is num && total == 0) || (d.containsKey('data') && d['success'] != false)) return const [];
        return null;
      }
      d = liste;
    }
    if (d is! List) return null;
    return [for (final e in d) if (e is Map) Map<String, dynamic>.from(e)];
  }

  /// Corps d'une réponse qui ressemble au message / à la page de connexion du serveur
  /// (« Veuillez vous connecter », page HTML de connexion) : session expirée.
  static bool ressembleSessionExpiree(dynamic data) {
    if (data is! String) return false;
    final t = data.toLowerCase();
    return t.contains('vous connecter') || (t.contains('<html') && (t.contains('login') || t.contains('connexion')));
  }

  /// Même requête et même lecture que [fetchArticleAnalysis] (GET /info?search=…, menu Analyse article),
  /// mais un échec lève [ApiLoadException] avec sa cause précise (code HTTP, délai, réseau, session expirée,
  /// réponse illisible) au lieu d'une liste vide ; une requête annulée ([cancelToken]) relance l'exception Dio
  /// d'annulation. Lecture tolérante : liste directe ou objet `{data: […]}` ([lignesInfo]).
  /// Délai maximal [delaiInfo] : jamais d'attente sans fin.
  Future<List<ArticleAnalysis>> fetchArticleAnalysisOrFail(String query, {CancelToken? cancelToken}) async {
    final Response<dynamic> response;
    final jeton = cancelToken ?? CancelToken();
    final delai = delaiInfo;
    try {
      // Corps lu en TEXTE puis décodé ici ([lignesInfo]) : un corps qui n'est pas du JSON (« Veuillez vous
      // connecter » d'un 401, page HTML) donne un message précis au lieu d'une erreur de décodage Dio.
      response = await _dio
          .get('/info', queryParameters: {'search': query}, cancelToken: jeton, options: optionsInfo(texte: true))
          .timeout(delai, onTimeout: () {
        jeton.cancel('Délai dépassé (GET /info)');
        throw ApiLoadException('Délai dépassé : pas de réponse du serveur en ${delai.inSeconds} s (GET /info). Réessayez.');
      });
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) rethrow;
      throw ApiLoadException(analyseErreurMessage(e));
    }
    final code = response.statusCode ?? 0;
    if (code != 200) throw ApiLoadException('Le serveur a répondu HTTP $code (GET /info).');
    final data = response.data;
    final lignes = lignesInfo(data);
    if (lignes == null) {
      if (ressembleSessionExpiree(data)) throw ApiLoadException('Session expirée — reconnectez-vous (GET /info, HTTP $code).');
      throw ApiLoadException('Réponse illisible du serveur (GET /info, HTTP $code) : ni liste de produits ni objet {data: […]}.');
    }
    try {
      return [for (final e in lignes) ArticleAnalysis.fromJson(e)];
    } catch (e) {
      throw ApiLoadException('Données illisibles (GET /info) : $e');
    }
  }

  /// Message précis d'un échec de GET /info : délai (avec sa durée), code HTTP, réseau.
  static String messageErreurInfo(Object e) {
    if (e is ApiLoadException) return e.message;
    if (e is DioException) return analyseErreurMessage(e);
    if (e is TimeoutException) return 'Délai dépassé : pas de réponse du serveur (GET /info). Réessayez.';
    return 'Analyse indisponible : $e';
  }

  static String analyseErreurMessage(DioException e) {
    String secondes(Duration? d) => d == null ? '' : ' en ${d.inSeconds} s';
    if (reponseIndisponible(e.response)) return '${MessagesServeur.indisponible} (GET /info)';
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
        return '${MessagesServeur.injoignable} (GET /info)';
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return 'Délai dépassé : pas de réponse du serveur${secondes(e.requestOptions.receiveTimeout)} (GET /info).';
      case DioExceptionType.badResponse:
        final code = e.response?.statusCode ?? 0;
        if (code == 401 || (code == 403 && ressembleSessionExpiree(e.response?.data))) {
          return 'Session expirée — reconnectez-vous (HTTP $code, GET /info).';
        }
        if (code == 403) return 'Accès refusé (HTTP 403, GET /info).';
        return 'Le serveur a répondu HTTP $code (GET /info).';
      case DioExceptionType.connectionError:
        return '${MessagesServeur.injoignable} (GET /info)';
      case DioExceptionType.badCertificate:
        return '${ErreurTls.messageCertificat} (GET /info)';
      default:
        if (e.error is SocketException) return '${MessagesServeur.injoignable} (GET /info)';
        final tls = ErreurTls.de(e);
        if (tls != null) return '${tls.message} (GET /info)';
        if (e.error is FormatException) {
          final code = e.response?.statusCode;
          if (code == 401 || ressembleSessionExpiree(e.response?.data)) return 'Session expirée — reconnectez-vous (GET /info).';
          return 'Réponse illisible du serveur (GET /info${code == null ? '' : ', HTTP $code'}).';
        }
        return 'Échec de GET /info : ${e.message ?? e.type.name}.';
    }
  }

  // Ajoutez ceci dans lib/api/api_service.dart

  /// Méthode générique pour effectuer des requêtes HTTP (GET, POST, etc.)
  Future<dynamic> request({
    required String method,
    required String url,
    Map<String, dynamic>? data,
    Map<String, dynamic>? queryParameters,
  }) async {
    try {
      final response = await _dio.request(
        url,
        data: data,
        queryParameters: queryParameters,
        options: Options(method: method),
      );
      return response.data;
    } catch (e) {
      journalErreur('Erreur ApiService.request', e);
      return null;
    }
  }

}