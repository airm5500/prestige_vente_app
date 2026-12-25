// 5.20.0 — serveur Prestige FICTIF des prix et taux de référence en vente assurance (transmission du 22/12/2026).
//
// Simule, pour les tests seulement, ce que fait le serveur (PrixReferenceRessource, recette du 29/10) : `referencesTp`
// des lignes (KEY_PRIX_REF_CAISSE = 1 et vente assurance), PUT …/ligne/{id} et …/premier, net recalculé, `parts`
// (§ 7, en essai), report sur la fiche article à la clôture seulement. Le téléphone, lui, ne calcule rien : ces
// calculs ne servent qu'à fabriquer les réponses du faux serveur.
//
// Données entièrement fictives : aucun patient, aucune pharmacie, aucun numéro de bon réel.
import 'package:prestige_vente_app/api/models/assurance_sale_summary.dart';
import 'package:prestige_vente_app/api/models/ayant_droit.dart';
import 'package:prestige_vente_app/api/models/client_assurance.dart';
import 'package:prestige_vente_app/api/models/payment_method_qr.dart';
import 'package:prestige_vente_app/api/models/product.dart';
import 'package:prestige_vente_app/api/models/reference_tp.dart';
import 'package:prestige_vente_app/api/models/sale.dart';
import 'package:prestige_vente_app/ventes/assurance/prix_reference.dart';
import 'package:prestige_vente_app/ventes/core/product_lookup.dart';
import 'package:prestige_vente_app/ventes/core/vente_gateway.dart';
import 'package:prestige_vente_app/ventes/core/vente_result.dart';

/// Assurance fictive du client (ordre = priorité).
typedef TpFictif = ({String tpId, String compteTp, String libelle, int taux});

const tpA = (tpId: 'TP-A', compteTp: 'CPT-A', libelle: 'ASSUREUR A', taux: 80);
const tpB = (tpId: 'TP-B', compteTp: 'CPT-B', libelle: 'MUTUELLE B', taux: 20);
const tpLong = (tpId: 'TP-L', compteTp: 'CPT-L', libelle: 'MUTUELLE GENERALE DES AGENTS DES ETABLISSEMENTS FICTIFS', taux: 20);

ProductSearchResult produitFictif(String id, String nom, int prix) =>
    ProductSearchResult(lgFAMILLEID: id, strNAME: nom, intCIP: '9990${id.hashCode.abs() % 1000}', intPRICE: prix, intNUMBERAVAILABLE: 50, strLIBELLEE: '', intPAF: 0);

final produitMille = produitFictif('PF-1000', 'PRODUIT FICTIF 1000', 1000);
final produitDeuxMille = produitFictif('PF-2000', 'PRODUIT FICTIF 2000', 2000);

ClientAssurance clientFictif(List<TpFictif> tps) => ClientAssurance(
      lgCLIENTID: 'CL-FICT-1',
      fullName: 'CLIENT FICTIF',
      strFIRSTNAME: 'CLIENT',
      strLASTNAME: 'FICTIF',
      strNUMEROSECURITESOCIAL: 'MAT-FICT',
      tiersPayants: [
        for (final (i, t) in tps.indexed)
          ClientTiersPayant(
              lgTIERSPAYANTID: t.tpId, tpFullName: t.libelle, taux: t.taux, numSecurity: 'MAT-${t.compteTp}', compteTp: t.compteTp, order: i + 1, principal: i == 0),
      ],
      ayantDroits: [
        AyantDroit(
            lgAYANTSDROITSID: 'CL-FICT-1',
            lgCLIENTID: 'CL-FICT-1',
            fullName: 'CLIENT FICTIF',
            strFIRSTNAME: 'CLIENT',
            strLASTNAME: 'FICTIF',
            strNUMEROSECURITESOCIAL: 'MAT-FICT',
            strSEXE: ''),
      ],
    );

class _Ligne {
  final String detailId;
  final ProductSearchResult produit;
  int qte;
  int pu;
  bool comptant = false;
  _Ligne(this.detailId, this.produit, this.qte, this.pu);
}

