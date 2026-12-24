// lib/providers/bl_control_provider.dart

import 'package:flutter/material.dart';
import 'package:prestige_vente_app/horsligne/horsligne.dart';
import 'package:prestige_vente_app/horsligne/stock/stock_horsligne.dart';
import 'package:prestige_vente_app/horsligne/stock/stock_models.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/models/bon_livraison.dart';
import 'package:prestige_vente_app/api/models/bon_livraison_item.dart';
import 'package:prestige_vente_app/providers/quantites_gardees.dart';
import 'package:prestige_vente_app/providers/quantity_sync.dart';
import 'package:prestige_vente_app/reception/controle_bl_serveur.dart';
import 'package:prestige_vente_app/reception/ecarts_compenses.dart';
import 'package:prestige_vente_app/reception/explications_ecarts.dart';
import 'package:prestige_vente_app/reception/mouvements_pointage.dart';
import 'package:prestige_vente_app/reception/presence_bl.dart';

class BlControlProvider with ChangeNotifier, QuantitySync {

  ApiService _apiService;

  BlControlProvider(this._apiService);

  void updateApiService(ApiService newApiService) {
    _apiService = newApiService;
  }

  bool _isLoading = false;

  /// Message si le dernier chargement de la liste des BL a échoué (null si chargé, même vide).
  String? _loadError;
  String? get loadError => _loadError;

  /// Message si le chargement des lignes du BL ouvert a échoué.
  String? _itemsError;
  String? get itemsError => _itemsError;

  List<BonLivraison> _bonsLivraison = [];

  BonLivraison? _selectedBonLivraison;

  List<BonLivraisonItem> _items = [];

  final Map<String, Map<String, int>> _checkedQuantitiesPerBl = {};

  String _currentBlQuery = '';

  String? _currentBlDtStart;

  String? _currentBlDtEnd;

  /// 5.10.0 (demande 81) : quantités vendue et entrée par ligne du BL ouvert (vide : serveur sans la route).
  final Map<String, MouvementsLigne> _mouvements = {};

  /// Heure de la lecture des lignes (le stock machine est relu avec elles) : départ de la période en référence machine.
  DateTime? _lignesLuesLe;

  /// Diagnostic (tests) : lectures des mouvements.
  int lecturesMouvements = 0;

  /// Mouvements de la ligne [detailId] ; null : rien à afficher.
  MouvementsLigne? mouvement(String detailId) => _mouvements[detailId];

  /// 5.19.0 : explications des écarts du BL ouvert (ligne → explication), lues par [chargerExplications].
  final Map<String, ExplicationEcart> _explications = {};

  /// Service des explications (terminal ou serveur, demande 89) ; remplaçable dans les tests.
  ExplicationsEcarts Function() explicationsEcarts = () => ExplicationsEcarts.instance;

  /// Explication de la ligne [detailId] ; null : aucune.
  ExplicationEcart? explication(String detailId) => _explications[detailId];

  /// Toutes les explications du BL ouvert (rapport PDF). 5.23.0 : sauf celles que le serveur a refusées (jamais
  /// enregistrées : gardées sur le terminal, montrées sous la ligne seulement).
  Map<String, ExplicationEcart> get explications =>
      Map.unmodifiable({for (final e in _explications.entries) if (e.value.refus.isEmpty) e.key: e.value});

  /// Serveur et officine de la session (clé du stockage des explications).
  ContexteExplications get contexteExplications => contexteSession(() => _apiService.dio.options.baseUrl);

  /// 5.27.0 : quantités non enregistrées gardées sur le téléphone (même coffre et même clé que les explications).
  @override
  EcranQuantites get ecranQuantites => EcranQuantites.pointageBl;
  @override
  ContexteExplications get contexteQuantites => contexteExplications;
  @override
  void restaurerQuantiteLocale(String bon, String ligne, int quantite) =>
      _checkedQuantitiesPerBl.putIfAbsent(bon, () => {})[ligne] = quantite;

  /// 5.19.0 : écarts qui se compensent peut-être (règle de lib/reception/ecarts_compenses.dart), sur toutes les lignes
  /// du BL ouvert, avec la référence [comparaison] de l'écran.
  List<PaireEcarts> pairesEcarts(String comparaison) =>
      ecartsCompenses(lignesEcartDuBl(_items, checkedQuantities, comparaison, mouvement: mouvement));

