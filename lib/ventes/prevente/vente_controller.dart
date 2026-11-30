// lib/ventes/prevente/vente_controller.dart
// Vente en cours du menu Pré-vente / Vente (nouvelle version) : copie fiabilisée de SaleProvider.
// Toutes les écritures passent par la file de la vente (une à la fois) ; rien n'est annoncé
// avant la réponse du serveur ; une réponse perdue est vérifiée en relisant le panier.
// La vente est créée en prévente (statut pending) ; le choix se fait à la fin :
// « Enregistrer en prévente » (terminerprevente) ou « Encaisser » (cloturer/vno).
// Hors ligne (étape H2) : panier local (aucun appel serveur), total calculé sur l'appareil, puis
// « prévente provisoire » ou « encaissement espèces provisoire » mis dans la file des ventes hors ligne.
// En ligne : rien ne change (le mode local n'existe que si la vente a commencé hors ligne).
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:prestige_vente_app/horsligne/horsligne.dart';
import 'package:prestige_vente_app/horsligne/panier_hors_ligne.dart';
import 'package:prestige_vente_app/horsligne/vente_hors_ligne.dart';
import 'package:prestige_vente_app/api/models/payment_method_qr.dart';
import 'package:prestige_vente_app/api/models/product.dart';
import 'package:prestige_vente_app/api/models/sale.dart';
import 'package:prestige_vente_app/ventes/core/paiement_multiple.dart';
import 'package:prestige_vente_app/ventes/core/pending_sale_store.dart';
import 'package:prestige_vente_app/ventes/core/sale_op_queue.dart';
import 'package:prestige_vente_app/ventes/core/product_lookup.dart';
import 'package:prestige_vente_app/ventes/core/vente_gateway.dart';
import 'package:prestige_vente_app/ventes/core/vente_result.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:prestige_vente_app/droits/droits_vente.dart';
import 'package:prestige_vente_app/ventes/common/remise_vente.dart';
import 'package:prestige_vente_app/paiements/prevente_payee.dart';

/// Résultat de l'encaissement : [dejaCloturee] = le serveur indique une vente déjà clôturée.
typedef ClotureOk = ({bool dejaCloturee});

class VenteController extends ChangeNotifier implements RemiseVenteHote {
  final VenteGateway gateway;
  VenteController({required this.gateway});

  static const _venteLocale = 'Vente saisie hors ligne : utilisez « Enregistrer (prévente provisoire) » ou « Encaisser en espèces ».';
  static const _commenceeEnLigne = 'Serveur hors ligne : cette vente a été commencée en ligne. '
      'Touchez « Terminer hors ligne » pour continuer, ou attendez le retour du serveur.';

  SaleOpQueue _queue = SaleOpQueue();
  int _working = 0;
  bool _disposed = false;

  String? _venteId;
  List<SaleItemDetail> _items = const [];
  SaleSummary _summary = SaleSummary();
  String? _cartError;
  String? _netError;
  int _changes = 0;
  int _netAt = -1;
  bool _finished = false;
  int _epoch = 0;
  List<PaymentMethodQr> _qr = const [];

  String? get venteId => _venteId;
  List<SaleItemDetail> get items => _items;
  SaleSummary get summary => _summary;

  /// Relecture du panier échouée : l'ancien panier reste affiché, encaissement bloqué.
  String? get cartError => _cartError;

  /// Calcul du net échoué : encaissement bloqué (jamais l'ancien net envoyé).
  String? get netError => _netError;

  /// Une opération est en cours ou en attente.
  bool get busy => _working > 0;
  bool get hasCart => (_venteId != null || _hl != null) && _items.isNotEmpty;

  /// Net calculé APRÈS la dernière modification.
  bool get netUpToDate => (_venteId != null || _hl != null) && _netAt == _changes && _netError == null;

  // ---------------------------------------------------------------------------
  // Hors ligne (étape H2)
  // ---------------------------------------------------------------------------

  PanierHorsLigne? _hl;

  /// Vente saisie hors ligne (panier local).
  bool get horsLigne => _hl != null;
  PanierHorsLigne? get panierHorsLigne => _hl;

  /// Serveur hors ligne (copie locale) : une nouvelle vente se fait sur l'appareil.
  static bool get serveurHorsLigne => HorsLigne.instance.offline;

  /// Vente commencée en ligne, serveur maintenant hors ligne : on peut la terminer hors ligne.
  bool get peutTerminerHorsLigne => serveurHorsLigne && _hl == null && !_finished && _venteId != null && _items.isNotEmpty;

  /// Le panier local devient celui de la vente (affichage identique), total calculé ici.
  void _syncLocal() {
    final hl = _hl;
    if (hl == null) return;
    _items = hl.items;
    final ref = hl.venteId == null || hl.reference.isEmpty ? hl.label : hl.reference;
    _summary = SaleSummary(montant: hl.total, montantNet: hl.total, reference: ref, venteId: _venteId ?? '');
    _cartError = null;
    _netError = null;
    _changes++;
    _netAt = _changes;
    _notify();
  }

