// lib/ventes/prevente/encaissement_page.dart
// Encaissement sur UNE page (remplace mode → espèces → confirmation) : total en grand, tuiles des modes
// activés dans les Réglages, espèces (montant reçu, touches rapides, monnaie), QR du mode mobile money,
// « Imprimer le ticket » coché. Mêmes appels serveur et même ordre que l'enchaînement précédent
// (modes de règlement, puis VenteController.encaisser). Erreurs affichées sur la page.
// Réutilisée par la Pré-vente Assurance via [EncaissementActions] (part client, ses propres appels).
// « + Ajouter un mode » : paiement en 2 modes (somme = net exactement, une seule clôture) ; sans ce
// bouton, la page reste exactement le paiement en un seul mode.
// Hors ligne ([horsLigneNote]) : espèces seulement (fournies par l'appelant), avertissement en tête,
// encaissement PROVISOIRE enregistré sur l'appareil ; sans ce paramètre, rien ne change.
// 5.7.0 (retour du pharmacien du 30/11) : le bouton de la page ouvre d'abord la VUE DE VALIDATION FINALE
// (lib/ventes/common/validation_finale.dart : QR du mode en grand s'il est configuré, montant, mode, « Retour » /
// « Valider la vente ») ; rien n'est envoyé avant « Valider la vente ». Sans cette vue : paiement par l'agrégateur B3
// (déjà confirmé par le serveur), prévente déjà payée (demande 62) et « Réessayer » après une panne.
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:prestige_vente_app/api/models/payment_method_qr.dart';
import 'package:prestige_vente_app/api/models/sale.dart';
import 'package:prestige_vente_app/providers/settings_provider.dart';
import 'package:prestige_vente_app/screens/auth/settings_screen.dart';
import 'package:prestige_vente_app/services/receipt_service.dart' show TicketReglement;
import 'package:prestige_vente_app/utils/constants.dart';
import 'package:prestige_vente_app/ventes/common/validation_finale.dart';
import 'package:prestige_vente_app/ventes/common/vente_messages.dart';
import 'package:prestige_vente_app/paiements/attente_paiement_screen.dart';
import 'package:prestige_vente_app/paiements/mode_paiement_logo.dart';
import 'package:prestige_vente_app/paiements/paiements_mobile.dart';
import 'package:prestige_vente_app/paiements/prevente_payee.dart';
import 'package:prestige_vente_app/ventes/core/paiement_multiple.dart';
import 'package:prestige_vente_app/ventes/core/vente_gateway.dart' show maxReglements;
import 'package:prestige_vente_app/ventes/core/vente_result.dart';
import 'package:prestige_vente_app/ventes/prevente/vente_controller.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:prestige_vente_app/widgets/responsive.dart';
import 'package:prestige_vente_app/widgets/sync_status.dart';
import 'package:prestige_vente_app/droits/droits_vente.dart';
import 'package:provider/provider.dart';

/// Encaissement confirmé par le serveur ; [copies] = 0 : pas d'impression.
/// [reglements] : détail du paiement en plusieurs modes (vide pour un seul mode).
typedef EncaissementDone = ({
  PaymentMethod method,
  int? recu,
  int? remis,
  bool dejaCloturee,
  int copies,
  List<ReglementLigne> reglements,
});

/// Détail par mode pour le ticket (null = un seul mode : ticket d'origine).
List<TicketReglement>? ticketReglementsOf(EncaissementDone d) => d.reglements.length < 2
    ? null
    : [
        for (final l in d.reglements)
          (mode: l.method.name, montant: l.montant, recu: l.especes ? l.recu : null, rendu: l.especes ? l.monnaie : null),
      ];

/// 5.6.0 : attente maximale des QR statiques avant d'afficher les modes de règlement.
const Duration attenteQr = Duration(seconds: 6);

/// Monnaie rendue au-delà de laquelle le montant est refusé (erreur de scan), comme avant.
const int maxMonnaie = maxMonnaieRendue;
const int _maxCopies = 9;

/// Appels de l'encaissement fournis par un autre menu (ex. Assurance) ; mêmes règles d'affichage.
class EncaissementActions {
  final Future<VenteResult<List<PaymentMethod>>> Function() paymentMethods;
  final Future<void> Function() loadQrMethods;
  final PaymentMethodQr? Function(String methodId) qrFor;

  /// Clôture avec le mode choisi (montants reçu / rendu pour les espèces).
  final Future<VenteResult<ClotureOk>> Function(PaymentMethod method, int? recu, int? remis) encaisser;

  /// Clôture en plusieurs modes (montant reçu total / monnaie) ; null : un seul mode possible.
  final Future<VenteResult<ClotureOk>> Function(List<ReglementLigne> lignes, int recu, int remis)? encaisserReglements;

  /// Échec après lequel la page se ferme (le menu affiche lui-même le message).
  final bool Function(VenteResult<ClotureOk> result)? leaveOn;

  const EncaissementActions({
    required this.paymentMethods,
    required this.loadQrMethods,
    required this.qrFor,
    required this.encaisser,
    this.encaisserReglements,
    this.leaveOn,
  });
}

class EncaissementPage extends StatefulWidget {
  /// Vente de la Pré-vente (ou [actions] pour un autre menu).
  final VenteController? controller;
  final String userId;

  /// Numéro de modification du panier vérifié (le panier ne doit pas changer entre-temps).
  final int expectedChanges;
  final SaleSummary summary;
  final int itemCount;
  final ListPresentation? presentation;

  /// Ouverture des Réglages (remplaçable dans les tests).
  final Future<void> Function(BuildContext context)? openSettings;

  /// Appels d'un autre menu (remplacent ceux de [controller]).
  final EncaissementActions? actions;

  /// Copies proposées (sinon le réglage « Nombre de tickets »).
  final int? initialCopies;

  /// Libellé du montant (« Total à payer » par défaut).
  final String totalLabel;

  /// Étapes du menu affichées en haut dans les trois présentations (remplacent la barre d'étapes C).
  final Widget Function(bool onDark)? stepsHeader;

  /// Hors ligne : avertissement affiché en tête ; les modes fournis ne sont pas filtrés par les Réglages.
  final String? horsLigneNote;

  /// B3 : paiement par QR mobile money (agrégateur) ; null : celui de l'appli (désactivé par défaut).
  final PaiementsMobile? paiementsMobile;

  /// 4.15.0 (demande 62) : prévente DÉJÀ PAYÉE par mobile money (champ `paiementMobile` du serveur) ; null : page
  /// d'origine, rien ne change.
  final PreventePayee? dejaPayee;

  /// Vente comptant : mode de l'opérateur imposé, montant payé non modifiable, « Terminer la vente » sans redemander
  /// l'argent (règle du serveur, ClotureComptoir). false (assurance) : bandeau seulement, le serveur n'y contrôle rien.
  final bool dejaPayeeImpose;

  const EncaissementPage({
    super.key,
    this.controller,
    this.userId = '',
    required this.expectedChanges,
    required this.summary,
    required this.itemCount,
    this.presentation,
    this.openSettings,
    this.actions,
    this.initialCopies,
    this.totalLabel = 'Total à payer',
    this.stepsHeader,
    this.horsLigneNote,
    this.paiementsMobile,
    this.dejaPayee,
    this.dejaPayeeImpose = true,
  }) : assert(controller != null || actions != null);