  /// 5.19.0 : lit les explications du BL ouvert (serveur avec la demande 89, sinon terminal). BL clos : effacées.
  /// Jamais d'exception ; rien n'est journalisé.
  Future<void> chargerExplications() async {
    final bl = _selectedBonLivraison;
    if (bl == null || bl.id.isEmpty) return;
    final ctx = contexteExplications;
    Map<String, ExplicationEcart> lues;
    try {
      // 5.23.0 : serveur V2 : aucun effacement global hors d'un 409 BL_CLOS explicite (jamais envoyé) ; sans V2 : 5.22.
      if (!explicationsEcarts().capacite() && blClosPourExplications(statutTraitement: bl.statutTraitement)) {
        await explicationsEcarts().effacerBl(ctx, bl.id);
        lues = const {};
      } else {
        lues = await explicationsEcarts().charger(ctx, bl.id);
      }
    } catch (_) {
      return;
    }
    if (_selectedBonLivraison?.id != bl.id) return;
    _explications
      ..clear()
      ..addAll(lues);
    notifyListeners();
  }

  /// 5.25.0 : explication gardée sur le terminal qui ne part pas automatiquement (autre utilisateur, auteur inconnu).
  BlocageExplication blocageExplication(String detailId) {
    final e = _explications[detailId];
    if (e == null) return BlocageExplication.aucun;
    try {
      return explicationsEcarts().blocage(e);
    } catch (_) {
      return BlocageExplication.aucun;
    }
  }

  /// 5.25.0 : envoi manuel d'une explication SANS AUTEUR (5.24 ou avant), après la confirmation « Envoyer sous votre
  /// nom ? » : elle devient une saisie de l'utilisateur connecté, puis les explications du BL sont relues (envoi par les
  /// règles habituelles). Faux si rien n'a été changé.
  Future<bool> envoyerExplicationSansAuteur(String detailId) async {
    final bl = _selectedBonLivraison;
    if (bl == null || blocageExplication(detailId) != BlocageExplication.auteurInconnu) return false;
    bool ok;
    try {
      ok = await explicationsEcarts().adopter(contexteExplications, bl.id, detailId);
    } catch (_) {
      ok = false;
    }
    if (ok) await chargerExplications();
    return ok;
  }

  /// 5.19.0 : enregistre (ou remplace) l'explication de l'écart d'une ligne du BL ouvert.
  Future<ResultatExplication> enregistrerExplication(ExplicationEcart e) async {
    final bl = _selectedBonLivraison;
    if (bl == null) return (issue: IssueEnregistrement.refusee, explication: null, message: 'Aucun BL ouvert.');
    ResultatExplication r;
    try {
      r = await explicationsEcarts().enregistrer(contexteExplications, bl.id, e);
    } catch (_) {
      return (issue: IssueEnregistrement.refusee, explication: null, message: 'Explication non enregistrée. Réessayez.');
    }
    final x = r.explication;
    if (x != null && _selectedBonLivraison?.id == bl.id) {
      _explications[x.detailId] = x;
      notifyListeners();
    }
    return r;
  }

  /// 5.19.0 : supprime l'explication de la ligne [detailId] du BL ouvert.
  Future<ResultatExplication> supprimerExplication(String detailId) async {
    final bl = _selectedBonLivraison;
    if (bl == null) return (issue: IssueEnregistrement.refusee, explication: null, message: 'Aucun BL ouvert.');
    ResultatExplication r;
    try {
      r = await explicationsEcarts().supprimer(contexteExplications, bl.id, detailId, existante: _explications[detailId]);
    } catch (_) {
      return (issue: IssueEnregistrement.refusee, explication: null, message: 'Suppression impossible. Réessayez.');
    }
    if (r.issue != IssueEnregistrement.refusee && _selectedBonLivraison?.id == bl.id) {
      _explications.remove(detailId);
      notifyListeners();
    }
    return r;
  }

  bool get isLoading => _isLoading;

  List<BonLivraison> get bonsLivraison => _bonsLivraison;

  BonLivraison? get selectedBonLivraison => _selectedBonLivraison;

  List<BonLivraisonItem> get items => _items;

  Map<String, int> get checkedQuantities => _selectedBonLivraison != null
      ? _checkedQuantitiesPerBl[_selectedBonLivraison!.id] ?? {}
      : {};

  List<String> get emplacements {
    if (_items.isEmpty) return [];
    final allEmplacements = _items.map((item) => item.zoneGeoName).toSet();
    return allEmplacements.toList()..sort();
  }

  bool get isCurrentBlCompleted {
    if (_selectedBonLivraison == null) return false;

    if (_selectedBonLivraison!.statutTraitement == "TERMINE") return true;

    if (_items.isEmpty) return false;

    return checkedQuantities.length == _items.length;
  }