/// Faux serveur + passerelle (VenteGateway et PrixReferenceGateway). Méthodes non simulées : erreur explicite.
class GatewayPrixReferenceFictive implements VenteGateway, PrixReferenceGateway {
  /// Paramètres de l'officine (texte, "1" = actif).
  final Map<String, String> parametres = {
    ClesPrixReference.caisse: '1',
    ClesPrixReference.priseEnChargeTotale: '1',
    ClesPrixReference.baseParTp: '0',
  };

  /// Serveur ancien : ni `referencesTp`, ni routes (404).
  bool serveurAncien = false;

  /// § 7 (branche serveur en essai) : `parts` dans la réponse et route …/parts.
  bool avecParts = false;

  /// 5.21.0 : assurances dont un plafond réduit la part sur la vente (`plafonne`), `parts: []` dans la réponse du
  /// PUT (serveur qui n'a pas pu les lire), POST …/parts en échec (403, réseau : null) ou lent.
  final Set<String> plafonnes = {};
  bool partsVides = false;
  bool partsPremierEnEchec = false;
  Duration? delaiPartsPremier;

  /// Prochaine écriture : réponse perdue (appliquée ou non), `msgNet`, net absent, refus forcé, 403.
  bool perdreProchaine = false;
  bool perdreSansAppliquer = false;
  String? msgNetProchain;
  bool sansNetProchain = false;
  bool interditProchain = false;

  /// Relecture des lignes en échec (coupure qui dure).
  bool detailsEnEchec = false;
  bool netEnEchec = false;

  /// Journal des appels (sans données de patient) : 'GET deatails', 'POST net', 'GET param KEY…', 'PUT saisie …'.
  final List<String> appels = [];
  final List<Map<String, dynamic>> corpsEcrits = [];

  final List<_Ligne> _lignes = [];
  String? venteId;
  List<VenteTp> _tpsVente = const [];
  List<TpFictif> tpsClient = [tpA];

  /// Saisies gardées SUR LA VENTE : (detailId, tpId) → (valeur, taux).
  final Map<(String, String), (int, int)> saisies = {};

  /// « Passe en premier » : detailId → tpId.
  final Map<String, String> premier = {};

  /// Fiche article : (produitId, tpId) → (valeur, taux), écrite à la clôture seulement.
  final Map<(String, String), (int, int)> fiche = {};
  bool cloturee = false;
  bool abandonnee = false;

  int get ecritures => appels.where((a) => a.startsWith('PUT saisie') || a.startsWith('PUT premier')).length;
  int get lecturesParametres => appels.where((a) => a.startsWith('GET param')).length;

  TpFictif _tp(String tpId) => tpsClient.firstWhere((t) => t.tpId == tpId);
  int _tauxVente(TpFictif t) => _tpsVente.where((v) => v.compteTp == t.compteTp).firstOrNull?.taux ?? t.taux;
  List<TpFictif> get _tpsDeLaVente => [for (final t in tpsClient) if (_tpsVente.any((v) => v.compteTp == t.compteTp)) t];

  /// Ligne de la vente (detailId) pour les tests.
  void mettreAuComptant(String detailId) => _lignes.firstWhere((l) => l.detailId == detailId).comptant = true;

  List<ReferenceTp> _refs(_Ligne l) => [
        for (final t in _tpsDeLaVente)
          ReferenceTp(
            detailId: l.detailId,
            tpId: t.tpId,
            compteTpId: t.compteTp,
            libelle: t.libelle,
            valeur: saisies[(l.detailId, t.tpId)]?.$1 ?? l.pu,
            taux: premier[l.detailId] == t.tpId ? 100 : (saisies[(l.detailId, t.tpId)]?.$2 ?? _tauxVente(t)),
            defaut: !saisies.containsKey((l.detailId, t.tpId)),
            premier: premier[l.detailId] == t.tpId,
          ),
      ];