  @override
  State<EncaissementPage> createState() => _EncaissementPageState();
}

/// Échec affiché sur la page.
typedef _Failure = ({String message, bool caisse, bool panne, VenteResult<dynamic> result});

class _EncaissementPageState extends State<EncaissementPage> with PresentationAware {
  @override
  ListPresentation? get forcedPresentation => widget.presentation;

  final _cash = TextEditingController();
  List<PaymentMethod>? _methods;
  String? _loadError;
  bool _loading = false;
  PaymentMethod? _selected;
  bool _print = true;
  int _copies = 1;
  bool _busy = false;
  bool _retrying = false;
  _Failure? _failure;

  /// Paiement en plusieurs modes (null = un seul mode, comportement d'origine).
  PaiementMultiple? _multi;
  final Map<String, TextEditingController> _parts = {};
  final Map<String, TextEditingController> _recus = {};

  /// Dernier montant corrigé (mode, message).
  ({String id, String text})? _correction;

  /// 5.6.0 : zone du mode choisi (QR statique / consigne) et parts « autre mode » du paiement multiple, amenées à
  /// l'écran dès le choix du mode. Sur un Sunmi 360 dp, avec 4 rangées de modes, le QR tombait SOUS la barre
  /// « VALIDER » et n'était plus vu (retour du pharmacien du 29/11 : « on ne voit plus le QR code »).
  final _cleVueMode = GlobalKey(debugLabel: 'encaissement-vue-mode');
  final Map<String, GlobalKey> _clesParts = {};