  BonLivraison _findBl(String blId) {
    return _bonsLivraison.firstWhere(
            (b) => b.id == blId,
        orElse: () => BonLivraison(
            id: '',
            ref: '',
            grossiste: '',
            date: '',
            nbreLignes: 0,
            montantTotal: 0,
            statutTraitement: 'A_FAIRE',
            strStatut: ''
        )
    );
  }

  bool isBlCompleted(String blId) {
    return _findBl(blId).statutTraitement == "TERMINE";
  }

  bool isBlInProgress(String blId) {
    return _findBl(blId).statutTraitement == "EN_COURS";
  }

  /// 5.13.0 : n° de la dernière lecture de la liste des BL : la réponse d'une lecture plus ancienne (autre période,
  /// accueil et écran lancés en même temps) n'écrase jamais la liste demandée en dernier.
  int _lectureBl = 0;

  Future<void> fetchBonsLivraison({String? query, String? dtStart, String? dtEnd}) async {
    final lecture = ++_lectureBl;
    _isLoading = true;
    _currentBlQuery = query ?? _currentBlQuery;
    _currentBlDtStart = dtStart;
    _currentBlDtEnd = dtEnd;
    _loadError = null;

    notifyListeners();

    List<BonLivraison>? lus;
    String? erreur;
    try {
      // Hors ligne : copie locale (H3) ; en ligne : inchangé.
      lus = HorsLigne.instance.offline
          ? await StockHorsLigne.instance.blsClotures(query: _currentBlQuery, dtStart: _currentBlDtStart, dtEnd: _currentBlDtEnd)
          : await _apiService.getBonsLivraison(
              query: _currentBlQuery,
              dtStart: _currentBlDtStart,
              dtEnd: _currentBlDtEnd,
            );
    } catch (e) {
      // La liste précédente reste affichée ; l'écran montre l'erreur avec « Réessayer ».
      erreur = e is ApiLoadException || e is StockHorsLigneException ? '$e' : 'Impossible de charger les BL : $e';
    }
    if (lecture != _lectureBl) return; // réponse périmée : la lecture la plus récente l'emporte
    if (lus != null) _bonsLivraison = lus;
    _loadError = erreur;

    _isLoading = false;
    notifyListeners();
  }

  Future<void> selectBonLivraison(BonLivraison bl) async {
    _isLoading = true;
    _selectedBonLivraison = bl;

    _checkedQuantitiesPerBl.putIfAbsent(bl.id, () => {});
    _itemsError = null;
    _items = [];
    _mouvements.clear();
    _explications.clear();
    notifyListeners();

    try {
      _items = HorsLigne.instance.offline ? await StockHorsLigne.instance.blItems(bl.id) : await _apiService.getBonLivraisonItems(bl.id);
      _lignesLuesLe = DateTime.now();
    } catch (e) {
      _itemsError = e is ApiLoadException || e is StockHorsLigneException ? '$e' : 'Impossible de charger les lignes du BL : $e';
    }

    // --- LA CORRECTION EST ICI ---
    // On restaure la valeur si :
    // 1. Le serveur dit explicitement que c'est "checked"
    // OU
    // 2. Le serveur renvoie une quantité saisie (checkedQuantity) > 0.
    // (Cela couvre le cas où l'utilisateur a saisi une valeur mais le backend
    // n'a pas encore passé le flag global à true pour une raison x ou y).
    for (var item in _items) {
      if (item.isChecked) {
        _checkedQuantitiesPerBl[bl.id]![item.id] = item.checkedQuantity;
      }
    }
    // 5.27.0 : quantités non enregistrées (gardées sur le téléphone, ou en mémoire) : restaurées, sans rien envoyer ;
    // elles restent la valeur affichée de leur ligne.
    await restaurerQuantites();

    _isLoading = false;
    notifyListeners();
  }

  /// 5.10.0 (demande 81) : relit les quantités vendue et entrée de toutes les lignes, ou de la seule [detailId] (ligne
  /// traitée). [comparaison] : paramètre « Comparaison » du contrôle des BL ('theorique' | 'machine'), qui fixe le départ
  /// de la période. Rien si le serveur n'annonce pas la route, hors ligne, ou en cas d'échec (indicateurs inchangés).
  /// 5.18.0 : renvoie true si la lecture a réussi (false : rien lu, indicateurs inchangés).
  Future<bool> chargerMouvements({required String comparaison, String? detailId}) async {
    final bl = _selectedBonLivraison;
    if (!ControleBlServeur.instance.mouvementsPointage && _mouvements.isNotEmpty) {
      // Route devenue absente (404) : les indicateurs déjà lus sont retirés.
      _mouvements.clear();
      notifyListeners();
    }
    if (bl == null || _items.isEmpty || HorsLigne.instance.offline || !ControleBlServeur.instance.mouvementsPointage) return false;
    lecturesMouvements++;
    final m = await _apiService.getMouvementsPointageBl(bl.id, comparaison: comparaison, lignesLuesLe: _lignesLuesLe, detailId: detailId);
    if (m == null || _selectedBonLivraison?.id != bl.id) return false;
    if (detailId == null) {
      _mouvements
        ..clear()
        ..addAll(m);
    } else if (m[detailId] case final l?) {
      _mouvements[detailId] = l;
    } else {
      _mouvements.remove(detailId);
    }
    notifyListeners();
    return true;
  }

