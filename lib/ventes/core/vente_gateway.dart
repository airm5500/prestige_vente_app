// lib/ventes/core/vente_gateway.dart
// Accès serveur des trois ventes (Pré-vente, Assurance, Carnet), version fiable :
// mêmes URL et mêmes données que lib/api/api_service.dart (copiées à l'identique),
// mais chaque appel renvoie un VenteResult : le message du serveur n'est jamais perdu
// et une panne n'est jamais confondue avec « aucun résultat ».
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:prestige_vente_app/services/search_mode.dart';
import 'package:prestige_vente_app/ventes/core/gs1_vente.dart';
import 'package:prestige_vente_app/ventes/assurance/prix_reference.dart';
import 'package:prestige_vente_app/api/models/reference_tp.dart';
import 'package:prestige_vente_app/ventes/common/remise_vente.dart';
import 'package:prestige_vente_app/api/utilisateur_session.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/models/assurance_sale_summary.dart';
import 'package:prestige_vente_app/api/models/ayant_droit.dart';
import 'package:prestige_vente_app/api/models/client_assurance.dart';
import 'package:prestige_vente_app/api/models/payment_method_qr.dart';
import 'package:prestige_vente_app/api/qr_images_modes.dart';
import 'package:prestige_vente_app/api/models/product.dart';
import 'package:prestige_vente_app/api/models/sale.dart';
import 'package:prestige_vente_app/api/models/tiers_payant_assurance.dart';
import 'package:prestige_vente_app/horsligne/client_ref.dart';
import 'package:prestige_vente_app/horsligne/synchro_officine.dart';
import 'package:prestige_vente_app/horsligne/routes_app_vente.dart';
import 'package:prestige_vente_app/serveur/adresse_serveur.dart';
import 'package:prestige_vente_app/ventes/core/product_lookup.dart';
import 'package:prestige_vente_app/ventes/core/vente_result.dart';
import 'package:prestige_vente_app/serveur/horloge_serveur.dart';
import 'package:prestige_vente_app/serveur/panne_serveur.dart';

/// Tiers payant d'une vente (forme attendue par le serveur).
typedef VenteTp = ({String compteTp, String numBon, int taux});

/// Règlement d'un paiement en plusieurs modes : part du mode ; [montantVerse] = reçu (espèces).
typedef VenteReglement = ({String typeReglementId, int montant, int? montantVerse});

/// Modes de règlement acceptés par le serveur dans une même clôture.
const int maxReglements = 2;

/// Contrôle d'une liste de règlements (null = correcte) : le serveur ne vérifie pas la somme.
String? reglementsInvalides(List<VenteReglement> reglements, int net) {
  if (reglements.isEmpty) return 'Aucun mode de règlement.';
  if (reglements.length > maxReglements) return '$maxReglements modes de règlement au maximum.';
  if (reglements.map((r) => r.typeReglementId).toSet().length != reglements.length) return 'Un même mode ne peut être utilisé qu\'une fois.';
  if (reglements.any((r) => r.montant <= 0)) return 'Chaque mode doit avoir un montant supérieur à 0.';
  final total = reglements.fold<int>(0, (s, r) => s + r.montant);
  if (total != net) return 'La somme des règlements ($total) doit être égale au net à payer ($net).';
  return null;
}

/// Mode principal (plus gros montant ; le premier en cas d'égalité) : typeRegleId de la clôture.
VenteReglement reglementPrincipal(List<VenteReglement> reglements) =>
    reglements.reduce((a, b) => b.montant > a.montant ? b : a);

abstract class VenteGateway {
  // --- Produits / panier (commun) ---
  Future<VenteResult<List<ProductSearchResult>>> searchProducts(String query);

  /// Recherche par pages avec le total du serveur (voir ProductLookup / ProductPager).
  Future<VenteResult<ProductPage>> searchProductsPage(String query, int start, int limit);
  Future<VenteResult<List<SaleItemDetail>>> saleDetails(String venteId);
  Future<VenteResult<void>> removeItem(String itemId);
  Future<VenteResult<void>> updateItem({required String itemId, required String produitId, required int qte, required int itemPu});
  Future<VenteResult<void>> terminerPrevente(String venteId);

  // --- Vente comptant (VNO) ---
  /// Renvoie l'identifiant de la vente (créée au 1er article).
  Future<VenteResult<String>> addItemVno({required String produitId, required int qte, required int itemPu, String? venteId, required bool prevente});
  Future<VenteResult<SaleSummary>> netVno(String venteId);
  Future<VenteResult<void>> updateClient(String venteId, String clientId);
  Future<VenteResult<Map<String, dynamic>>> cloturerVno({
    required String venteId,
    required SaleSummary summary,
    required String typeReglementId,
    required String clientId,
    required String userVendeurId,
    int? montantRecu,
    int? montantRemis,
  });

  /// Clôture comptant en plusieurs modes : une seule requête avec la liste des règlements
  /// (typeRegleId = mode principal). Liste contrôlée avant l'envoi.
  Future<VenteResult<Map<String, dynamic>>> cloturerVnoReglements({
    required String venteId,
    required SaleSummary summary,
    required List<VenteReglement> reglements,
    required String clientId,
    required String userVendeurId,
    required int montantRecu,
    required int montantRemis,
  });
  Future<VenteResult<List<PaymentMethod>>> paymentMethods();
  Future<VenteResult<List<PaymentMethodQr>>> paymentMethodsWithQr();

  /// Préventes à encaisser (statut is_Process), comme getPreventes.
  Future<VenteResult<List<PreventeListItem>>> preventes();

  /// Historique 50 dernières ventes d'un type ('1' VNO, '2' assurance, '3' carnet), comme fetchPreventesByType.
  Future<VenteResult<List<PreventeListItem>>> ventesByType(String typeVenteId);

  /// Détail complet d'une vente (/ventestats/{id}).
  Future<VenteResult<Map<String, dynamic>>> fullSale(String venteId);

  // --- Assurance / carnet ---
  Future<VenteResult<List<ClientAssurance>>> searchClients(String query, {required String typeClientId});
  Future<VenteResult<List<TiersPayantAssurance>>> searchTiersPayants(String query, {required bool carnet});
  Future<VenteResult<List<AyantDroit>>> ayantDroits(String clientId);
  Future<VenteResult<AyantDroit>> createAyantDroit({required String clientId, required String firstName, required String lastName, required String numSecu});
  Future<VenteResult<ClientAssurance>> createClientAssurance({
    required String firstName,
    required String lastName,
    required String numSecu,
    required String tiersPayantId,
    required int pourcentage,
  });
  Future<VenteResult<ClientAssurance>> createClientCarnet({required String firstName, required String lastName, required String numSecu, required String tiersPayantId});
  Future<VenteResult<ClientAssurance>> addTiersPayantToClient({required ClientAssurance client, required Map<String, dynamic> newTiersPayantPayload});
  Future<VenteResult<ClientAssurance>> updateClientAssurance({required ClientAssurance client, required List<Map<String, dynamic>> tiersPayantsPayload});