  /// « Terminer hors ligne » : la vente commencée en ligne garde son identifiant serveur ;
  /// à l'envoi, seuls les articles manquants seront ajoutés.
  Future<VenteResult<void>> passerHorsLigne() => _run(() async {
        final id = _venteId;
        if (_hl != null) return const VenteOk(null);
        if (id == null || _finished) return const VenteRefused('Aucune vente en cours.');
        try {
          final n = await HorsLigne.instance.ventes.reserverNumero();
          _hl = PanierHorsLigne.depuisServeur(numero: n, venteId: id, reference: _summary.reference, items: _items);
        } catch (e) {
          return VenteFailed('Hors ligne : enregistrement local impossible ($e).');
        }
        _syncLocal();
        return const VenteOk(null);
      });

  Future<VenteResult<void>> _addLocal(ProductSearchResult p, int qty) async {
    if (_hl == null) {
      try {
        _hl = PanierHorsLigne(numero: await HorsLigne.instance.ventes.reserverNumero());
      } catch (e) {
        return VenteFailed('Hors ligne : enregistrement local impossible ($e).');
      }
    }
    final r = _hl!.ajouter(p, qty);
    if (r.isOk) _syncLocal();
    return r;
  }

  /// Fin hors ligne : la vente part dans la file (prévente provisoire ou espèces provisoire).
  Future<VenteResult<VenteHorsLigne>> enregistrerHorsLigne({
    required FinVenteHL fin,
    required String userId,
    String userName = '',
    int? montantRecu,
    int? montantRendu,
    String modeNom = 'ESPECES',
  }) =>
      _run(() async {
        final hl = _hl;
        if (hl == null) return const VenteRefused('Vente en ligne : utilisez Prévente ou Encaisser.');
        if (_finished) return const VenteRefused('Vente déjà terminée.');
        // 4.5.1 : vente terminée hors ligne par un compte sans le droit : bloquée à la source (droits en mémoire de la
        // dernière lecture) ; la prévente hors ligne reste possible.
        if (fin == FinVenteHL.especes && !DroitsVente.instance.terminerVente) return const VenteRefused(DroitsVente.messageHorsLigne);
        if (hl.isEmpty) return const VenteRefused('Le panier est vide.');
        final file = HorsLigne.instance.ventes;
        final now = file.now;
        final v = VenteHorsLigne(
          id: file.nouvelId(),
          numero: hl.numero,
          type: TypeVenteHL.comptant,
          lignes: hl.lignes,
          fin: fin,
          totalEstime: hl.total,
          netEstime: hl.total,
          montantRecu: montantRecu,
          montantRendu: montantRendu,
          modeNom: modeNom,
          venteId: hl.venteId,
          commenceeEnLigne: hl.venteId != null,
          reference: hl.venteId == null ? null : (hl.reference.isEmpty ? null : hl.reference),
          createdAt: now,
          updatedAt: now,
          userId: userId,
          userName: userName,
        );
        try {
          await file.ajouter(v);
        } catch (e) {
          return VenteFailed('Vente non enregistrée sur l\'appareil : $e');
        }
        _finished = true;
        await PendingSaleStore.clear(VenteMenu.prevente);
        _notify();
        return VenteOk(v);
      });

  /// Numéro de la dernière modification (pour vérifier que le panier n'a pas changé entre-temps).
  int get changes => _changes;

  /// Pourquoi la vente ne peut pas être terminée (null = possible).
  String? get finishBlockedReason {
    if ((_venteId == null && _hl == null) || _items.isEmpty) return 'Le panier est vide.';
    if (busy) return 'Envoi en cours, patientez…';
    if (_cartError != null) return 'Panier non relu : touchez « Réessayer » avant de terminer.';
    if (!netUpToDate) return 'Net à payer non calculé : touchez « Réessayer » avant de terminer.';
    return null;
  }

  bool get canFinish => finishBlockedReason == null;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<T> _run<T>(Future<T> Function() op) async {
    _working++;
    _notify();
    try {
      return await _queue.run(op);
    } finally {
      _working--;
      _notify();
    }
  }

  /// Attend la fin des opérations en cours.
  Future<void> idle() => _queue.idle();

  // ---------------------------------------------------------------------------
  // Vente
  // ---------------------------------------------------------------------------

  /// Nouvelle vente (le panier précédent reste sur le serveur).
  void reset() {
    _epoch++;
    _queue = SaleOpQueue();
    _hl = null;
    _venteId = null;
    _items = const [];
    _summary = SaleSummary();
    _cartError = null;
    _netError = null;
    _changes = 0;
    _netAt = -1;
    _finished = false;
    _client = null;
    _clientNonLu = null;
    _remise.vider();
    _payee = null;
    _notify();
  }