  void _montrer(GlobalKey Function() cle) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = cle().currentContext;
      if (!mounted || c == null) return;
      Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 220), curve: Curves.easeOut, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
    });
  }

  int get _net => widget.summary.montantNet;

  /// Appels : ceux du menu appelant, sinon ceux de la Pré-vente.
  late final EncaissementActions _actions = widget.actions ?? _preventeActions(widget.controller!);

  EncaissementActions _preventeActions(VenteController c) => EncaissementActions(
        paymentMethods: c.paymentMethods,
        loadQrMethods: c.loadQrMethods,
        qrFor: c.qrFor,
        encaisser: (method, recu, remis) => c.encaisser(
          method: method,
          userId: widget.userId,
          expectedChanges: widget.expectedChanges,
          montantRecu: recu,
          montantRemis: remis,
        ),
        encaisserReglements: (lignes, recu, remis) => c.encaisserReglements(
          lignes: lignes,
          userId: widget.userId,
          expectedChanges: widget.expectedChanges,
          montantRecu: recu,
          montantRemis: remis,
        ),
      );

  @override
  void initState() {
    super.initState();
    loadPresentation();
    final initial = widget.initialCopies;
    if (initial != null) {
      _copies = initial.clamp(1, _maxCopies);
    } else {
      try {
        _copies = Provider.of<SettingsProvider>(context, listen: false).numberOfTickets.clamp(1, _maxCopies);
      } catch (_) {}
    }
    _loadMethods();
    _chargerMobile();
  }

  // --- B3 : paiement par QR mobile money (agrégateur) ----------------------------
  /// Opérateurs proposés par le serveur (vide : réglage désactivé, hors ligne ou serveur sans module).
  List<String> _opsMobile = const [];
  PaiementsMobile get _pm => widget.paiementsMobile ?? PaiementsMobile.instance;

  Future<void> _chargerMobile() async {
    if (widget.horsLigneNote != null || widget.summary.venteId.isEmpty) return;
    final o = await _pm.operateurs();
    if (mounted && o.isNotEmpty) setState(() => _opsMobile = o);
  }

  /// Opérateur proposable pour ce mode (null : bouton masqué, écran d'origine).
  String? _opMobile(PaymentMethod m) {
    final op = operateurDuMode(m.id);
    return op != null && _opsMobile.contains(op) && widget.horsLigneNote == null ? op : null;
  }

  Future<PaiementMobile?> _payerParQr(String op, int? part) async {
    final api = _pm.api;
    if (api == null || _busy) return null;
    final exp = _pm.capacitesConnues?.expirationMin ?? 10;
    return Navigator.of(context).push<PaiementMobile>(MaterialPageRoute(
      builder: (_) => AttentePaiementScreen(api: api, venteId: widget.summary.venteId, operateur: op, part: part, delai: Duration(minutes: exp)),
    ));
  }

  Widget _boutonQr(String op, String cle, Future<void> Function() onTap) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: OutlinedButton.icon(
          key: ValueKey(cle),
          onPressed: _busy ? null : onTap,
          icon: const Icon(Icons.qr_code_2),
          label: Text('Payer par QR / lien ${nomOperateur[op] ?? op}'),
        ),
      );

  // --- 4.15.0 (demande 62) : prévente déjà payée par mobile money -----------------------
  PreventePayee? get _payee => widget.horsLigneNote == null ? widget.dejaPayee : null;

  /// Mode imposé : vente comptant déjà payée (sinon page d'origine, bandeau seulement pour l'assurance).
  bool get _impose => _payee != null && widget.dejaPayeeImpose;

  /// Mode de l'opérateur : celui de la liste du serveur (même s'il n'est pas activé sur l'appareil), sinon construit.
  PaymentMethod _modePayee() {
    final p = _payee!;
    return (_methods ?? const <PaymentMethod>[]).where((m) => m.id == p.typeReglement).firstOrNull ??
        PaymentMethod(id: p.typeReglement, name: p.operateurLibelle);
  }

  /// Complément (net augmenté depuis le paiement) : mode choisi, montant reçu (espèces) ou « Reçu » coché.
  PaymentMethod? _complementMode;
  final _complementRecu = TextEditingController();
  bool _complementConfirme = false;

  int get _complement => _net - (_payee?.montant ?? 0);

  ReglementLigne? _ligneComplement() {
    final m = _complementMode;
    if (m == null || _complement <= 0) return null;
    return ReglementLigne(m, _complement, recu: int.tryParse(_complementRecu.text.trim()), confirme: _complementConfirme);
  }

  /// Pourquoi « Terminer la vente » est bloqué (null : prêt).
  String? get _blocagePayee {
    final p = _payee;
    if (p == null) return null;
    if (_net < p.montant) return p.consigne(_net);
    if (_net == p.montant) return null;
    final l = _ligneComplement();
    if (l == null) return 'Choisissez le mode du complément (${Constants.formatNumber(_complement)} F).';
    if (_actions.encaisserReglements == null) return 'Complément impossible ici : voyez le responsable.';
    final e = l.erreur;
    return e == null ? null : (e.isEmpty ? 'Complément non reçu.' : e);
  }

  Future<void> _validerPayee() async {
    final p = _payee;
    if (_busy || p == null || _blocagePayee != null) return;
    final op = _modePayee();
    if (_net == p.montant) {
      // Une seule clôture, mode de l'opérateur pour tout le net : rien n'est encaissé à nouveau.
      await _submit(
        () => _actions.encaisser(op, null, null),
        (deja) => (method: op, recu: null, remis: null, dejaCloturee: deja, copies: _print ? _copies : 0, reglements: const []),
      );
      return;
    }
    final lignes = [ReglementLigne(op, p.montant, confirme: true), _ligneComplement()!];
    final monnaie = lignes.fold<int>(0, (s, l) => s + l.monnaie);
    final recu = _net + monnaie;
    final principal = lignes.reduce((a, b) => b.montant > a.montant ? b : a).method;
    await _submit(
      () => _actions.encaisserReglements!(lignes, recu, monnaie),
      (deja) => (method: principal, recu: recu, remis: monnaie, dejaCloturee: deja, copies: _print ? _copies : 0, reglements: lignes),
    );
  }

  @override
  void dispose() {
    _complementRecu.dispose();
    _cash.dispose();
    for (final c in [..._parts.values, ..._recus.values]) {
      c.dispose();
    }
    super.dispose();
  }

  List<String> _allowed(BuildContext context) {
    try {
      return context.watch<SettingsProvider>().enabledPaymentMethodIds;
    } catch (_) {
      return const [];
    }
  }

  Future<void> _loadMethods() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _loadError = null;
    });
    final a = _actions;
    final r = await a.paymentMethods();
    final qr = _qrChargement = a.loadQrMethods();
    // 5.6.0 : les QR (images) sont attendus au plus [attenteQr] : une lecture qui traîne (images lourdes, réseau
    // lent) ne bloque plus les modes de règlement ; le QR s'affiche dès qu'il arrive (sinon celui de la session).
    var qrLu = false;
    await qr.then((_) => qrLu = true).timeout(attenteQr, onTimeout: () => false);
    if (!qrLu) unawaited(qr.then((_) => mounted ? setState(() {}) : null, onError: (_) {}));
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (r case VenteOk(:final value)) {
        _methods = value;
      } else {
        _loadError = venteMessage(r.message);
      }
    });
  }

  /// Modes activés sur l'appareil ; Espèces choisi d'office s'il existe (ou le seul mode).
  List<PaymentMethod> _enabled(List<String> allowed) => (_methods ?? const <PaymentMethod>[]).where((m) => allowed.contains(m.id)).toList();

  PaymentMethod? _current(List<PaymentMethod> methods) {
    final s = _selected;
    if (s != null && methods.any((m) => m.id == s.id)) return s;
    return methods.where((m) => m.id == '1').firstOrNull ?? (methods.length == 1 ? methods.first : null);
  }

  // --- Espèces ---------------------------------------------------------------
  int? get _recu => int.tryParse(_cash.text.trim());

  /// null = montant correct ; sinon message (vide = rien saisi).
  String? get _cashError {
    final t = _cash.text.trim();
    if (t.isEmpty) return '';
    final v = _recu;
    if (v == null) return 'Valeur invalide';
    if (v - _net > maxMonnaie) return 'Montant aberrant (erreur de scan ?)';
    if (v < _net) return 'Montant insuffisant : il manque ${Constants.formatNumber(_net - v)} F';
    return null;
  }

  void _setCash(int v) {
    _cash.text = '$v';
    _cash.selection = TextSelection.collapsed(offset: _cash.text.length);
    setState(() {});
  }

  // --- Validation --------------------------------------------------------------
  /// 5.7.0 : lecture des QR en cours (la vue de validation finale affiche l'image dès qu'elle arrive).
  Future<void>? _qrChargement;

  /// Vue de validation finale ouverte (un second appui ne l'ouvre pas deux fois).
  bool _vueFinale = false;

  /// 5.7.0 : vue de validation finale ; true = « Valider la vente ». Rien n'est envoyé avant.
  Future<bool> _confirmerFinale(List<LigneValidation> lignes) async {
    if (_vueFinale) return false;
    _vueFinale = true;
    try {
      return await showValidationFinale(
        context,
        lignes: lignes,
        total: _net,
        qrFor: _actions.qrFor,
        qrChargement: _qrChargement,
        totalLabel: widget.totalLabel,
        note: widget.horsLigneNote == null ? null : 'Hors ligne : encaissement PROVISOIRE enregistré sur cet appareil.',
      );
    } finally {
      _vueFinale = false;
    }
  }

  /// [confirmer] false : paiement déjà confirmé (agrégateur B3) ou nouvel essai après une panne.
  Future<void> _validate(PaymentMethod method, {bool confirmer = true}) async {
    if (_busy || _vueFinale) return;
    int? recu, remis;
    if (method.id == '1') {
      if (_cashError != null) return;
      recu = _recu;
      remis = (recu ?? 0) - _net;
    }
    if (confirmer && !(_failure?.panne ?? false)) {
      if (!await _confirmerFinale([(method: method, montant: _net, recu: recu, rendu: remis)]) || !mounted) return;
    }
    await _submit(
      () => _actions.encaisser(method, recu, remis),
      (deja) => (method: method, recu: recu, remis: remis, dejaCloturee: deja, copies: _print ? _copies : 0, reglements: const []),
    );
  }

  /// Paiement en plusieurs modes : une seule clôture avec la liste des règlements.
  Future<void> _validateMulti() async {
    final p = _multi, call = _actions.encaisserReglements;
    if (_busy || _vueFinale || p == null || call == null || !p.valide) return;
    final lignes = p.lignes, recu = p.montantRecu, remis = p.monnaie, principal = p.principal.method;
    if (!(_failure?.panne ?? false)) {
      final vue = [for (final l in lignes) (method: l.method, montant: l.montant, recu: l.especes ? l.recu : null, rendu: l.especes ? l.monnaie : null)];
      if (!await _confirmerFinale(vue) || !mounted) return;
    }
    await _submit(
      () => call(lignes, recu, remis),
      (deja) => (method: principal, recu: recu, remis: remis, dejaCloturee: deja, copies: _print ? _copies : 0, reglements: lignes),
    );
  }

  Future<void> _submit(Future<VenteResult<ClotureOk>> Function() call, EncaissementDone Function(bool dejaCloturee) done) async {
    if (_busy) return;
    final retry = _failure?.panne ?? false;
    setState(() {
      _busy = true;
      _retrying = retry;
      _failure = null;
    });
    final r = await call();
    if (!mounted) return;
    if (r case VenteOk(:final value)) {
      Navigator.of(context).pop(done(value.dejaCloturee));
      return;
    }
    if (_actions.leaveOn?.call(r) ?? false) {
      Navigator.of(context).pop();
      return;
    }
    final caisse = r is VenteRefused<ClotureOk> && r.caisseFermee;
    setState(() {
      _busy = false;
      _retrying = false;
      _failure = (message: venteMessage(r.message), caisse: caisse, panne: r is VenteFailed, result: r);
    });
    // Caisse fermée : même proposition qu'avant (ouvrir la caisse).
    if (caisse) await handleCaisseFermee(context, r);
  }

  Future<void> _openSettings() async {
    final open = widget.openSettings;
    if (open != null) {
      await open(context);
    } else {
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen()));
    }
    if (mounted) setState(() {});
  }

  // --- Plusieurs modes ----------------------------------------------------------
  bool get _multiPossible => _actions.encaisserReglements != null;

  TextEditingController _partCtl(String id) => _parts.putIfAbsent(id, TextEditingController.new);
  TextEditingController _recuCtl(String id) => _recus.putIfAbsent(id, TextEditingController.new);

  /// Recopie les parts du modèle dans les champs (sauf celui en cours de saisie).
  void _syncParts({String? except}) {
    final p = _multi;
    if (p == null) return;
    for (final l in p.lignes) {
      if (l.method.id == except) continue;
      final c = _partCtl(l.method.id);
      final want = l.montant == 0 ? '' : '${l.montant}';
      if (c.text != want) c.text = want;
    }
  }

  /// Modes pouvant être ajoutés (activés et pas encore utilisés).
  List<PaymentMethod> _candidates(List<PaymentMethod> methods, Set<String> used) => methods.where((m) => !used.contains(m.id)).toList();

  Future<PaymentMethod?> _pickMode(List<PaymentMethod> candidates) => showModalBottomSheet<PaymentMethod>(
        context: context,
        builder: (ctx) => SafeArea(
          child: ListView(shrinkWrap: true, children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Text('Ajouter un mode de paiement', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Pal.ink)),
            ),
            for (final m in candidates)
              ListTile(
                key: ValueKey('ajout-mode-${m.id}'),
                leading: ModePaiementLogo(modeId: m.id, libelle: m.name, size: 32),
                title: Text(m.name),
                onTap: () => Navigator.of(ctx).pop(m),
              ),
          ]),
        ),
      );

  /// « + Ajouter un mode » : passe au paiement en plusieurs modes (le nouveau mode reçoit le reste).
  Future<void> _addMode(List<PaymentMethod> methods, PaymentMethod? current) async {
    if (_busy) return;
    final p = _multi;
    final used = p == null ? {if (current != null) current.id} : {for (final l in p.lignes) l.method.id};
    final candidates = _candidates(methods, used);
    if (candidates.isEmpty || (p == null && current == null) || (p != null && !p.peutAjouter)) return;
    final m = candidates.length == 1 ? candidates.first : await _pickMode(candidates);
    if (m == null || !mounted || _busy) return;
    setState(() {
      final multi = p ?? PaiementMultiple(_net, current!, max: maxReglements);
      final err = multi.ajouter(m);
      if (err != null) {
        _correction = (id: m.id, text: err);
        return;
      }
      _multi = multi;
      _recuCtl(m.id).clear();
      if (p == null) _recuCtl(current!.id).clear();
      _correction = null;
      _syncParts();
      if (_failure?.caisse != true) _failure = null;
    });
    // 5.6.0 : part du mode ajouté (QR statique, case « Reçu ») rendue visible.
    if (!estEspeces(m)) _montrer(() => _clesParts.putIfAbsent(m.id, GlobalKey.new));
  }

  /// Retour au paiement en un seul mode (comportement d'origine) avec [m].
  void _leaveMulti(PaymentMethod m) {
    _multi = null;
    _selected = m;
    _correction = null;
    _cash.clear();
  }

  void _setPart(int i, String text) {
    final p = _multi;
    if (p == null || i >= p.lignes.length) return;
    final id = p.lignes[i].method.id;
    final msg = p.modifier(i, int.tryParse(text.trim()) ?? 0);
    setState(() {
      _correction = msg == null ? null : (id: id, text: msg);
      if (msg != null) {
        final c = _partCtl(id);
        c.text = '${p.lignes[i].montant}';
        c.selection = TextSelection.collapsed(offset: c.text.length);
      }
      _syncParts(except: id);
    });
  }

  void _removeLine(int i) {
    final p = _multi;
    if (_busy || p == null) return;
    setState(() {
      p.retirer(i);
      if (p.lignes.length < 2) {
        _leaveMulti(p.lignes.first.method);
      } else {
        _correction = null;
        _syncParts();
      }
    });
  }

  void _toutEn(PaymentMethod m) {
    if (_busy || _multi == null) return;
    setState(() => _leaveMulti(m));
  }

  void _moitie() {
    final p = _multi;
    if (_busy || p == null) return;
    setState(() {
      p.moitie();
      _correction = null;
      _syncParts();
    });
  }

  // --- Affichage --------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    final methods = widget.horsLigneNote != null ? (_methods ?? const <PaymentMethod>[]) : _enabled(_allowed(context));
    final method = _methods == null ? null : _current(methods);
    final ref = widget.summary.reference;
    final n = widget.itemCount;
    final subtitle = '${ref.isEmpty ? 'Vente en cours' : ref} · $n article${n > 1 ? 's' : ''}';
    final totalText = '${Constants.formatNumber(_net)} F';
    final top = widget.stepsHeader;

    Widget body;
    if (_methods == null && _loadError != null) {
      body = LoadErrorView(message: 'Modes de règlement non chargés : $_loadError', onRetry: _loadMethods);
    } else if (_methods == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_impose) {
      // 4.15.0 : mode imposé même s'il n'est pas activé sur l'appareil (aucune page « aucun mode »).
      body = _formPayee(methods);
    } else if (methods.isEmpty) {
      body = _noMethod();
    } else {
      body = _form(methods, method);
    }
    // Tablette paysage : résumé de la vente à côté des modes de règlement.
    final split = Responsive.isExpanded(context);
    if (split && _methods != null && methods.isNotEmpty && !_impose) {
      body = Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: body),
        SizedBox(width: 320, child: _resume(method, totalText)),
      ]);
    }

    return PopScope(
      canPop: !_busy,
      child: PresentationScaffold(
        style: style,
        wide: split,
        title: 'Encaissement',
        subtitle: subtitle,
        actions: (col) => const [],
        steps: top != null
            ? null
            : const StepsBar(active: 2, steps: [
                (title: 'Panier', detail: 'produits', onTap: null),
                (title: 'Vérifier', detail: 'total', onTap: null),
                (title: 'Encaisser', detail: 'paiement', onTap: null),
              ]),
        header: [
          if (top != null) top(true),
          Column(children: [
            Text(widget.totalLabel, style: const TextStyle(fontSize: 13, color: Pal.headerMuted)),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(totalText,
                  key: const ValueKey('encaissement-total'), style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: Colors.white)),
            ),
          ]),
        ],
        compactHeader: [
          if (top != null) top(false),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(10), border: Border.all(color: Pal.line)),
            child: Row(children: [
              Expanded(child: Text(widget.totalLabel, style: const TextStyle(fontSize: 14, color: Pal.muted))),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(totalText,
                      key: const ValueKey('encaissement-total'), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: Pal.navy)),
                ),
              ),
            ]),
          ),
        ],
        body: body,
        bottomNavigationBar: _impose && _methods != null ? _bottomPayee() : _bottom(methods, method),
      ),
    );
  }

  Widget _noMethod() => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.payments_outlined, size: 56, color: Colors.orange.shade700),
            const SizedBox(height: 12),
            const Text('Aucun mode de règlement activé', textAlign: TextAlign.center, style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Pal.ink)),
            const SizedBox(height: 8),
            const Text(
              'Aucun mode de règlement n\'est activé sur cet appareil.\n'
              'Activez-en au moins un dans Réglages › Modes de paiement, puis revenez encaisser.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Pal.muted, height: 1.35),
            ),
          ]),
        ),
      );

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 8),
        child: Text(t.toUpperCase(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Pal.muted, letterSpacing: 0.5)),
      );

  Widget _form(List<PaymentMethod> methods, PaymentMethod? method) {
    final f = _failure;
    final p = _multi;
    if (p != null) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
        children: [
          if (f != null) ..._failureViews(f),
          _label('Règlements'),
          for (var i = 0; i < p.lignes.length; i++) ...[_line(p, i), const SizedBox(height: 8)],
          _addButton(methods, method),
          const SizedBox(height: 8),
          _shortcuts(p, methods),
          const SizedBox(height: 10),
          _resteRow(p),
          const SizedBox(height: 10),
          _printRow(),
        ],
      );
    }
    final note = widget.horsLigneNote;
    final payee = _payee;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
      children: [
        if (note != null) ...[_Notice(key: const ValueKey('encaissement-hors-ligne'), icon: Icons.cloud_off, text: note), const SizedBox(height: 10)],
        // 4.15.0 (demande 62) : prévente assurance déjà payée par mobile money : bandeau (le serveur n'impose rien).
        if (payee != null) ...[PreventePayeeBandeau(payee: payee), const SizedBox(height: 10)],
        if (f != null) ..._failureViews(f),
        if (_multiPossible && methods.length > 1)
          // Même hauteur que le titre seul : la page d'origine ne bouge pas.
          SizedBox(
            height: 28,
            child: Row(children: [
              Expanded(child: _label('Mode de paiement')),
              _addLink(methods, method),
            ]),
          )
        else
          _label('Mode de paiement'),
        LayoutBuilder(builder: (context, box) {
          final cols = Responsive.isExpanded(context) ? 4 : 2; // tablette paysage : 4 modes par rangée
          final w = (box.maxWidth - 8 * (cols - 1)) / cols;
          return Wrap(spacing: 8, runSpacing: 8, children: [
            for (final m in methods)
              SizedBox(width: w, child: _tile(m, selected: method?.id == m.id)),
          ]);
        }),
        const SizedBox(height: 14),
        if (method == null)
          const Text('Choisissez le mode de paiement.', style: TextStyle(color: Pal.muted))
        else if (method.id == '1')
          ..._cashViews()
        else
          _otherView(method),
        const SizedBox(height: 10),
        _printRow(),
      ],
    );
  }

  /// 4.15.0 (demande 62) : prévente comptant déjà payée par mobile money. Mode de l'opérateur imposé (liste
  /// verrouillée), montant reçu = montant payé (non modifiable), aucun QR ni montant à encaisser ; si le net a
  /// augmenté, complément dans un autre mode (seul cas accepté par le serveur avec un second mode).
  Widget _formPayee(List<PaymentMethod> enabled) {
    final p = _payee!;
    final op = _modePayee();
    final f = _failure;
    final complements = enabled.where((m) => m.id != op.id).toList();
    final cm = _complementMode;
    return ListView(
      key: const ValueKey('encaissement-payee'),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
      children: [
        PreventePayeeBandeau(payee: p, net: _net),
        const SizedBox(height: 10),
        if (f != null) ..._failureViews(f),
        _label('Mode de paiement (imposé)'),
        Container(
          key: ValueKey('mode-impose-${op.id}'),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          decoration: BoxDecoration(color: const Color(0xFFE3ECF7), borderRadius: BorderRadius.circular(14), border: Border.all(color: Pal.navy, width: 2)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              ModePaiementLogo(modeId: op.id, libelle: op.name, size: 32),
              const SizedBox(width: 10),
              Expanded(child: Text(op.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Pal.navy))),
              const Icon(Icons.lock_outline, color: Pal.muted, size: 20),
            ]),
            const SizedBox(height: 10),
            TextFormField(
              key: const ValueKey('encaissement-payee-recu'),
              initialValue: Constants.formatNumber(p.montant),
              enabled: false,
              readOnly: true,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Pal.ink),
              decoration: InputDecoration(
                labelText: 'Montant reçu (F) — déjà payé',
                prefixIcon: const Icon(Icons.check_circle, color: Pal.green),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ]),
        ),
        if (_net > p.montant) ...[
          const SizedBox(height: 14),
          _label('Complément : ${_f(_complement)}'),
          if (complements.isEmpty)
            const Text('Aucun autre mode activé sur cet appareil (Réglages › Modes de paiement).', style: TextStyle(color: Pal.muted))
          else
            LayoutBuilder(builder: (context, box) {
              final cols = Responsive.isExpanded(context) ? 4 : 2;
              final w = (box.maxWidth - 8 * (cols - 1)) / cols;
              return Wrap(spacing: 8, runSpacing: 8, children: [
                for (final m in complements)
                  SizedBox(
                    width: w,
                    child: KeyedSubtree(
                      key: ValueKey('complement-${m.id}'),
                      child: _tileAction(m, selected: cm?.id == m.id, onTap: () => setState(() {
                            _complementMode = m;
                            _complementRecu.clear();
                            _complementConfirme = false;
                            if (_failure?.caisse != true) _failure = null;
                          })),
                    ),
                  ),
              ]);
            }),
          if (cm != null) ...[
            const SizedBox(height: 10),
            if (estEspeces(cm))
              TextField(
                key: const ValueKey('complement-recu'),
                controller: _complementRecu,
                enabled: !_busy,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Espèces reçues pour le complément (F)',
                  errorText: () {
                    final e = _ligneComplement()?.erreur;
                    return _complementRecu.text.trim().isEmpty || e == null || e.isEmpty ? null : e;
                  }(),
                  helperText: 'À rendre : ${_f(_ligneComplement()?.monnaie ?? 0)}',
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              )
            else
              InkWell(
                onTap: _busy ? null : () => setState(() => _complementConfirme = !_complementConfirme),
                child: Row(children: [
                  Checkbox(
                    key: const ValueKey('complement-confirme'),
                    value: _complementConfirme,
                    activeColor: Pal.green,
                    onChanged: _busy ? null : (v) => setState(() => _complementConfirme = v ?? false),
                  ),
                  Expanded(child: Text('Reçu : ${_f(_complement)} par ${cm.name}', style: const TextStyle(fontSize: 14, color: Pal.ink))),
                ]),
              ),
          ],
        ],
        const SizedBox(height: 10),
        _printRow(),
      ],
    );
  }

  /// Barre du bas de la prévente déjà payée : « TERMINER LA VENTE » (ou motif du blocage).
  Widget _bottomPayee() {
    final guided = style == ListPresentation.guided;
    final back = OutlinedButton(
      style: outlineButton,
      onPressed: _busy ? null : () => Navigator.of(context).maybePop(),
      child: const Text('RETOUR'),
    );
    final blocage = _blocagePayee;
    final ready = !_busy && blocage == null;
    Widget content = Row(children: [
      Expanded(child: back),
      const SizedBox(width: 8),
      Expanded(
        flex: 2,
        child: ElevatedButton(
          key: const ValueKey('encaissement-valider'),
          style: guided ? amberButton : navyButton,
          onPressed: ready ? _validerPayee : null,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (_busy) ...[
              const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4)),
              const SizedBox(width: 10),
            ],
            Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(_busy ? 'VALIDATION…' : 'TERMINER LA VENTE'))),
          ]),
        ),
      ),
    ]);
    // Compte sans droit de terminer une vente (profil prévente) : comme la page d'origine.
    if (!DroitsVente.instance.terminerVente) {
      content = Row(children: [
        Expanded(child: back),
        const SizedBox(width: 8),
        const Expanded(
          flex: 2,
          child: Text(DroitsVente.messageReserve, key: ValueKey('encaissement-reserve'), style: TextStyle(color: Pal.muted)),
        ),
      ]);
    }
    return Material(
      color: Colors.white,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: SizedBox(height: 54, width: double.infinity, child: content),
        ),
      ),
    );
  }

  /// Résumé de la vente (tablette paysage) : référence, articles, total, mode(s) choisi(s).
  Widget _resume(PaymentMethod? method, String totalText) {
    final p = _multi;
    final ref = widget.summary.reference;
    Widget row(String label, String value, {bool strong = false, PaymentMethod? mode}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(crossAxisAlignment: mode == null ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
            if (mode != null) ...[ModePaiementLogo(modeId: mode.id, libelle: mode.name, size: 24), const SizedBox(width: 8)],
            Expanded(child: Text(label, style: const TextStyle(fontSize: 13.5, color: Pal.muted))),
            const SizedBox(width: 8),
            Flexible(
              child: Text(value,
                  textAlign: TextAlign.right,
                  style: TextStyle(fontSize: strong ? 18 : 14, fontWeight: strong ? FontWeight.bold : FontWeight.w600, color: Pal.ink)),
            ),
          ]),
        );
    return Padding(
      key: const ValueKey('encaissement-resume'),
      padding: const EdgeInsets.fromLTRB(0, 12, 12, 20),
      child: SoftCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _label('Résumé'),
          row('Vente', ref.isEmpty ? 'En cours' : ref),
          row('Articles', '${widget.itemCount}'),
          const Divider(height: 16, color: Pal.line),
          row(widget.totalLabel, totalText, strong: true),
          const Divider(height: 16, color: Pal.line),
          if (p != null) ...[
            for (final l in p.lignes) row(l.method.name, _f(l.montant), mode: l.method),
            row('Reste à payer', _f(p.reste)),
          ] else
            row('Mode de paiement', method?.name ?? '—', mode: method),
        ]),
      ),
    );
  }

  bool _canAdd(List<PaymentMethod> methods, PaymentMethod? method) {
    final p = _multi;
    final used = p == null ? {if (method != null) method.id} : {for (final l in p.lignes) l.method.id};
    return !_busy && _candidates(methods, used).isNotEmpty && (p == null ? method != null : p.peutAjouter);
  }

  /// Paiement en un seul mode : lien discret « + Ajouter un mode » à côté du titre.
  Widget _addLink(List<PaymentMethod> methods, PaymentMethod? method) => TextButton.icon(
        key: const ValueKey('paiement-ajouter-mode'),
        style: TextButton.styleFrom(
          foregroundColor: Pal.navy,
          minimumSize: const Size(0, 28),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        ),
        onPressed: _canAdd(methods, method) ? () => _addMode(methods, method) : null,
        icon: const Icon(Icons.add, size: 18),
        label: const Text('Ajouter un mode'),
      );

  Widget _addButton(List<PaymentMethod> methods, PaymentMethod? method) {
    final can = _canAdd(methods, method);
    return OutlinedButton.icon(
      key: const ValueKey('paiement-ajouter-mode'),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(46),
        foregroundColor: Pal.navy,
        side: BorderSide(color: can ? Pal.navy : Pal.line, style: BorderStyle.solid),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      onPressed: can ? () => _addMode(methods, method) : null,
      icon: const Icon(Icons.add),
      label: const FittedBox(fit: BoxFit.scaleDown, child: Text('Ajouter un mode ($maxReglements maximum)')),
    );
  }

  String _f(int v) => '${Constants.formatNumber(v)} F';

  /// Un mode du paiement multiple : part modifiable, ✕ retirer ; espèces (reçu, monnaie) ou QR + « Reçu ».
  Widget _line(PaiementMultiple p, int i) {
    final l = p.lignes[i];
    final id = l.method.id;
    final last = i == p.lignes.length - 1;
    final corr = _correction?.id == id ? _correction?.text : null;
    final String status;
    if (l.montant <= 0) {
      status = 'Saisissez la part de ce mode';
    } else if (l.especes) {
      status = l.erreur == null ? 'Reçu ${Constants.formatNumber(l.recu ?? 0)} · à rendre ${Constants.formatNumber(l.monnaie)}' : 'Montant reçu à saisir';
    } else {
      status = l.confirme ? '✓ reçu' : 'En attente du paiement…';
    }
    final ok = l.erreur == null;
    return Container(
      key: ValueKey('reglement-$id'),
      padding: const EdgeInsets.fromLTRB(10, 8, 2, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ok ? const Color(0xFF86C79A) : Pal.line, width: 1.5),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          ModePaiementLogo(modeId: l.method.id, libelle: l.method.name, size: 28),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(l.method.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, color: Pal.ink, fontSize: 15)),
              Text(last ? '$status · reste auto' : status,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: ok ? const Color(0xFF14532D) : Pal.muted)),
            ]),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 112,
            child: TextField(
              key: ValueKey('reglement-montant-$id'),
              controller: _partCtl(id),
              enabled: !_busy,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.right,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              onChanged: (t) => _setPart(i, t),
              decoration: InputDecoration(
                isDense: true,
                hintText: '0',
                suffixText: 'F',
                contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
          IconButton(
            key: ValueKey('reglement-retirer-$id'),
            tooltip: 'Retirer ce mode',
            onPressed: _busy ? null : () => _removeLine(i),
            icon: const Icon(Icons.close),
          ),
        ]),
        if (corr != null)
          Padding(
            padding: const EdgeInsets.only(top: 6, right: 8),
            child: Text('✋ $corr', key: ValueKey('reglement-correction-$id'), style: const TextStyle(color: Color(0xFF9A3412), fontSize: 13)),
          ),
        if (l.montant > 0) ...[
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: l.especes ? _cashPart(p, i) : _mobilePart(p, i),
          ),
        ],
      ]),
    );
  }

  /// Espèces : montant reçu (≥ part) et monnaie calculée sur la part espèces seulement.
  Widget _cashPart(PaiementMultiple p, int i) {
    final l = p.lignes[i];
    final id = l.method.id;
    final c = _recuCtl(id);
    final err = l.erreur;
    final showErr = c.text.trim().isNotEmpty && err != null && err.isNotEmpty;
    final rounded = <int>{for (final step in [1000, 5000, 10000]) ((l.montant + step - 1) ~/ step) * step}.where((v) => v > l.montant).take(2);
    Widget chip(String label, int value) {
      final on = l.recu == value;
      return ChoiceChip(
        label: Text(label),
        selected: on,
        showCheckmark: false,
        labelStyle: TextStyle(fontWeight: FontWeight.w600, color: on ? Colors.white : Pal.navy),
        selectedColor: Pal.navy,
        backgroundColor: Colors.white,
        side: BorderSide(color: on ? Pal.navy : const Color(0xFFC5D0DE)),
        onSelected: _busy
            ? null
            : (_) => setState(() {
                  c.text = '$value';
                  c.selection = TextSelection.collapsed(offset: c.text.length);
                  p.setRecu(i, value);
                }),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: TextField(
            key: ValueKey('reglement-recu-montant-$id'),
            controller: c,
            enabled: !_busy,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
            onChanged: (t) => setState(() => p.setRecu(i, int.tryParse(t.trim()))),
            decoration: InputDecoration(
              isDense: true,
              labelText: 'Montant reçu (F)',
              errorText: showErr ? err : null,
              errorMaxLines: 2,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          const Text('À rendre', style: TextStyle(fontSize: 12, color: Pal.muted)),
          Text(_f(l.monnaie),
              key: const ValueKey('reglement-monnaie'),
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: err == null ? const Color(0xFF14532D) : Pal.muted)),
        ]),
      ]),
      const SizedBox(height: 4),
      Wrap(spacing: 6, children: [
        chip('Exact', l.montant),
        for (final v in rounded) chip(Constants.formatNumber(v), v),
      ]),
    ]);
  }

  /// Autre mode : QR du mode pour SA part, case « Reçu » obligatoire.
  Widget _mobilePart(PaiementMultiple p, int i) {
    final l = p.lignes[i];
    final id = l.method.id;
    final qr = _actions.qrFor(id)?.qrCode;
    return Column(key: _clesParts.putIfAbsent(id, GlobalKey.new), children: [
      if (qr != null) ...[
        SizedBox(
          key: ValueKey('reglement-qr-$id'),
          width: 120,
          height: 120,
          child: Image.memory(qr, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Center(child: Text('QR illisible'))),
        ),
        const SizedBox(height: 4),
        Text('Faites scanner · ${_f(l.montant)}', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w600, color: Pal.ink)),
      ] else
        Text('Encaissez ${_f(l.montant)} par ${l.method.name}.', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w600, color: Pal.ink)),
      InkWell(
        onTap: _busy ? null : () => setState(() => p.setConfirme(i, !l.confirme)),
        child: Row(children: [
          Checkbox(
            key: ValueKey('reglement-recu-$id'),
            value: l.confirme,
            activeColor: Pal.green,
            onChanged: _busy ? null : (v) => setState(() => p.setConfirme(i, v ?? false)),
          ),
          Expanded(child: Text('Reçu : ${_f(l.montant)} par ${l.method.name}', style: const TextStyle(fontSize: 14, color: Pal.ink))),
        ]),
      ),
      // B3 : la part mobile money payée par QR (montant contrôlé par le serveur) coche « Reçu » automatiquement.
      if (!l.confirme && l.montant > 0)
        if (_opMobile(l.method) case final op?)
          _boutonQr(op, 'pm-qr-$id', () async {
            final paye = await _payerParQr(op, l.montant);
            if (paye != null && mounted) setState(() => p.setConfirme(i, true));
          }),
    ]);
  }

  /// Raccourcis : « Tout en espèces », « Tout en <mode> », « 50 / 50 ».
  Widget _shortcuts(PaiementMultiple p, List<PaymentMethod> methods) {
    final especes = methods.where(estEspeces).firstOrNull;
    final targets = <PaymentMethod>[
      if (especes != null) especes,
      for (final l in p.lignes)
        if (!l.especes) l.method,
    ];
    Widget chip(Key key, String label, VoidCallback onTap) => ActionChip(
          key: key,
          label: Text(label, overflow: TextOverflow.ellipsis),
          labelStyle: const TextStyle(fontWeight: FontWeight.w600, color: Pal.navy),
          backgroundColor: Colors.white,
          side: const BorderSide(color: Color(0xFFC5D0DE)),
          onPressed: _busy ? null : onTap,
        );
    return Wrap(spacing: 6, runSpacing: 4, children: [
      for (final m in targets)
        chip(ValueKey('raccourci-tout-${m.id}'), estEspeces(m) ? 'Tout en espèces' : 'Tout en ${m.name}', () => _toutEn(m)),
      if (p.lignes.length == 2) chip(const ValueKey('raccourci-moitie'), '50 / 50', _moitie),
    ]);
  }

  Widget _resteRow(PaiementMultiple p) {
    final zero = p.reste == 0;
    final fg = zero ? const Color(0xFF14532D) : const Color(0xFF7F1D1D);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: zero ? const Color(0xFFE6F4EA) : const Color(0xFFFDECEC), borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        Expanded(child: Text('Reste à payer', style: TextStyle(color: fg, fontSize: 14))),
        Text('${_f(p.reste)}${zero ? ' ✓' : ''}', key: const ValueKey('paiement-reste'), style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: fg)),
      ]),
    );
  }

  List<Widget> _failureViews(_Failure f) {
    if (f.caisse) {
      return [
        _Notice(
          key: const ValueKey('encaissement-caisse-fermee'),
          error: true,
          icon: Icons.lock_outline,
          text: 'Caisse fermée : ouvrez-la avant de valider.',
          action: 'Ouvrir',
          onAction: _busy ? null : () => handleCaisseFermee(context, f.result),
        ),
        const SizedBox(height: 10),
      ];
    }
    if (f.panne) {
      return [
        const _Notice(icon: Icons.hourglass_bottom, text: 'Pas de réponse du serveur : la vente a été vérifiée.'),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: Pal.line)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Vente non encaissée', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: Pal.ink)),
            const SizedBox(height: 4),
            Text(f.message, style: const TextStyle(fontSize: 13, color: Pal.muted)),
            const SizedBox(height: 4),
            const Text('Le panier est conservé : réessayer est sans risque de double encaissement.', style: TextStyle(fontSize: 13, color: Pal.muted)),
          ]),
        ),
        const SizedBox(height: 10),
      ];
    }
    return [_Notice(error: true, icon: Icons.error_outline, text: f.message), const SizedBox(height: 10)];
  }

  Widget _tile(PaymentMethod m, {required bool selected}) => _tileAction(m,
      selected: selected,
      key: ValueKey('mode-${m.id}'),
      onTap: () {
        setState(() {
          _selected = m;
          if (_failure?.caisse != true) _failure = null;
        });
        // 5.6.0 : QR statique (ou consigne) du mode choisi rendu visible, au-dessus de la barre « VALIDER ».
        if (m.id != '1') _montrer(() => _cleVueMode);
      });

  Widget _tileAction(PaymentMethod m, {required bool selected, required VoidCallback onTap, Key? key}) => Material(
        color: selected ? const Color(0xFFE3ECF7) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: selected ? Pal.navy : Pal.line, width: selected ? 2 : 1.5),
        ),
        child: InkWell(
          key: key,
          borderRadius: BorderRadius.circular(14),
          onTap: _busy ? null : onTap,
          // 5.6.0 : 74 dp comme avant, plus haut seulement si le libellé (2 lignes, texte agrandi) ne tient pas.
          child: Container(
            constraints: const BoxConstraints(minHeight: 74),
            alignment: Alignment.center,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                ModePaiementLogo(modeId: m.id, libelle: m.name, size: 28),
                const SizedBox(height: 4),
                Text(m.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: selected ? Pal.navy : Pal.ink)),
              ]),
            ),
          ),
        ),
      );

  List<Widget> _cashViews() {
    final err = _cashError;
    final ok = err == null;
    final monnaie = ok ? (_recu ?? 0) - _net : 0;
    final rounded = <int>{for (final step in [1000, 5000, 10000]) ((_net + step - 1) ~/ step) * step}.where((v) => v > _net).take(3);
    Widget chip(String label, int value) {
      final on = _recu == value;
      return ChoiceChip(
        label: Text(label),
        selected: on,
        showCheckmark: false,
        labelStyle: TextStyle(fontWeight: FontWeight.w600, color: on ? Colors.white : Pal.navy),
        selectedColor: Pal.navy,
        backgroundColor: Colors.white,
        side: BorderSide(color: on ? Pal.navy : const Color(0xFFC5D0DE)),
        materialTapTargetSize: MaterialTapTargetSize.padded,
        onSelected: _busy ? null : (_) => _setCash(value),
      );
    }

    return [
      TextField(
        key: const ValueKey('encaissement-recu'),
        controller: _cash,
        enabled: !_busy,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: 'Montant reçu (F)',
          prefixIcon: const Icon(Icons.money),
          errorText: err == null || err.isEmpty ? null : err,
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Pal.navy, width: 2)),
        ),
      ),
      const SizedBox(height: 8),
      Wrap(spacing: 6, runSpacing: 0, children: [
        chip('Exact', _net),
        for (final v in rounded) chip(Constants.formatNumber(v), v),
      ]),
      const SizedBox(height: 8),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: ok ? const Color(0xFFE6F4EA) : const Color(0xFFF1F4F8), borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          Expanded(child: Text('Monnaie à rendre', style: TextStyle(color: ok ? const Color(0xFF14532D) : Pal.muted, fontSize: 14))),
          Text('${Constants.formatNumber(monnaie)} F',
              key: const ValueKey('encaissement-monnaie'),
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: ok ? const Color(0xFF14532D) : Pal.muted)),
        ]),
      ),
    ];
  }

  Widget _otherView(PaymentMethod m) {
    final qr = _actions.qrFor(m.id)?.qrCode;
    return Container(
      key: _cleVueMode,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: Pal.line)),
      child: Column(children: [
        if (qr != null) ...[
          SizedBox(
            key: const ValueKey('encaissement-qr'),
            width: 150,
            height: 150,
            child: Image.memory(qr, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Center(child: Text('QR illisible'))),
          ),
          const SizedBox(height: 8),
          const Text('Faites scanner ce QR au client', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w600, color: Pal.ink)),
        ] else
          Text('Encaissez le montant par ${m.name}, puis validez.', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w600, color: Pal.ink)),
        const SizedBox(height: 2),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          ModePaiementLogo(modeId: m.id, libelle: m.name, size: 28),
          const SizedBox(width: 8),
          Flexible(child: Text('${m.name} · ${Constants.formatNumber(_net)} F', textAlign: TextAlign.center, style: const TextStyle(color: Pal.muted))),
        ]),
        // B3 : QR du montant exact, confirmation automatique, puis encaissement comme d'habitude.
        if (_opMobile(m) case final op?)
          _boutonQr(op, 'pm-qr-unique', () async {
            final p = await _payerParQr(op, null);
            if (p != null && mounted) await _validate(m, confirmer: false);
          }),
      ]),
    );
  }

  Widget _printRow() => Container(
        padding: const EdgeInsets.fromLTRB(4, 2, 4, 2),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: Pal.line)),
        child: Row(children: [
          Expanded(
            child: InkWell(
              onTap: _busy ? null : () => setState(() => _print = !_print),
              child: Row(children: [
                Checkbox(
                  key: const ValueKey('encaissement-imprimer'),
                  value: _print,
                  activeColor: Pal.navy,
                  onChanged: _busy ? null : (v) => setState(() => _print = v ?? false),
                ),
                const Flexible(child: Text('Imprimer le ticket', style: TextStyle(fontSize: 14.5, color: Pal.ink))),
              ]),
            ),
          ),
          if (_print) ...[
            IconButton(
              tooltip: 'Moins de copies',
              onPressed: _busy || _copies <= 1 ? null : () => setState(() => _copies--),
              icon: const Icon(Icons.remove_circle_outline),
            ),
            Text('$_copies', key: const ValueKey('encaissement-copies'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            IconButton(
              tooltip: 'Plus de copies',
              onPressed: _busy || _copies >= _maxCopies ? null : () => setState(() => _copies++),
              icon: const Icon(Icons.add_circle_outline),
            ),
          ],
        ]),
      );

  Widget _bottom(List<PaymentMethod> methods, PaymentMethod? method) {
    final guided = style == ListPresentation.guided;
    final back = OutlinedButton(
      style: outlineButton,
      onPressed: _busy ? null : () => Navigator.of(context).maybePop(),
      child: const Text('RETOUR'),
    );
    Widget content;
    if (_methods != null && methods.isEmpty) {
      content = Row(children: [
        Expanded(child: back),
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: ElevatedButton.icon(
            style: navyButton,
            onPressed: _openSettings,
            icon: const Icon(Icons.settings, size: 20),
            label: const FittedBox(fit: BoxFit.scaleDown, child: Text('OUVRIR LES RÉGLAGES')),
          ),
        ),
      ]);
    } else {
      final p = _multi;
      final cash = method?.id == '1';
      final ready = p != null ? !_busy && p.valide : method != null && !_busy && (!cash || _cashError == null);
      final panne = _failure?.panne ?? false;
      final label = _busy
          ? (_retrying ? 'VÉRIFICATION…' : 'VALIDATION…')
          : panne
              ? 'RÉESSAYER'
              : p != null
                  ? (p.nbRecus < p.lignes.length ? 'EN ATTENTE DES PAIEMENTS (${p.nbRecus}/${p.lignes.length})' : 'VALIDER L\'ENCAISSEMENT')
                  : widget.horsLigneNote != null
                      ? 'ENCAISSER EN ESPÈCES (PROVISOIRE)'
                      : (method == null || cash ? 'VALIDER L\'ENCAISSEMENT' : 'PAIEMENT REÇU — VALIDER');
      final main = ElevatedButton(
        key: const ValueKey('encaissement-valider'),
        style: guided ? amberButton : navyButton,
        onPressed: !ready
            ? null
            : p != null
                ? _validateMulti
                : () => _validate(method!),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (_busy) ...[
            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4)),
            const SizedBox(width: 10),
          ],
          Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(label))),
        ]),
      );
      content = panne ? Row(children: [Expanded(child: back), const SizedBox(width: 8), Expanded(flex: 2, child: main)]) : main;
      // 4.5.1 : compte sans droit de terminer une vente (profil prévente) : aucun bouton de validation.
      if (!DroitsVente.instance.terminerVente) {
        content = Row(children: [
          Expanded(child: back),
          const SizedBox(width: 8),
          const Expanded(
            flex: 2,
            child: Text(DroitsVente.messageReserve, key: ValueKey('encaissement-reserve'), style: TextStyle(color: Pal.muted)),
          ),
        ]);
      }
    }
    return Material(
      color: Colors.white,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: SizedBox(height: 54, width: double.infinity, child: content),
        ),
      ),
    );
  }
}

/// Bandeau d'avertissement (ambre) ou d'erreur (rouge) avec action éventuelle.
class _Notice extends StatelessWidget {
  final IconData icon;
  final String text;
  final bool error;
  final String? action;
  final VoidCallback? onAction;
  const _Notice({super.key, required this.icon, required this.text, this.error = false, this.action, this.onAction});

  @override
  Widget build(BuildContext context) {
    final bg = error ? const Color(0xFFFDECEC) : const Color(0xFFFFF4E0);
    final border = error ? const Color(0xFFF5C2C2) : const Color(0xFFF5D08A);
    final fg = error ? const Color(0xFF7F1D1D) : const Color(0xFF7C2D12);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12), border: Border.all(color: border)),
      child: Row(children: [
        Icon(icon, color: fg, size: 20),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: TextStyle(color: fg, fontSize: 13.5))),
        if (action != null)
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(64, 44), foregroundColor: Pal.navy, textStyle: const TextStyle(fontWeight: FontWeight.bold)),
            onPressed: onAction,
            child: Text(action!),
          ),
      ]),
    );
  }
}