  /// Ajout d'un article à une vente assurance ('2') ou carnet ('3'). Renvoie l'identifiant de la vente.
  Future<VenteResult<String>> addItemAssurance({
    required String produitId,
    required int qte,
    required int itemPu,
    required String clientId,
    required String ayantDroitId,
    required String natureVenteId,
    required String typeVenteId,
    required String? userVendeurId,
    required List<VenteTp> tierspayants,
    String? venteId,
  });
  Future<VenteResult<AssuranceSaleSummary>> netAssurance({required String venteId, required List<VenteTp> tierspayants});
  Future<VenteResult<Map<String, dynamic>>> cloturerAssurance({
    required String venteId,
    required String clientId,
    required String ayantDroitId,
    required String natureVenteId,
    required String typeVenteId,
    required String? userVendeurId,
    required AssuranceSaleSummary summary,
    required String typeReglementId,
    required List<VenteTp> tierspayants,
    int? montantRecu,
    int? montantRemis,
  });

  /// Clôture assurance (part client) en plusieurs modes, comme [cloturerVnoReglements].
  Future<VenteResult<Map<String, dynamic>>> cloturerAssuranceReglements({
    required String venteId,
    required String clientId,
    required String ayantDroitId,
    required String natureVenteId,
    required String typeVenteId,
    required String? userVendeurId,
    required AssuranceSaleSummary summary,
    required List<VenteReglement> reglements,
    required List<VenteTp> tierspayants,
    required int montantRecu,
    required int montantRemis,
  });
}

/// 4.13.0 — client d'une vente comptant (« client rapide » du poste, route v1/client/lambda).
/// [nom] = strFIRSTNAME, [prenom] = strLASTNAME, [telephone] = strADRESSE (le poste l'affiche comme « Téléphone »).
/// Données personnelles : jamais écrites dans un journal (ni nom, ni téléphone, ni texte cherché).
class ClientVente {
  final String id;
  final String nom;
  final String prenom;
  final String telephone;
  const ClientVente({required this.id, required this.nom, required this.prenom, this.telephone = ''});

  static String _t(Object? v) => v == null || '$v' == 'null' ? '' : '$v'.trim();

  /// Client lu dans une réponse du serveur ; null sans identifiant (un nom seul ne se rattache pas).
  static ClientVente? depuisJson(Object? j) {
    if (j is! Map) return null;
    final id = _t(j['lgCLIENTID']);
    if (id.isEmpty) return null;
    return ClientVente(id: id, nom: _t(j['strFIRSTNAME']), prenom: _t(j['strLASTNAME']), telephone: _t(j['strADRESSE']));
  }

  /// « NOM Prénom » (ou « Client » si le serveur n'a renvoyé aucun nom).
  String get nomComplet {
    final n = '$nom $prenom'.trim();
    return n.isEmpty ? 'Client' : n;
  }

  /// Ne jamais afficher ni journaliser l'objet entier par erreur.
  @override
  String toString() => 'ClientVente(…)';
}

/// 4.13.0 — client d'une vente COMPTANT : recherche, création rapide, rattachement immédiat à la vente.
/// Interface à part (comme [ClientRefGateway]) : une passerelle qui ne l'implémente pas n'affiche pas la zone Client.
abstract class ClientVenteGateway {
  /// GET v1/client/lambda?query= (nom, prénom, « nom prénom » ou numéro).
  Future<VenteResult<List<ClientVente>>> rechercherClientsVente(String texte);

  /// POST v1/client/add/lambda : refus du serveur → son `msg` tel quel.
  Future<VenteResult<ClientVente>> creerClientVente({required String nom, required String prenom, required String telephone});

  /// POST v1/vente/update/client {venteId, clientId} ; [clientId] null = retirer le client.
  /// Seul un `lgCLIENTID` reçu du serveur est envoyé (jamais un nom de mode de règlement).
  Future<VenteResult<void>> rattacherClientVente(String venteId, String? clientId);
}

/// Réponse `success:true` du serveur pour un identifiant inconnu : le client de la vente n'a PAS changé.
bool clientInchangeDe(Object? body) {
  if (body is! Map) return false;
  final m = '${body['msg'] ?? ''}'.toLowerCase();
  return m.contains('client inconnu') || m.contains('inchang');
}

/// Recherche de client lancée à partir de 3 caractères, ou d'un numéro de 4 chiffres (espaces ignorés).
bool rechercheClientPossible(String texte) {
  final t = texte.trim();
  final chiffres = t.replaceAll(RegExp(r'[\s.\-]'), '');
  if (chiffres.isNotEmpty && RegExp(r'^\+?\d+$').hasMatch(chiffres)) return chiffres.replaceAll('+', '').length >= 4;
  return t.replaceAll(RegExp(r'\s+'), ' ').length >= 3;
}