  /// Parts d'une ligne (simulation du serveur) : l'assurance en premier d'abord, chacune bornée au reste.
  List<PartLigneTp> _parts(_Ligne l, {String? premierForce}) {
    if (l.comptant) return const [];
    final p = premierForce ?? premier[l.detailId];
    final ordre = [..._tpsDeLaVente.where((t) => t.tpId == p), ..._tpsDeLaVente.where((t) => t.tpId != p)];
    var reste = l.pu * l.qte;
    final r = <PartLigneTp>[];
    for (final t in ordre) {
      final s = saisies[(l.detailId, t.tpId)];
      final base = (s?.$1 ?? l.pu) * l.qte;
      final taux = t.tpId == p ? 100 : (s?.$2 ?? _tauxVente(t));
      final demande = base * taux ~/ 100;
      final part = demande < reste ? demande : reste;
      reste -= part;
      r.add(PartLigneTp(tiersPayantId: t.tpId, demande: demande, part: part, plafonne: plafonnes.contains(t.tpId)));
    }
    return r;
  }

  AssuranceSaleSummary _net() {
    final total = _lignes.fold<int>(0, (s, l) => s + l.pu * l.qte);
    final parTp = <String, int>{};
    for (final l in _lignes) {
      for (final p in _parts(l)) {
        parTp[p.tiersPayantId] = (parTp[p.tiersPayantId] ?? 0) + p.part;
      }
    }
    final tps = [
      for (final t in _tpsDeLaVente)
        TiersPayantSummary(numBon: _tpsVente.firstWhere((v) => v.compteTp == t.compteTp).numBon, taux: _tauxVente(t), compteTp: t.compteTp, tpnet: parTp[t.tpId] ?? 0),
    ];
    final tp = tps.fold<int>(0, (s, t) => s + t.tpnet);
    return AssuranceSaleSummary(montant: total, montantTp: tp, montantNet: total - tp, tierspayants: tps);
  }

  /// 5.28.0 : lignes telles que GET deatails les rend (pour le faux serveur HTTP, test/outils/prix_reference_http_fictif.dart).
  List<Map<String, dynamic>> lignesJson() => [for (final l in _lignes) _ligneJson(l)];

  /// 5.28.0 : parts actuelles d'une ligne selon le faux serveur (réponse de …/premier avec `parts`).
  List<PartLigneTp> partsDe(String detailId) => _parts(_lignes.firstWhere((l) => l.detailId == detailId));

  /// Net actuel du faux serveur (comparaison avec ce qu'affiche le téléphone).
  AssuranceSaleSummary get netServeur => _net();

  Map<String, dynamic> _ligneJson(_Ligne l) => {
        'lgPREENREGISTREMENTDETAILID': l.detailId,
        'lgFAMILLEID': l.produit.lgFAMILLEID,
        'strNAME': l.produit.strNAME,
        'intCIP': l.produit.intCIP,
        'intQUANTITY': l.qte,
        'intPRICEUNITAIR': l.pu,
        'intPRICE': l.pu * l.qte,
        'strREF': 'REF-FICT-1',
        'comptant': l.comptant,
        'champInconnu': {'ignore': true},
        if (!serveurAncien && parametres[ClesPrixReference.caisse] == '1')
          'referencesTp': [
            for (final r in _refs(l))
              {
                'detailId': r.detailId,
                'tpId': r.tpId,
                'compteTpId': r.compteTpId,
                'libelle': r.libelle,
                'valeur': r.valeur,
                'taux': r.taux,
                'defaut': r.defaut,
                'premier': r.premier,
                'type': r.defaut ? null : 'MIX_TAUX_PRIX',
                'prixReferenceId': null,
                'nouveauChamp': 42,
              },
          ],
      };

