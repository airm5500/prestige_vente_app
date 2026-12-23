// lib/ventes/assurance/assurance_step_produits.dart
// Étape 3 : carte client permanente dans l'en-tête (client → ayant droit, TP avec taux et bon,
// « ✎ Couverture »), champ de scan (brique commune), panier comme la Pré-vente (cartes A / lignes B /
// bandes C ; ancien panier gardé si la relecture échoue), bandeau d'état et pied fixe : répartition
// toujours visible (Total, part de chaque TP, Part client ; « Calcul… » pendant le recalcul automatique),
// « PRÉVENTE » et « ENCAISSER X F » / « VALIDER (0 F) », désactivés tant que le net n'est pas à jour.
import 'package:prestige_vente_app/ventes/common/remise_vente.dart';
import 'package:flutter/material.dart';
import 'package:prestige_vente_app/api/models/product.dart';
import 'package:prestige_vente_app/utils/constants.dart';
import 'package:prestige_vente_app/ventes/assurance/assurance_controller.dart';
import 'package:prestige_vente_app/ventes/assurance/assurance_frame.dart';
import 'package:prestige_vente_app/ventes/common/vente_layout.dart';
import 'package:prestige_vente_app/ventes/common/vente_product_search.dart';
import 'package:prestige_vente_app/ventes/prevente/vente_cart.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:provider/provider.dart';
import 'package:prestige_vente_app/droits/droits_vente.dart';
import 'package:prestige_vente_app/ventes/core/taux_affiches.dart';
import 'package:prestige_vente_app/api/models/sale.dart';
import 'package:prestige_vente_app/ventes/assurance/prise_en_charge_panel.dart';
import 'package:prestige_vente_app/ventes/common/vente_dialogs.dart' show LigneSupplement;

class AssuranceStepProduits extends StatefulWidget {
  /// Présentation et en-tête communs.
  final AssuranceFrame frame;
  final Future<bool> Function(ProductSearchResult product, int qty) addProduct;
  final VoidCallback onPrevente;
  final VoidCallback onValider;

  /// Fin de vente en cours (boutons et saisie bloqués).
  final bool paying;

  /// Hors ligne : terminer sur l'appareil une vente commencée en ligne.
  final VoidCallback? onTerminerHorsLigne;
  const AssuranceStepProduits({
    super.key,
    required this.frame,
    required this.addProduct,
    required this.onPrevente,
    required this.onValider,
    required this.paying,
    this.onTerminerHorsLigne,
  });

  @override
  State<AssuranceStepProduits> createState() => AssuranceStepProduitsState();
}

class AssuranceStepProduitsState extends State<AssuranceStepProduits> {
  final _searchKey = GlobalKey<VenteProductSearchState>();

  /// Stock connu à l'ajout (produits ajoutés sur cet appareil) : signale un stock dépassé / forcé.
  final Map<String, int> _stockOf = {};

  void focusSearch() => _searchKey.currentState?.requestFocus();

  Future<bool> _add(ProductSearchResult product, int qty) {
    _stockOf[product.lgFAMILLEID] = product.intNUMBERAVAILABLE;
    return widget.addProduct(product, qty);
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.frame;
    final c = context.watch<AssuranceController>();
    final locked = widget.paying || c.finished;
    final split = venteSplit(context); // tablette paysage : client et recherche à gauche, panier à droite
    final search = VenteProductSearch(
      key: _searchKey,
      search: c.searchProducts,
      pageSearch: c.searchPage,
      visible: c.visibleProduct,
      addProduct: _add,
      enabled: !locked,
      onDark: !f.compact && !split,
      padding: f.compact || split ? EdgeInsets.zero : null,
    );
    final card = AssuranceClientCard(controller: c, onDark: !f.compact && !split, onCouverture: locked ? null : c.returnToCouverture);
    final ref = c.reference;
    final n = c.items.length;
    final hl = c.panierHorsLigne;
    final subtitle = hl != null
        ? '${hl.label} · prévente hors ligne · $n article${n > 1 ? 's' : ''}'
        : c.venteId == null
            ? 'Nouvelle vente'
            : '${ref.isEmpty ? 'Vente en cours' : 'Réf. $ref'} · $n article${n > 1 ? 's' : ''}';
    return f.scaffold(
      step: 2,
      title: 'Produits',
      subtitle: subtitle,
      header: split ? const [] : [card, search],
      compactHeader: split ? const [] : [card, search],
      wide: split,
      body: _body(c, locked, split ? [card, search] : null),
      bottom: _footer(c),
    );
  }

