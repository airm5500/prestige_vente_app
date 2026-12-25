// lib/ventes/assurance/assurance_controller.dart
// Vente assurance en cours (nouvelle version) : copie fiabilisée d'AssuranceSaleProvider.
// Le contrôleur appartient à l'écran (plus de vente perdue en pleine saisie).
// Toutes les écritures passent par la file de la vente ; rien n'est annoncé avant la réponse
// du serveur ; une réponse perdue est vérifiée en relisant le panier ; le net est recalculé
// automatiquement après chaque changement (panier, tiers payants, taux, bons).
// Hors ligne (étape H2) : client choisi dans la copie locale (création impossible), panier local,
// parts TP / client ESTIMÉES sur l'appareil, « prévente provisoire » mise dans la file d'envoi.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:prestige_vente_app/horsligne/horsligne.dart';
import 'package:prestige_vente_app/horsligne/panier_hors_ligne.dart';
import 'package:prestige_vente_app/horsligne/vente_hors_ligne.dart';
import 'package:prestige_vente_app/api/models/assurance_sale_summary.dart';
import 'package:prestige_vente_app/api/models/ayant_droit.dart';
import 'package:prestige_vente_app/api/models/client_assurance.dart';
import 'package:prestige_vente_app/api/models/payment_method_qr.dart';
import 'package:prestige_vente_app/api/models/product.dart';
import 'package:prestige_vente_app/api/models/sale.dart';
import 'package:prestige_vente_app/api/models/tiers_payant_assurance.dart';
import 'package:prestige_vente_app/services/search_mode.dart';
import 'package:prestige_vente_app/ventes/core/paiement_multiple.dart';
import 'package:prestige_vente_app/ventes/core/pending_sale_store.dart';
import 'package:prestige_vente_app/ventes/core/sale_op_queue.dart';
import 'package:prestige_vente_app/ventes/core/product_lookup.dart';
import 'package:prestige_vente_app/ventes/core/vente_gateway.dart';
import 'package:prestige_vente_app/ventes/core/vente_input.dart';
import 'package:prestige_vente_app/ventes/core/vente_result.dart';
import 'package:prestige_vente_app/ventes/prevente/vente_controller.dart' show VenteController;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:prestige_vente_app/droits/droits_vente.dart';
import 'package:prestige_vente_app/ventes/common/remise_vente.dart';
import 'package:prestige_vente_app/paiements/prevente_payee.dart';
import 'package:prestige_vente_app/api/models/reference_tp.dart';
import 'package:prestige_vente_app/ventes/assurance/prix_reference.dart';

enum AssuranceStep { clientSearch, bonAndAyantDroit, productSearch }

/// Tiers payant utilisé pour la vente (taux modifiable pour cette vente).
class ActiveTiersPayant {
  final ClientTiersPayant originalData;
  int taux;
  ActiveTiersPayant({required this.originalData, required this.taux});

  String get compteTp => originalData.compteTp;
  String get tpFullName => originalData.tpFullName;
  String get numSecurity => originalData.numSecurity;
}

/// Résultat de la validation : [dejaCloturee] = le serveur indique une vente déjà clôturée.
typedef AssuranceClotureOk = ({bool dejaCloturee});

/// Reprise d'une prévente : ce qui n'a pas pu être retrouvé (vide = tout retrouvé).
typedef AssuranceResume = ({List<String> missing});

class AssuranceController extends ChangeNotifier with RemiseVenteVoMixin {
  final VenteGateway gateway;

  /// Vendeur (comme l'original : identifiant de l'utilisateur connecté, '' si inconnu).
  final String userId;

  AssuranceController({required this.gateway, this.userId = ''});

  static const String natureVenteId = '1';
  static const String typeVenteId = '2';

  SaleOpQueue _queue = SaleOpQueue();
  int _working = 0;
  bool _disposed = false;
  int _epoch = 0;

  AssuranceStep _step = AssuranceStep.clientSearch;
  ClientAssurance? _client;
  List<AyantDroit> _ayantDroits = const [];
  AyantDroit? _ayantDroit;
  String? _ayantDroitsError;
  List<ActiveTiersPayant> _activeTps = [];
  Map<String, String> _bons = {};

  String? _venteId;
  String _reference = '';
  List<SaleItemDetail> _items = const [];
  AssuranceSaleSummary? _summary;
  String? _cartError;
  String? _netError;
  int _changes = 0;
  int _netAt = -1;
  bool _finished = false;
  List<PaymentMethodQr> _qr = const [];
  String? _couvertureMessage;

  AssuranceStep get step => _step;
  ClientAssurance? get client => _client;
  List<AyantDroit> get ayantDroits => _ayantDroits;
  AyantDroit? get ayantDroit => _ayantDroit;
  String? get ayantDroitsError => _ayantDroitsError;
  List<ActiveTiersPayant> get activeTiersPayants => List.unmodifiable(_activeTps);
  Map<String, String> get bonNumbers => Map.unmodifiable(_bons);
  String? get venteId => _venteId;
  String get reference => _reference;
  List<SaleItemDetail> get items => _items;
  AssuranceSaleSummary? get summary => _summary;
  String? get cartError => _cartError;
  String? get netError => _netError;
  bool get busy => _working > 0;

  /// Message du serveur à afficher à l'étape des bons (ex. bon déjà utilisé).
  String? get couvertureMessage => _couvertureMessage;
  bool get finished => _finished;
  bool get hasCart => (_venteId != null || _hl != null) && _items.isNotEmpty;
  int get changes => _changes;

  /// Net calculé APRÈS la dernière modification (panier, TP, taux, bons).
  bool get netUpToDate => (_venteId != null || _hl != null) && _summary != null && _netAt == _changes && _netError == null;

  // ---------------------------------------------------------------------------
  // Hors ligne (étape H2)
  // ---------------------------------------------------------------------------

  PanierHorsLigne? _hl;

  /// Vente saisie hors ligne (panier local, net estimé).
  bool get horsLigne => _hl != null;
  PanierHorsLigne? get panierHorsLigne => _hl;
  static bool get serveurHorsLigne => HorsLigne.instance.offline;

  /// Vente commencée en ligne, serveur maintenant hors ligne : on peut la terminer hors ligne.
  bool get peutTerminerHorsLigne => serveurHorsLigne && _hl == null && !_finished && _venteId != null && _items.isNotEmpty;

  static const _horsLigneCreation = 'Hors ligne : création ou modification de fiche client impossible. '
      'Choisissez un client existant (copie locale) ou attendez le retour du serveur.';
  static const _venteLocale = 'Vente saisie hors ligne : utilisez « Enregistrer (prévente provisoire) ».';

  List<TpHL> get _tpsHL => [
        for (final tp in _activeTps) TpHL(compteTp: tp.compteTp, numBon: VenteInput.cleanBon(_bons[tp.compteTp]), taux: tp.taux, nom: tp.tpFullName),
      ];

  /// Net estimé sur l'appareil (le net définitif sera celui du serveur).
  void _recalcLocal() {
    final hl = _hl;
    if (hl == null) return;
    _items = hl.items;
    if (hl.venteId == null) _reference = hl.label;
    _summary = estimerAssurance(hl.total, _tpsHL, reference: _reference);
    _cartError = null;
    _netError = null;
    _netAt = _changes;
  }

  void _syncLocal() {
    _changes++;
    _recalcLocal();
    _notify();
  }