  /// Affiche une vente existante (prévente de la liste, reprise, ordonnance).
  Future<void> loadVente(String id) {
    reset();
    _venteId = id;
    _changes = 1;
    return _run(() async {
      // 4.14.0 : la vente est relue AVANT le net (une seule lecture, client et remise) : le net d'une vente remisée
      // part avec sa remise (sans elle, net/vno remet la remise à 0 sur le serveur).
      final vente = _clients != null || _remises != null ? await gateway.fullSale(id) : null;
      if (vente != null) {
        _lireRemise(vente);
        _lirePayee(vente);
      }
      await _reload();
      await _remember();
      await _lireClient(id, deja: vente);
    });
  }

  /// Relit le panier et recalcule le net (bouton « Réessayer »).
  Future<void> reload() => _run(_reload);

  Future<void> _reload() async {
    if (_hl != null) return; // hors ligne : panier local
    final id = _venteId;
    if (id == null) return;
    final at = _changes;
    final results = await Future.wait([gateway.saleDetails(id), _netVno(id)]);
    final details = results[0] as VenteResult<List<SaleItemDetail>>;
    final net = results[1] as VenteResult<SaleSummary>;
    if (id != _venteId) return;
    if (details case VenteOk(:final value)) {
      _items = value;
      _cartError = null;
    } else {
      _cartError = details.message ?? 'Panier non relu.';
    }
    if (net case VenteOk(:final value)) {
      _summary = value;
      _netError = null;
      _netAt = at;
    } else {
      _netError = net.message ?? 'Net non calculé.';
    }
    _notify();
  }

  /// 4.15.1 : panier relu, net déjà rendu par vente/remise (`data` : même calcul que net/vno).
  Future<void> _reloadAvecNet(SaleSummary net) async {
    if (_hl != null) return;
    final id = _venteId;
    if (id == null) return;
    final at = _changes;
    final details = await gateway.saleDetails(id);
    if (id != _venteId) return;
    if (details case VenteOk(:final value)) {
      _items = value;
      _cartError = null;
    } else {
      _cartError = details.message ?? 'Panier non relu.';
    }
    _summary = SaleSummary(
      montant: net.montant,
      remise: net.remise,
      montantNet: net.montantNet,
      marge: net.marge,
      montantTva: net.montantTva,
      venteId: _summary.venteId.isNotEmpty ? _summary.venteId : id,
      reference: _summary.reference,
    );
    _netError = null;
    _netAt = at;
    _notify();
  }

  void _changed() {
    _changes++;
    _notify();
  }

  int _qtyOf(String produitId) => _items.where((i) => i.lgFAMILLEID == produitId).fold(0, (s, i) => s + i.intQUANTITY);

  /// Vente en cours mémorisée (reprise après fermeture) ; effacée si le panier est vide.
  Future<void> _remember() async {
    final id = _venteId;
    if (id == null || _finished || _hl != null) return;
    if (_items.isEmpty && _cartError == null) {
      await PendingSaleStore.clear(VenteMenu.prevente);
      return;
    }
    await PendingSaleStore.save(
      VenteMenu.prevente,
      PendingSale(venteId: id, reference: _summary.reference, itemCount: _items.length, total: _summary.montantNet, savedAt: DateTime.now()),
    );
  }

  // ---------------------------------------------------------------------------
  // Recherche
  // ---------------------------------------------------------------------------

  /// Recherche produit (≥ 3 caractères) ; produits « RV » masqués selon le réglage, comme avant.
  bool _hideRv = true;
  bool _rvLoaded = false;

  /// Recherche par pages (total du serveur) : utilisée par la barre de recherche pour les codes exacts
  /// et les longues listes. Le réglage « masquer RV » est lu une fois.
  Future<VenteResult<ProductPage>> searchPage(String query, int start, int limit) async {
    if (!_rvLoaded) {
      try {
        _hideRv = (await SharedPreferences.getInstance()).getBool('hide_rv_products') ?? true;
      } catch (_) {}
      _rvLoaded = true;
    }
    // Hors ligne : copie locale ; en ligne : serveur (inchangé).
    return offlineAware(gateway.searchProductsPage)(query, start, limit);
  }

  /// Produit affiché dans les résultats (produits « RV » masqués selon le réglage).
  bool visibleProduct(ProductSearchResult p) => !_hideRv || !p.strNAME.toUpperCase().startsWith('RV ');

  Future<VenteResult<List<ProductSearchResult>>> search(String query) async {
    final r = await gateway.searchProducts(query);
    if (r is! VenteOk<List<ProductSearchResult>>) return r;
    var hideRv = true;
    try {
      hideRv = (await SharedPreferences.getInstance()).getBool('hide_rv_products') ?? true;
    } catch (_) {}
    if (!hideRv) return r;
    return VenteOk(r.value.where((p) => !p.strNAME.toUpperCase().startsWith('RV ')).toList());
  }