  /// 5.18.0 — Avant l'édition du PDF du pointage BL : relit les quantités vendue et entrée de TOUTES les lignes (même
  /// référence que l'écran : [comparaison]), pour imprimer des valeurs à jour. Ne bloque jamais l'édition :
  ///  - serveur sans la capacité, ou route devenue absente (404 / 405 / 501) : [MouvementsRapport.aucun] (PDF d'avant) ;
  ///  - lecture impossible (hors ligne, réseau, réponse illisible, erreur) : [MouvementsRapport.lectureImpossible]
  ///    (PDF sans les colonnes, mention « Quantités vendues/entrées indisponibles ») ;
  ///  - lecture réussie : [MouvementsRapport.lus] avec les quantités relues (indicateurs de l'écran mis à jour aussi).
  Future<MouvementsRapport> mouvementsPourRapport({required String comparaison}) async {
    if (!ControleBlServeur.instance.mouvementsPointage || _selectedBonLivraison == null || _items.isEmpty) return MouvementsRapport.aucun;
    bool lu;
    try {
      lu = await chargerMouvements(comparaison: comparaison);
    } catch (_) {
      lu = false;
    }
    if (!ControleBlServeur.instance.mouvementsPointage) return MouvementsRapport.aucun;
    return lu ? MouvementsRapport.lus(_mouvements) : MouvementsRapport.lectureImpossible;
  }

  @override
  int? localQuantity(String detailId) {
    for (final m in _checkedQuantitiesPerBl.values) {
      if (m.containsKey(detailId)) return m[detailId];
    }
    return null;
  }

  /// Enregistre la quantité localement puis attend le serveur ; `false` si elle n'est pas enregistrée.
  /// 5.25.0 : [auteur] (identifiant local ; par défaut l'utilisateur connecté) : quantité saisie par un utilisateur
  /// qui n'est plus connecté (fermeture de l'écran après un changement de compte) : gardée non enregistrée de son
  /// auteur, rien n'est envoyé.
  Future<bool> updateCheckedQuantity(String detailId, int quantity, {Object? auteur = auteurUtilisateurConnecte}) async {
    if (_selectedBonLivraison == null) return false;

    _checkedQuantitiesPerBl[_selectedBonLivraison!.id]![detailId] = quantity;
    notifyListeners();

    final blId = _selectedBonLivraison!.id;
    return sendQuantity(detailId, quantity, () => _post(detailId, quantity, blId), auteur: auteur, bon: blId);
  }

  /// 5.22.0 (demande 88) : dernier refus 409 BL_OCCUPE d'une écriture (un autre terminal tient le BL) ; lu une fois.
  ReponseReservation? _refusOccupe;
  ReponseReservation? prendreRefusOccupe() {
    final r = _refusOccupe;
    _refusOccupe = null;
    return r;
  }

  /// En ligne : envoi au serveur (inchangé). Hors ligne : file des opérations (envoyée plus tard).
  /// 5.22.0 : serveur qui annonce la réservation du BL (demande 88) : `appareil` en plus dans le corps, 409 BL_OCCUPE
  /// gardé pour l'écran (quantité « non enregistrée ») ; sans l'annonce : même appel qu'avant.
  Future<bool> _post(String detailId, int quantity, [String? blId]) async {
    if (!HorsLigne.instance.offline) {
      final appareil = await PresencePointageBl.appareilEcriture();
      if (appareil == null) return _apiService.postBonItemCheckedQuantity(detailId: detailId, quantity: quantity);
      final refus = await _apiService.postBonItemCheckedQuantityReserve(detailId: detailId, quantity: quantity, appareil: appareil);
      if (refus == null) return true;
      if (refus.issue == IssuePresence.occupe) _refusOccupe = refus;
      return false;
    }
    await StockHorsLigne.instance.pointerBl(blId, detailId, quantity);
    return true;
  }

  Future<int> retryUnsyncedQuantities() => retryUnsynced((id, q) => _post(id, q));
}