  /// Bandeau d'état et panier ; [side] (tablette paysage) : panneau de gauche.
  Widget _body(AssuranceController c, bool locked, List<Widget>? side) {
    final f = widget.frame;
    final cart = LayoutBuilder(
        builder: (context, box) => Column(children: [
          // Bandeau d'état : au plus la moitié de la hauteur (petits écrans), le panier reste visible.
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: box.maxHeight / 2),
            child: SingleChildScrollView(child: AssuranceStatusBanner(controller: c, onTerminerHorsLigne: locked ? null : widget.onTerminerHorsLigne)),
          ),
          // 4.14.0 : remise de la vente (en ligne, vente créée, compte autorisé) ; masquée clavier ouvert.
          if ((c.remiseDisponible || c.remiseId != null) && MediaQuery.viewInsetsOf(context).bottom == 0)
            RemiseVenteZone(hote: c, enabled: !locked),
          Expanded(
            child: VenteCartList(
              source: CartSource(
                items: c.items,
                cartError: c.cartError,
                hasVente: c.venteId != null || c.horsLigne,
                busy: c.busy,
                locked: locked,
                reload: c.reload,
                updateLine: c.updateLine,
                removeLine: c.removeLine,
                // 5.20.0 : prix et taux de référence, seulement si la fonction est active (sinon : panier d'avant).
                sousLigne: c.prixReferenceActif ? c.resumePriseEnCharge : null,
                supplement: c.prixReferenceActif ? (item) => _priseEnCharge(c, item) : null,
                // 5.21.0 : répartition entre assurances rendue par le serveur (`parts`), sinon rien.
                repartition: c.prixReferenceActif ? (item) => _repartition(c, item) : null,
              ),
              onDone: focusSearch,
              style: f.style,
              stockOf: _stockOf,
            ),
          ),
        ]),
    );
    return side == null ? cart : VenteSplitBody(panelKey: const ValueKey('assurance-panneau-client'), side: side, main: cart);
  }

  /// 5.21.0 — répartition d'une ligne (montants du serveur, mis en forme seulement).
  List<LigneRepartitionPanier> _repartition(AssuranceController c, SaleItemDetail item) => [
        for (final l in c.repartitionDe(item)) (tpId: l.tpId, nom: l.nom, montants: l.montants, plafonne: l.plafonne),
      ];

  /// 5.20.0 — action « Prise en charge » de la fenêtre « Modifier » (désactivée hors ligne).
  LigneSupplement? _priseEnCharge(AssuranceController c, SaleItemDetail item) {
    if (!c.priseEnChargeProposee(item)) return null;
    return LigneSupplement(
      label: 'Prise en charge',
      icon: Icons.health_and_safety_outlined,
      indisponible: c.priseEnChargeIndisponible,
      ouvrir: () async {
        if (!mounted) return;
        await showPriseEnChargePanel(context, c, item.lgPREENREGISTREMENTDETAILID);
      },
    );
  }

  Widget _split(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 1),
        child: Row(children: [
          Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: Pal.muted))),
          const SizedBox(width: 6),
          Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Pal.ink)),
        ]),
      );

  Widget _footer(AssuranceController c) => ListenableBuilder(listenable: DroitsVente.instance, builder: (_, __) => _pied(c));

  Widget _pied(AssuranceController c) {
    final f = widget.frame;
    final s = c.summary;
    final upToDate = c.netUpToDate;
    final reason = c.hasCart && !c.finished ? c.finishBlockedReason : null;
    final enabled = c.canFinish && !widget.paying && !c.finished;
    String amount(int v) => !c.hasCart ? '0 F' : (upToDate ? '${Constants.formatNumber(v)} F' : (c.busy ? 'Calcul…' : '—'));
    final net = upToDate && s != null ? s.montantNet : null;
    final tauxVente = tauxAffiches([for (final tp in c.activeTiersPayants) tp.taux]);
    int partOf(String compteTp) => s?.tierspayants.where((t) => t.compteTp == compteTp).firstOrNull?.tpnet ?? 0;
    final valider = net == 0 ? 'VALIDER (0 F)' : (net == null ? 'ENCAISSER' : 'ENCAISSER ${Constants.formatNumber(net)} F');
    final hl = c.horsLigne;
    final est = hl ? ' (estimé)' : '';
    return AssuranceBottomBar(children: [
      // Répartition toujours visible (net recalculé automatiquement) : Total et part de chaque TP à gauche,
      // part client en grand à droite.
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          flex: 3,
          child: Column(key: const ValueKey('assurance-repartition'), mainAxisSize: MainAxisSize.min, children: [
            _split('Total$est', amount(s?.montant ?? 0)),
            // 5.1.0 : taux de CETTE vente plafonnés à 100 % au total, comme le web (80 % + 30 % → 80 % + 20 %).
            for (final (i, tp) in c.activeTiersPayants.indexed)
              _split('${tp.tpFullName} (${tauxVente[i]} %)$est', amount(partOf(tp.compteTp))),
          ]),
        ),
        const SizedBox(width: 14),
        Expanded(
          flex: 2,
          child: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              if (c.busy)
                const Padding(padding: EdgeInsets.only(right: 6), child: SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2))),
              Flexible(child: Text(hl ? 'Part client (estimée)' : 'Part client', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: Pal.muted))),
            ]),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(amount(s?.montantNet ?? 0),
                  key: const ValueKey('assurance-net'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Pal.ink)),
            ),
          ]),
        ),
      ]),
      // Raison du blocage (sauf si un bandeau « Réessayer » l'explique déjà).
      if (reason != null && !c.busy && c.cartError == null && c.netError == null)
        Row(children: [
          Expanded(child: Text(reason, style: TextStyle(fontSize: 12, color: Colors.red.shade700))),
          if (!upToDate && c.hasCart)
            TextButton(style: TextButton.styleFrom(minimumSize: const Size(0, 40)), onPressed: c.reload, child: const Text('Réessayer')),
        ]),
      const SizedBox(height: 8),
      if (hl)
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            key: const ValueKey('assurance-hl-prevente'),
            style: f.mainButton.copyWith(minimumSize: const WidgetStatePropertyAll(Size(0, 50))),
            onPressed: enabled ? widget.onPrevente : null,
            icon: const Icon(Icons.bookmark_add_outlined, size: 20),
            label: const FittedBox(fit: BoxFit.scaleDown, child: Text('ENREGISTRER (PRÉVENTE PROVISOIRE)')),
          ),
        )
      else
      Row(children: [
        Expanded(
          flex: 2,
          child: Tooltip(
            message: 'Enregistrer en prévente',
            child: OutlinedButton.icon(
              key: const ValueKey('assurance-prevente'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 50),
                foregroundColor: Pal.navy,
                side: BorderSide(color: enabled ? Pal.navy : Pal.line, width: 1.5),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              onPressed: enabled ? widget.onPrevente : null,
              icon: const Icon(Icons.bookmark_add_outlined, size: 20),
              label: const FittedBox(fit: BoxFit.scaleDown, child: Text('PRÉVENTE')),
            ),
          ),
        ),
        // 4.5.1 : « ENCAISSER » / « VALIDER (0 F) » seulement avec le droit de terminer une vente.
        if (DroitsVente.instance.terminerVente) ...[
        const SizedBox(width: 8),
        Expanded(
          flex: 3,
          child: ElevatedButton.icon(
            key: const ValueKey('assurance-valider'),
            style: f.mainButton.copyWith(
              minimumSize: const WidgetStatePropertyAll(Size(0, 50)),
              padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 8)),
            ),
            onPressed: enabled ? widget.onValider : null,
            icon: Icon(net == 0 ? Icons.check_circle : Icons.point_of_sale, size: 20),
            label: FittedBox(fit: BoxFit.scaleDown, child: Text(valider)),
          ),
        ),
        ],
      ]),
      if (!hl && !DroitsVente.instance.terminerVente)
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text(DroitsVente.messageReserve, key: ValueKey('assurance-encaissement-reserve'), style: TextStyle(fontSize: 12, color: Pal.muted)),
        ),
    ]);
  }
}