  // ---------------------------------------------------------------------------
  // Panier
  // ---------------------------------------------------------------------------

  /// Ajoute [qty] unités. Le 1ᵉʳ ajout crée la vente (en prévente) ; les ajouts suivants attendent son identifiant.
  Future<VenteResult<void>> addProduct(ProductSearchResult p, int qty) => _run(() async {
        if (_finished) return const VenteRefused('Vente déjà terminée : commencez une nouvelle vente.');
        if (qty < 1 || qty > 9999) return const VenteRefused('Quantité invalide (1 à 9 999).');
        // Hors ligne : panier local (une vente commencée en ligne passe par « Terminer hors ligne »).
        if (_hl != null || (_venteId == null && serveurHorsLigne)) return _addLocal(p, qty);
        if (peutTerminerHorsLigne) return const VenteRefused(_commenceeEnLigne);
        final id = _venteId;
        final epoch = _epoch;
        final before = _qtyOf(p.lgFAMILLEID);
        final r = await gateway.addItemVno(produitId: p.lgFAMILLEID, qte: qty, itemPu: p.intPRICE, venteId: id, prevente: true);
        if (epoch != _epoch) return const VenteRefused('Vente abandonnée : produit non ajouté au nouveau panier.');
        if (r case VenteOk(:final value)) {
          _venteId = value;
          _changed();
          await _reload();
          await _remember();
          return const VenteOk(null);
        }
        if (r.uncertain && id != null) {
          // Réponse perdue : relire le panier avant toute nouvelle tentative.
          _changed();
          await _reload();
          if (_cartError == null && _qtyOf(p.lgFAMILLEID) >= before + qty) {
            await _remember();
            return const VenteOk(null);
          }
          return VenteFailed('${r.message ?? ''} Produit non ajouté : vérifiez le panier puis réessayez.'.trim());
        }
        if (r.uncertain) {
          return VenteFailed('${r.message ?? ''} La vente a peut-être été créée sans réponse du serveur : '
                  'vérifiez avant de recommencer.'
              .trim());
        }
        return r.map((_) {});
      });

  /// Modifie quantité et prix d'une ligne.
  Future<VenteResult<void>> updateLine(SaleItemDetail item, int qty, int price) => _run(() async {
        if (_finished) return const VenteRefused('Vente déjà terminée.');
        final hl = _hl;
        if (hl != null) {
          final l = hl.modifier(item.lgPREENREGISTREMENTDETAILID, qty, price);
          if (l.isOk) _syncLocal();
          return l;
        }
        final r = await gateway.updateItem(itemId: item.lgPREENREGISTREMENTDETAILID, produitId: item.lgFAMILLEID, qte: qty, itemPu: price);
        if (r.isOk || r.uncertain) {
          _changed();
          await _reload();
          await _remember();
        }
        if (r.isOk) return const VenteOk(null);
        if (r.uncertain) {
          final line = _items.where((i) => i.lgPREENREGISTREMENTDETAILID == item.lgPREENREGISTREMENTDETAILID).firstOrNull;
          if (_cartError == null && line != null && line.intQUANTITY == qty && line.intPRICEUNITAIR == price) return const VenteOk(null);
          return VenteFailed('${r.message ?? ''} Modification non confirmée : vérifiez la ligne.'.trim());
        }
        return r;
      });

  /// Retire une ligne.
  Future<VenteResult<void>> removeLine(SaleItemDetail item) => _run(() async {
        if (_finished) return const VenteRefused('Vente déjà terminée.');
        final hl = _hl;
        if (hl != null) {
          final l = hl.retirer(item.lgPREENREGISTREMENTDETAILID);
          if (l.isOk) _syncLocal();
          return l;
        }
        final r = await gateway.removeItem(item.lgPREENREGISTREMENTDETAILID);
        if (r.isOk || r.uncertain) {
          _changed();
          await _reload();
          await _remember();
        }
        if (r.isOk) return const VenteOk(null);
        if (r.uncertain) {
          final still = _items.any((i) => i.lgPREENREGISTREMENTDETAILID == item.lgPREENREGISTREMENTDETAILID);
          if (_cartError == null && !still) return const VenteOk(null);
          return VenteFailed('${r.message ?? ''} Suppression non confirmée : vérifiez le panier.'.trim());
        }
        return r;
      });

  // ---------------------------------------------------------------------------
  // Fin de vente
  // ---------------------------------------------------------------------------

  /// Statut lu sur /ventestats/{id} (null si illisible).
  static String? statutOf(Map<String, dynamic> data) {
    for (final k in const ['strSTATUT', 'statut', 'str_STATUT', 'status']) {
      final v = data[k];
      if (v is String && v.isNotEmpty) return v;
    }
    return null;
  }