class DioVenteGateway
    implements VenteGateway, ClientRefGateway, ClientVenteGateway, RemiseVenteGateway, RemiseVenteNetGateway, PrixReferenceGateway, ApercuPremierGateway {
  final ApiService _api;

  /// H4 : clé client envoyée (en-tête `X-Client-Ref`) sur la création de la vente (1ᵉʳ article) ; null = aucune.
  final String? _clientRef;
  DioVenteGateway(this._api) : _clientRef = null;
  DioVenteGateway._avecRef(this._api, String this._clientRef);

  Dio get _dio => _api.dio;

  /// En-tête de la clé client sur une création (rien sans clé : requête identique à l'origine).
  Options? _creation(bool first) {
    final ref = _clientRef;
    return first && ref != null ? Options(headers: {enteteClientRef: ref}) : null;
  }

  // ---------------------------------------------------------------------------
  // H4 — clé client (serveur avec le patch docs/serveur/H4_client_ref.patch)
  // ---------------------------------------------------------------------------

  @override
  VenteGateway avecClientRef(String ref) => DioVenteGateway._avecRef(_api, ref);

  @override
  Future<bool> clientRefSupporte() => CapaciteClientRef.verifier(_dio.options.baseUrl, () async {
        // /app-vente/capacites, repli sur l'ancien /mobile/capacites (voir routes_app_vente.dart).
        final r = await RoutesAppVente.lireCapacites(_dio.options.baseUrl, (chemin) async {
          final x = await _dio.get(chemin, options: Options(validateStatus: (_) => true));
          return (status: x.statusCode ?? 0, body: x.data);
        });
        return CapaciteClientRef.depuisReponse(r.status, r.body);
      });

  @override
  Future<VenteResult<ClientRefInfo?>> lireClientRef(String ref) async {
    try {
      final chemin = RoutesAppVente.clientRef(ref, RoutesAppVente.prefixePour(_dio.options.baseUrl));
      final r = await _dio.get(chemin, options: Options(validateStatus: (_) => true));
      return clientRefDepuisReponse(r.statusCode ?? 0, r.data);
    } on DioException catch (e) {
      return VenteFailed(_networkMessage(e, 'relire la création'));
    } catch (e) {
      return VenteFailed('Impossible de relire la création : $e');
    }
  }

  // ---------------------------------------------------------------------------
  // Exécution commune
  // ---------------------------------------------------------------------------

  /// Exécute la requête. `write` : opération qui modifie le serveur (délai de réponse dépassé = peut-être appliquée).
  Future<VenteResult<dynamic>> _call(Future<Response<dynamic>> Function() request, {required String what, bool write = false}) async {
    try {
      final r = await request();
      final code = r.statusCode ?? 0;
      final refus = _refusSecurite(code, r.data);
      if (refus != null) return refus;
      if (code != 200 && code != 202) {
        return VenteFailed('Erreur du serveur (code $code) : $what.', maybeApplied: write);
      }
      final body = r.data;
      if (body is Map && body['success'] == false) {
        final msg = '${body['msg'] ?? body['message'] ?? ''}'.trim();
        // 4.15.0 (demande 62) : clôture refusée d'une prévente déjà payée par mobile money (message tel quel).
        final code = body['paiementMobile'] == true ? VenteRefused.codePaiementMobile : body['codeError']?.toString();
        return VenteRefused(msg.isEmpty ? 'Le serveur a refusé : $what.' : msg, code: code);
      }
      if (body is String && body.trim().startsWith('<')) {
        return VenteFailed('Réponse inattendue du serveur ($what). La session a peut-être expiré : reconnectez-vous.');
      }
      return VenteOk(body);
    } on DioException catch (e) {
      final refus = _refusSecurite(e.response?.statusCode, e.response?.data);
      if (refus != null) return refus;
      return VenteFailed(_networkMessage(e, what), maybeApplied: write && _mayHaveReached(e));
    } catch (e) {
      return VenteFailed('Impossible de $what : $e', maybeApplied: write);
    }
  }

  /// 4.5.1 (demande du serveur du 19/10/2026) : refus de sécurité, rien n'a été enregistré.
  /// - 403 `interdit` (droit manquant) : refus avec le message du serveur — la vente reste telle quelle, aucune
  ///   relance, JAMAIS une déconnexion (seul 401 = session absente) ;
  /// - 409 `sessionChangee` : échec sans effet (la requête n'a pas été exécutée ; l'application revient à l'accueil,
  ///   lib/connexion/changement_utilisateur.dart) ; une vente hors ligne reste en attente (aucune anomalie).
  static VenteResult<dynamic>? _refusSecurite(int? code, Object? body) {
    final interdit = refusDeDroit(code, body);
    if (interdit != null) return VenteRefused(interdit, code: VenteRefused.codeInterdit);
    // 5.9.0 : envoi depuis la file refusé par les synchronisations (409 AUTRE_OFFICINE / TROP_ANCIENNE, rien d'écrit).
    final synchro = SynchroOfficine.refusDe(code, body);
    if (synchro != null) return VenteRefused(synchro.message, code: synchro.code);
    final change = sessionChangeeDe(code, body);
    if (change != null) return VenteFailed(change);
    // 5.5.0 : heure du serveur fausse (423 horlogeBloquee) : refus, rien n'a été exécuté (file : vente gardée).
    final horloge = horlogeBloqueeDe(code, body);
    if (horloge != null) return VenteRefused(horloge, code: VenteRefused.codeHorloge);
    return null;
  }

  // Échec TLS (certificat refusé, port non HTTPS) : la requête n'est jamais partie.
  // 4.3.3 : Prestige non déployé (404 de Payara vérifié, 502/503/504) : rien n'a été exécuté.
  static bool _mayHaveReached(DioException e) => ErreurTls.de(e) != null || reponseIndisponible(e.response)
      ? false
      : switch (e.type) {
        DioExceptionType.connectionTimeout => false,
        DioExceptionType.sendTimeout => false,
        DioExceptionType.cancel => false,
        DioExceptionType.connectionError => false,
        DioExceptionType.badCertificate => false,
        // Délai de réponse dépassé, erreur serveur, connexion coupée en cours : la requête a pu être traitée.
        _ => true,
      };

  static String _networkMessage(DioException e, String what) {
    final tls = ErreurTls.de(e);
    if (tls != null) return '${tls.message} ($what)';
    // 4.3.3 : serveur injoignable (aucune réponse) ≠ Prestige indisponible (démarrage / redéploiement).
    if (reponseIndisponible(e.response)) return '${MessagesServeur.indisponible} ($what)';
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.connectionError:
        return '${MessagesServeur.injoignable} ($what)';
      case DioExceptionType.receiveTimeout:
        return 'Le serveur met trop de temps à répondre ($what). Vérification nécessaire avant de réessayer.';
      case DioExceptionType.badResponse:
        final code = e.response?.statusCode ?? 0;
        if (code == 401 || code == 403) return 'Session expirée ou accès refusé ($what). Reconnectez-vous.';
        final data = e.response?.data;
        if (data is Map && (data['msg'] ?? data['message']) != null) return '${data['msg'] ?? data['message']}';
        return 'Erreur du serveur (code $code) : $what.';
      default:
        if (e.error is SocketException) return '${MessagesServeur.injoignable} ($what)';
        return 'Impossible de $what : ${e.message ?? e.type.name}.';
    }
  }

  /// Liste `data: [...]` → objets ; réponse illisible = échec (jamais une liste vide).
  VenteResult<List<T>> _list<T>(VenteResult<dynamic> r, String what, T Function(Map<String, dynamic>) parse) {
    if (r is! VenteOk) return r.map((_) => <T>[]);
    final body = r.value;
    if (body is! Map) return VenteFailed('Réponse inattendue du serveur ($what).');
    final data = body['data'];
    if (data == null) return const VenteOk([]);
    if (data is! List) return VenteFailed('Réponse inattendue du serveur ($what).');
    try {
      return VenteOk([for (final e in data) if (e is Map) parse(Map<String, dynamic>.from(e))]);
    } catch (e) {
      return VenteFailed('Données illisibles ($what) : $e');
    }
  }

  VenteResult<T> _object<T>(VenteResult<dynamic> r, String what, T Function(Map<String, dynamic>) parse) {
    if (r is! VenteOk) return r.map((_) => throw StateError('inutilisé'));
    final body = r.value;
    try {
      final data = body is Map ? body['data'] : null;
      if (data is! Map) return VenteFailed('Réponse inattendue du serveur ($what).');
      return VenteOk(parse(Map<String, dynamic>.from(data)));
    } catch (e) {
      return VenteFailed('Données illisibles ($what) : $e');
    }
  }

  VenteResult<void> _void(VenteResult<dynamic> r, {bool requireSuccess = true}) {
    if (r is! VenteOk) return r.map((_) {});
    final body = r.value;
    if (requireSuccess && !(body is Map && body['success'] == true)) {
      return const VenteRefused('Le serveur n\'a pas confirmé l\'opération.');
    }
    return const VenteOk(null);
  }

  static List<Map<String, dynamic>> _tp(List<VenteTp> tps) =>
      [for (final tp in tps) {"cmu": "false", "compteTp": tp.compteTp, "numBon": tp.numBon, "taux": tp.taux}];

  // ---------------------------------------------------------------------------
  // Produits / panier
  // ---------------------------------------------------------------------------

  @override
  Future<VenteResult<List<ProductSearchResult>>> searchProducts(String query) async => _list(
        await _call(() => _dio.get('/vente/search', queryParameters: {'query': query, 'page': 1, 'start': 0, 'limit': 30}),
            what: 'rechercher le produit'),
        'recherche produit',
        ProductSearchResult.fromJson,
      );

  /// Recherche par pages avec le total du serveur (« 50 sur 252 »), pour ne plus couper la liste.
  @override
  Future<VenteResult<ProductPage>> searchProductsPage(String query, int start, int limit) async {
    final r = await _call(
      () => _dio.get('/vente/search', queryParameters: {'query': query, 'page': start ~/ limit + 1, 'start': start, 'limit': limit}),
      what: 'rechercher le produit',
    );
    final list = _list(r, 'recherche produit', ProductSearchResult.fromJson);
    if (list is! VenteOk<List<ProductSearchResult>>) return list.map((_) => const ProductPage([], 0));
    final body = (r as VenteOk).value;
    final total = body is Map ? int.tryParse('${body['total'] ?? ''}') : null;
    return VenteOk(ProductPage(list.value, total ?? list.value.length));
  }

  @override
  Future<VenteResult<List<SaleItemDetail>>> saleDetails(String venteId) async => _list(
        await _call(() => _dio.get('/vente/deatails', queryParameters: {'venteId': venteId, 'page': 1, 'start': 0, 'limit': 100}),
            what: 'relire le panier'),
        'panier',
        SaleItemDetail.fromJson,
      );

  @override
  Future<VenteResult<void>> removeItem(String itemId) async =>
      _void(await _call(() => _dio.post('/vente/remove/vno/item/$itemId'), what: 'supprimer la ligne', write: true));

  @override
  Future<VenteResult<void>> updateItem({required String itemId, required String produitId, required int qte, required int itemPu}) async => _void(
        await _call(
          () => _dio.post('/vente/update/item/vno', data: {"itemId": itemId, "produitId": produitId, "qte": qte, "qteServie": qte, "itemPu": itemPu}),
          what: 'modifier la ligne',
          write: true,
        ),
      );

  @override
  Future<VenteResult<void>> terminerPrevente(String venteId) async =>
      _void(await _call(() => _dio.put('/vente/terminerprevente/$venteId'), what: 'enregistrer la prévente', write: true));

  // ---------------------------------------------------------------------------
  // Vente comptant
  // ---------------------------------------------------------------------------

  @override
  Future<VenteResult<String>> addItemVno({required String produitId, required int qte, required int itemPu, String? venteId, required bool prevente}) async {
    final first = venteId == null;
    final r = await _call(
      () => _dio.post(first ? '/vente/add/vno' : '/vente/add/item', data: {
        "typeVenteId": "1",
        "natureVenteId": "1",
        "produitId": produitId,
        "itemPu": itemPu,
        "qte": qte,
        "qteServie": qte,
        "devis": false,
        "venteId": venteId,
        "prevente": prevente,
        "remiseId": null,
        "userVendeurId": null,
        // 4.9.0 : lot de la boîte scannée (lecture GS1, mode B), comme le web ; absent sinon (corps inchangé).
        ...LotScanneEnAttente.champ(produitId),
      }, options: _creation(first)),
      what: 'ajouter le produit',
      write: true,
    );
    // Comme addItemToSale : l'identifiant renvoyé n'est lu qu'au 1er article.
    return _saleId(r, venteId, readResponseId: first);
  }

  VenteResult<String> _saleId(VenteResult<dynamic> r, String? venteId, {bool readResponseId = true}) {
    if (r is! VenteOk) return r.map((_) => '');
    final body = r.value;
    if (!(body is Map && body['success'] == true)) return const VenteRefused('Le serveur n\'a pas confirmé l\'ajout.');
    final data = body['data'];
    final id = readResponseId && data is Map ? data['lgPREENREGISTREMENTID']?.toString() : null;
    final result = (id != null && id.isNotEmpty) ? id : venteId;
    if (result == null || result.isEmpty) {
      return const VenteFailed('Vente créée sans identifiant renvoyé : vérifiez la liste des préventes.', maybeApplied: true);
    }
    return VenteOk(result);
  }

  @override
  Future<VenteResult<SaleSummary>> netVno(String venteId) async {
    final r = await _call(() => _dio.post('/vente/net/vno', data: {"venteId": venteId, "checkUg": false}), what: 'calculer le net');
    if (r is! VenteOk) return r.map((_) => throw StateError('inutilisé'));
    try {
      return VenteOk(SaleSummary.fromNetResponse(Map<String, dynamic>.from(r.value as Map)));
    } catch (e) {
      return VenteFailed('Net illisible : $e');
    }
  }

  // ---------------------------------------------------------------------------
  // 4.14.0 — remise de la vente (contrat du web, lib/ventes/common/remise_vente.dart)
  // ---------------------------------------------------------------------------

  @override
  Future<VenteResult<List<RemiseOption>>> remisesVente() async {
    final r = await _call(() => _dio.get('/common/remises-client'), what: 'lire les remises');
    if (r is! VenteOk) return r.map((_) => <RemiseOption>[]);
    final body = r.value;
    final data = body is Map ? body['data'] : null;
    if (data is! List) return const VenteFailed('Réponse inattendue du serveur (remises).');
    return VenteOk([for (final e in data) RemiseOption.depuisJson(e)].whereType<RemiseOption>().toList());
  }

  @override
  Future<VenteResult<void>> appliquerRemise(String venteId, String? remiseId) async => _void(
        await _call(() => _dio.post('/vente/remise', data: {"remiseId": remiseId, "venteId": venteId}), what: 'appliquer la remise', write: true),
      );

  /// 4.15.1 (demande 63, point 5) : même appel, avec le net d'une vente comptant quand le serveur le rend (`data`,
  /// identique à celui de net/vno) ; null sans `data` (serveur ancien, assurance / carnet).
  @override
  Future<VenteResult<SaleSummary?>> appliquerRemiseNet(String venteId, String? remiseId) async {
    final r = await _call(() => _dio.post('/vente/remise', data: {"remiseId": remiseId, "venteId": venteId}), what: 'appliquer la remise', write: true);
    final v = _void(r);
    if (v is! VenteOk) return v.map((_) => null);
    final data = (r as VenteOk).value['data'];
    if (data is! Map || data['montantNet'] == null) return const VenteOk(null);
    try {
      return VenteOk(SaleSummary.fromNetResponse({'data': Map<String, dynamic>.from(data), 'lgPREENREGISTREMENTID': venteId}));
    } catch (_) {
      return const VenteOk(null);
    }
  }

  @override
  Future<VenteResult<SaleSummary>> netVnoRemise(String venteId, String? remiseId) async {
    final r = await _call(
      () => _dio.post('/vente/net/vno', data: {"remiseId": remiseId, "venteId": venteId, "checkUg": false}),
      what: 'calculer le net',
    );
    if (r is! VenteOk) return r.map((_) => throw StateError('inutilisé'));
    try {
      return VenteOk(SaleSummary.fromNetResponse(Map<String, dynamic>.from(r.value as Map)));
    } catch (e) {
      return VenteFailed('Net illisible : $e');
    }
  }

  /// 4.13.0 : plus appelée à l'encaissement (l'application y envoyait le nom du mode de règlement).
  /// Le client d'une vente comptant passe par [rattacherClientVente], avec un `lgCLIENTID` reçu du serveur.
  @override
  Future<VenteResult<void>> updateClient(String venteId, String clientId) => rattacherClientVente(venteId, clientId);

  // ---------------------------------------------------------------------------
  // 4.13.0 — client d'une vente comptant
  // ---------------------------------------------------------------------------

  @override
  Future<VenteResult<List<ClientVente>>> rechercherClientsVente(String texte) async {
    final r = await _call(() => _dio.get('/client/lambda', queryParameters: {'query': texte.trim()}), what: 'rechercher le client');
    if (r is! VenteOk) return r.map((_) => <ClientVente>[]);
    final body = r.value;
    final data = body is Map ? body['data'] : null;
    if (body is! Map || (data != null && data is! List)) return const VenteFailed('Réponse inattendue du serveur (recherche de client).');
    return VenteOk([
      for (final e in (data as List?) ?? const [])
        if (ClientVente.depuisJson(e) case final c?) c,
    ]);
  }

  @override
  Future<VenteResult<ClientVente>> creerClientVente({required String nom, required String prenom, required String telephone}) async {
    final r = await _call(
      () => _dio.post('/client/add/lambda', data: {
        "strFIRSTNAME": nom.trim(),
        "strLASTNAME": prenom.trim(),
        "strADRESSE": telephone.trim(),
        // Type « client standard » (6), comme le formulaire du poste : la recherche v1/client/lambda ne trouve que lui.
        "lgTYPECLIENTID": "6",
      }),
      what: 'créer le client',
      write: true,
    );
    if (r is! VenteOk) return r.map((_) => throw StateError('inutilisé'));
    final body = r.value;
    final c = body is Map ? ClientVente.depuisJson(body['data']) : null;
    if (body is! Map || body['success'] != true) return const VenteRefused('Le serveur n\'a pas confirmé la création du client.');
    if (c == null) return const VenteFailed('Client créé sans identifiant renvoyé : cherchez-le avant de le recréer.', maybeApplied: true);
    return VenteOk(c);
  }

  @override
  Future<VenteResult<void>> rattacherClientVente(String venteId, String? clientId) async {
    final r = await _call(
      () => _dio.post('/vente/update/client', data: {"venteId": venteId, "clientId": clientId}),
      what: clientId == null ? 'retirer le client' : 'associer le client',
      write: true,
    );
    // « Client inconnu : le client de la vente est inchangé » (success:true) : rien n'a changé, le dire.
    if (r case VenteOk(:final value) when clientId != null && clientInchangeDe(value)) {
      final m = '${(value as Map)['msg'] ?? ''}'.trim();
      return VenteRefused(m.isEmpty ? 'Client inconnu : le client de la vente est inchangé.' : m);
    }
    return _void(r);
  }

  @override
  Future<VenteResult<Map<String, dynamic>>> cloturerVno({
    required String venteId,
    required SaleSummary summary,
    required String typeReglementId,
    required String clientId,
    required String userVendeurId,
    int? montantRecu,
    int? montantRemis,
  }) async {
    final r = await _call(
      () => _dio.post('/vente/cloturer/vno',
          data: _vnoBody(
            venteId: venteId,
            summary: summary,
            reglements: [
              {"montant": summary.montantNet, "montantAttentu": summary.montantNet, "typeReglement": typeReglementId}
            ],
            typeRegleId: typeReglementId,
            clientId: clientId,
            userVendeurId: userVendeurId,
            montantRecu: montantRecu,
            montantRemis: montantRemis,
          )),
      what: 'encaisser la vente',
      write: true,
    );
    return _closeResult(r);
  }

  /// Corps de la clôture comptant (même forme qu'avant ; seule la liste des règlements varie).
  static Map<String, dynamic> _vnoBody({
    required String venteId,
    required SaleSummary summary,
    required List<Map<String, dynamic>> reglements,
    required String typeRegleId,
    required String clientId,
    required String userVendeurId,
    int? montantRecu,
    int? montantRemis,
  }) =>
      {
        "banque": "",
        // 4.13.0 : client RATTACHÉ à la vente (lgCLIENTID reçu du serveur) ou null, comme le poste ; jamais le nom
        // du mode de règlement (envoyé avant 4.13.0, sans effet sur le serveur : client inconnu ignoré).
        "clientId": clientId.isEmpty ? null : clientId,
        "commentaire": "",
        "data": summary.toJson(),
        "devis": false,
        "lieux": "",
        "marge": summary.marge,
        "medecinId": null,
        "montantPaye": summary.montantNet,
        "montantRecu": montantRecu ?? summary.montantNet,
        "montantRemis": montantRemis ?? 0,
        "natureVenteId": "1",
        "nom": "",
        "partTP": 0,
        "reglements": reglements,
        "remiseId": null,
        "totalRecap": summary.montantNet,
        "typeRegleId": typeRegleId,
        "typeVenteId": "1",
        "userVendeurId": userVendeurId,
        "venteId": venteId,
      };

  /// Règlements envoyés : part du mode (montant = montantAttentu) ; montantVerse seulement pour les espèces.
  static List<Map<String, dynamic>> _reglementsJson(List<VenteReglement> reglements) => [
        for (final r in reglements)
          {
            "montant": r.montant,
            "montantAttentu": r.montant,
            "typeReglement": r.typeReglementId,
            if (r.montantVerse != null) "montantVerse": r.montantVerse,
          }
      ];

  @override
  Future<VenteResult<Map<String, dynamic>>> cloturerVnoReglements({
    required String venteId,
    required SaleSummary summary,
    required List<VenteReglement> reglements,
    required String clientId,
    required String userVendeurId,
    required int montantRecu,
    required int montantRemis,
  }) async {
    final invalid = reglementsInvalides(reglements, summary.montantNet);
    if (invalid != null) return VenteRefused(invalid);
    final r = await _call(
      () => _dio.post('/vente/cloturer/vno',
          data: _vnoBody(
            venteId: venteId,
            summary: summary,
            reglements: _reglementsJson(reglements),
            typeRegleId: reglementPrincipal(reglements).typeReglementId,
            clientId: clientId,
            userVendeurId: userVendeurId,
            montantRecu: montantRecu,
            montantRemis: montantRemis,
          )),
      what: 'encaisser la vente',
      write: true,
    );
    return _closeResult(r);
  }

  VenteResult<Map<String, dynamic>> _closeResult(VenteResult<dynamic> r) {
    if (r is! VenteOk) return r.map((_) => <String, dynamic>{});
    final body = r.value;
    if (body is! Map) return const VenteFailed('Réponse inattendue du serveur à la clôture : vérifiez la vente.', maybeApplied: true);
    if (body['success'] != true) return const VenteRefused('Le serveur n\'a pas confirmé la clôture.');
    return VenteOk(Map<String, dynamic>.from(body));
  }

  @override
  Future<VenteResult<List<PaymentMethod>>> paymentMethods() async => _list(
        await _call(() => _dio.get('/common/reglement', queryParameters: {'page': 1, 'start': 0, 'limit': 25}), what: 'charger les modes de paiement'),
        'modes de paiement',
        PaymentMethod.fromJson,
      );

  @override
  Future<VenteResult<List<PaymentMethodQr>>> paymentMethodsWithQr() async {
    final r = _list(
      await _call(() => _dio.get('/modereglement/all', queryParameters: {'page': 1, 'start': 0, 'limit': 20}), what: 'charger les QR de paiement'),
      'QR de paiement',
      PaymentMethodQr.fromJson,
    );
    // 5.7.0 : serveur du 26/11 : images lues par leur adresse (`qrCodeUrl`), en parallèle borné, gardées en mémoire.
    if (r case VenteOk(:final value)) return VenteOk(await QrImagesModes.completer(_dio, value));
    return r;
  }

  @override
  Future<VenteResult<List<PreventeListItem>>> preventes() async => _list(
        await _call(
          () => _dio.get('/ventestats/preventes', queryParameters: {
            'statut': 'is_Process',
            'limit': 9999,
            'sort': '[{"property":"heure","direction":"DESC"}]',
            'page': 1,
            'start': 0,
          }),
          what: 'charger les préventes',
        ),
        'préventes',
        PreventeListItem.fromJson,
      );

  @override
  Future<VenteResult<List<PreventeListItem>>> ventesByType(String typeVenteId) async {
    final r = await _call(
      () => _dio.get('/ventestats/preventes', queryParameters: {'statut': 'ALL', 'limit': 50, 'page': 1, 'start': 0, 'query': ''}),
      what: 'charger l\'historique',
    );
    if (r is! VenteOk) return r.map((_) => <PreventeListItem>[]);
    final body = r.value;
    final data = body is Map ? body['data'] : null;
    final rows = data is List ? data : (data is Map ? data.values.toList() : const []);
    try {
      return VenteOk([
        for (final item in rows)
          if (item is Map && item['lgTYPEVENTEID'].toString() == typeVenteId) PreventeListItem.fromJson(Map<String, dynamic>.from(item)),
      ]);
    } catch (e) {
      return VenteFailed('Historique illisible : $e');
    }
  }

  @override
  Future<VenteResult<Map<String, dynamic>>> fullSale(String venteId) async {
    final r = await _call(() => _dio.get('/ventestats/$venteId'), what: 'charger la vente');
    if (r is! VenteOk) return r.map((_) => <String, dynamic>{});
    final body = r.value;
    final data = body is Map ? body['data'] : null;
    if (data is! Map) return const VenteFailed('Vente introuvable ou réponse illisible.');
    return VenteOk(Map<String, dynamic>.from(data));
  }

  // ---------------------------------------------------------------------------
  // Assurance / carnet
  // ---------------------------------------------------------------------------

  @override
  Future<VenteResult<List<ClientAssurance>>> searchClients(String query, {required String typeClientId}) async => _list(
        await _call(
          // 5.13.0 : « contient » : mode=contient, numéro sans joker (parametresRechercheClient).
          () => _dio.get('/client/all',
              queryParameters: {...parametresRechercheClient(query), 'typeClientId': typeClientId, 'page': 1, 'start': 0, 'limit': 25}),
          what: 'rechercher le client',
        ),
        'clients',
        ClientAssurance.fromJson,
      );

  @override
  Future<VenteResult<List<TiersPayantAssurance>>> searchTiersPayants(String query, {required bool carnet}) async => _list(
        await _call(
          () => _dio.get(carnet ? '/client/tiers-payants/carnet' : '/client/tiers-payants/assurance',
              queryParameters: {'query': query, 'page': 1, 'start': 0, 'limit': 25}),
          what: carnet ? 'rechercher le carnet' : 'rechercher l\'assurance',
        ),
        'tiers payants',
        TiersPayantAssurance.fromJson,
      );

  @override
  Future<VenteResult<List<AyantDroit>>> ayantDroits(String clientId) async => _list(
        await _call(() => _dio.get('/client/ayant-droits', queryParameters: {'clientId': clientId}), what: 'charger les ayants droit'),
        'ayants droit',
        AyantDroit.fromJson,
      );

  @override
  Future<VenteResult<AyantDroit>> createAyantDroit({required String clientId, required String firstName, required String lastName, required String numSecu}) async =>
      _object(
        await _call(
          () => _dio.post('/client/ayant-droits/$clientId', data: {
            "dtNAISSANCE": "",
            "lgVILLEID": "",
            "strFIRSTNAME": firstName,
            "strLASTNAME": lastName,
            "strNUMEROSECURITESOCIAL": numSecu,
          }),
          what: 'créer l\'ayant droit',
          write: true,
        ),
        'ayant droit',
        AyantDroit.fromJson,
      );

  @override
  Future<VenteResult<ClientAssurance>> createClientAssurance({
    required String firstName,
    required String lastName,
    required String numSecu,
    required String tiersPayantId,
    required int pourcentage,
  }) async =>
      _object(
        await _call(
          () => _dio.post('/client/add/assurance', data: {
            "bIsAbsolute": false,
            "compteTp": "",
            "dblQUOTACONSOMENSUELLE": 0,
            "dbPLAFONDENCOURS": 0,
            "dtNAISSANCE": "",
            "intPOURCENTAGE": pourcentage,
            "intPRIORITY": 1,
            "lgCATEGORIEAYANTDROITID": "",
            "lgCLIENTID": "",
            "lgCOMPANYID": "",
            "lgRISQUEID": "",
            "lgTIERSPAYANTID": tiersPayantId,
            "lgTYPECLIENTID": "1",
            "lgVILLEID": "",
            "strADRESSE": "",
            "strCODEPOSTAL": "",
            "strFIRSTNAME": firstName,
            "strLASTNAME": lastName,
            "strNUMEROSECURITESOCIAL": numSecu,
            "strSEXE": "",
            "tiersPayants": [],
          }),
          what: 'créer le client',
          write: true,
        ),
        'client',
        ClientAssurance.fromJson,
      );

  @override
  Future<VenteResult<ClientAssurance>> createClientCarnet({required String firstName, required String lastName, required String numSecu, required String tiersPayantId}) async =>
      _object(
        await _call(
          () => _dio.post('/client/add/carnet', data: {
            "bIsAbsolute": false,
            "compteTp": "",
            "dblQUOTACONSOMENSUELLE": 0,
            "dbPLAFONDENCOURS": 0,
            "dtNAISSANCE": "",
            "intPOURCENTAGE": 100,
            "intPRIORITY": 1,
            "lgCATEGORIEAYANTDROITID": "",
            "lgCLIENTID": "",
            "lgCOMPANYID": "",
            "lgRISQUEID": "",
            "lgTIERSPAYANTID": tiersPayantId,
            "lgTYPECLIENTID": "2",
            "lgVILLEID": "",
            "remiseId": "",
            "strADRESSE": "",
            "strCODEPOSTAL": "",
            "strFIRSTNAME": firstName,
            "strLASTNAME": lastName,
            "strNUMEROSECURITESOCIAL": numSecu,
            "strSEXE": "",
          }),
          what: 'créer le client carnet',
          write: true,
        ),
        'client',
        ClientAssurance.fromJson,
      );

  Map<String, dynamic> _clientBase(ClientAssurance client) {
    final mainTp = client.tiersPayants.firstWhere((tp) => tp.principal || tp.order == 1, orElse: () => client.tiersPayants.first);
    return {
      "bIsAbsolute": false,
      "compteTp": mainTp.compteTp,
      "dblQUOTACONSOMENSUELLE": 0,
      "dbPLAFONDENCOURS": 0,
      "dtNAISSANCE": "",
      "intPOURCENTAGE": mainTp.taux,
      "intPRIORITY": mainTp.order,
      "lgCATEGORIEAYANTDROITID": "",
      "lgCLIENTID": client.lgCLIENTID,
      "lgCOMPANYID": "",
      "lgRISQUEID": "",
      "lgTIERSPAYANTID": mainTp.lgTIERSPAYANTID,
      "lgTYPECLIENTID": "1",
      "lgVILLEID": "",
      "strADRESSE": "",
      "strCODEPOSTAL": "",
      "strFIRSTNAME": client.strFIRSTNAME,
      "strLASTNAME": client.strLASTNAME,
      "strNUMEROSECURITESOCIAL": mainTp.numSecurity,
      "strSEXE": "",
    };
  }

  @override
  Future<VenteResult<ClientAssurance>> addTiersPayantToClient({required ClientAssurance client, required Map<String, dynamic> newTiersPayantPayload}) async {
    if (client.tiersPayants.isEmpty) return const VenteRefused('Ce client n\'a aucun tiers payant principal.');
    return _object(
      await _call(
        () => _dio.post('/client/add/assurance', data: {..._clientBase(client), "tiersPayants": [newTiersPayantPayload]}),
        what: 'ajouter le tiers payant',
        write: true,
      ),
      'client',
      ClientAssurance.fromJson,
    );
  }

  @override
  Future<VenteResult<ClientAssurance>> updateClientAssurance({required ClientAssurance client, required List<Map<String, dynamic>> tiersPayantsPayload}) async {
    if (client.tiersPayants.isEmpty) return const VenteRefused('Ce client n\'a aucun tiers payant principal.');
    return _object(
      await _call(
        () => _dio.post('/client/add/assurance', data: {..._clientBase(client), "tiersPayants": tiersPayantsPayload}),
        what: 'mettre à jour les tiers payants',
        write: true,
      ),
      'client',
      ClientAssurance.fromJson,
    );
  }

  @override
  Future<VenteResult<String>> addItemAssurance({
    required String produitId,
    required int qte,
    required int itemPu,
    required String clientId,
    required String ayantDroitId,
    required String natureVenteId,
    required String typeVenteId,
    required String? userVendeurId,
    required List<VenteTp> tierspayants,
    String? venteId,
  }) async {
    final first = venteId == null;
    final r = await _call(
      () => _dio.post(first ? '/vente/add/assurance' : '/vente/add/item', data: {
        "ayantDroitId": ayantDroitId,
        "clientId": clientId,
        "devis": false,
        "itemPu": itemPu,
        "natureVenteId": natureVenteId,
        "prevente": true,
        "produitId": produitId,
        "qte": qte,
        "qteServie": qte,
        "remiseId": null,
        "tierspayants": _tp(tierspayants),
        "typeVenteId": typeVenteId,
        "userVendeurId": userVendeurId,
        "venteId": venteId,
        // 4.9.0 : lot de la boîte scannée (lecture GS1, mode B).
        ...LotScanneEnAttente.champ(produitId),
      }, options: _creation(first)),
      what: 'ajouter le produit',
      write: true,
    );
    return _saleId(r, venteId);
  }

  @override
  Future<VenteResult<AssuranceSaleSummary>> netAssurance({required String venteId, required List<VenteTp> tierspayants}) async {
    final r = await _call(
      () => _dio.post('/vente/net/assurance', data: {"remiseId": null, "tierspayants": _tp(tierspayants), "venteId": venteId}),
      what: 'calculer le net',
    );
    if (r is! VenteOk) return r.map((_) => throw StateError('inutilisé'));
    try {
      return VenteOk(AssuranceSaleSummary.fromNetResponse(Map<String, dynamic>.from(r.value as Map)));
    } catch (e) {
      return VenteFailed('Net illisible : $e');
    }
  }

  @override
  Future<VenteResult<Map<String, dynamic>>> cloturerAssurance({
    required String venteId,
    required String clientId,
    required String ayantDroitId,
    required String natureVenteId,
    required String typeVenteId,
    required String? userVendeurId,
    required AssuranceSaleSummary summary,
    required String typeReglementId,
    required List<VenteTp> tierspayants,
    int? montantRecu,
    int? montantRemis,
  }) async {
    final r = await _call(
      () => _dio.post('/vente/cloturer/assurance',
          data: _assuranceBody(
            venteId: venteId,
            clientId: clientId,
            ayantDroitId: ayantDroitId,
            natureVenteId: natureVenteId,
            typeVenteId: typeVenteId,
            userVendeurId: userVendeurId,
            summary: summary,
            reglements: [
              {"montant": summary.montantNet, "montantAttentu": summary.montantNet, "typeReglement": typeReglementId}
            ],
            typeRegleId: typeReglementId,
            tierspayants: tierspayants,
            montantRecu: montantRecu,
            montantRemis: montantRemis,
          )),
      what: 'valider la vente',
      write: true,
    );
    return _closeResult(r);
  }

  /// Corps de la clôture assurance (même forme qu'avant ; seule la liste des règlements varie).
  static Map<String, dynamic> _assuranceBody({
    required String venteId,
    required String clientId,
    required String ayantDroitId,
    required String natureVenteId,
    required String typeVenteId,
    required String? userVendeurId,
    required AssuranceSaleSummary summary,
    required List<Map<String, dynamic>> reglements,
    required String typeRegleId,
    required List<VenteTp> tierspayants,
    int? montantRecu,
    int? montantRemis,
  }) =>
      {
        "ayantDroitId": ayantDroitId,
        "banque": "",
        "clientId": clientId,
        "commentaire": "",
        "data": summary.toJson(),
        "devis": false,
        "lieux": "",
        "marge": summary.marge,
        "medecinId": null,
        "montantPaye": summary.montantNet,
        "montantRecu": montantRecu ?? summary.montantNet,
        "montantRemis": montantRemis ?? 0,
        "natureVenteId": natureVenteId,
        "nom": "",
        "partTP": summary.montantTp.toString(),
        "reglements": reglements,
        "remiseId": null,
        "sansBon": false,
        "tierspayants": [
          for (final tp in tierspayants)
            {
              "activeTiersPayant": false,
              "cmu": false,
              "compteTp": tp.compteTp,
              "dblPLAFOND": 0,
              "dblQUOTACONSOMENSUELLE": 0,
              "dbPLAFONDENCOURS": 0,
              "discount": 0,
              "enabled": false,
              "numBon": tp.numBon,
              "numSecurity": "",
              "order": 0,
              "principal": false,
              "taux": tp.taux,
              "tpnet": summary.tierspayants
                  .firstWhere((ts) => ts.compteTp == tp.compteTp,
                      orElse: () => TiersPayantSummary(numBon: '', taux: 0, compteTp: '', tpnet: 0))
                  .tpnet,
            }
        ],
        "totalRecap": summary.montant,
        "typeRegleId": typeRegleId,
        "typeVenteId": typeVenteId,
        "userVendeurId": userVendeurId,
        "venteId": venteId,
      };

  @override
  Future<VenteResult<Map<String, dynamic>>> cloturerAssuranceReglements({
    required String venteId,
    required String clientId,
    required String ayantDroitId,
    required String natureVenteId,
    required String typeVenteId,
    required String? userVendeurId,
    required AssuranceSaleSummary summary,
    required List<VenteReglement> reglements,
    required List<VenteTp> tierspayants,
    required int montantRecu,
    required int montantRemis,
  }) async {
    final invalid = reglementsInvalides(reglements, summary.montantNet);
    if (invalid != null) return VenteRefused(invalid);
    final r = await _call(
      () => _dio.post('/vente/cloturer/assurance',
          data: _assuranceBody(
            venteId: venteId,
            clientId: clientId,
            ayantDroitId: ayantDroitId,
            natureVenteId: natureVenteId,
            typeVenteId: typeVenteId,
            userVendeurId: userVendeurId,
            summary: summary,
            reglements: _reglementsJson(reglements),
            typeRegleId: reglementPrincipal(reglements).typeReglementId,
            tierspayants: tierspayants,
            montantRecu: montantRecu,
            montantRemis: montantRemis,
          )),
      what: 'valider la vente',
      write: true,
    );
    return _closeResult(r);
  }

  // ---------------------------------------------------------------------------
  // 5.20.0 — prix et taux de référence en vente assurance (lib/ventes/assurance/prix_reference.dart)
  // ---------------------------------------------------------------------------

  @override
  Future<bool> parametreActif(String cle) async {
    try {
      final r = await _dio.get<dynamic>('/app-params/value/$cle',
          options: Options(validateStatus: (_) => true, receiveTimeout: const Duration(seconds: 8)));
      final j = r.data is String ? jsonDecode(r.data as String) : r.data;
      return r.statusCode == 200 && j is Map && j['success'] == true && '${j['data'] ?? ''}'.trim() == '1';
    } catch (_) {
      return false;
    }
  }

  /// Écriture d'une référence : 400 = refus (motif `msg`), 403 = fonction inactive, 404 = route absente, 401 =
  /// session absente (rien d'écrit, jamais « peut-être appliqué ») ; délai de réponse dépassé = peut-être appliquée.
  Future<VenteResult<ReponseSaisieReference>> _ecrireReference(String chemin, Map<String, dynamic> corps, String what) async {
    VenteResult<ReponseSaisieReference>? refusHttp(int? code, Object? data) {
      final msg = data is Map ? '${data['msg'] ?? data['message'] ?? ''}'.trim() : '';
      switch (code) {
        case 400:
          return VenteRefused(msg.isEmpty ? 'Le serveur a refusé : $what.' : msg);
        case 401:
          return VenteRefused(msg.isEmpty ? 'Veuillez vous connecter.' : msg, code: RefusPrixReference.session);
        case 403:
          // Le serveur répond 403 `interdit` « paramètre KEY_… » : fonction inactive (aucun droit dédié, § 4.7).
          return VenteRefused(msg, code: RefusPrixReference.inactive);
        case 404:
          return VenteRefused(msg, code: RefusPrixReference.absente);
      }
      return null;
    }

    try {
      final r = await _dio.put<dynamic>(chemin, data: corps);
      final code = r.statusCode ?? 0;
      final securite = _refusSecurite(code, r.data);
      if (securite != null) return securite.map((_) => const ReponseSaisieReference());
      final body = r.data is String && !(r.data as String).trim().startsWith('<') ? _jsonOuNull(r.data as String) : r.data;
      if (code != 200 || body is! Map) {
        return VenteFailed('Réponse inattendue du serveur ($what).', maybeApplied: true);
      }
      if (body['success'] != true) {
        final msg = '${body['msg'] ?? ''}'.trim();
        return VenteRefused(msg.isEmpty ? 'Le serveur a refusé : $what.' : msg);
      }
      AssuranceSaleSummary? net;
      final n = body['net'];
      if (n is Map && n['success'] != false && n['data'] is Map) {
        try {
          net = AssuranceSaleSummary.fromNetResponse(Map<String, dynamic>.from(n));
        } catch (_) {
          net = null; // net illisible : redemandé par le chemin habituel
        }
      }
      final msgNet = '${body['msgNet'] ?? ''}'.trim();
      return VenteOk(ReponseSaisieReference(net: net, msgNet: msgNet.isEmpty ? null : msgNet, parts: PartLigneTp.listeDepuis(body['parts'])));
    } on DioException catch (e) {
      final rep = e.response;
      if (rep != null && !reponseIndisponible(rep)) {
        final refus = refusHttp(rep.statusCode, rep.data is String ? _jsonOuNull(rep.data as String) : rep.data);
        if (refus != null) return refus;
      }
      final securite = _refusSecurite(rep?.statusCode, rep?.data);
      if (securite != null) return securite.map((_) => const ReponseSaisieReference());
      return VenteFailed(_networkMessage(e, what), maybeApplied: _mayHaveReached(e));
    } catch (e) {
      return VenteFailed('Impossible de $what : $e', maybeApplied: true);
    }
  }

  static Object? _jsonOuNull(String s) {
    try {
      return jsonDecode(s);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<VenteResult<ReponseSaisieReference>> enregistrerReference({
    required String venteId,
    required String detailId,
    required String tiersPayantId,
    required int valeur,
    required int taux,
    required List<VenteTp> tierspayants,
  }) =>
      _ecrireReference(
        '/prix-reference/vente/${Uri.encodeComponent(venteId)}/ligne/${Uri.encodeComponent(detailId)}',
        corpsSaisieReference(tiersPayantId: tiersPayantId, valeur: valeur, taux: taux, tierspayants: tierspayants),
        'enregistrer la prise en charge',
      );

  @override
  Future<VenteResult<ReponseSaisieReference>> passerEnPremier({
    required String venteId,
    required String detailId,
    required String tiersPayantId,
    required int valeur,
    required int taux,
    required List<VenteTp> tierspayants,
  }) =>
      _ecrireReference(
        '/prix-reference/vente/${Uri.encodeComponent(venteId)}/ligne/${Uri.encodeComponent(detailId)}/premier',
        corpsSaisieReference(tiersPayantId: tiersPayantId, valeur: valeur, taux: taux, tierspayants: tierspayants),
        'faire passer l\'assurance en premier',
      );

  @override
  Future<({List<PartLigneTp> avant, List<PartLigneTp> parts})?> partsSiPremier({
    required String venteId,
    required String detailId,
    required String tiersPayantId,
    required int valeur,
    required List<VenteTp> tierspayants,
  }) async =>
      (await apercuPremier(venteId: venteId, detailId: detailId, tiersPayantId: tiersPayantId, valeur: valeur, tierspayants: tierspayants))
          ?.repartition;

  /// 5.28.0 : même POST (lecture seule) ; 400 → refus avec le motif du serveur tel quel (correction 1 proposée le
  /// 25/12/2026 : même refus que …/premier) ; 403, 404, autre réponse, réseau → null (confirmation sans montants).
  @override
  Future<ApercuPremier?> apercuPremier({
    required String venteId,
    required String detailId,
    required String tiersPayantId,
    required int valeur,
    required List<VenteTp> tierspayants,
  }) async {
    try {
      final r = await _dio.post<dynamic>(
        '/prix-reference/vente/${Uri.encodeComponent(venteId)}/ligne/${Uri.encodeComponent(detailId)}/parts',
        data: corpsSaisieReference(tiersPayantId: tiersPayantId, valeur: valeur, taux: 100, tierspayants: tierspayants),
        options: Options(validateStatus: (_) => true, receiveTimeout: const Duration(seconds: 8)),
      );
      final j = r.data is String ? _jsonOuNull(r.data as String) : r.data;
      if (r.statusCode == 400) {
        final msg = j is Map ? '${j['msg'] ?? j['message'] ?? ''}'.trim() : '';
        return ApercuPremier.refus(msg.isEmpty ? 'Le serveur refuse le passage en premier sur cette ligne.' : msg);
      }
      if (r.statusCode != 200 || j is! Map || j['success'] != true) return null;
      final avant = PartLigneTp.listeDepuis(j['avant']), parts = PartLigneTp.listeDepuis(j['parts']);
      if (avant == null || parts == null) return null;
      return ApercuPremier.repartition((avant: avant, parts: parts));
    } catch (_) {
      return null;
    }
  }
}
