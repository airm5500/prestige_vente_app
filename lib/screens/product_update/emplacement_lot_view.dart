// lib/screens/product_update/emplacement_lot_view.dart
// 5.12.0 (17/12/2026) : menu Mise à jour Emplacement, mode « Par emplacement ».
// 1. On choisit l'emplacement cible (liste du serveur, recherche au clavier).
// 2. On ajoute les produits : douchette (CIP, EAN, DataMatrix GS1 : recherche produit commune, PagedProductSearch),
//    appareil photo, ou recherche au clavier (lettres et chiffres). Le champ garde le focus après chaque ajout :
//    on scanne ou on tape le suivant sans toucher l'écran. Un doublon n'est pas ajouté (signalé).
// 3. « Valider » (confirmation) met les produits à jour UN PAR UN (route existante), avec progression et statut par
//    ligne ; une erreur ne bloque pas les suivants ; les lignes réussies quittent la liste, les autres restent.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:prestige_vente_app/accueil/recherche_globale_screen.dart' show CodeScanner, scannerParDefaut;
import 'package:prestige_vente_app/api/models/product.dart';
import 'package:prestige_vente_app/api/models/rayon.dart';
import 'package:prestige_vente_app/providers/product_update_provider.dart';
import 'package:prestige_vente_app/screens/product_update/emplacement_lot.dart';
import 'package:prestige_vente_app/ventes/core/product_lookup.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:prestige_vente_app/widgets/product_paging.dart';
import 'package:provider/provider.dart';

/// Les deux modes du menu Mise à jour Emplacement.
enum ModeEmplacement { parProduit, parEmplacement }

/// Choix du mode, en tête d'écran (pastilles blanches sur fond bleu, ou claires en présentation B).
class ModeEmplacementChoix extends StatelessWidget {
  final ModeEmplacement value;

  /// null : choix bloqué (envoi en cours).
  final ValueChanged<ModeEmplacement>? onChanged;
  final bool dark;
  const ModeEmplacementChoix({super.key, required this.value, required this.onChanged, required this.dark});

  static const libelles = {
    ModeEmplacement.parProduit: 'Produit → emplacement',
    ModeEmplacement.parEmplacement: 'Par emplacement',
  };