  Future<String?> _statut(String id) async {
    final r = await gateway.fullSale(id);
    return r is VenteOk<Map<String, dynamic>> ? statutOf(r.value) : null;
  }

  /// Vente déjà clôturée sur le serveur (ex. encaissée par un caissier) ; null si inconnu.
  Future<bool?> isClosedOnServer(String id) async {
    final s = await _statut(id);
    return s == null ? null : s == 'is_Closed';
  }

  /// « Enregistrer en prévente » : la vente passe dans la liste des préventes à encaisser.
  Future<VenteResult<void>> terminerPrevente() => _run(() async {
        if (_hl != null) return const VenteRefused(_venteLocale);
        final id = _venteId;
        if (id == null || _items.isEmpty) return const VenteRefused('Le panier est vide.');
        if (_finished) return const VenteOk(null);
        final r = await gateway.terminerPrevente(id);
        if (r.isOk) return _finish();
        if (r.uncertain) {
          final s = await _statut(id);
          if (s == 'is_Process' || s == 'is_Closed') return _finish();
          return VenteFailed('${r.message ?? ''} Enregistrement non confirmé : vérifiez la liste des préventes puis réessayez.'.trim());
        }
        return r;
      });

  /// « Encaisser » : clôture (cloturer/vno) avec le client RATTACHÉ à la vente, ou aucun.
  /// [expectedChanges] : le panier confirmé par le vendeur ne doit pas avoir changé.
  Future<VenteResult<ClotureOk>> encaisser({
    required PaymentMethod method,
    required String userId,
    required int expectedChanges,
    int? montantRecu,
    int? montantRemis,
  }) =>
      _cloturer(
        expectedChanges: expectedChanges,
        close: (id, clientId) => gateway.cloturerVno(
          venteId: id,
          summary: _summary,
          typeReglementId: method.id,
          clientId: clientId,
          userVendeurId: userId,
          montantRecu: montantRecu,
          montantRemis: montantRemis,
        ),
      );

  /// « Encaisser » en plusieurs modes (2 maximum) : une seule clôture avec la liste des règlements.
  /// La somme doit être exactement le net (contrôlé ici et par la passerelle avant l'envoi).
  Future<VenteResult<ClotureOk>> encaisserReglements({
    required List<ReglementLigne> lignes,
    required String userId,
    required int expectedChanges,
    required int montantRecu,
    required int montantRemis,
  }) {
    final reglements = reglementsDe(lignes);
    final invalid = reglementsInvalides(reglements, _summary.montantNet);
    if (invalid != null) return Future.value(VenteRefused(invalid));
    return _cloturer(
      expectedChanges: expectedChanges,
      close: (id, clientId) => gateway.cloturerVnoReglements(
        venteId: id,
        summary: _summary,
        reglements: reglements,
        clientId: clientId,
        userVendeurId: userId,
        montantRecu: montantRecu,
        montantRemis: montantRemis,
      ),
    );
  }

  /// Clôture (un ou plusieurs modes) ; réponse perdue → relecture.
  /// 4.13.0 : plus d'appel « client = nom du mode de règlement » avant la clôture (il aurait remplacé, ou tenté de
  /// remplacer, le client choisi ; le serveur l'ignorait : « Client inconnu : le client de la vente est inchangé »).
  /// Le mode de règlement part dans la clôture (typeRegleId, reglements) ; `clientId` = le client rattaché
  /// (lgCLIENTID reçu du serveur) ou rien, comme le poste.
  Future<VenteResult<ClotureOk>> _cloturer({
    required int expectedChanges,
    required Future<VenteResult<Map<String, dynamic>>> Function(String venteId, String clientId) close,
  }) =>
      _run(() async {
        if (_hl != null) return const VenteRefused(_venteLocale);
        // 4.5.1 : compte sans droit de terminer une vente (le serveur refuserait aussi, 403 interdit).
        if (!DroitsVente.instance.terminerVente) return const VenteRefused(DroitsVente.messageReserve, code: VenteRefused.codeInterdit);
        final id = _venteId;
        if (id == null || _items.isEmpty) return const VenteRefused('Le panier est vide.');
        if (_finished) return const VenteOk((dejaCloturee: true));
        if (expectedChanges != _changes) return const VenteRefused('Le panier a changé : vérifiez le total puis encaissez à nouveau.');
        if (_cartError != null || !netUpToDate) return const VenteRefused('Net à payer non à jour : touchez « Réessayer » puis encaissez.');
        final r = await close(id, _client?.id ?? '');
        if (r.isOk) {
          await _finish();
          return const VenteOk((dejaCloturee: false));
        }
        if (r is VenteRefused<Map<String, dynamic>> && r.dejaCloturee) {
          await _finish();
          return const VenteOk((dejaCloturee: true));
        }
        if (r is VenteRefused<Map<String, dynamic>> && r.paiementMobile) {
          // 4.15.0 (demande 62) : prévente déjà payée par mobile money, clôture refusée par le serveur (rien n'est
          // écrit) : message du serveur tel quel, vente gardée ; le paiement est relu (bandeau, mode imposé).
          final v = await gateway.fullSale(id);
          if (id == _venteId) _lirePayee(v);
          _notify();
          return r.map((_) => (dejaCloturee: false));
        }
        if (r.uncertain) {
          // Réponse perdue : relire la vente, jamais de seconde clôture à l'aveugle.
          if (await _statut(id) == 'is_Closed') {
            await _finish();
            return const VenteOk((dejaCloturee: false));
          }
          return VenteFailed('${r.message ?? ''} Encaissement non confirmé : vérifiez la vente. '
                  'Encaisser à nouveau est sans risque (le serveur refuse une double clôture).'
              .trim());
        }
        return r.map((_) => (dejaCloturee: false));
      });