  /// « Terminer hors ligne » : la vente commencée en ligne garde son identifiant serveur.
  Future<VenteResult<void>> passerHorsLigne() => _run(() async {
        final id = _venteId;
        if (_hl != null) return const VenteOk(null);
        if (id == null || _finished) return const VenteRefused('Aucune vente en cours.');
        try {
          final n = await HorsLigne.instance.ventes.reserverNumero();
          _hl = PanierHorsLigne.depuisServeur(numero: n, venteId: id, reference: _reference, items: _items);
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

  /// Fin hors ligne : prévente provisoire mise dans la file des ventes hors ligne.
  Future<VenteResult<VenteHorsLigne>> enregistrerHorsLigne({required String userName, required int expectedChanges}) => _run(() async {
        final hl = _hl, c = _client, ad = _ayantDroit, s = _summary;
        if (hl == null) return const VenteRefused('Vente en ligne : utilisez Prévente ou Encaisser.');
        if (_finished) return const VenteRefused('Vente déjà terminée.');
        if (hl.isEmpty) return const VenteRefused('Le panier est vide.');
        if (c == null || ad == null || s == null) return const VenteRefused('Client ou ayant droit manquant.');
        if (expectedChanges != _changes) return const VenteRefused('La vente a changé : vérifiez le net puis recommencez.');
        final file = HorsLigne.instance.ventes;
        final now = file.now;
        final v = VenteHorsLigne(
          id: file.nouvelId(),
          numero: hl.numero,
          type: TypeVenteHL.assurance,
          lignes: hl.lignes,
          client: _clientJson(c),
          ayantDroit: _ayantDroitJson(ad),
          tps: _tpsHL,
          fin: FinVenteHL.prevente,
          totalEstime: s.montant,
          netEstime: s.montantNet,
          venteId: hl.venteId,
          commenceeEnLigne: hl.venteId != null,
          reference: hl.venteId == null || _reference.isEmpty ? null : _reference,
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
        await _finish();
        return VenteOk(v);
      });

  static Map<String, dynamic> _clientJson(ClientAssurance c) => {
        'lgCLIENTID': c.lgCLIENTID,
        'fullName': c.fullName,
        'strFIRSTNAME': c.strFIRSTNAME,
        'strLASTNAME': c.strLASTNAME,
        'strNUMEROSECURITESOCIAL': c.strNUMEROSECURITESOCIAL,
      };

  static Map<String, dynamic> _ayantDroitJson(AyantDroit a) => {
        'lgAYANTSDROITSID': a.lgAYANTSDROITSID,
        'lgCLIENTID': a.lgCLIENTID,
        'fullName': a.fullName,
        'strFIRSTNAME': a.strFIRSTNAME,
        'strLASTNAME': a.strLASTNAME,
        'strNUMEROSECURITESOCIAL': a.strNUMEROSECURITESOCIAL,
      };

  /// Le client lui-même comme ayant droit (hors ligne, liste vide dans la copie locale).
  static AyantDroit _self(ClientAssurance c) => AyantDroit(
        lgAYANTSDROITSID: c.lgCLIENTID,
        lgCLIENTID: c.lgCLIENTID,
        fullName: c.fullName.isNotEmpty ? c.fullName : '${c.strFIRSTNAME} ${c.strLASTNAME}'.trim(),
        strFIRSTNAME: c.strFIRSTNAME,
        strLASTNAME: c.strLASTNAME,
        strNUMEROSECURITESOCIAL: c.strNUMEROSECURITESOCIAL,
        strSEXE: '',
      );

  /// Pourquoi la vente ne peut pas être terminée (null = possible).
  String? get finishBlockedReason {
    if (_client == null || _ayantDroit == null) return 'Client ou ayant droit manquant.';
    if (_activeTps.isEmpty) return 'Aucun tiers payant actif.';
    if ((_venteId == null && _hl == null) || _items.isEmpty) return 'Le panier est vide.';
    if (busy) return 'Calcul en cours, patientez…';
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

  // 4.14.0 — remise (lib/ventes/common/remise_vente.dart)
  @override
  Object get passerelleRemise => gateway;
  @override
  String? get venteIdRemise => _venteId;
  @override
  bool get remiseHorsLigne => _hl != null || serveurHorsLigne;
  @override
  bool get remiseTerminee => _finished;
  @override
  int get remiseEpoch => _epoch;
  @override
  int get remiseDuNet => hasCart && netUpToDate ? (_summary?.remise ?? 0) : 0;
  @override
  Future<T> remiseDansLaFile<T>(Future<T> Function() op) => _run(op);
  @override
  Future<void> apresRemise() async {
    _changed();
    await _reload();
    await _remember();
  }
  @override
  Future<VenteResult<Map<String, dynamic>>> relireVentePourRemise(String id) => gateway.fullSale(id);

  // ---------------------------------------------------------------------------
  // Vente
  // ---------------------------------------------------------------------------

  /// Nouvelle vente (une vente commencée reste sur le serveur, en prévente).
  /// 4.15.0 (demande 62) : prévente assurance déjà payée par mobile money (champ `paiementMobile` de ventestats/{id}) ;
  /// bandeau seulement : le serveur ne contrôle pas la clôture d'une vente assurance. null : serveur sans la demande 62.
  PreventePayee? _payee;
  PreventePayee? get preventePayee => _hl == null ? _payee : null;

  void reset() {
    _payee = null;
    _epoch++;
    _queue = SaleOpQueue();
    _hl = null;
    _step = AssuranceStep.clientSearch;
    _client = null;
    _ayantDroits = const [];
    _ayantDroit = null;
    _ayantDroitsError = null;
    _activeTps = [];
    _bons = {};
    _venteId = null;
    _reference = '';
    _items = const [];
    _summary = null;
    _cartError = null;
    _netError = null;
    _changes = 0;
    _netAt = -1;
    _finished = false;
    _couvertureMessage = null;
    _repartitions.clear();
    remiseEtat.vider();
    _notify();
  }

  void _changed() {
    _changes++;
    _notify();
  }

  List<VenteTp> get _tpPayload =>
      [for (final tp in _activeTps) (compteTp: tp.compteTp, numBon: VenteInput.cleanBon(_bons[tp.compteTp]), taux: tp.taux)];

  /// Relit le panier et recalcule le net (bouton « Réessayer »).
  Future<void> reload() => _run(_reload);

  Future<void> _reload() async {
    if (_hl != null) {
      // Hors ligne : net estimé sur l'appareil.
      _recalcLocal();
      _notify();
      return;
    }
    final id = _venteId;
    if (id == null) return;
    final at = _changes;
    final results = await Future.wait([gateway.saleDetails(id), gateway.netAssurance(venteId: id, tierspayants: _tpPayload)]);
    final details = results[0] as VenteResult<List<SaleItemDetail>>;
    final net = results[1] as VenteResult<AssuranceSaleSummary>;
    if (id != _venteId) return;
    if (details case VenteOk(:final value)) {
      _items = value;
      _cartError = null;
      final ref = value.where((i) => i.strREF.isNotEmpty).firstOrNull?.strREF;
      if (ref != null) _reference = ref;
      _voirReferences(value);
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

  /// Net recalculé automatiquement (décision n°4) après un changement des TP / taux / bons.
  Future<void> _autoNet() async {
    if (_venteId == null && _hl == null) return;
    await _run(_reload);
    await _remember();
  }

  Future<void> _remember() async {
    final id = _venteId;
    if (id == null || _finished || _hl != null) return;
    if (_items.isEmpty && _cartError == null) {
      await PendingSaleStore.clear(VenteMenu.assurance);
      return;
    }
    await PendingSaleStore.save(
      VenteMenu.assurance,
      PendingSale(
        venteId: id,
        reference: _reference,
        itemCount: _items.length,
        total: _summary?.montantNet ?? 0,
        savedAt: DateTime.now(),
        extra: {'client': _client?.fullName ?? ''},
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Étape 1 : client
  // ---------------------------------------------------------------------------

  /// Recherche client (≥ 2 caractères, comme avant). Une panne reste une panne (jamais « introuvable »).
  /// Le texte suit le réglage « Commence par » / « Contient ».
  Future<VenteResult<List<ClientAssurance>>> searchClients(String query) {
    final q = serverQuery(query, modeFor(query));
    if (q.isEmpty) return Future.value(const VenteOk([]));
    if (serveurHorsLigne) return _clientsLocaux(q);
    return gateway.searchClients(q, typeClientId: '1');
  }

  /// Hors ligne : clients de la copie locale (même texte que celui envoyé au serveur).
  static Future<VenteResult<List<ClientAssurance>>> _clientsLocaux(String q) async {
    try {
      final rows = await HorsLigne.instance.store.searchClients(q, typeClientId: '1', limit: 25);
      return VenteOk([for (final r in rows) ClientAssurance.fromJson(r)]);
    } catch (e) {
      return VenteFailed('Hors ligne : recherche locale des clients impossible ($e).');
    }
  }

  Future<VenteResult<List<TiersPayantAssurance>>> searchTiersPayants(String query) {
    final q = serverQuery(query, modeFor(query));
    if (q.isEmpty) return Future.value(const VenteOk([]));
    return gateway.searchTiersPayants(q, carnet: false);
  }

  /// Client choisi : tous ses TP actifs, bons vides, ayant droit = le client s'il figure dans la liste.
  Future<void> selectClient(ClientAssurance client) async {
    _client = client;
    _activeTps = [for (final tp in client.tiersPayants) ActiveTiersPayant(originalData: tp, taux: tp.taux)];
    _bons = {for (final tp in _activeTps) tp.compteTp: ''};
    _ayantDroits = client.ayantDroits;
    _ayantDroit = client.ayantDroits.where((ad) => ad.lgAYANTSDROITSID == client.lgCLIENTID).firstOrNull ??
        client.ayantDroits.firstOrNull;
    _ayantDroitsError = null;
    _step = AssuranceStep.bonAndAyantDroit;
    if (serveurHorsLigne && _ayantDroit == null) {
      // Hors ligne : le client lui-même (création d'ayant droit impossible).
      _ayantDroits = [..._ayantDroits, _self(client)];
      _ayantDroit = _ayantDroits.last;
    }
    _changed();
    if (_ayantDroits.isEmpty) await loadAyantDroits();
  }

  /// Création du client : Nom → strFIRSTNAME, Prénom(s) → strLASTNAME (sens de la fiche Prestige).
  Future<VenteResult<ClientAssurance>> createClient({
    required String nom,
    required String prenom,
    required String matricule,
    required TiersPayantAssurance tiersPayant,
    required int taux,
  }) async {
    if (serveurHorsLigne) return const VenteRefused(_horsLigneCreation);
    final n = VenteInput.cleanName(nom), p = VenteInput.cleanName(prenom), m = VenteInput.cleanName(matricule);
    if (n.isEmpty || m.isEmpty) return const VenteRefused('Nom et matricule obligatoires.');
    if (taux < 1 || taux > 100) return const VenteRefused('Taux invalide (1 à 100).');
    final r = await _run(() => gateway.createClientAssurance(
          firstName: n,
          lastName: p,
          numSecu: m,
          tiersPayantId: tiersPayant.lgTIERSPAYANTID,
          pourcentage: taux,
        ));
    if (r case VenteOk(:final value)) await selectClient(value);
    if (r.uncertain) {
      return VenteFailed('${r.message ?? ''} Le client a peut-être été créé : recherchez-le avant de recommencer.'.trim());
    }
    return r;
  }

  // ---------------------------------------------------------------------------
  // Étape 2 : ayant droit, tiers payants, bons
  // ---------------------------------------------------------------------------

  Future<void> loadAyantDroits() => _run(() async {
        final c = _client;
        if (c == null) return;
        if (serveurHorsLigne) {
          // Hors ligne : ayants droit de la copie locale (ou le client lui-même).
          if (_ayantDroits.isEmpty) _ayantDroits = [_self(c)];
          _ayantDroit ??= _ayantDroits.first;
          _ayantDroitsError = null;
          _notify();
          return;
        }
        final r = await gateway.ayantDroits(c.lgCLIENTID);
        if (_client != c) return;
        if (r case VenteOk(:final value)) {
          _ayantDroits = value;
          _ayantDroitsError = null;
          final current = _ayantDroit;
          if (current == null || !value.contains(current)) {
            _ayantDroit = value.where((ad) => ad.lgAYANTSDROITSID == c.lgCLIENTID).firstOrNull ?? value.firstOrNull;
          }
        } else {
          _ayantDroitsError = r.message ?? 'Ayants droit non chargés.';
        }
        _notify();
      });

  void selectAyantDroit(AyantDroit? ad) {
    if (ad == null || ad == _ayantDroit) return;
    _ayantDroit = ad;
    _notify();
  }

  /// Création d'un ayant droit : Nom → strFIRSTNAME, Prénom(s) → strLASTNAME (même sens que le client ;
  /// l'ancienne version inversait les deux, défaut n°12).
  Future<VenteResult<AyantDroit>> createAyantDroit({required String nom, required String prenom, required String matricule}) async {
    final c = _client;
    if (c == null) return const VenteRefused('Aucun client sélectionné.');
    if (serveurHorsLigne) return const VenteRefused(_horsLigneCreation);
    final n = VenteInput.cleanName(nom), p = VenteInput.cleanName(prenom), m = VenteInput.cleanName(matricule);
    if (n.isEmpty || m.isEmpty) return const VenteRefused('Nom et matricule obligatoires.');
    final r = await _run(() => gateway.createAyantDroit(clientId: c.lgCLIENTID, firstName: n, lastName: p, numSecu: m));
    if (r case VenteOk(:final value)) {
      await loadAyantDroits();
      _ayantDroit = _ayantDroits.where((ad) => ad.lgAYANTSDROITSID == value.lgAYANTSDROITSID).firstOrNull ?? value;
      if (!_ayantDroits.contains(_ayantDroit)) _ayantDroits = [..._ayantDroits, value];
      _notify();
    }
    if (r.uncertain) {
      await loadAyantDroits();
      return VenteFailed('${r.message ?? ''} L\'ayant droit a peut-être été créé : vérifiez la liste avant de recommencer.'.trim());
    }
    return r;
  }

  bool isActive(String compteTp) => _activeTps.any((t) => t.compteTp == compteTp);

  void toggleTiersPayant(ClientTiersPayant tp, bool active) {
    if (active) {
      if (isActive(tp.compteTp)) return;
      _activeTps.add(ActiveTiersPayant(originalData: tp, taux: tp.taux));
      _bons[tp.compteTp] = '';
    } else {
      if (_activeTps.length <= 1) return; // au moins un TP actif
      _activeTps.removeWhere((t) => t.compteTp == tp.compteTp);
      _bons.remove(tp.compteTp);
    }
    _changed();
    unawaited(_autoNet());
  }

  /// Taux de couverture pour cette vente (0 à 100).
  VenteResult<void> updateTaux(String compteTp, int taux) {
    if (taux < 0 || taux > 100) return const VenteRefused('Taux invalide (0 à 100).');
    final tp = _activeTps.where((t) => t.compteTp == compteTp).firstOrNull;
    if (tp == null || tp.taux == taux) return const VenteOk(null);
    tp.taux = taux;
    _changed();
    unawaited(_autoNet());
    return const VenteOk(null);
  }

  /// Bons saisis : obligatoires, nettoyés, sans doublon. Renvoie le message d'erreur (null si valides).
  String? checkBons(Map<String, String> bons) {
    if (_activeTps.isEmpty) return 'Veuillez activer au moins un tiers payant pour cette vente.';
    for (final tp in _activeTps) {
      if (VenteInput.cleanBon(bons[tp.compteTp]).isEmpty) return 'Le N° de bon pour ${tp.tpFullName} est requis.';
    }
    final used = {for (final tp in _activeTps) tp.compteTp: bons[tp.compteTp] ?? ''};
    if (VenteInput.hasDuplicateBons(used)) return 'Le même N° de bon est saisi pour deux tiers payants.';
    return null;
  }

  /// Fin de l'étape 2 : ayant droit obligatoire (défaut n°11), bons valides ; net recalculé si le panier existe.
  String? validateCouverture(Map<String, String> bons) {
    if (_client == null) return 'Aucun client sélectionné.';
    if (_ayantDroit == null) {
      return _ayantDroitsError != null
          ? 'Ayants droit non chargés : touchez « Réessayer ».'
          : 'Choisissez ou créez un ayant droit (patient) avant de continuer.';
    }
    final err = checkBons(bons);
    if (err != null) return err;
    var changed = false;
    for (final tp in _activeTps) {
      final b = VenteInput.cleanBon(bons[tp.compteTp]);
      if (_bons[tp.compteTp] != b) {
        _bons[tp.compteTp] = b;
        changed = true;
      }
    }
    _step = AssuranceStep.productSearch;
    _couvertureMessage = null;
    if (changed) _changes++;
    _notify();
    if (changed || (_venteId != null && !netUpToDate)) unawaited(_autoNet());
    return null;
  }

  void returnToCouverture() {
    _step = AssuranceStep.bonAndAyantDroit;
    _notify();
  }

  /// Ajoute un tiers payant à la fiche du client (serveur), comme avant.
  Future<VenteResult<ClientAssurance>> addTiersPayantToClient(TiersPayantAssurance tp, {required String matricule, required int taux}) async {
    final c = _client;
    if (c == null) return const VenteRefused('Aucun client sélectionné.');
    if (serveurHorsLigne) return const VenteRefused(_horsLigneCreation);
    if (c.tiersPayants.any((t) => t.lgTIERSPAYANTID == tp.lgTIERSPAYANTID)) {
      return VenteRefused('${tp.strNAME.isEmpty ? tp.strFULLNAME : tp.strNAME} est déjà associé à ce client.');
    }
    if (taux < 1 || taux > 100) return const VenteRefused('Taux invalide (1 à 100).');
    final m = VenteInput.cleanName(matricule);
    if (m.isEmpty) return const VenteRefused('Matricule obligatoire.');
    final payload = {
      "bIsAbsolute": false,
      "compteTp": "",
      "dbPLAFONDENCOURS": 0,
      "lgTIERSPAYANTID": tp.lgTIERSPAYANTID,
      "numSecurity": m,
      "order": c.tiersPayants.length + 1,
      "taux": taux,
      "tpFullName": tp.strFULLNAME,
    };
    final r = await _run(() => gateway.addTiersPayantToClient(client: c, newTiersPayantPayload: payload));
    if (r case VenteOk(:final value)) {
      _applyUpdatedClient(value, keepActive: {for (final t in _activeTps) t.originalData.lgTIERSPAYANTID}, activate: tp.lgTIERSPAYANTID);
    }
    if (r.uncertain) {
      return VenteFailed('${r.message ?? ''} Le tiers payant a peut-être été ajouté : resélectionnez le client pour vérifier.'.trim());
    }
    return r;
  }

  /// « Changer l'assurance » (décision n°5 : fonctionnement actuel conservé) : met à jour la fiche client
  /// sur le serveur — le nouveau TP passe en 1er, les anciens suivent.
  Future<VenteResult<ClientAssurance>> replaceTiersPayant(ActiveTiersPayant activeTp, TiersPayantAssurance newTp, int taux) async {
    final c = _client;
    if (c == null) return const VenteRefused('Aucun client sélectionné.');
    if (serveurHorsLigne) return const VenteRefused(_horsLigneCreation);
    if (taux < 0 || taux > 100) return const VenteRefused('Taux invalide (0 à 100).');
    final payload = <Map<String, dynamic>>[
      {
        "bIsAbsolute": false,
        "compteTp": "",
        "dbPLAFONDENCOURS": 0,
        "lgTIERSPAYANTID": newTp.lgTIERSPAYANTID,
        "numSecurity": activeTp.numSecurity,
        "order": 1,
        "taux": taux,
        "tpFullName": newTp.strFULLNAME,
      },
    ];
    var order = 2;
    for (final tp in c.tiersPayants) {
      payload.add({
        "bIsAbsolute": false,
        "compteTp": tp.compteTp,
        "dbPLAFONDENCOURS": 0,
        "lgTIERSPAYANTID": tp.lgTIERSPAYANTID,
        "numSecurity": tp.numSecurity,
        "order": order++,
        "taux": tp.taux,
        "tpFullName": tp.tpFullName,
      });
    }
    final r = await _run(() => gateway.updateClientAssurance(client: c, tiersPayantsPayload: payload));
    if (r case VenteOk(:final value)) {
      final keep = {for (final t in _activeTps) if (t.compteTp != activeTp.compteTp) t.originalData.lgTIERSPAYANTID};
      _applyUpdatedClient(value, keepActive: keep, activateFirst: newTp.lgTIERSPAYANTID);
    }
    if (r.uncertain) {
      return VenteFailed('${r.message ?? ''} La fiche client a peut-être été modifiée : resélectionnez le client pour vérifier.'.trim());
    }
    return r;
  }

  /// Fiche client mise à jour : TP actifs conservés (bons déjà saisis gardés), net recalculé.
  void _applyUpdatedClient(ClientAssurance updated, {required Set<String> keepActive, String? activate, String? activateFirst}) {
    final oldBons = {for (final t in _activeTps) t.originalData.lgTIERSPAYANTID: _bons[t.compteTp] ?? ''};
    final oldTaux = {for (final t in _activeTps) t.originalData.lgTIERSPAYANTID: t.taux};
    _client = ClientAssurance(
      lgCLIENTID: updated.lgCLIENTID,
      fullName: updated.fullName,
      strFIRSTNAME: updated.strFIRSTNAME,
      strLASTNAME: updated.strLASTNAME,
      strNUMEROSECURITESOCIAL: updated.strNUMEROSECURITESOCIAL,
      tiersPayants: updated.tiersPayants,
      ayantDroits: updated.ayantDroits.isNotEmpty ? updated.ayantDroits : _ayantDroits,
    );
    _activeTps = [];
    _bons = {};
    for (final tp in updated.tiersPayants) {
      final id = tp.lgTIERSPAYANTID;
      final isNewFirst = activateFirst != null && tp.order == 1 && id == activateFirst;
      if (isNewFirst || id == activate || keepActive.contains(id)) {
        final keep = keepActive.contains(id) && !isNewFirst;
        _activeTps.add(ActiveTiersPayant(originalData: tp, taux: keep ? (oldTaux[id] ?? tp.taux) : tp.taux));
        _bons[tp.compteTp] = keep ? (oldBons[id] ?? '') : '';
      }
    }
    _changed();
    unawaited(_autoNet());
  }

  // ---------------------------------------------------------------------------
  // Étape 3 : panier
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

  Future<VenteResult<List<ProductSearchResult>>> searchProducts(String query) async {
    final r = await gateway.searchProducts(query);
    if (r is! VenteOk<List<ProductSearchResult>>) return r;
    var hideRv = true;
    try {
      hideRv = (await SharedPreferences.getInstance()).getBool('hide_rv_products') ?? true;
    } catch (_) {}
    if (!hideRv) return r;
    return VenteOk(r.value.where((p) => !p.strNAME.toUpperCase().startsWith('RV ')).toList());
  }

  int _qtyOf(String produitId) => _items.where((i) => i.lgFAMILLEID == produitId).fold(0, (s, i) => s + i.intQUANTITY);

  /// Ajoute [qty] unités. Le 1ᵉʳ ajout crée la vente ; les ajouts suivants attendent son identifiant.
  Future<VenteResult<void>> addProduct(ProductSearchResult p, int qty) => _run(() async {
        if (_finished) return const VenteRefused('Vente déjà terminée : commencez une nouvelle vente.');
        final c = _client, ad = _ayantDroit;
        if (c == null || ad == null) return const VenteRefused('Aucun client ou ayant droit sélectionné.');
        if (_activeTps.isEmpty) return const VenteRefused('Aucun tiers payant actif.');
        if (qty < 1 || qty > VenteInput.maxQuantity) return const VenteRefused('Quantité invalide (1 à 9 999).');
        // Hors ligne : panier local (une vente commencée en ligne passe par « Terminer hors ligne »).
        if (_hl != null || (_venteId == null && serveurHorsLigne)) return _addLocal(p, qty);
        if (peutTerminerHorsLigne) {
          return const VenteRefused('Serveur hors ligne : cette vente a été commencée en ligne. '
              'Touchez « Terminer hors ligne » pour continuer, ou attendez le retour du serveur.');
        }
        final id = _venteId;
        final epoch = _epoch;
        final before = _qtyOf(p.lgFAMILLEID);
        final r = await gateway.addItemAssurance(
          produitId: p.lgFAMILLEID,
          qte: qty,
          itemPu: p.intPRICE,
          clientId: c.lgCLIENTID,
          ayantDroitId: ad.lgAYANTSDROITSID,
          natureVenteId: natureVenteId,
          typeVenteId: typeVenteId,
          userVendeurId: userId,
          tierspayants: _tpPayload,
          venteId: id,
        );
        if (epoch != _epoch) return const VenteRefused('Vente abandonnée : produit non ajouté au nouveau panier.');
        if (r case VenteOk(:final value)) {
          _venteId = value;
          _changed();
          await _reload();
          await _remember();
          return const VenteOk(null);
        }
        if (r.uncertain && id != null) {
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
                  'vérifiez l\'historique du client avant de recommencer.'
              .trim());
        }
        return r.map((_) {});
      });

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
  // 5.20.0 — prix et taux de référence (transmission du 22/12/2026, lib/ventes/assurance/prix_reference.dart)
  // ---------------------------------------------------------------------------
  //
  // Rien ne s'affiche et aucun appel n'est fait tant qu'aucune ligne ne porte `referencesTp` (le serveur ne l'envoie
  // qu'avec KEY_PRIX_REF_CAISSE = 1 en vente assurance) : les réglages sont alors lus UNE fois pour cet écran (aucun
  // cache durable), lecture impossible = fonction inactive. Aucune copie locale des références : elles viennent
  // toujours des lignes relues. Aucune part calculée ici : le net affiché est celui rendu par le serveur.

  ReglagesPrixReference _reglagesRef = ReglagesPrixReference.inactifs;
  Future<void>? _lectureReglagesRef;

  /// 403 / 404 reçu sur une écriture : la fonction disparaît pour cet écran, sans message (§ 6.1).
  bool _refAbsente = false;

  PrixReferenceGateway? get _refGw => gateway is PrixReferenceGateway ? gateway as PrixReferenceGateway : null;

  ReglagesPrixReference get reglagesPrixReference => _reglagesRef;

  /// Fonction active pour cet écran (réglage lu à 1, serveur qui a les routes).
  bool get prixReferenceActif => !_refAbsente && _reglagesRef.caisse && _refGw != null;

  /// Lecture des réglages en cours (tests) : attendre sa fin.
  Future<void> reglagesPrixReferenceLus() => _lectureReglagesRef ?? Future.value();

  void _voirReferences(List<SaleItemDetail> lignes) {
    if (_lectureReglagesRef != null || _refGw == null) return;
    if (!lignes.any((l) => l.referencesTp != null)) return;
    final gw = _refGw!;
    _lectureReglagesRef = () async {
      final r = await Future.wait([
        gw.parametreActif(ClesPrixReference.caisse),
        gw.parametreActif(ClesPrixReference.priseEnChargeTotale),
        gw.parametreActif(ClesPrixReference.baseParTp),
      ]);
      _reglagesRef = ReglagesPrixReference(caisse: r[0], priseEnChargeTotale: r[1], baseParTp: r[2]);
      _notify();
    }();
  }

  /// Références affichables d'une ligne (vide : fonction inactive, ligne au comptant, serveur sans le champ).
  List<ReferenceTp> referencesDe(SaleItemDetail item) =>
      prixReferenceActif && !item.comptant && _hl == null ? (item.referencesTp ?? const []) : const [];

  /// Petite ligne sous le produit (§ 5.1) ; null : rien de plus sur la ligne.
  String? resumePriseEnCharge(SaleItemDetail item) => resumeReferences(referencesDe(item));

  /// L'action « Prise en charge » est proposée pour cette ligne (§ 4.1, 4.6).
  bool priseEnChargeProposee(SaleItemDetail item) => _venteId != null && !_finished && referencesDe(item).isNotEmpty;

  /// Raison pour laquelle l'action est désactivée (§ 6.3) ; null = disponible.
  String? get priseEnChargeIndisponible => serveurHorsLigne ? 'Connexion nécessaire' : null;

  /// Ligne relue du panier (null : plus dans le panier).
  SaleItemDetail? ligne(String detailId) => _items.where((i) => i.lgPREENREGISTREMENTDETAILID == detailId).firstOrNull;

  // 5.21.0 — répartition entre assurances rendue par le PUT de saisie (`parts`). EN MÉMOIRE seulement, le temps de
  // l'écran (jamais écrite sur l'appareil, jamais journalisée) ; montrée tant que rien n'a bougé sur la vente depuis
  // la réponse (même vente, même compteur de modifications, mêmes références relues sur la ligne). Après toute autre
  // modification, elle disparaît : le téléphone ne la recalcule jamais.
  final Map<String, ({String venteId, int changes, List<ReferenceTp> refs, List<PartLigneTp> parts})> _repartitions = {};

  static bool _memesReferences(List<ReferenceTp>? a, List<ReferenceTp>? b) {
    if (a == null || b == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      final x = a[i], y = b[i];
      if (x.tpId != y.tpId || x.valeur != y.valeur || x.taux != y.taux || x.defaut != y.defaut || x.premier != y.premier) return false;
    }
    return true;
  }

  /// Répartition rendue par le serveur pour cette ligne, dans l'ordre des assurances ; vide : rien à montrer
  /// (serveur sans `parts`, `parts` vide, vente modifiée depuis, fonction inactive) → affichage de la 5.20.0.
  List<LigneRepartition> repartitionDe(SaleItemDetail item) {
    final r = _repartitions[item.lgPREENREGISTREMENTDETAILID];
    if (r == null || r.venteId != _venteId || r.changes != _changes) return const [];
    final refs = referencesDe(item);
    if (refs.isEmpty || !_memesReferences(r.refs, item.referencesTp)) return const [];
    return repartitionAffichee(r.parts, refs);
  }

  /// § 7 : parts si [ref] passait en premier (POST …/parts, lecture seule, jamais une écriture) ; null sans la route,
  /// en cas d'échec, de 403, hors ligne, de refus (5.28.0 : voir [apercuPremier]).
  Future<({List<PartLigneTp> avant, List<PartLigneTp> parts})?> partsSiPremier(String detailId, ReferenceTp ref, int valeur) async =>
      (await apercuPremier(detailId, ref, valeur))?.repartition;

  /// 5.28.0 — aperçu « passe en premier » (POST …/parts, lecture seule) : répartition, ou refus du serveur (400) à
  /// afficher tel quel ; null sans la route, en cas d'échec, de 403, hors ligne. Aucun appel quand une AUTRE assurance
  /// passe déjà en premier sur la ligne relue (réponse du serveur du 25/12/2026, point 1 : …/premier refusera).
  Future<ApercuPremier?> apercuPremier(String detailId, ReferenceTp ref, int valeur) async {
    final gw = _refGw, id = _venteId;
    if (gw == null || id == null || _finished || !prixReferenceActif || serveurHorsLigne) return null;
    if ((ligne(detailId)?.referencesTp ?? const <ReferenceTp>[]).any((r) => r.premier && r.tpId != ref.tpId)) return null;
    return _lireApercu(gw, id, detailId, ref.tpId, valeur);
  }

  /// 5.28.0 — aperçu de la question « passe en premier » d'un [plan] : aucun appel si une référence du plan doit
  /// d'abord être enregistrée (point 2 : l'aperçu serait faux) ni si une autre assurance passe déjà en premier.
  Future<ApercuPremier?> apercuDuPlan(String detailId, PlanReference plan) async {
    final choisie = plan.aConfirmer;
    if (choisie == null || plan.referenceAEnregistrer) return null;
    final e = plan.etapes.where((x) => x.premier && x.ref.tpId == choisie.tpId).firstOrNull;
    return e == null ? null : apercuPremier(detailId, choisie, e.valeur);
  }

  Future<ApercuPremier?> _lireApercu(PrixReferenceGateway gw, String id, String detailId, String tpId, int valeur) async {
    if (gw is ApercuPremierGateway) {
      return (gw as ApercuPremierGateway).apercuPremier(venteId: id, detailId: detailId, tiersPayantId: tpId, valeur: valeur, tierspayants: _tpPayload);
    }
    final p = await gw.partsSiPremier(venteId: id, detailId: detailId, tiersPayantId: tpId, valeur: valeur, tierspayants: _tpPayload);
    return p == null ? null : ApercuPremier.repartition(p);
  }

  /// 5.28.0 (point 5) : saisie enregistrée, net absent de la réponse (ni `net` ni `msgNet`) alors que `tierspayants` a
  /// été envoyé, et net relu par le chemin habituel en échec. L'encaissement reste bloqué (« Réessayer »).
  static const netNonRecu = 'Prise en charge enregistrée, mais le net à payer n\'a pas été recalculé. '
      'Encaissement impossible tant qu\'il n\'est pas à jour : touchez « Réessayer ».';

  /// La relecture montre-t-elle l'étape [e] appliquée ? (réponse perdue, § 6.4)
  bool _etapeAppliquee(String detailId, EtapeReference e) {
    final r = ligne(detailId)?.referencesTp?.where((x) => x.tpId == e.ref.tpId).firstOrNull;
    if (r == null) return false;
    if (e.premier) return r.premier;
    return !r.defaut && r.valeur == e.valeur && (r.taux == e.taux || r.premier);
  }

  /// Envoie les [etapes] du panneau, l'une après l'autre (jamais en même temps) ; au premier refus, arrêt avec le
  /// `msg` du serveur. Après une écriture, le net d'avant ne peut plus servir : « Terminer » reste bloqué jusqu'au net
  /// rendu par le serveur (réponse) ou relu par le chemin habituel (`msgNet`, net absent, réponse perdue).
  Future<ResultatPriseEnCharge> enregistrerPriseEnCharge(String detailId, List<EtapeReference> etapes, {bool avecNom = false}) => _run(() async {
        final gw = _refGw, id = _venteId;
        if (gw == null || !prixReferenceActif) return const ResultatPriseEnCharge(succes: false, fermer: true);
        if (id == null || _finished) return const ResultatPriseEnCharge(succes: false, message: 'Aucune vente en cours.');
        if (_hl != null || serveurHorsLigne) return const ResultatPriseEnCharge(succes: false, message: 'Connexion nécessaire.');
        if (ligne(detailId) == null) return const ResultatPriseEnCharge(succes: false, message: 'Cette ligne n\'est plus dans le panier.', fermer: true);
        if (etapes.isEmpty) return const ResultatPriseEnCharge(succes: true);
        final epoch = _epoch;
        AssuranceSaleSummary? net;
        String? msgNet;
        var ecrit = false, relu = false;
        String? arret;
        var fermer = false;
        final avertissements = <String>[];
        // 5.21.0 : `parts` de la dernière saisie réussie ; oublié après une réponse perdue.
        // 5.28.0 (point 3) : après un « premier » réussi, `parts` de sa réponse s'il y est (correction 3 proposée) ;
        // sinon un POST …/parts (même corps, lecture seule) après la relecture, et son `avant` est affiché.
        List<PartLigneTp>? partsLigne;
        EtapeReference? premierARelire;
        // 5.28.0 (point 5) : 200 sans `net` ni `msgNet` alors que `tierspayants` a été envoyé = net en échec.
        var netAbsent = false;
        for (final e in etapes) {
          final r = e.premier
              ? await gw.passerEnPremier(venteId: id, detailId: detailId, tiersPayantId: e.ref.tpId, valeur: e.valeur, taux: e.taux, tierspayants: _tpPayload)
              : await gw.enregistrerReference(venteId: id, detailId: detailId, tiersPayantId: e.ref.tpId, valeur: e.valeur, taux: e.taux, tierspayants: _tpPayload);
          if (epoch != _epoch || id != _venteId) return const ResultatPriseEnCharge(succes: false, message: 'La vente a changé.', fermer: true);
          if (r case VenteOk(:final value)) {
            ecrit = true;
            relu = false;
            _changes++;
            net = value.net;
            msgNet = value.msgNet;
            netAbsent = value.net == null && value.msgNet == null && _tpPayload.isNotEmpty;
            if (!e.premier) {
              final a = avertissementParts(value.parts, e.ref, e.taux, avecNom: avecNom);
              if (a != null) avertissements.add(a);
            }
            partsLigne = value.parts;
            premierARelire = e.premier && value.parts == null ? e : null;
            continue;
          }
          if (RefusPrixReference.fonctionAbsente(r)) {
            // Fonction coupée entre-temps ou serveur sans la route : plus rien n'est affiché, sans message.
            _refAbsente = true;
            fermer = true;
            break;
          }
          if (r.uncertain) {
            // Pas de réponse : ne pas supposer l'échec. Relecture, comparaison, puis l'utilisateur peut recommencer.
            ecrit = true;
            _changes++;
            partsLigne = null;
            premierARelire = null;
            netAbsent = false;
            await _reload();
            relu = true;
            net = null;
            if (_cartError == null && _etapeAppliquee(detailId, e)) continue;
            arret = _cartError != null
                ? 'Pas de réponse du serveur : vérification impossible. Relisez la vente puis recommencez si besoin '
                    '(renvoyer la même saisie est sans danger).'
                : 'Pas de réponse du serveur : la saisie n\'apparaît pas sur la vente. Vous pouvez recommencer.';
            break;
          }
          arret = r.message ?? 'Le serveur a refusé la saisie.';
          break;
        }
        if (ecrit && !relu) {
          final n = net;
          if (n != null && msgNet == null) {
            // Net rendu par le serveur, affiché tel quel ; lignes relues (références à jour), sans second calcul.
            _summary = n;
            _netError = null;
            _netAt = _changes;
            final details = await gateway.saleDetails(id);
            if (id == _venteId) {
              if (details case VenteOk(:final value)) {
                _items = value;
                _cartError = null;
              } else {
                _cartError = details.message ?? 'Panier non relu.';
              }
            }
          } else {
            await _reload();
            // 5.28.0 (point 5) : net relu en échec lui aussi → message ; « Terminer » reste bloqué (net non à jour).
            if (netAbsent && id == _venteId && !netUpToDate) avertissements.insert(0, netNonRecu);
          }
        }
        if (ecrit) await _remember();
        final relire = premierARelire;
        if (ecrit && relire != null && id == _venteId && !_refAbsente) {
          // 5.28.0 (point 3) : répartition enregistrée = `avant` de POST …/parts (lecture seule), lu une fois ; échec,
          // refus, 403, 404 : rien d'affiché, jamais de calcul local.
          final changes = _changes;
          final a = await _lireApercu(gw, id, detailId, relire.ref.tpId, relire.valeur);
          if (epoch != _epoch || id != _venteId) return const ResultatPriseEnCharge(succes: false, message: 'La vente a changé.', fermer: true);
          if (changes == _changes) partsLigne = a?.repartition?.avant;
        }
        if (ecrit) {
          final p = partsLigne;
          if (p != null && p.isNotEmpty && id == _venteId && !_refAbsente) {
            _repartitions[detailId] = (venteId: id, changes: _changes, refs: ligne(detailId)?.referencesTp ?? const [], parts: p);
          } else {
            _repartitions.remove(detailId);
          }
        }
        _notify();
        if (arret != null) return ResultatPriseEnCharge(succes: false, message: arret);
        if (fermer) return const ResultatPriseEnCharge(succes: false, fermer: true);
        final messages = [if (msgNet != null) msgNet, ...avertissements];
        return ResultatPriseEnCharge(succes: true, message: messages.isEmpty ? null : messages.join('\n'), avertissement: messages.isNotEmpty);
      });

  // ---------------------------------------------------------------------------
  // Fin de vente
  // ---------------------------------------------------------------------------

  Future<String?> _statut(String id) async {
    final r = await gateway.fullSale(id);
    return r is VenteOk<Map<String, dynamic>> ? VenteController.statutOf(r.value) : null;
  }

  /// Vente déjà clôturée sur le serveur ; null si inconnu.
  Future<bool?> isClosedOnServer(String id) async {
    final s = await _statut(id);
    return s == null ? null : s == 'is_Closed';
  }

  /// « Prévente » : la vente passe dans la liste des préventes à encaisser.
  Future<VenteResult<void>> terminerPrevente({required int expectedChanges}) => _run(() async {
        if (_hl != null) return const VenteRefused(_venteLocale);
        final id = _venteId;
        if (id == null || _items.isEmpty) return const VenteRefused('Le panier est vide.');
        if (_finished) return const VenteOk(null);
        if (expectedChanges != _changes) return const VenteRefused('La vente a changé : vérifiez le net puis recommencez.');
        if (_cartError != null || !netUpToDate) return const VenteRefused('Net à payer non à jour : touchez « Réessayer ».');
        final r = await gateway.terminerPrevente(id);
        if (r.isOk) return _finish();
        if (r.uncertain) {
          final s = await _statut(id);
          if (s == 'is_Process' || s == 'is_Closed') return _finish();
          return VenteFailed('${r.message ?? ''} Enregistrement non confirmé : vérifiez l\'historique du client puis réessayez.'.trim());
        }
        return r;
      });

  /// Validation (clôture) avec le net calculé après la dernière modification. [method] null = part client 0
  /// (même règle qu'avant : ESPECES).
  Future<VenteResult<AssuranceClotureOk>> cloturer({
    PaymentMethod? method,
    required int expectedChanges,
    int? montantRecu,
    int? montantRemis,
  }) =>
      _cloturer(
        expectedChanges: expectedChanges,
        close: (id, c, ad, s) => gateway.cloturerAssurance(
          venteId: id,
          clientId: c.lgCLIENTID,
          ayantDroitId: ad.lgAYANTSDROITSID,
          natureVenteId: natureVenteId,
          typeVenteId: typeVenteId,
          userVendeurId: userId,
          summary: s,
          typeReglementId: (method ?? PaymentMethod(id: '1', name: 'ESPECES')).id,
          tierspayants: _tpPayload,
          montantRecu: montantRecu,
          montantRemis: montantRemis,
        ),
      );

  /// Part client en plusieurs modes (2 maximum) : une seule clôture avec la liste des règlements ;
  /// la somme doit être exactement la part client.
  Future<VenteResult<AssuranceClotureOk>> cloturerReglements({
    required List<ReglementLigne> lignes,
    required int expectedChanges,
    required int montantRecu,
    required int montantRemis,
  }) {
    final reglements = reglementsDe(lignes);
    final net = _summary?.montantNet;
    final invalid = net == null ? null : reglementsInvalides(reglements, net);
    if (invalid != null) return Future.value(VenteRefused(invalid));
    return _cloturer(
      expectedChanges: expectedChanges,
      close: (id, c, ad, s) => gateway.cloturerAssuranceReglements(
        venteId: id,
        clientId: c.lgCLIENTID,
        ayantDroitId: ad.lgAYANTSDROITSID,
        natureVenteId: natureVenteId,
        typeVenteId: typeVenteId,
        userVendeurId: userId,
        summary: s,
        reglements: reglements,
        tierspayants: _tpPayload,
        montantRecu: montantRecu,
        montantRemis: montantRemis,
      ),
    );
  }

  /// Clôture (un ou plusieurs modes) ; réponse perdue → relecture de la vente.
  Future<VenteResult<AssuranceClotureOk>> _cloturer({
    required int expectedChanges,
    required Future<VenteResult<Map<String, dynamic>>> Function(String id, ClientAssurance c, AyantDroit ad, AssuranceSaleSummary s) close,
  }) =>
      _run(() async {
        if (_hl != null) return const VenteRefused(_venteLocale);
        // 4.5.1 : compte sans droit de terminer une vente (le serveur refuserait aussi, 403 interdit).
        if (!DroitsVente.instance.terminerVente) return const VenteRefused(DroitsVente.messageReserve, code: VenteRefused.codeInterdit);
        final id = _venteId, c = _client, ad = _ayantDroit, s = _summary;
        if (id == null || _items.isEmpty) return const VenteRefused('Le panier est vide.');
        if (_finished) return const VenteOk((dejaCloturee: true));
        if (c == null || ad == null) return const VenteRefused('Données de vente incomplètes.');
        if (expectedChanges != _changes) return const VenteRefused('La vente a changé : vérifiez le net puis validez à nouveau.');
        if (s == null || _cartError != null || !netUpToDate) return const VenteRefused('Net à payer non à jour : touchez « Réessayer » puis validez.');
        final r = await close(id, c, ad, s);
        if (r.isOk) {
          await _finish();
          return const VenteOk((dejaCloturee: false));
        }
        if (r is VenteRefused<Map<String, dynamic>> && r.dejaCloturee) {
          await _finish();
          return const VenteOk((dejaCloturee: true));
        }
        if (r is VenteRefused<Map<String, dynamic>> && r.message.contains('est déjà utilisé')) {
          // Bon déjà utilisé : retour à l'étape des bons, comme avant.
          _step = AssuranceStep.bonAndAyantDroit;
          _couvertureMessage = r.message;
          _netError = null;
          _changed();
          return r.map((_) => (dejaCloturee: false));
        }
        if (r.uncertain) {
          if (await _statut(id) == 'is_Closed') {
            await _finish();
            return const VenteOk((dejaCloturee: false));
          }
          return VenteFailed('${r.message ?? ''} Validation non confirmée : vérifiez la vente. '
                  'Valider à nouveau est sans risque (le serveur refuse une double clôture).'
              .trim());
        }
        return r.map((_) => (dejaCloturee: false));
      });

  Future<VenteResult<void>> _finish() async {
    _finished = true;
    await PendingSaleStore.clear(VenteMenu.assurance);
    _notify();
    return const VenteOk(null);
  }

  // ---------------------------------------------------------------------------
  // Modes de paiement
  // ---------------------------------------------------------------------------

  Future<VenteResult<List<PaymentMethod>>> paymentMethods() => gateway.paymentMethods();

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

  // ---------------------------------------------------------------------------
  // Historique : reprise d'une prévente (décision n°7) et réimpression
  // ---------------------------------------------------------------------------

  /// Historique des ventes assurance (50 dernières, type '2').
  Future<VenteResult<List<PreventeListItem>>> history() => gateway.ventesByType(typeVenteId);

  /// Recharge une prévente : client, ayant droit, TP/bons, panier, net. Renvoie ce qui manque.
  Future<VenteResult<AssuranceResume>> resumeSale(String venteId) async {
    final full = await gateway.fullSale(venteId);
    if (full is! VenteOk<Map<String, dynamic>>) return full.map((_) => (missing: const <String>[]));
    final data = full.value;
    if (VenteController.statutOf(data) == 'is_Closed') {
      return const VenteRefused('Cette vente est déjà clôturée : elle ne peut pas être reprise (réimpression seulement).');
    }
    final parsed = AssuranceSaleData.parse(data, venteId: venteId);
    final client = parsed.client;
    if (client == null) return const VenteRefused('Client introuvable dans cette vente : reprise impossible.');

    reset();
    final missing = <String>[];
    lireRemiseDe(data);
    _payee = PreventePayee.depuisVente(data);
    _client = client;
    _venteId = venteId;
    _reference = parsed.reference;
    _ayantDroits = client.ayantDroits;
    // TP de la vente (compte, bon, taux) rapprochés de la fiche client.
    for (final tp in parsed.tiersPayants) {
      final info = client.tiersPayants.where((c) => c.compteTp == tp.compteTp).firstOrNull ??
          ClientTiersPayant(lgTIERSPAYANTID: '', tpFullName: tp.compteTp, taux: tp.taux, numSecurity: '', compteTp: tp.compteTp, order: 0, principal: false);
      _activeTps.add(ActiveTiersPayant(originalData: info, taux: tp.taux));
      _bons[tp.compteTp] = VenteInput.cleanBon(tp.numBon);
    }
    if (_activeTps.isEmpty) missing.add('tiers payants et bons');
    if (_activeTps.any((t) => (_bons[t.compteTp] ?? '').isEmpty)) missing.add('n° de bon');
    _changes = 1;
    _repartitions.clear();
    _step = AssuranceStep.bonAndAyantDroit;
    _notify();
    await _run(_reload);
    if (_ayantDroits.isEmpty) await loadAyantDroits();
    // Ayant droit de la vente (jamais remplacé en silence par un autre).
    var ad = parsed.ayantDroit;
    final wantedId = parsed.ayantDroitId;
    if (ad == null && wantedId != null) ad = _ayantDroits.where((a) => a.lgAYANTSDROITSID == wantedId).firstOrNull;
    if (ad != null && !_ayantDroits.contains(ad)) _ayantDroits = [..._ayantDroits, ad];
    _ayantDroit = ad;
    if (ad == null) missing.insert(0, 'ayant droit');
    _step = missing.isEmpty ? AssuranceStep.productSearch : AssuranceStep.bonAndAyantDroit;
    await _remember();
    _notify();
    return VenteOk((missing: missing));
  }

  /// Données complètes d'une vente pour la réimpression (vraie référence, panier).
  Future<VenteResult<({AssuranceSaleData data, List<SaleItemDetail> items})>> loadForPrint(PreventeListItem item) async {
    final full = await gateway.fullSale(item.lgPREENREGISTREMENTID);
    if (full is! VenteOk<Map<String, dynamic>>) return full.map((_) => throw StateError('inutilisé'));
    final data = AssuranceSaleData.parse(full.value, venteId: item.lgPREENREGISTREMENTID, fallbackRef: item.strREF);
    final details = await gateway.saleDetails(item.lgPREENREGISTREMENTID);
    // Panier illisible : impression possible quand même (ticket de prévente sans articles), référence du serveur.
    final items = details.valueOrNull ?? const <SaleItemDetail>[];
    return VenteOk((data: data, items: items));
  }
}

/// Lecture de /ventestats/{id} pour une vente assurance (formats souples : nombres en texte acceptés).
class AssuranceSaleData {
  final ClientAssurance? client;
  final AyantDroit? ayantDroit;
  final String? ayantDroitId;
  final List<TiersPayantSummary> tiersPayants;
  final String reference;
  final String venteId;
  final int total;

  const AssuranceSaleData({
    required this.client,
    required this.ayantDroit,
    required this.ayantDroitId,
    required this.tiersPayants,
    required this.reference,
    required this.venteId,
    required this.total,
  });

  static int _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}'.trim()) ?? 0;
  static String _str(Object? v) => v == null ? '' : '$v';
  static bool _bool(Object? v) => v == true || '$v'.toLowerCase() == 'true';

  static AssuranceSaleData parse(Map<String, dynamic> data, {required String venteId, String fallbackRef = ''}) {
    ClientAssurance? client;
    final c = data['client'];
    if (c is Map && _str(c['lgCLIENTID']).isNotEmpty) {
      final tps = <ClientTiersPayant>[
        if (c['tiersPayants'] is List)
          for (final tp in c['tiersPayants'] as List)
            if (tp is Map)
              ClientTiersPayant(
                lgTIERSPAYANTID: _str(tp['lgTIERSPAYANTID']),
                tpFullName: _str(tp['tpFullName']),
                taux: _int(tp['taux']),
                numSecurity: _str(tp['numSecurity'] ?? tp['strNUMEROSECURITESOCIAL']),
                compteTp: _str(tp['compteTp']),
                order: _int(tp['order']),
                principal: _bool(tp['principal']),
              ),
      ];
      final ads = <AyantDroit>[
        if (c['ayantDroits'] is List)
          for (final a in c['ayantDroits'] as List)
            if (a is Map) _ad(Map<String, dynamic>.from(a)),
      ];
      final first = _str(c['strFIRSTNAME']), last = _str(c['strLASTNAME']);
      client = ClientAssurance(
        lgCLIENTID: _str(c['lgCLIENTID']),
        fullName: _str(c['fullName']).isNotEmpty ? _str(c['fullName']) : '$first $last'.trim(),
        strFIRSTNAME: first,
        strLASTNAME: last,
        strNUMEROSECURITESOCIAL: _str(c['strNUMEROSECURITESOCIAL']),
        tiersPayants: tps,
        ayantDroits: ads,
      );
    }
    final a = data['ayantDroit'];
    final ad = a is Map && _str(a['lgAYANTSDROITSID']).isNotEmpty ? _ad(Map<String, dynamic>.from(a)) : null;
    final adId = ad?.lgAYANTSDROITSID ?? (_str(data['ayantDroitId']).isNotEmpty ? _str(data['ayantDroitId']) : null);
    final tps = <TiersPayantSummary>[
      if (data['tierspayants'] is List)
        for (final tp in data['tierspayants'] as List)
          if (tp is Map && _str(tp['compteTp']).isNotEmpty)
            TiersPayantSummary(numBon: _str(tp['numBon']), taux: _int(tp['taux']), compteTp: _str(tp['compteTp']), tpnet: _int(tp['tpnet'])),
    ];
    final ref = _str(data['strREF']);
    return AssuranceSaleData(
      client: client,
      ayantDroit: ad,
      ayantDroitId: adId,
      tiersPayants: tps,
      reference: ref.isNotEmpty ? ref : fallbackRef,
      venteId: _str(data['lgPREENREGISTREMENTID']).isNotEmpty ? _str(data['lgPREENREGISTREMENTID']) : venteId,
      total: _int(data['intPRICE']),
    );
  }

  static AyantDroit _ad(Map<String, dynamic> a) {
    final first = _str(a['strFIRSTNAME']), last = _str(a['strLASTNAME']);
    return AyantDroit(
      lgAYANTSDROITSID: _str(a['lgAYANTSDROITSID']),
      lgCLIENTID: _str(a['lgCLIENTID']),
      fullName: _str(a['fullName']).isNotEmpty ? _str(a['fullName']) : '$first $last'.trim(),
      strFIRSTNAME: first,
      strLASTNAME: last,
      strNUMEROSECURITESOCIAL: _str(a['strNUMEROSECURITESOCIAL']),
      strSEXE: _str(a['strSEXE']),
    );
  }

  /// Résumé pour le ticket de réimpression (même calcul que l'ancienne réimpression).
  AssuranceSaleSummary get summary {
    final tp = tiersPayants.fold<int>(0, (s, t) => s + t.tpnet);
    return AssuranceSaleSummary(montant: total, montantTp: tp, montantNet: total - tp, reference: reference, venteId: venteId, tierspayants: tiersPayants);
  }

  /// Ayant droit du ticket : celui de la vente, sinon le client lui-même (comme l'ancienne réimpression).
  AyantDroit? get ticketAyantDroit {
    final c = client;
    if (ayantDroit != null) return ayantDroit;
    if (c == null) return null;
    return AyantDroit(
      lgAYANTSDROITSID: c.lgCLIENTID,
      lgCLIENTID: c.lgCLIENTID,
      fullName: c.fullName,
      strFIRSTNAME: c.strFIRSTNAME,
      strLASTNAME: c.strLASTNAME,
      strNUMEROSECURITESOCIAL: c.strNUMEROSECURITESOCIAL,
      strSEXE: '',
    );
  }
}

/// 5.20.0 — issue d'un envoi du panneau « Prise en charge ».
class ResultatPriseEnCharge {
  /// Toutes les assurances modifiées ont été enregistrées.
  final bool succes;

  /// Refus (motif du serveur), avertissement (§ 7) ou `msgNet` ; null : rien à dire.
  final String? message;

  /// [message] est un avertissement (saisie gardée), pas un refus.
  final bool avertissement;

  /// Le panneau doit se fermer (fonction absente, ligne disparue, vente changée).
  final bool fermer;
  const ResultatPriseEnCharge({required this.succes, this.message, this.avertissement = false, this.fermer = false});
}
