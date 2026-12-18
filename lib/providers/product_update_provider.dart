// lib/providers/product_update_provider.dart
// 29/10/2025 23:30
import 'package:flutter/material.dart';
import 'package:prestige_vente_app/horsligne/horsligne.dart';
import 'package:prestige_vente_app/horsligne/stock/stock_horsligne.dart';
import 'package:prestige_vente_app/horsligne/stock/stock_models.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/models/product.dart';
import 'package:prestige_vente_app/api/models/rayon.dart';
// MODIFICATION : Import pour les détails du produit
import 'package:prestige_vente_app/api/models/product_search_result.dart';
import 'package:prestige_vente_app/services/product_finder.dart';
import 'package:prestige_vente_app/screens/product_update/emplacement_lot.dart' show rayonAssignable;

class ProductUpdateProvider with ChangeNotifier, PagedProductSearchHost {
  ApiService _apiService;
  ProductUpdateProvider(this._apiService);
  void updateApiService(ApiService newApiService) { _apiService = newApiService; }

  bool _isLoading = false;
  /// Code → produit exact (EAN-13 → CIP7…) ; texte → liste par pages (« 50 sur 120 »).
  @override
  late final PagedProductSearch productSearch = PagedProductSearch(() => _apiService);
  ProductSearchResult? _selectedProduct;
  // MODIFICATION : Ajout pour stocker les détails (qui contiennent l'EAN)
  ProductDetails? _selectedProductDetails;
  List<Rayon> _rayons = [];
  bool _rayonsLoaded = false;
  String? _errorMessage;

  bool get isLoading => _isLoading;
  List<ProductSearchResult> get searchResults => productSearch.items;

  /// Panne de la dernière recherche (≠ produit introuvable).
  String? get searchError => productSearch.error;

  /// Code inconnu : « Code X introuvable (essayé aussi Y) ».
  String? get searchNotFound => productSearch.notFound;
  ProductSearchResult? get selectedProduct => _selectedProduct;
  // MODIFICATION : Getter pour les détails
  ProductDetails? get selectedProductDetails => _selectedProductDetails;
  List<Rayon> get rayons => _rayons;
  String? get errorMessage => _errorMessage;

  void clearAll() {
    productSearch.clear();
    _selectedProduct = null;
    _selectedProductDetails = null; // MODIFICATION
    _errorMessage = null;
    notifyListeners();
  }

  void clearSelection() {
    _selectedProduct = null;
    _selectedProductDetails = null; // MODIFICATION
    notifyListeners();
  }

  Future<void> search(String query) async {
    if (query.length < 3) {
      productSearch.clear();
      notifyListeners();
      return;
    }
    _isLoading = true;
    _selectedProduct = null;
    _selectedProductDetails = null; // MODIFICATION
    notifyListeners();
    await productSearch.run(query); // une recherche plus récente remplace celle-ci
    _isLoading = false;
    notifyListeners();
  }

  // MODIFICATION : La sélection charge maintenant les détails complets
  Future<void> selectProduct(ProductSearchResult product) async {
    _isLoading = true;
    _selectedProduct = product;
    _selectedProductDetails = null; // On efface les anciens détails
    productSearch.clear();
    notifyListeners(); // Affiche le chargement et cache les résultats

    // On charge les détails (qui contiennent 'intEan13')
    // Hors ligne : pas d'appel (H3) ; l'écran EAN indique « en ligne uniquement ».
    _selectedProductDetails = HorsLigne.instance.offline ? null : await _apiService.getProductDetailsForSearch(product.intCIP);

    _isLoading = false;
    notifyListeners(); // Affiche le formulaire avec les détails
  }

  Future<bool> updateEAN(String ean) async {
    if (_selectedProduct == null) return false;
    if (HorsLigne.instance.offline) {
      _errorMessage = 'Mise à jour EAN : $kEnLigneUniquement.';
      notifyListeners();
      return false;
    }
    _isLoading = true;
    notifyListeners();

    final success = await _apiService.updateLiteInfo({
      "id": _selectedProduct!.lgFAMILLEID,
      "codeEanFabriquant": ean,
    });

    _isLoading = false;
    // 5.13.0 : message du serveur s'il y en a un (droit, produit inconnu…), sinon le texte d'avant.
    if (!success) _errorMessage = _apiService.messageServeurLiteInfo ?? "Échec de la mise à jour EAN.";
    notifyListeners();
    return success;
  }

  Future<void> loadRayons() async {
    if (_rayonsLoaded) return;
    _isLoading = true;
    notifyListeners();
    try {
      // Hors ligne : rayons de la copie locale (H3).
      _rayons = HorsLigne.instance.offline ? await StockHorsLigne.instance.rayons() : await _apiService.getRayons();
      // Liste vide = échec probable du serveur : on pourra réessayer.
      _rayonsLoaded = _rayons.isNotEmpty;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// 5.12.0 : mode « Par emplacement » : recherche à part (le mode produit garde la sienne).
  late final PagedProductSearch lotSearch = PagedProductSearch(() => _apiService);

  /// 5.12.0 : met UN produit du lot dans [rayon] (même route que [updateEmplacement]) ; null si enregistré, sinon le
  /// message à afficher sur la ligne. Hors ligne : enregistré sur l'appareil, envoyé au retour du serveur (H3).
  Future<String?> majEmplacementLot(ProductSearchResult p, Rayon rayon) async {
    if (!rayonAssignable(rayon)) return 'Emplacement invalide : choisissez-le dans la liste.';
    if (HorsLigne.instance.offline) {
      try {
        await StockHorsLigne.instance.queue.setEmplacement(produitId: p.lgFAMILLEID, produit: p.strNAME, rayonId: rayon.id, rayon: rayon.libelle);
        return null;
      } catch (_) {
        return 'Hors ligne : emplacement non enregistré sur l\'appareil.';
      }
    }
    return _apiService.majEmplacementProduit(p.lgFAMILLEID, rayon.id);
  }

  Future<bool> updateEmplacement(String rayonId) async {
    if (_selectedProduct == null) return false;
    _isLoading = true;
    notifyListeners();

    if (HorsLigne.instance.offline) {
      // Hors ligne : enregistré sur l'appareil, envoyé au retour du serveur (H3).
      final p = _selectedProduct!;
      final rayon = _rayons.where((r) => r.id == rayonId).firstOrNull;
      try {
        await StockHorsLigne.instance.queue.setEmplacement(produitId: p.lgFAMILLEID, produit: p.strNAME, rayonId: rayonId, rayon: rayon?.libelle ?? rayonId);
      } catch (e) {
        _isLoading = false;
        _errorMessage = 'Hors ligne : emplacement non enregistré sur l\'appareil ($e).';
        notifyListeners();
        return false;
      }
      _isLoading = false;
      notifyListeners();
      return true;
    }

    final success = await _apiService.updateLiteInfo({
      "id": _selectedProduct!.lgFAMILLEID,
      "rayonId": rayonId,
    });

    _isLoading = false;
    // 5.13.0 : message du serveur s'il y en a un (demande 84 : droit, produit ou emplacement inconnu), sinon le texte
    // d'avant.
    if (!success) _errorMessage = _apiService.messageServeurLiteInfo ?? "Échec de la mise à jour de l'emplacement.";
    notifyListeners();
    return success;
  }
}