  Future<VenteResult<void>> _finish() async {
    _finished = true;
    await PendingSaleStore.clear(VenteMenu.prevente);
    _notify();
    return const VenteOk(null);
  }

  bool get finished => _finished;

  // ---------------------------------------------------------------------------
  // 4.13.0 — client de la vente comptant (facultatif)
  // ---------------------------------------------------------------------------

  ClientVente? _client;
  String? _clientNonLu;

  /// Client rattaché à la vente sur le serveur (affiché seulement après la confirmation du serveur).
  ClientVente? get client => _client;

  /// Relecture du client de la vente reprise impossible (message) ; null sinon.
  String? get clientNonLu => _clientNonLu;

  ClientVenteGateway? get _clients => gateway is ClientVenteGateway ? gateway as ClientVenteGateway : null;

  /// Zone Client proposée : passerelle capable, vente créée sur le serveur, en ligne (la recherche est en ligne),
  /// vente pas terminée. Une vente hors ligne n'a jamais de zone Client.
  bool get clientDisponible => _clients != null && _venteId != null && _hl == null && !serveurHorsLigne && !_finished;

  /// Reprise d'une vente : client lu avec la vente (GET ventestats/{id}, champ `client`), comme le poste.
  Future<void> _lireClient(String id, {VenteResult<Map<String, dynamic>>? deja}) async {
    if (_clients == null || _hl != null) return;
    final r = deja ?? await gateway.fullSale(id);
    if (id != _venteId) return;
    if (r case VenteOk(:final value)) {
      final type = '${value['lgTYPEVENTEID'] ?? '1'}';
      _client = type == '1' ? ClientVente.depuisJson(value['client']) : null;
      _clientNonLu = null;
    } else {
      _clientNonLu = r.message ?? 'Client de la vente non relu.';
    }
    _notify();
  }

  /// « Réessayer » la relecture du client de la vente.
  Future<void> relireClient() {
    final id = _venteId;
    if (id == null) return Future.value();
    return _run(() => _lireClient(id));
  }

  /// Recherche (lecture seule, hors file) : à partir de 3 caractères ou d'un numéro de 4 chiffres.
  Future<VenteResult<List<ClientVente>>> rechercherClients(String texte) async {
    final g = _clients;
    if (g == null) return const VenteRefused('Recherche de client indisponible.');
    if (serveurHorsLigne) return const VenteRefused(messageClientHorsLigne);
    if (!rechercheClientPossible(texte)) return const VenteRefused(messageClientRecherche);
    return g.rechercherClientsVente(texte);
  }

  static const messageClientHorsLigne = 'Serveur hors ligne : la recherche de client se fait en ligne.';
  static const messageClientRecherche = 'Tapez au moins 3 lettres, ou 4 chiffres du numéro.';

  /// Choisir un client : rattachement immédiat ; le client n'est retenu qu'après `success:true`.
  /// Échec : message du serveur, client précédent gardé.
  Future<VenteResult<void>> choisirClient(ClientVente c) => _rattacher(c);

  /// Retirer le client (clientId:null) ; échec : client gardé.
  Future<VenteResult<void>> retirerClient() => _rattacher(null);

  Future<VenteResult<void>> _rattacher(ClientVente? c) => _run(() async {
        final g = _clients;
        final id = _venteId;
        if (g == null || id == null) return const VenteRefused('Aucune vente en cours : ajoutez d\'abord un article.');
        if (_hl != null || serveurHorsLigne) return const VenteRefused(messageClientHorsLigne);
        if (_finished) return const VenteRefused('Vente déjà terminée.');
        final epoch = _epoch;
        final r = await g.rattacherClientVente(id, c?.id);
        if (epoch != _epoch || id != _venteId) return const VenteRefused('Vente changée : client non associé.');
        if (r.isOk) {
          _client = c;
          _clientNonLu = null;
          _notify();
          return const VenteOk(null);
        }
        if (r.uncertain) {
          // Réponse perdue : relire le client de la vente (jamais d'affichage sans confirmation).
          await _lireClient(id);
          if (_clientNonLu == null && _client?.id == c?.id) return const VenteOk(null);
          return VenteFailed('${r.message ?? ''} Client non confirmé : vérifiez la vente.'.trim());
        }
        return r;
      });