  @override
  Widget build(BuildContext context) {
    final fond = dark ? Colors.white.withValues(alpha: 0.14) : Pal.page;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: fond, borderRadius: BorderRadius.circular(12), border: dark ? null : Border.all(color: Pal.line)),
      child: Row(children: [
        for (final m in ModeEmplacement.values)
          Expanded(
            child: Semantics(
              selected: m == value,
              button: true,
              child: Material(
                color: m == value ? (dark ? Colors.white : Pal.navy) : Colors.transparent,
                borderRadius: BorderRadius.circular(9),
                child: InkWell(
                  key: ValueKey('mode_${m.name}'),
                  borderRadius: BorderRadius.circular(9),
                  canRequestFocus: false, // le champ de scan garde le focus
                  onTap: onChanged == null || m == value ? null : () => onChanged!(m),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 40),
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        child: Text(
                          libelles[m]!,
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: m == value ? (dark ? Pal.navy : Colors.white) : (dark ? Colors.white : Pal.ink),
                            fontWeight: m == value ? FontWeight.w600 : FontWeight.w500,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Écran du mode « Par emplacement » (le lot appartient à l'écran parent : changer de mode ne le perd pas).
class EmplacementLotView extends StatefulWidget {
  final ListPresentation style;
  final ValueChanged<ListPresentation> onStyle;
  final LotEmplacement lot;

  /// Choix du mode (en tête), bloqué pendant l'envoi.
  final Widget Function({required bool dark, required bool enabled}) modeChoix;

  /// État du chargement des emplacements (géré par l'écran parent).
  final bool rayonsLoading;
  final bool rayonsFailed;
  final VoidCallback onReloadRayons;

  /// Appareil photo (tests : faux scanner).
  final CodeScanner? scanner;

  const EmplacementLotView({
    super.key,
    required this.style,
    required this.onStyle,
    required this.lot,
    required this.modeChoix,
    required this.rayonsLoading,
    required this.rayonsFailed,
    required this.onReloadRayons,
    this.scanner,
  });

  @override
  State<EmplacementLotView> createState() => _EmplacementLotViewState();
}

enum _TonMessage { info, ok, alerte, erreur }

class _EmplacementLotViewState extends State<EmplacementLotView> {
  final _rayonQ = TextEditingController();
  final _rayonFocus = FocusNode(debugLabel: 'lot_rayon');
  final _saisie = TextEditingController();
  final _saisieFocus = FocusNode(debugLabel: 'lot_saisie');
  Timer? _debounce;

  /// Codes validés (Entrée de la douchette) en attente : traités dans l'ordre, aucun n'est perdu si on scanne vite.
  final _file = <String>[];
  bool _traitement = false;
  bool _recherche = false;
  bool _resultats = false; // liste de résultats d'une recherche au clavier affichée
  bool _confirmation = false; // garde contre le double envoi (confirmation comprise)
  String? _message;
  _TonMessage _ton = _TonMessage.info;

  LotEmplacement get lot => widget.lot;
  ProductUpdateProvider get _provider => Provider.of<ProductUpdateProvider>(context, listen: false);

  @override
  void initState() {
    super.initState();
    lot.addListener(_lotChange);
    _saisie.addListener(_onSaisie);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _provider.lotSearch.clear();
      _focusEtape();
    });
  }

  @override
  void didUpdateWidget(covariant EmplacementLotView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lot != lot) {
      oldWidget.lot.removeListener(_lotChange);
      lot.addListener(_lotChange);
    }
  }

  @override
  void dispose() {
    lot.removeListener(_lotChange);
    _debounce?.cancel();
    _rayonQ.dispose();
    _rayonFocus.dispose();
    _saisie.dispose();
    _saisieFocus.dispose();
    super.dispose();
  }

  void _lotChange() {
    if (mounted) setState(() {});
  }

  /// Focus du champ de l'étape en cours : emplacement à choisir, sinon scan / recherche produit.
  void _focusEtape() {
    if (!mounted) return;
    final node = lot.cible == null ? _rayonFocus : _saisieFocus;
    node.canRequestFocus = true;
    node.requestFocus();
  }

  // ---------------------------------------------------------------- étape 1 : emplacement cible

  List<Rayon> get _rayonsFiltres => filtrerRayons(_provider.rayons, _rayonQ.text);

  void _choisirRayon(Rayon r) {
    lot.choisirCible(r);
    _rayonQ.clear();
    setState(() => _message = null); // la carte « Emplacement cible » suffit
    WidgetsBinding.instance.addPostFrameCallback((_) => _focusEtape());
  }

  void _changerRayon() {
    if (lot.envoi) return;
    _annulerRecherche();
    lot.oublierCible();
    setState(() => _message = null);
    WidgetsBinding.instance.addPostFrameCallback((_) => _focusEtape());
  }

  // ---------------------------------------------------------------- étape 2 : produits

  void _dire(String m, _TonMessage ton) {
    _message = m;
    _ton = ton;
  }

  void _annulerRecherche() {
    _debounce?.cancel();
    _provider.lotSearch.clear();
    _resultats = false;
    _recherche = false;
  }

  /// Frappe au clavier (ou douchette sans touche Entrée) : recherche après une courte pause.
  void _onSaisie() {
    _debounce?.cancel();
    final q = nettoyerSaisieLot(_saisie.text);
    if (q.isEmpty) {
      // Champ vidé : la liste d'une recherche au clavier disparaît ; les codes scannés en file continuent.
      if (!_traitement && (_resultats || _recherche)) setState(_annulerRecherche);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 500), () {
      if (!mounted || _traitement) return;
      final actuel = nettoyerSaisieLot(_saisie.text);
      if (actuel.length < 3) return;
      _chercher(actuel, auto: true);
    });
  }

  /// Entrée (clavier ou douchette) : un code est retiré du champ et mis en file (scans rapides), un texte est cherché.
  void _onEntree(String raw) {
    _debounce?.cancel();
    final q = nettoyerSaisieLot(raw);
    if (q.isEmpty) {
      _saisieFocus.requestFocus();
      return;
    }
    if (q.length < 3) {
      setState(() => _dire('Saisissez au moins 3 caractères.', _TonMessage.alerte));
      _saisieFocus.requestFocus();
      return;
    }
    if (ProductLookup.looksLikeCode(q)) {
      _enFile(q); // d'abord : la file est marquée « en cours » avant que le champ vidé ne soit écouté
      _saisie.clear(); // prêt pour le code suivant
    } else {
      _chercher(q, auto: false);
    }
    _saisieFocus.requestFocus();
  }

  Future<void> _enFile(String code) async {
    _file.add(code);
    if (_traitement) return;
    setState(() => _traitement = true);
    try {
      while (_file.isNotEmpty && mounted) {
        final c = _file.removeAt(0);
        await _chercher(c, auto: false, code: true);
      }
    } finally {
      if (mounted) setState(() => _traitement = false);
    }
  }

  /// Recherche [q] : produit unique trouvé par son code (ou Entrée sur un seul résultat) → ajouté ; plusieurs →
  /// liste à toucher ; aucun → message, champ prêt pour le suivant.
  Future<void> _chercher(String q, {required bool auto, bool code = false}) async {
    final search = _provider.lotSearch;
    setState(() {
      _recherche = true;
      _resultats = false;
      _dire('Recherche de « $q »…', _TonMessage.info);
    });
    var frais = await search.run(q, asCode: code ? true : null);
    // Recherche au clavier remplacée par un scan (ou l'inverse) : le scan est relancé, la frappe abandonnée.
    if (!frais && code && mounted) frais = await search.run(q, asCode: true);
    if (!mounted || !frais) return;
    setState(() => _recherche = false);
    if (search.error != null) {
      setState(() => _dire('Recherche impossible : ${search.error}', _TonMessage.erreur));
      _garderSaisie(code);
      return;
    }
    final items = search.items;
    if (items.isEmpty) {
      setState(() => _dire(search.notFound ?? 'Aucun produit trouvé pour « $q ».', _TonMessage.alerte));
      _garderSaisie(code);
      return;
    }
    if (items.length == 1 && (code || search.byCode || !auto)) {
      // Code de la file : le champ contient peut-être déjà le code suivant (douchette), il n'est pas vidé.
      _ajouter(items.first, viderChamp: !code);
      return;
    }
    setState(() {
      _resultats = true;
      _dire('${search.showCount ? search.countLabel : items.length} résultats : touchez le produit à ajouter.', _TonMessage.info);
    });
  }

  /// Après un échec : le texte saisi reste sélectionné (le scan suivant le remplace), focus gardé.
  void _garderSaisie(bool code) {
    if (!code) _saisie.selection = TextSelection(baseOffset: 0, extentOffset: _saisie.text.length);
    _saisieFocus.requestFocus();
  }

  void _ajouter(ProductSearchResult p, {required bool viderChamp}) {
    final nom = p.strNAME.trim().isEmpty ? p.intCIP : p.strNAME.trim();
    final r = lot.ajouter(p);
    setState(() {
      switch (r) {
        case AjoutLot.ajoute:
          _dire('Ajouté : $nom', _TonMessage.ok);
        case AjoutLot.doublon:
          _dire('Déjà dans la liste : $nom (non ajouté une 2ᵉ fois)', _TonMessage.alerte);
        case AjoutLot.sansIdentifiant:
          _dire('$nom : produit sans identifiant Prestige, non ajouté.', _TonMessage.erreur);
        case AjoutLot.envoiEnCours:
          _dire('Envoi en cours : patientez avant d\'ajouter un produit.', _TonMessage.alerte);
      }
      if (viderChamp) _annulerRecherche();
      _resultats = false;
    });
    if (viderChamp) _saisie.clear();
    _saisieFocus.canRequestFocus = true;
    _saisieFocus.requestFocus(); // on scanne ou on tape le suivant sans toucher l'écran
  }

  Future<void> _camera() async {
    final scanner = widget.scanner ?? scannerParDefaut;
    final code = await scanner(context);
    if (!mounted) return;
    if (code != null && code.trim().isNotEmpty) {
      final q = nettoyerSaisieLot(code);
      if (q.length >= 3) _enFile(q);
    }
    _saisieFocus.requestFocus();
  }

  // ---------------------------------------------------------------- étape 3 : validation

  Future<void> _valider() async {
    if (_confirmation || !lot.peutValider) return; // pas de double envoi
    final cible = lot.cible!;
    final n = lot.nombre;
    setState(() => _confirmation = true);
    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Text('Mettre ${nProduits(n)} dans ${cible.libelle} ?'),
          content: const Text('Les produits sont mis à jour l\'un après l\'autre. Une erreur sur un produit n\'arrête pas les suivants.'),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Annuler')),
            ElevatedButton(style: navyButton, onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Mettre à jour')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      setState(_annulerRecherche);
      final provider = _provider;
      final resume = await lot.valider(provider.majEmplacementLot);
      if (resume == null || !mounted) return;
      setState(() => _dire(texteResume(resume).split('\n').first, resume.erreurs == 0 ? _TonMessage.ok : _TonMessage.alerte));
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          icon: Icon(resume.erreurs == 0 ? Icons.check_circle : Icons.error_outline,
              color: resume.erreurs == 0 ? Pal.green : const Color(0xFFB42318), size: 36),
          title: Text(resume.erreurs == 0 ? 'Mise à jour terminée' : 'Terminé avec des erreurs'),
          content: Text(texteResume(resume)),
          actions: [ElevatedButton(style: navyButton, onPressed: () => Navigator.of(ctx).pop(), child: const Text('OK'))],
        ),
      );
    } finally {
      _confirmation = false;
      if (mounted) {
        setState(() {}); // « Valider » réactivé
        WidgetsBinding.instance.addPostFrameCallback((_) => _focusEtape());
      }
    }
  }

  Future<void> _quitter() async {
    if (lot.envoi) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Mise à jour en cours : patientez jusqu\'à la fin.')));
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Quitter sans valider ?'),
        content: Text('${nProduits(lot.nombre)} de la liste ne ${lot.nombre <= 1 ? 'sera' : 'seront'} pas mis à jour.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Rester')),
          TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Quitter')),
        ],
      ),
    );
    if (ok == true && mounted) {
      lot.vider();
      Navigator.of(context).maybePop();
    }
  }

  // ---------------------------------------------------------------- affichage

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ProductUpdateProvider>();
    final cible = lot.cible;
    final style = widget.style;
    final etape = cible == null ? 0 : (lot.envoi ? 2 : 1);
    Widget entete(bool dark) => Column(mainAxisSize: MainAxisSize.min, children: [
          widget.modeChoix(dark: dark, enabled: !lot.envoi && !_confirmation),
          const SizedBox(height: 8),
          cible == null ? _champRayon(dark) : _champSaisie(dark),
        ]);
    return PopScope(
      canPop: !lot.envoi && lot.nombre == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _quitter();
      },
      child: PresentationScaffold(
        style: style,
        title: 'Mise à jour Emplacement',
        subtitle: style == ListPresentation.dashboard
            ? (cible == null ? 'Choisissez l\'emplacement cible' : 'Scannez ou recherchez les produits')
            : null,
        actions: (c) => [PresentationMenuButton(value: style, onChanged: widget.onStyle, color: c)],
        steps: StepsBar(active: etape, steps: const [
          (title: 'Emplacement', detail: 'dans la liste', onTap: null),
          (title: 'Produits', detail: 'scan ou clavier', onTap: null),
          (title: 'Validation', detail: 'un par un', onTap: null),
        ]),
        header: [entete(true)],
        compactHeader: [entete(false)],
        clavierCompact: true, // clavier ouvert : en-tête réduit, « Valider » au-dessus du clavier, focus gardé
        body: Column(children: [
          if (_recherche || (provider.isLoading && cible == null)) const LinearProgressIndicator(minHeight: 2),
          if (widget.rayonsFailed && !widget.rayonsLoading && cible == null) _erreurRayons(),
          Expanded(child: cible == null ? _listeRayons(provider) : _etapeProduits(provider, cible)),
        ]),
        bottomNavigationBar: cible == null ? null : _barreValider(),
      ),
    );
  }

  InputDecoration _deco({required bool dark, required String hint, required IconData icon, List<Widget> suffix = const []}) =>
      InputDecoration(
        hintText: hint,
        prefixIcon: Icon(icon),
        filled: true,
        fillColor: dark ? Colors.white : Pal.page,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
        suffixIcon: suffix.isEmpty ? null : Row(mainAxisSize: MainAxisSize.min, children: suffix),
      );

  Widget _champRayon(bool dark) => TextField(
        key: const ValueKey('lot_champ_rayon'),
        controller: _rayonQ,
        focusNode: _rayonFocus,
        autocorrect: false,
        enableSuggestions: false,
        textInputAction: TextInputAction.search,
        decoration: _deco(dark: dark, hint: 'Rechercher l\'emplacement cible', icon: Icons.shelves, suffix: [
          if (_rayonQ.text.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.clear),
              tooltip: 'Effacer',
              onPressed: () {
                _rayonQ.clear();
                setState(() {});
                _rayonFocus.requestFocus();
              },
            ),
        ]),
        onChanged: (_) => setState(() {}),
        // Entrée : un seul emplacement correspond → choisi.
        onSubmitted: (_) {
          final l = _rayonsFiltres;
          if (l.length == 1) {
            _choisirRayon(l.first);
          } else {
            _rayonFocus.requestFocus();
          }
        },
        onEditingComplete: () {}, // Entrée ne retire pas le focus
      );

  Widget _champSaisie(bool dark) => TextField(
        key: const ValueKey('lot_champ_saisie'),
        controller: _saisie,
        focusNode: _saisieFocus,
        enabled: true, // jamais désactivé : le focus n'est jamais perdu (même pendant l'envoi)
        readOnly: lot.envoi,
        autocorrect: false,
        enableSuggestions: false,
        inputFormatters: lotSaisieFormatters,
        textInputAction: TextInputAction.search,
        decoration: _deco(dark: dark, hint: 'Scanner ou rechercher un produit (CIP, nom)', icon: Icons.qr_code_scanner, suffix: [
          if (_saisie.text.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.clear),
              tooltip: 'Effacer',
              onPressed: () {
                _saisie.clear();
                setState(_annulerRecherche);
                _saisieFocus.requestFocus();
              },
            ),
          IconButton(icon: const Icon(Icons.photo_camera_outlined), tooltip: 'Scanner avec l\'appareil photo', onPressed: lot.envoi ? null : _camera),
        ]),
        onSubmitted: lot.envoi ? null : _onEntree,
        onEditingComplete: () {}, // Entrée (douchette) ne retire pas le focus
      );

  Widget _erreurRayons() => Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          decoration: BoxDecoration(
            color: const Color(0xFFFDECEC),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFF5C2C2)),
          ),
          child: Row(children: [
            const Icon(Icons.cloud_off, color: Color(0xFFB42318)),
            const SizedBox(width: 10),
            const Expanded(
              child: Text('Impossible de charger la liste des emplacements. Vérifiez la connexion au serveur.',
                  style: TextStyle(color: Color(0xFF7A1A12), fontSize: 13)),
            ),
            TextButton(onPressed: widget.onReloadRayons, child: const Text('Réessayer')),
          ]),
        ),
      );

  Widget _vide(IconData icon, String texte) => ListView(children: [_videContenu(icon, texte)]);

  Widget _videContenu(IconData icon, String texte) => Padding(
        padding: const EdgeInsets.all(32),
        child: Column(children: [
          Icon(icon, size: 56, color: Colors.grey.shade400),
          const SizedBox(height: 12),
          Text(texte, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, color: Pal.ink)),
        ]),
      );

  Widget _listeRayons(ProductUpdateProvider provider) {
    if (provider.rayons.where(rayonAssignable).isEmpty) {
      return _vide(Icons.shelves, widget.rayonsLoading || provider.isLoading ? 'Chargement des emplacements…' : 'Liste des emplacements indisponible.');
    }
    final l = _rayonsFiltres;
    if (l.isEmpty) return _vide(Icons.search_off, 'Aucun emplacement ne correspond à « ${_rayonQ.text.trim()} ».');
    final compact = widget.style == ListPresentation.compact;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text('Choisissez l\'emplacement cible (${l.length})', style: const TextStyle(fontSize: 13, color: Pal.muted)),
        ),
      ),
      Expanded(
        child: ListView.separated(
          padding: EdgeInsets.fromLTRB(compact ? 0 : 12, 6, compact ? 0 : 12, 16),
          itemCount: l.length,
          separatorBuilder: (_, __) => SizedBox(height: compact ? 0 : 6),
          itemBuilder: (context, i) {
            final r = l[i];
            final ligne = Row(children: [
              const Icon(Icons.shelves, color: Pal.muted, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(r.libelle, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Pal.ink)),
              ),
              const Icon(Icons.chevron_right, color: Pal.muted),
            ]);
            return InkWell(
              key: ValueKey('lot_rayon_${r.id}'),
              borderRadius: BorderRadius.circular(compact ? 0 : 16),
              canRequestFocus: false,
              onTap: () => _choisirRayon(r),
              child: compact
                  ? Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFEEF1F5)))),
                      child: ligne)
                  : SoftCard(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14), child: ligne),
            );
          },
        ),
      ),
    ]);
  }

  /// Carte de l'emplacement cible et bandeau : en tête de la liste, ils défilent avec elle (rien ne déborde, même
  /// en texte agrandi ou clavier ouvert).
  Widget _etapeProduits(ProductUpdateProvider provider, Rayon cible) {
    final haut = <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
        child: SoftCard(
          band: widget.style == ListPresentation.guided ? Pal.navy : null,
          padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
          child: Row(children: [
            const Icon(Icons.location_on, color: Pal.navy),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Emplacement cible', style: TextStyle(fontSize: 12, color: Pal.muted)),
                Text(cible.libelle,
                    key: const ValueKey('lot_cible'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Pal.ink)),
                Text('${nProduits(lot.nombre)} dans la liste', style: const TextStyle(fontSize: 12, color: Pal.muted)),
              ]),
            ),
            IconButton(
              icon: const Icon(Icons.edit_location_alt_outlined, color: Pal.navy),
              tooltip: 'Changer d\'emplacement',
              onPressed: lot.envoi ? null : _changerRayon,
            ),
          ]),
        ),
      ),
      if (_message != null) _bandeau(),
    ];
    return _resultats ? _listeResultats(provider, haut) : _listeLot(cible, haut);
  }

  Widget _bandeau() {
    final (fond, bord, texte, icone) = switch (_ton) {
      _TonMessage.ok => (const Color(0xFFE8F6EE), const Color(0xFFB7E2C6), const Color(0xFF0F5132), Icons.check_circle),
      _TonMessage.alerte => (const Color(0xFFFFF4E0), const Color(0xFFF5D9A6), const Color(0xFF7A4B00), Icons.warning_amber_rounded),
      _TonMessage.erreur => (const Color(0xFFFDECEC), const Color(0xFFF5C2C2), const Color(0xFF7A1A12), Icons.error_outline),
      _TonMessage.info => (const Color(0xFFEAF1FB), const Color(0xFFC9D9F1), Pal.ink, Icons.info_outline),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Semantics(
        liveRegion: true,
        child: Container(
          key: const ValueKey('lot_message'),
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(color: fond, borderRadius: BorderRadius.circular(12), border: Border.all(color: bord)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icone, color: texte, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(_message!,
                  maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: texte, fontSize: 13, fontWeight: FontWeight.w600)),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _listeResultats(ProductUpdateProvider provider, List<Widget> haut) {
    final search = provider.lotSearch;
    final items = search.items;
    final compact = widget.style == ListPresentation.compact;
    final footer = ProductPagingFooter.visibleFor(search);
    Future<void> suite() async {
      final f = search.loadMore();
      setState(() {});
      await f;
      if (mounted) setState(() {});
    }

    final avant = haut.length + 1; // en-tête, puis « 50 sur 120 »
    final list = ListView.builder(
      padding: const EdgeInsets.only(bottom: 16),
      itemCount: avant + items.length + (footer ? 1 : 0),
      itemBuilder: (context, j) {
        if (j < haut.length) return haut[j];
        if (j == haut.length) return Padding(padding: const EdgeInsets.only(top: 4), child: ProductPagingCount(search));
        final i = j - avant;
        if (i >= items.length) return ProductPagingFooter(search, onLoadMore: suite);
        final p = items[i];
        final deja = lot.ligneDe(p) != null;
        final place = p.strLIBELLEE.trim();
        final ligne = Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.strNAME.trim().isEmpty ? '—' : p.strNAME,
                  maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Pal.ink)),
              Text('CIP: ${p.intCIP} | Stock: ${p.intNUMBERAVAILABLE}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: Pal.muted)),
              Text(place.isEmpty ? 'Emplacement actuel inconnu' : 'Actuel : $place',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: Pal.muted)),
              if (deja) const Text('Déjà dans la liste', style: TextStyle(fontSize: 12, color: Color(0xFF7A4B00), fontWeight: FontWeight.w600)),
            ]),
          ),
          Icon(deja ? Icons.playlist_add_check : Icons.add_circle_outline, color: deja ? Pal.muted : Pal.navy),
        ]);
        final tuile = InkWell(
          key: ValueKey('lot_resultat_${cleProduit(p)}'),
          borderRadius: BorderRadius.circular(compact ? 0 : 16),
          canRequestFocus: false, // le champ de saisie garde le focus
          onTap: () => _ajouter(p, viderChamp: true),
          child: compact
              ? Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFEEF1F5)))),
                  child: ligne)
              : SoftCard(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12), child: ligne),
        );
        return compact ? tuile : Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 0), child: tuile);
      },
    );
    return ProductPagingScroll(search: search, onLoadMore: suite, child: list);
  }

  Widget _listeLot(Rayon cible, List<Widget> haut) {
    final lignes = lot.lignes;
    if (lignes.isEmpty) {
      return ListView(children: [
        ...haut,
        _videContenu(Icons.qr_code_scanner, 'Scannez les produits à ranger dans ${cible.libelle}, ou recherchez-les par nom ou CIP.'),
      ]);
    }
    final compact = widget.style == ListPresentation.compact;
    return ListView.builder(
      padding: EdgeInsets.only(top: compact ? 8 : 0, bottom: 16),
      itemCount: haut.length + lignes.length,
      itemBuilder: (context, j) {
        if (j < haut.length) return haut[j];
        final l = lignes[j - haut.length];
        final p = l.produit;
        final actuel = l.emplacementActuel;
        final dejaLa = actuel.isNotEmpty && actuel.toLowerCase() == cible.libelle.trim().toLowerCase();
        final Widget statut = switch (l.etat) {
          EtatLigneLot.attente => const Icon(Icons.inventory_2_outlined, color: Pal.muted),
          EtatLigneLot.envoi => const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4)),
          EtatLigneLot.ok => const Icon(Icons.check_circle, color: Pal.green),
          EtatLigneLot.erreur => const Icon(Icons.error, color: Color(0xFFB42318)),
        };
        final ligne = Row(children: [
          Semantics(label: _libelleEtat(l.etat), child: SizedBox(width: 28, child: Center(child: statut))),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.strNAME.trim().isEmpty ? '—' : p.strNAME,
                  maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Pal.ink)),
              Text('CIP: ${p.intCIP.trim().isEmpty ? '—' : p.intCIP}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: Pal.muted)),
              Text(actuel.isEmpty ? 'Emplacement actuel inconnu' : 'Actuel : $actuel',
                  maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: Pal.muted)),
              if (dejaLa) const Text('Déjà dans cet emplacement', style: TextStyle(fontSize: 12, color: Pal.muted, fontStyle: FontStyle.italic)),
              if (l.etat == EtatLigneLot.erreur && l.message != null)
                Text(l.message!, style: const TextStyle(fontSize: 13, color: Color(0xFFB42318), fontWeight: FontWeight.w600)),
            ]),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: 'Retirer',
            onPressed: lot.envoi
                ? null
                : () {
                    lot.retirer(l.cle);
                    _saisieFocus.requestFocus();
                  },
          ),
        ]);
        final enErreur = l.etat == EtatLigneLot.erreur;
        return Padding(
          key: ValueKey('lot_ligne_${l.cle}'),
          padding: compact ? EdgeInsets.zero : const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: compact
              ? Container(
                  padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                  decoration: BoxDecoration(
                    color: enErreur ? const Color(0xFFFDF3F2) : null,
                    border: const Border(bottom: BorderSide(color: Color(0xFFEEF1F5))),
                  ),
                  child: ligne)
              : SoftCard(
                  band: enErreur ? const Color(0xFFB42318) : null,
                  padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                  child: ligne),
        );
      },
    );
  }

  static String _libelleEtat(EtatLigneLot e) => switch (e) {
        EtatLigneLot.attente => 'À envoyer',
        EtatLigneLot.envoi => 'Envoi en cours',
        EtatLigneLot.ok => 'Mis à jour',
        EtatLigneLot.erreur => 'Erreur',
      };

  Widget _barreValider() {
    final envoi = lot.envoi;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (envoi)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ThinProgress(
                key: const ValueKey('lot_progression'),
                value: lot.total == 0 ? 0 : lot.traites / lot.total,
                left: 'Mise à jour…',
                right: '${lot.traites} / ${lot.total}',
              ),
            ),
          SizedBox(
            height: 52,
            width: double.infinity,
            child: ElevatedButton.icon(
              key: const ValueKey('lot_valider'),
              style: widget.style == ListPresentation.guided ? amberButton : navyButton,
              icon: envoi
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                  : const Icon(Icons.check_circle),
              onPressed: lot.peutValider && !_confirmation ? _valider : null,
              label: Text(
                envoi ? 'Envoi en cours…' : (lot.nombre == 0 ? 'Valider' : 'Valider (${lot.nombre})'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 17),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