  // --- VenteGateway (ce que l'écran assurance utilise) ---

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
    appels.add('POST add/item');
    this.venteId ??= 'V-FICT-1';
    _tpsVente = tierspayants;
    final p = [produitMille, produitDeuxMille].firstWhere((x) => x.lgFAMILLEID == produitId);
    _lignes.add(_Ligne('L${_lignes.length + 1}', p, qte, itemPu));
    return VenteOk(this.venteId!);
  }

  @override
  Future<VenteResult<List<SaleItemDetail>>> saleDetails(String venteId) async {
    appels.add('GET deatails');
    if (detailsEnEchec) return const VenteFailed('Serveur injoignable (relire le panier).');
    return VenteOk([for (final l in _lignes) SaleItemDetail.fromJson(_ligneJson(l))]);
  }

  @override
  Future<VenteResult<AssuranceSaleSummary>> netAssurance({required String venteId, required List<VenteTp> tierspayants}) async {
    appels.add('POST net');
    if (netEnEchec) return const VenteFailed('Serveur injoignable (calculer le net).');
    _tpsVente = tierspayants;
    return VenteOk(_net());
  }

  @override
  Future<VenteResult<void>> updateItem({required String itemId, required String produitId, required int qte, required int itemPu}) async {
    appels.add('POST update/item');
    final l = _lignes.firstWhere((l) => l.detailId == itemId);
    l
      ..qte = qte
      ..pu = itemPu;
    return const VenteOk(null);
  }

  @override
  Future<VenteResult<void>> removeItem(String itemId) async {
    appels.add('POST remove/item');
    _lignes.removeWhere((l) => l.detailId == itemId);
    saisies.removeWhere((k, _) => k.$1 == itemId);
    premier.remove(itemId);
    return const VenteOk(null);
  }

  @override
  Future<VenteResult<void>> terminerPrevente(String venteId) async {
    appels.add('PUT terminerprevente');
    return const VenteOk(null);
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
    appels.add('POST cloturer');
    cloturer();
    return const VenteOk({'success': true});
  }

  /// Clôture côté serveur : les saisies de la vente vont sur la fiche article (jamais le 100 % du « premier »).
  void cloturer() {
    cloturee = true;
    for (final e in saisies.entries) {
      final l = _lignes.firstWhere((l) => l.detailId == e.key.$1);
      fiche[(l.produit.lgFAMILLEID, e.key.$2)] = e.value;
    }
  }

  /// Vente abandonnée : rien ne va sur la fiche article.
  void abandonner() => abandonnee = true;

  @override
  Future<VenteResult<Map<String, dynamic>>> fullSale(String venteId) async => VenteOk({'strSTATUT': cloturee ? 'is_Closed' : 'pending'});

  List<ProductSearchResult> _catalogue(String q) =>
      [for (final p in [produitMille, produitDeuxMille]) if (p.strNAME.toLowerCase().contains(q.toLowerCase().replaceAll('%', '')) || p.intCIP == q) p];

  @override
  Future<VenteResult<List<ProductSearchResult>>> searchProducts(String query) async => VenteOk(_catalogue(query));

  @override
  Future<VenteResult<ProductPage>> searchProductsPage(String query, int start, int limit) async {
    final l = _catalogue(query);
    return VenteOk(ProductPage(start == 0 ? l : const [], l.length));
  }

  @override
  Future<VenteResult<List<ClientAssurance>>> searchClients(String query, {required String typeClientId}) async => VenteOk([clientFictif(tpsClient)]);

  @override
  Future<VenteResult<List<AyantDroit>>> ayantDroits(String clientId) async => VenteOk(clientFictif(tpsClient).ayantDroits);

  @override
  Future<VenteResult<List<PaymentMethodQr>>> paymentMethodsWithQr() async => const VenteOk([]);

  @override
  Future<VenteResult<List<PaymentMethod>>> paymentMethods() async => VenteOk([PaymentMethod(id: '1', name: 'ESPECES')]);

  // --- PrixReferenceGateway ---

  @override
  Future<bool> parametreActif(String cle) async {
    appels.add('GET param $cle');
    if (serveurAncien) return false;
    return (parametres[cle] ?? '').trim() == '1';
  }

  VenteResult<ReponseSaisieReference>? _refusCommun(String detailId, String tpId) {
    if (serveurAncien) return const VenteRefused('', code: RefusPrixReference.absente);
    if (parametres[ClesPrixReference.caisse] != '1' || interditProchain) {
      interditProchain = false;
      return const VenteRefused('Droit manquant : saisie des prix de référence à la caisse (paramètre KEY_PRIX_REF_CAISSE)',
          code: RefusPrixReference.inactive);
    }
    if (cloturee) return const VenteRefused('La vente est déjà clôturée.');
    if (!_lignes.any((l) => l.detailId == detailId)) return const VenteRefused('Ligne de vente introuvable.');
    if (!_tpsDeLaVente.any((t) => t.tpId == tpId)) return const VenteRefused('Ce tiers-payant n\'est pas sur la vente.');
    return null;
  }

  VenteResult<ReponseSaisieReference> _reponse(_Ligne l, String tpId, {required bool avecPartsSaisie}) {
    if (perdreProchaine) {
      perdreProchaine = false;
      return const VenteFailed('Le serveur met trop de temps à répondre (enregistrer la prise en charge). Vérification nécessaire avant de réessayer.',
          maybeApplied: true);
    }
    final msgNet = msgNetProchain;
    msgNetProchain = null;
    final sansNet = sansNetProchain;
    sansNetProchain = false;
    return VenteOk(ReponseSaisieReference(
      net: msgNet != null || sansNet ? null : _net(),
      msgNet: msgNet,
      parts: avecParts && avecPartsSaisie ? (partsVides ? const [] : _parts(l)) : null,
    ));
  }

  @override
  Future<VenteResult<ReponseSaisieReference>> enregistrerReference({
    required String venteId,
    required String detailId,
    required String tiersPayantId,
    required int valeur,
    required int taux,
    required List<VenteTp> tierspayants,
  }) async {
    appels.add('PUT saisie $detailId $tiersPayantId $valeur $taux');
    corpsEcrits.add(corpsSaisieReference(tiersPayantId: tiersPayantId, valeur: valeur, taux: taux, tierspayants: tierspayants));
    final refus = _refusCommun(detailId, tiersPayantId);
    if (refus != null) return refus;
    final l = _lignes.firstWhere((l) => l.detailId == detailId);
    if (valeur < 5) return VenteRefused('Le prix de référence ($valeur) doit être d\'au moins 5.');
    if (valeur > l.pu) return const VenteRefused('Le prix de référence dépasse le prix de vente.');
    if (taux < 5 || taux > 100) return VenteRefused('Le taux ($taux) doit être compris entre 5 et 100.');
    if (perdreSansAppliquer) {
      perdreSansAppliquer = false;
      return const VenteFailed('Le serveur met trop de temps à répondre.', maybeApplied: true);
    }
    var t = taux;
    if (premier[detailId] == tiersPayantId) {
      if (taux != 100) {
        premier.remove(detailId);
      } else {
        t = saisies[(detailId, tiersPayantId)]?.$2 ?? _tauxVente(_tp(tiersPayantId));
      }
    }
    saisies[(detailId, tiersPayantId)] = (valeur, t);
    return _reponse(l, tiersPayantId, avecPartsSaisie: true);
  }

  @override
  Future<VenteResult<ReponseSaisieReference>> passerEnPremier({
    required String venteId,
    required String detailId,
    required String tiersPayantId,
    required int valeur,
    required int taux,
    required List<VenteTp> tierspayants,
  }) async {
    appels.add('PUT premier $detailId $tiersPayantId');
    corpsEcrits.add(corpsSaisieReference(tiersPayantId: tiersPayantId, valeur: valeur, taux: taux, tierspayants: tierspayants));
    final refus = _refusCommun(detailId, tiersPayantId);
    if (refus != null) return refus;
    if (parametres[ClesPrixReference.priseEnChargeTotale] != '1') {
      return const VenteRefused('Droit manquant : prise en charge totale', code: RefusPrixReference.inactive);
    }
    final deja = premier[detailId];
    if (deja != null && deja != tiersPayantId) {
      return VenteRefused('${_tp(deja).libelle} passe déjà en premier sur cette ligne : une seule assurance par ligne.');
    }
    premier[detailId] = tiersPayantId;
    return _reponse(_lignes.firstWhere((l) => l.detailId == detailId), tiersPayantId, avecPartsSaisie: false);
  }

  @override
  Future<({List<PartLigneTp> avant, List<PartLigneTp> parts})?> partsSiPremier({
    required String venteId,
    required String detailId,
    required String tiersPayantId,
    required int valeur,
    required List<VenteTp> tierspayants,
  }) async {
    appels.add('POST parts $detailId $tiersPayantId $valeur');
    if (delaiPartsPremier case final d?) await Future<void>.delayed(d);
    if (!avecParts || serveurAncien || partsPremierEnEchec) return null; // 404 : route absente ; 403 / réseau
    final l = _lignes.firstWhere((l) => l.detailId == detailId);
    return (avant: _parts(l), parts: _parts(l, premierForce: tiersPayantId));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}