  /// « Nouveau client » : création (POST client/add/lambda), puis rattachement. Renvoie le client créé (même si le
  /// rattachement échoue : on le rattache ensuite par [choisirClient], sans le recréer).
  Future<VenteResult<ClientVente>> creerClient({required String nom, required String prenom, required String telephone}) async {
    final g = _clients;
    if (g == null || _venteId == null) return const VenteRefused('Aucune vente en cours : ajoutez d\'abord un article.');
    if (serveurHorsLigne || _hl != null) return const VenteRefused(messageClientHorsLigne);
    if (nom.trim().isEmpty && prenom.trim().isEmpty) return const VenteRefused('Le nom ou le prénom du client est obligatoire.');
    return _run(() => g.creerClientVente(nom: nom, prenom: prenom, telephone: telephone));
  }

  // ---------------------------------------------------------------------------
  // 4.15.0 — demande 62 (point 3b) : prévente déjà payée par mobile money (lib/paiements/prevente_payee.dart)
  // ---------------------------------------------------------------------------

  PreventePayee? _payee;

  /// Paiement mobile money reçu pour cette prévente, pas encore terminée (champ `paiementMobile` de GET
  /// ventestats/{id}) ; null : serveur sans la demande 62, ou prévente non payée. Le comptoir la termine avec ce
  /// paiement (mode imposé, montant payé, rien à encaisser).
  PreventePayee? get preventePayee => _hl == null ? _payee : null;

  void _lirePayee(VenteResult<Map<String, dynamic>> vente) {
    if (vente case VenteOk(:final value)) _payee = PreventePayee.depuisVente(value);
  }

  // ---------------------------------------------------------------------------
  // 4.14.0 — remise de la vente (lib/ventes/common/remise_vente.dart)
  // ---------------------------------------------------------------------------

  final RemiseVenteEtat _remise = RemiseVenteEtat();

  RemiseVenteGateway? get _remises => gateway is RemiseVenteGateway ? gateway as RemiseVenteGateway : null;

  /// Net comptant : avec la remise choisie (sinon le serveur la remettrait à 0).
  Future<VenteResult<SaleSummary>> _netVno(String id) {
    final g = _remises;
    return g != null && _remise.id != null ? g.netVnoRemise(id, _remise.id) : gateway.netVno(id);
  }

  void _lireRemise(VenteResult<Map<String, dynamic>> vente) {
    if (vente case VenteOk(:final value)) {
      final id = '${value['lgREMISEID'] ?? ''}'.trim();
      _remise.id = id.isEmpty || id == 'null' || id == '0' ? null : id;
      _remise.nom = null;
    }
  }

  @override
  bool get remiseDisponible =>
      _remises != null && _venteId != null && _hl == null && !serveurHorsLigne && !_finished && remiseAutorisee(DroitsVente.instance);

  @override
  String? get remiseId => _remise.id;

  @override
  String? get remiseNom => _remise.nom;

  @override
  int get montantRemise => hasCart && netUpToDate ? _summary.remise : 0;

  @override
  Future<VenteResult<List<RemiseOption>>> remisesProposees() async {
    final g = _remises;
    if (g == null) return const VenteRefused('Remise indisponible.');
    if (serveurHorsLigne || _hl != null) return const VenteRefused(messageRemiseHorsLigne);
    return _remise.liste(g);
  }

  static const messageRemiseHorsLigne = 'Serveur hors ligne : la remise se choisit en ligne.';

  @override
  Future<VenteResult<void>> choisirRemise(RemiseOption r) => _poserRemise(r);

  @override
  Future<VenteResult<void>> retirerRemise() => _poserRemise(null);

  /// POST vente/remise puis net relu avec la remise ; rien n'est affiché avant `success:true`.
  Future<VenteResult<void>> _poserRemise(RemiseOption? r) => _run(() async {
        final g = _remises;
        final id = _venteId;
        if (g == null || id == null) return const VenteRefused('Aucune vente en cours : ajoutez d\'abord un article.');
        if (_hl != null || serveurHorsLigne) return const VenteRefused(messageRemiseHorsLigne);
        if (_finished) return const VenteRefused('Vente déjà terminée.');
        if (!remiseAutorisee(DroitsVente.instance)) return const VenteRefused('Remise réservée aux comptes autorisés.', code: VenteRefused.codeInterdit);
        final epoch = _epoch;
        // 4.15.1 (demande 63) : « sans remise » = "0" sur un serveur qui le connaît, null sinon (comme 4.15.0) ;
        // net rendu par vente/remise (`data`) : pas de second appel à net/vno.
        final envoye = remiseIdEnvoye(r, DroitsVente.instance);
        final gn = gateway is RemiseVenteNetGateway ? gateway as RemiseVenteNetGateway : null;
        SaleSummary? netRendu;
        VenteResult<void> res;
        if (gn != null) {
          final x = await gn.appliquerRemiseNet(id, envoye);
          if (x case VenteOk(:final value)) netRendu = value;
          res = x.map((_) {});
        } else {
          res = await g.appliquerRemise(id, envoye);
        }
        if (epoch != _epoch || id != _venteId) return const VenteRefused('Vente changée : remise non appliquée.');
        if (res is VenteRefused<void> && res.interdit) {
          remiseRefuseeParServeur();
          _notify();
          return res;
        }
        if (res.uncertain) {
          // Réponse perdue : la remise de la vente est relue sur le serveur (jamais affichée sans confirmation).
          final v = await gateway.fullSale(id);
          if (v case VenteOk(:final value)) {
            if (remiseRelueEgale(value['lgREMISEID'], envoye)) res = const VenteOk(null);
          }
        }
        if (!res.isOk) return res;
        _remise.id = remiseIdRetenue(envoye);
        _remise.nom = _remise.id == null ? null : r?.nom;
        _changed();
        if (netRendu != null) {
          // Seul un serveur avec la demande 63 rend `data` : il connaît le droit et « 0 ».
          DroitsVente.instance.controleConstate(droitRemiseVente);
          await _reloadAvecNet(netRendu);
        } else {
          await _reload();
        }
        await _remember();
        return const VenteOk(null);
      });

  // ---------------------------------------------------------------------------
  // Modes de paiement / liste
  // ---------------------------------------------------------------------------

  Future<VenteResult<List<PaymentMethod>>> paymentMethods() => gateway.paymentMethods();

  /// QR des modes de paiement (échec sans gravité : pas de QR affiché, comme avant).
  Future<void> loadQrMethods() async {
    if (_qr.isNotEmpty && !_qr.any((m) => m.imageALire)) return; // 5.7.0 : image annoncée non lue → relue
    final r = await gateway.paymentMethodsWithQr();
    if (r case VenteOk(:final value)) {
      _qr = value;
      QrStatiquesSession.retenir(value);
    }
  }

  /// 5.6.0 : QR statique du mode (lecture de cet écran, sinon copie de la session lue à la connexion, comme les
  /// anciens écrans) ; par type de règlement puis id du mode, celui qui a une image d'abord.
  PaymentMethodQr? qrFor(String methodId) => qrStatiquePour(methodId, [_qr, QrStatiquesSession.liste]);

  /// Préventes comptant à encaisser, sans doublon, les plus récentes d'abord.
  Future<VenteResult<List<PreventeListItem>>> preventes() async {
    final r = await gateway.preventes();
    if (r is! VenteOk<List<PreventeListItem>>) return r;
    final unique = <String, PreventeListItem>{};
    for (final p in r.value.where((p) => p.lgTYPEVENTEID == '1')) {
      unique.putIfAbsent(p.lgPREENREGISTREMENTID, () => p);
    }
    final list = unique.values.toList();
    list.sort((a, b) {
      final da = preventeDateTime(a), db = preventeDateTime(b);
      if (da == null || db == null) return 0;
      return db.compareTo(da);
    });
    return VenteOk(list);
  }
}

/// Date/heure d'une prévente (le serveur envoie « dd/MM/yyyy » + « HH:mm:ss » ; ISO accepté).
DateTime? preventeDateTime(PreventeListItem p) {
  final d = p.dtUPDATED.trim();
  DateTime? day;
  try {
    day = DateFormat('dd/MM/yyyy').parseStrict(d);
  } catch (_) {
    day = DateTime.tryParse(d);
  }
  if (day == null) return null;
  final m = RegExp(r'^(\d{1,2}):(\d{2})(?::(\d{2}))?').firstMatch(p.heure.trim());
  if (m == null || d.contains('T')) return day;
  return DateTime(day.year, day.month, day.day, int.parse(m.group(1)!), int.parse(m.group(2)!), int.tryParse(m.group(3) ?? '') ?? 0);
}

/// Date affichée dans la liste : « dd/MM/yyyy HH:mm » (texte du serveur tel quel s'il est illisible).
String preventeDateLabel(PreventeListItem p) {
  final dt = preventeDateTime(p);
  if (dt == null) return '${p.dtUPDATED} ${p.heure}'.trim();
  final hasTime = RegExp(r'^\d{1,2}:\d{2}').hasMatch(p.heure.trim()) || p.dtUPDATED.contains('T');
  return hasTime ? DateFormat('dd/MM/yyyy HH:mm').format(dt) : DateFormat('dd/MM/yyyy').format(dt);
}
