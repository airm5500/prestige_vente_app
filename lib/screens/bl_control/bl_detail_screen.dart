// lib/screens/bl_control/bl_detail_screen.dart
// Pointage d'un BL : scan / recherche dans l'en-tête, quantité comptée par ligne, rapport en bas (présentations A, B, C).
// 5.10.0 (demande 81) : à côté de la quantité comptée, quantité vendue (« -5 », rouge) et quantité entrée (« +3 »,
// vert) depuis la référence du stock comparé (paramètre « Comparaison »), si le serveur les donne et seulement si elles
// ne sont pas nulles ; relues à l'ouverture et pour la ligne traitée (lib/reception/mouvements_pointage.dart).
// 5.15.0 : ouverture de chaque BL en « Tous (Groupés) » (par emplacement) ; le rapport ouvert d'ici suit l'affichage.
// 5.17.0 : un même BL n'est pas ouvert sur deux terminaux (lib/reception/presence_bl.dart) : refus à l'ouverture si un
// autre terminal le tient (« Réessayer », « Retour », aucune saisie), signal toutes les 20 s au premier plan, lecture
// seule si un autre terminal plus ancien apparaît ; vérification impossible : pointage comme avant, avis discret.
// Consultation seule (toutes les lignes pointées sans droit de modifier) : aucune vérification.
// 5.22.0 (demande 88) : serveur qui annonce `reservationBl` : la garde réserve le BL au serveur (refus 409 avec le
// message du serveur, rendue en quittant l'écran) ; une quantité refusée à l'écriture (409 BL_OCCUPE) reste « non
// enregistrée » et le BL passe en lecture seule. Sans l'annonce : comme en 5.21.
// 5.19.0 (demandes du pharmacien du 22/12) :
//  - quantités vendue / entrée en PASTILLES sous la saisie (« Vendu 5 » rouge, « Entré 3 » vert, avec icône) au lieu de
//    « -5 » / « +3 » (BadgesMouvements, lib/reception/mouvements_pointage.dart) ;
//  - écarts qui se compensent peut-être (lib/reception/ecarts_compenses.dart) : « Peut-être confondu avec B (+1) » sous
//    la ligne ; le toucher fait défiler jusqu'à B (filtre et recherche levés si B est masqué) ;
//  - « Expliquer l'écart » sur une ligne en écart (motif, produit confondu, commentaire ; lib/reception/
//    explications_ecarts.dart) : seulement si la saisie est possible (droit de modifier le pointage, BL non tenu par
//    un autre terminal : verrou de la 5.17.0) ; le motif s'affiche sous la ligne.
// 5.23.0 (demande 89, serveur qui annonce `explicationsEcartsV2`) : sous le motif, l'auteur et l'heure rendus par le
//   serveur (« Par … · 22/12 21:05 ») ; explication refusée par le serveur (gardée sur le terminal) : « Non
//   enregistrée sur le serveur : <message du serveur> ». « Expliquer l'écart » reste permis sur un BL entré en stock
//   (droit de modifier le pointage, BL non réservé ailleurs). Sans V2 : affichage de la 5.22.
// 5.25.0 : une saisie de cet écran appartient à l'utilisateur qui l'a ouvert ([_auteurEcran], identifiant local) :
//   la quantité en cours enregistrée à la fermeture (et toute quantité envoyée d'ici) ne part que si cet utilisateur est
//   encore connecté ; sinon elle reste « non enregistrée » de son auteur. Quantités et explications d'un autre
//   utilisateur : « Saisie par un autre utilisateur : non envoyée » ; explication sans auteur (5.24 ou avant) : « Auteur
//   inconnu : non envoyée », « Envoyer… » après la confirmation « Envoyer sous votre nom ? ». Jamais de nom affiché.
import 'dart:async';
import 'dart:math' as math;

import 'package:prestige_vente_app/api/utilisateur_session.dart';
import 'package:prestige_vente_app/providers/auth_provider.dart';
import 'package:prestige_vente_app/reception/controle_bl_serveur.dart';
import 'package:prestige_vente_app/reception/ecarts_compenses.dart';
import 'package:prestige_vente_app/reception/explications_ecarts.dart';
import 'package:prestige_vente_app/reception/mouvements_pointage.dart';
import 'package:prestige_vente_app/reception/presence_bl.dart';
import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:prestige_vente_app/api/models/bon_livraison_item.dart';
import 'package:prestige_vente_app/providers/bl_control_provider.dart';
import 'package:prestige_vente_app/providers/settings_provider.dart';
import 'package:prestige_vente_app/screens/bl_control/bl_report_screen.dart';
import 'package:prestige_vente_app/screens/bl_control/explication_ecart_dialog.dart';
import 'package:prestige_vente_app/utils/constants.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:prestige_vente_app/widgets/sync_status.dart';
import 'package:provider/provider.dart';

/// Quantité comptée maximale acceptée pour une ligne.
const int kBlMaxCountedQty = 10000;

/// Écart jugé anormal (faute de frappe probable) : à confirmer avant l'envoi.
/// Écart supérieur à 20 boîtes ET au stock de référence lui-même.
bool isSuspiciousBlCount({required int counted, required int reference}) {
  final diff = (counted - reference).abs();
  return diff > math.max(20, reference.abs());
}

class BlDetailScreen extends StatefulWidget {
  /// Présentation (A, B, C) ; celle de l'appareil si non précisée.
  final ListPresentation? presentation;

  const BlDetailScreen({super.key, this.presentation});

  @override
  State<BlDetailScreen> createState() => _BlDetailScreenState();
}

class _BlDetailScreenState extends State<BlDetailScreen> with PresentationAware, WidgetsBindingObserver {
  @override
  ListPresentation? get forcedPresentation => widget.presentation;

  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();

  final Map<String, FocusNode> _itemFocusNodes = {};
  final Map<String, TextEditingController> _itemControllers = {};
  final Set<String> _confirming = {};
  bool _disposing = false;

  static const String _groupAllKey = "__GROUP_ALL__";

  List<BonLivraisonItem> _filteredItems = [];

  /// 5.15.0 (demande du pharmacien : « à l'ouverture d'un BL, qu'il soit groupé par défaut ») : chaque BL s'ouvre en
  /// « Tous (Groupés) » (par emplacement), comme le Contrôle Réception. Un autre choix vaut pour ce BL seulement
  /// (état de l'écran, rien n'est enregistré) : le BL suivant repart en groupé. null : « Aucun (Liste plate) ».
  String? _selectedEmplacement = _groupAllKey; // Par défaut : Groupé

  // Gardés pour l'enregistrement à la perte du focus (même pendant la fermeture de l'écran).
  late final BlControlProvider _provider;
  late final SettingsProvider _settings;

  /// 5.25.0 : utilisateur (identifiant local) qui a ouvert l'écran : auteur des quantités saisies ici.
  late final String? _auteurEcran;

  /// 5.17.0 : présence de ce terminal sur le BL ; null : vérification non branchée ou consultation seule.
  GardePresenceBl? _garde;

  /// Saisie impossible : un autre terminal tient le BL (ou vérification en cours).
  bool get _saisieBloquee => _garde?.saisieBloquee ?? false;

  /// 5.19.0 : défilement jusqu'à la ligne suggérée (« Peut-être confondu avec… »).
  final ScrollController _scrollController = ScrollController();
  final Map<String, GlobalKey> _clesLignes = {};
  List<BonLivraisonItem> _affiches = const [];

  /// Ligne mise en évidence après le défilement (2 s).
  String? _surligne;
  Timer? _minuteurSurligne;

  @override
  void initState() {
    super.initState();
    loadPresentation();
    _auteurEcran = UtilisateurSession.id;
    _provider = Provider.of<BlControlProvider>(context, listen: false);
    _settings = Provider.of<SettingsProvider>(context, listen: false);
    // 5.7.0 (demande 75) : réglages communs du contrôle des BL relus (paramètre du serveur, droits du profil).
    final capacites = ControleBlServeur.instance.relire();
    capacites.then((_) {
      if (!mounted) return;
      setState(() {});
      // 5.10.0 (demande 81) : quantités vendue et entrée de toutes les lignes (capacité lue ci-dessus).
      _provider.chargerMouvements(comparaison: _settings.blStockComparisonMode);
      // 5.19.0 : explications des écarts (serveur avec la demande 89, capacité lue ci-dessus ; sinon terminal).
      _provider.chargerExplications();
    });
    _filteredItems = _provider.items;
    _initializeControllers(_provider);
    _brancherPresence(capacites);

    _searchController.addListener(_onSearchChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) FocusScope.of(context).requestFocus(_searchFocusNode);
    });
  }

  /// 5.17.0 : vérification des autres terminaux à l'ouverture d'un BL à pointer.
  /// 5.22.0 : [capacites] (lecture de GET v1/reception/parametres, déjà demandée) attendue avant la première
  /// vérification : réservation du serveur (demande 88) si elle est annoncée, sinon règle 5.17.
  void _brancherPresence(Future<void> capacites) {
    final fabrique = PresencePointageBl.api;
    final bl = _provider.selectedBonLivraison;
    if (fabrique == null || bl == null || bl.id.isEmpty) return;
    // Consultation seule : toutes les lignes pointées et modification non permise.
    final items = _provider.items;
    final consultation = !_settings.canEditBlControl &&
        items.isNotEmpty &&
        items.every((i) => _provider.checkedQuantities.containsKey(i.id));
    if (consultation) return;
    final g = GardePresenceBl(blId: bl.id, api: fabrique(), capacites: () => capacites);
    _garde = g;
    g.addListener(_presenceChangee);
    WidgetsBinding.instance.addObserver(this);
    unawaited(g.ouvrir());
  }

  void _presenceChangee() {
    if (!mounted || _disposing) return;
    final g = _garde;
    if (g != null && g.saisieBloquee) {
      // Plus de saisie : la case en cours est enregistrée à la perte du focus (quantité déjà tapée gardée).
      final f = FocusManager.instance.primaryFocus;
      if (f != null && _itemFocusNodes.containsValue(f)) f.unfocus();
    }
    setState(() {});
    if (g != null && g.courseASignaler) {
      g.courseASignaler = false;
      _signalerCourse(g);
    }
  }

  Future<void> _signalerCourse(GardePresenceBl g) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(Icons.devices_other, color: Colors.orange.shade800, size: 40),
        title: const Text('BL ouvert sur un autre terminal'),
        content: Text('${g.message ?? ''}\n\n'
            'Ce BL passe en lecture seule sur ce terminal. Les quantités déjà enregistrées sont conservées.'),
        actions: [ElevatedButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Compris'))],
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final g = _garde;
    if (g == null) return;
    if (state == AppLifecycleState.resumed) {
      g.premierPlan(true);
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden || state == AppLifecycleState.detached) {
      g.premierPlan(false);
    }
  }

  void _initializeControllers(BlControlProvider provider) {
    final checkedQuantities = provider.checkedQuantities;

    for (var item in provider.items) {
      if (!_itemControllers.containsKey(item.id)) {
        final savedQuantity = checkedQuantities[item.id];
        final controller = TextEditingController(
          text: savedQuantity != null ? savedQuantity.toString() : '',
        );

        final focusNode = FocusNode();

        focusNode.addListener(() {
          // 5.17.0 : ligne en cours envoyée avec le signal de présence.
          final g = _garde;
          if (g != null) {
            if (focusNode.hasFocus) {
              g.ligneEnCours = item.id;
            } else if (g.ligneEnCours == item.id) {
              g.ligneEnCours = null;
            }
          }
          if (focusNode.hasFocus) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              controller.selection = TextSelection(
                baseOffset: 0,
                extentOffset: controller.text.length,
              );
            });
          } else {
            // --- SÉCURITÉ : SAUVEGARDE À LA PERTE DU FOCUS ---
            // Déclenché quand on appuie sur "Entrée" (changement de case)
            // ou qu'on touche un autre produit.
            _commitField(item);
          }
        });

        _itemFocusNodes[item.id] = focusNode;
        _itemControllers[item.id] = controller;
      }
    }
  }

  @override
  void dispose() {
    // Retour arrière pendant une saisie : la quantité en cours est enregistrée (sans dialogue).
    _disposing = true;
    for (final item in _provider.items) {
      if (_itemFocusNodes[item.id]?.hasFocus ?? false) _commitField(item);
    }
    final g = _garde;
    if (g != null) {
      WidgetsBinding.instance.removeObserver(this);
      g.removeListener(_presenceChangee);
      g.dispose();
    }
    _minuteurSurligne?.cancel();
    _scrollController.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    _itemFocusNodes.forEach((_, node) => node.dispose());
    _itemControllers.forEach((_, controller) => controller.dispose());
    super.dispose();
  }

  void _setStyle(ListPresentation p) {
    setState(() => style = p);
    if (widget.presentation == null) PresentationPrefs.save(p);
  }

  int _reference(BonLivraisonItem item) =>
      _settings.blStockComparisonMode == 'machine' ? item.stockFinal : item.stockFinalTheorique;

  /// 5.10.0 : ligne traitée (quantité enregistrée) : ses quantités vendue et entrée sont relues.
  void _ligneTraitee(BonLivraisonItem item) {
    if (mounted && !_disposing) _provider.chargerMouvements(comparaison: _settings.blStockComparisonMode, detailId: item.id);
  }

  /// Contrôle et envoi de la quantité saisie dans la case d'une ligne.
  Future<void> _commitField(BonLivraisonItem item) async {
    final controller = _itemControllers[item.id];
    if (controller == null || _confirming.contains(item.id)) return;
    final text = controller.text.trim();
    if (text.isEmpty) return;

    final saved = _provider.checkedQuantities[item.id];
    final quantity = int.tryParse(text);
    if (quantity == null || quantity < 0 || quantity > kBlMaxCountedQty) {
      if (_disposing) return;
      controller.text = saved?.toString() ?? '';
      if (mounted && !_disposing) {
        Constants.showSnackBar(context, 'Quantité refusée pour ${item.nomProduit} : de 0 à $kBlMaxCountedQty.', isError: true);
      }
      return;
    }

    // On vérifie si la valeur a changé par rapport à la base
    // pour ne pas envoyer de requêtes inutiles au serveur
    if (saved == quantity) return;

    // 5.27.0 : la ligne a une quantité non envoyée d'un autre utilisateur (ou d'auteur inconnu) : confirmation avant
    // de la remplacer ; écran fermé (pas de confirmation possible) : rien n'est remplacé.
    if (_provider.isUnsyncedAutre(item.id)) {
      if (!mounted || _disposing) return;
      _confirming.add(item.id);
      final remplacer = await confirmerRemplacementSaisie(context, _provider, item.id);
      _confirming.remove(item.id);
      if (!remplacer) {
        if (!_disposing) controller.text = saved?.toString() ?? '';
        return;
      }
    }

    if (isSuspiciousBlCount(counted: quantity, reference: _reference(item))) {
      // Écran fermé : pas de confirmation possible, rien n'est envoyé.
      if (!mounted || _disposing) return;
      _confirming.add(item.id);
      final ok = await _confirmEcart(item, quantity);
      _confirming.remove(item.id);
      if (!ok) {
        controller.text = saved?.toString() ?? '';
        return;
      }
    }
    // C'est cet appel qui va sauvegarder en base ET mettre la ligne en vert !
    if (_disposing) {
      // Pas de notification pendant la fermeture de l'écran : envoi juste après.
      final provider = _provider;
      // 5.25.0 : envoyée seulement si l'auteur est encore connecté ; sinon gardée « non enregistrée » de son auteur.
      final auteur = _auteurEcran;
      Future.microtask(() => provider.updateCheckedQuantity(item.id, quantity, auteur: auteur));
    } else {
      _provider.updateCheckedQuantity(item.id, quantity, auteur: _auteurEcran).then((ok) {
        if (!ok) _refusEcriture();
        if (!ok && mounted) showUnsyncedSnack(context);
        if (ok) _ligneTraitee(item);
      });
    }
  }

  bool _leaving = false;

  /// Retour : enregistre la case en cours, attend les envois, prévient s'il reste des quantités non enregistrées.
  Future<void> _leave() async {
    if (_leaving) return;
    _leaving = true;
    FocusScope.of(context).unfocus();
    await Future.delayed(const Duration(milliseconds: 100));
    if (!mounted) return;
    if (_confirming.isNotEmpty) {
      // Une confirmation d'écart est ouverte : on la laisse se terminer d'abord.
      _leaving = false;
      return;
    }
    final canLeave = await confirmLeaveWithUnsynced(context, _provider, _provider.retryUnsyncedQuantities);
    if (!mounted) return;
    if (!canLeave) {
      _leaving = false;
      return;
    }
    Navigator.of(context).pop();
  }

  /// 5.22.0 (demande 88) : écriture refusée (409 BL_OCCUPE) : le BL passe en lecture seule sur ce terminal.
  void _refusEcriture() {
    final r = _provider.prendreRefusOccupe();
    if (r != null && mounted && !_disposing) _garde?.refusEcriture(r);
  }

  Future<void> _retryUnsynced() async {
    final left = await _provider.retryUnsyncedQuantities();
    _refusEcriture();
    if (!mounted) return;
    Constants.showSnackBar(
      context,
      left == 0 ? 'Quantités enregistrées.' : '$left quantité(s) toujours non enregistrée(s). Vérifiez le réseau.',
      isError: left > 0,
    );
  }

  Future<bool> _confirmEcart(BonLivraisonItem item, int quantity) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        icon: Icon(Icons.warning_amber, color: Colors.orange.shade800, size: 40),
        title: const Text('Quantité inhabituelle'),
        content: Text('$quantity pour ${item.nomProduit}\n\n'
            'Cette quantité s\'écarte fortement du stock attendu. Vérifiez le comptage avant de confirmer.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Corriger')),
          ElevatedButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text('Confirmer $quantity')),
        ],
      ),
    );
    return ok == true;
  }

  void _onSearchChanged() {
    _applyFilters();
  }

  void _onSearchSubmitted(String value) {
    if (_filteredItems.length == 1 && _saisieBloquee) {
      Constants.showSnackBar(
          context,
          _garde?.etat == EtatPresenceBl.verification
              ? 'Vérification des autres terminaux en cours…'
              : 'Saisie impossible : ce BL est ouvert sur un autre terminal.',
          isError: true);
      return;
    }
    if (_filteredItems.length == 1) {
      _showQuickScanDialog(_filteredItems.first);
    } else if (value.trim().isNotEmpty && _filteredItems.isEmpty) {
      Constants.showSnackBar(context, 'Aucun produit de ce BL ne correspond à « ${value.trim()} ».', isError: true);
    }
  }

  void _applyFilters() {
    final query = _searchController.text.toLowerCase().trim();

    List<BonLivraisonItem> tempItems = _provider.items;

    if (_selectedEmplacement != null && _selectedEmplacement != _groupAllKey) {
      tempItems = tempItems.where((item) => item.zoneGeoName == _selectedEmplacement).toList();
    }

    if (query.isNotEmpty) {
      tempItems = tempItems.where((item) {
        return item.nomProduit.toLowerCase().contains(query) || item.cip.contains(query);
      }).toList();
    }

    setState(() {
      _filteredItems = tempItems;
    });
  }

  Future<void> _showQuickScanDialog(BonLivraisonItem item) async {
    final existingQty = _provider.checkedQuantities[item.id];
    final String initialValue = (existingQty != null && existingQty > 0) ? existingQty.toString() : "";

    _garde?.ligneEnCours = item.id;
    final int? result = await showDialog<int>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _QuantityInputDialog(
        item: item,
        initialValue: initialValue,
      ),
    );
    if (_garde?.ligneEnCours == item.id) _garde?.ligneEnCours = null;

    if (result == null || !mounted) return;
    if (_saisieBloquee) {
      // Un autre terminal plus ancien est apparu pendant la saisie : rien n'est envoyé.
      Constants.showSnackBar(context, 'Quantité non enregistrée : ce BL est ouvert sur un autre terminal.', isError: true);
      return;
    }
    // 5.27.0 : quantité non envoyée d'un autre utilisateur sur la ligne : confirmation avant de la remplacer.
    if (result != existingQty && !await confirmerRemplacementSaisie(context, _provider, item.id)) {
      if (mounted) _searchFocusNode.requestFocus();
      return;
    }
    if (!mounted) return;
    if (isSuspiciousBlCount(counted: result, reference: _reference(item)) && !await _confirmEcart(item, result)) {
      if (mounted) _searchFocusNode.requestFocus();
      return;
    }
    if (!mounted) return;

    _provider.updateCheckedQuantity(item.id, result, auteur: _auteurEcran).then((ok) {
      if (!ok) _refusEcriture();
      if (!ok && mounted) showUnsyncedSnack(context);
      if (ok) _ligneTraitee(item);
    });

    if (_itemControllers.containsKey(item.id)) {
      _itemControllers[item.id]?.text = result.toString();
    }

    _searchController.clear();
    _searchFocusNode.requestFocus();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text("Quantité mise à jour : $result pour ${item.nomProduit}"),
        duration: const Duration(milliseconds: 800),
        backgroundColor: Colors.green,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settingsProvider = Provider.of<SettingsProvider>(context, listen: false);
    final bool canEdit = settingsProvider.canEditBlControl;

    return Consumer<BlControlProvider>(
      builder: (context, provider, child) {
        final bl = provider.selectedBonLivraison;
        if (bl == null) {
          return PresentationScaffold(
            style: style,
            title: 'Pointage BL',
            actions: (_) => const [],
            body: const Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.receipt_long, size: 48, color: Pal.muted),
                SizedBox(height: 12),
                Text("Aucun BL sélectionné."),
              ]),
            ),
          );
        }

        final bool isGrouped = (_selectedEmplacement == _groupAllKey);

        List<BonLivraisonItem> itemsToDisplay;

        if (isGrouped) {
          final groupedItems = groupBy(_filteredItems, (BonLivraisonItem item) => item.zoneGeoName);
          final sortedKeys = groupedItems.keys.toList()..sort();

          final List<BonLivraisonItem> sortedGroupedItems = [];
          for (final key in sortedKeys) {
            final itemsInGroup = groupedItems[key] ?? [];
            itemsInGroup.sort((a, b) => a.nomProduit.compareTo(b.nomProduit));
            sortedGroupedItems.addAll(itemsInGroup);
          }
          itemsToDisplay = sortedGroupedItems;
        } else {
          itemsToDisplay = List.from(_filteredItems);
          itemsToDisplay.sort((a, b) => a.nomProduit.compareTo(b.nomProduit));
        }

        // 5.19.0 : lignes affichées (défilement vers une ligne suggérée) et écarts qui se compensent peut-être.
        _affiches = itemsToDisplay;
        final paires = pairesParLigne(provider.pairesEcarts(_settings.blStockComparisonMode));

        String filterName = "Tous";
        if (_selectedEmplacement != null && _selectedEmplacement != _groupAllKey) {
          filterName = "Emplacement $_selectedEmplacement";
        } else if (_selectedEmplacement == _groupAllKey) {
          filterName = "Tous (Groupés)";
        }

        final total = provider.items.length;
        final checked = provider.items.where((i) => provider.checkedQuantities.containsKey(i.id)).length;
        final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
        final compact = style == ListPresentation.compact;

        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _leave();
          },
          child: PresentationScaffold(
          style: style,
          title: bl.ref.trim().isEmpty ? 'BL —' : 'BL ${bl.ref}',
          subtitle: bl.grossiste.trim().isEmpty ? null : bl.grossiste,
          // 5.19.0 (demande du pharmacien : « le bouton Rapport est caché par le clavier ») : « Rapport » dans la barre
          // du haut, visible clavier ouvert, en portrait comme en paysage ; plus de bouton en bas (une seule action).
          actions: (col) => [
            _boutonRapport(col, itemsToDisplay, filterName),
            PresentationMenuButton(value: style, onChanged: _setStyle, color: col),
          ],
          // 5.19.0 : clavier ouvert, étapes masquées (présentation C) : l'en-tête et « Rapport » restent visibles.
          steps: keyboardOpen
              ? null
              : const StepsBar(active: 1, steps: [
                  (title: 'Choisir le BL', detail: 'liste', onTap: null),
                  (title: 'Pointer', detail: 'scan, quantités', onTap: null),
                  (title: 'Rapport', detail: 'écarts, impression', onTap: null),
                ]),
          header: [
            // Clavier ouvert : en-tête allégé pour laisser la place à la saisie. 5.19.0 : de même en paysage sur un
            // petit écran (Sunmi V2s 640 × 360 : sinon la liste n'a plus de place et la page déborde).
            if (style == ListPresentation.dashboard && !keyboardOpen && !_ecranBas(context) && _garde?.etat != EtatPresenceBl.refuse)
              Row(children: [
                Expanded(child: KpiTile('$checked/$total', 'pointés')),
                const SizedBox(width: 8),
                Expanded(child: KpiTile('${total - checked}', 'restants', highlight: true)),
                const SizedBox(width: 8),
                Expanded(child: KpiTile('${provider.emplacements.length}', 'emplacements')),
              ]),
            _buildProgress(checked, total, dark: true),
            _buildScanBar(dark: true),
          ],
          compactHeader: [
            _buildProgress(checked, total, dark: false),
            const SizedBox(height: 8),
            _buildScanBar(dark: false),
            // 5.19.0 : clavier ouvert, sélecteur d'emplacement masqué (place laissée à la liste en cours de saisie).
            if (_garde?.etat != EtatPresenceBl.refuse && !keyboardOpen) ...[
              const SizedBox(height: 8),
              _buildFilterBar(provider.isLoading, provider.emplacements),
            ],
          ],
          body: LayoutBuilder(builder: (context, corps) => Column(
            children: [
              if (!compact && !keyboardOpen && _garde?.etat != EtatPresenceBl.refuse)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                  child: _buildFilterBar(provider.isLoading, provider.emplacements),
                ),
              if (provider.isLoading) const LinearProgressIndicator(minHeight: 2),
              // 5.27.0 : bandeau compact, au plus un quart de la hauteur laissée par l'en-tête (texte défilant au-delà) :
              // plus de débordement à 360 × 640 et texte × 1,3.
              ConstrainedBox(
                constraints: BoxConstraints(
                    maxHeight: corps.maxHeight.isFinite ? math.max(UnsyncedBanner.hauteurMin, corps.maxHeight * 0.25) : double.infinity),
                child: UnsyncedBanner(
                    count: provider.unsyncedCount, autres: provider.unsyncedAutresCount, retrying: provider.isRetrying, onRetry: _retryUnsynced),
              ),
              ..._bandeauPresence(),
              Expanded(
                child: _garde?.etat == EtatPresenceBl.refuse
                    ? _refusPresence(_garde!)
                    : itemsToDisplay.isEmpty
                    ? _empty(provider.isLoading)
                    : ListView.builder(
                        controller: _scrollController,
                        padding: EdgeInsets.fromLTRB(compact ? 0 : 12, 6, compact ? 0 : 12, 16),
                        itemCount: itemsToDisplay.length,
                        itemBuilder: (context, index) {
                          final item = itemsToDisplay[index];

                          final bool isFirstInGroup =
                              isGrouped && (index == 0 || itemsToDisplay[index - 1].zoneGeoName != item.zoneGeoName);

                          BonLivraisonItem? nextItem;
                          if (index + 1 < itemsToDisplay.length) {
                            nextItem = itemsToDisplay[index + 1];
                          }

                          final isChecked = provider.checkedQuantities.containsKey(item.id);
                          final bool isEnabled = (canEdit || !isChecked) && !_saisieBloquee;

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (isFirstInGroup)
                                Padding(
                                  padding: EdgeInsets.fromLTRB(compact ? 16 : 4, 14, 16, 6),
                                  child: Text(
                                    item.zoneGeoName.toUpperCase(),
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, letterSpacing: 0.6, color: Pal.navy),
                                  ),
                                ),
                              _buildItemTile(context, item, nextItem, provider, isEnabled,
                                  paire: paires[item.id], peutExpliquer: canEdit && !_saisieBloquee),
                            ],
                          );
                        },
                      ),
              ),
            ],
          )),
          ),
        );
      },
    );
  }

  /// 5.19.0 : « Rapport » dans la barre du haut (toujours visible, clavier ouvert compris). Même action qu'avant
  /// (bouton du bas jusqu'à la 5.18.0) : rapport de la liste affichée, avec le filtre et le mode groupé de l'écran.
  Widget _boutonRapport(Color col, List<BonLivraisonItem> itemsToDisplay, String filterName) {
    final surFonce = col == Colors.white;
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: ElevatedButton.icon(
        key: const Key('bl_rapport'),
        style: ElevatedButton.styleFrom(
          backgroundColor: surFonce ? Colors.white : Pal.navy,
          foregroundColor: surFonce ? Pal.navy : Colors.white,
          minimumSize: const Size(48, 40),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          visualDensity: VisualDensity.compact,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
        icon: const Icon(Icons.assessment, size: 20),
        label: const Text('Rapport', maxLines: 1),
        onPressed: () {
          FocusScope.of(context).unfocus();
          Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => BlReportScreen(
                    filteredItems: itemsToDisplay,
                    filterName: filterName,
                    presentation: style,
                  )));
        },
      ),
    );
  }

  /// 5.17.0 : vérification en cours, lecture seule ou vérification impossible (refus : [_refusPresence]).
  List<Widget> _bandeauPresence() {
    final g = _garde;
    if (g == null) return const [];
    switch (g.etat) {
      case EtatPresenceBl.verification:
        return const [
          LinearProgressIndicator(minHeight: 2),
          Padding(
            padding: EdgeInsets.fromLTRB(16, 6, 16, 2),
            child: Text('Vérification des autres terminaux…', style: TextStyle(fontSize: 12, color: Pal.muted)),
          ),
        ];
      case EtatPresenceBl.indisponible:
        return const [
          Padding(
            key: Key('presence_impossible'),
            padding: EdgeInsets.fromLTRB(16, 6, 16, 2),
            child: Row(children: [
              Icon(Icons.cloud_off, size: 14, color: Pal.muted),
              SizedBox(width: 6),
              Expanded(
                child: Text(avisPresenceImpossible,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: Pal.muted)),
              ),
            ]),
          ),
        ];
      case EtatPresenceBl.lectureSeule:
        return [
          Container(
            key: const Key('presence_lecture_seule'),
            margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF4E0),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFF0B45A)),
            ),
            child: Row(children: [
              Icon(Icons.lock_outline, color: Colors.orange.shade800),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Lecture seule. ${g.message ?? ''}',
                    maxLines: 4, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: Pal.ink)),
              ),
              TextButton(onPressed: () => g.reessayer(), child: const Text('Réessayer')),
            ]),
          ),
        ];
      case EtatPresenceBl.libre:
      case EtatPresenceBl.refuse:
        return const [];
    }
  }

  /// 5.17.0 : un autre terminal tient le BL : aucune saisie, « Réessayer » et « Retour ».
  Widget _refusPresence(GardePresenceBl g) => SingleChildScrollView(
        key: const Key('presence_refus'),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Icon(Icons.devices_other, size: 40, color: Pal.navy),
          const SizedBox(height: 8),
          Text(g.message ?? '', textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, color: Pal.ink, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          const Text('Un même BL ne peut pas être pointé sur deux terminaux en même temps.',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: Pal.muted)),
          if (g.occupantSurCeTerminal) ...[
            const SizedBox(height: 8),
            const Text(texteSessionPrecedentePresence,
                key: Key('presence_meme_terminal'), textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: Pal.muted)),
          ],
          const SizedBox(height: 20),
          Wrap(alignment: WrapAlignment.center, spacing: 12, runSpacing: 8, children: [
            SizedBox(
              height: 48,
              child: OutlinedButton.icon(onPressed: _leave, icon: const Icon(Icons.arrow_back), label: const Text('Retour')),
            ),
            SizedBox(
              height: 48,
              child: ElevatedButton.icon(
                style: navyButton,
                onPressed: () => g.reessayer(),
                icon: const Icon(Icons.refresh),
                label: const Text('Réessayer'),
              ),
            ),
          ]),
        ]),
      );

  Widget _empty(bool loading) => ListView(children: [
        Padding(
          padding: const EdgeInsets.all(32),
          child: Column(children: [
            const Icon(Icons.search_off, size: 48, color: Pal.muted),
            const SizedBox(height: 12),
            Text(loading ? 'Chargement des lignes...' : 'Aucun produit ne correspond.', textAlign: TextAlign.center),
            if (!loading && _searchController.text.isNotEmpty)
              TextButton(
                onPressed: () {
                  _searchController.clear();
                  _searchFocusNode.requestFocus();
                },
                child: const Text('Effacer la recherche'),
              ),
          ]),
        ),
      ]);

  Widget _buildProgress(int done, int total, {required bool dark}) => Row(children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: total == 0 ? 0 : done / total,
              minHeight: 8,
              backgroundColor: dark ? Colors.white.withValues(alpha: 0.2) : const Color(0xFFE6EBF2),
              color: dark ? Pal.amber : Pal.green,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Text('$done/$total lignes',
            style: TextStyle(fontSize: 12, color: dark ? Colors.white : Pal.ink, fontWeight: FontWeight.w500)),
      ]);

  Widget _buildScanBar({required bool dark}) => TextField(
        controller: _searchController,
        focusNode: _searchFocusNode,
        textInputAction: TextInputAction.search,
        onSubmitted: _onSearchSubmitted,
        maxLength: 64,
        inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'[\x00-\x1F\x7F]'))],
        decoration: InputDecoration(
          hintText: 'Rechercher (Scan, Nom, CIP)',
          counterText: '',
          prefixIcon: const Icon(Icons.qr_code_scanner),
          suffixIcon: IconButton(
            icon: const Icon(Icons.clear),
            tooltip: 'Effacer',
            onPressed: () {
              _searchController.clear();
              _searchFocusNode.requestFocus();
            },
          ),
          filled: true,
          fillColor: dark ? Colors.white : Pal.page,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
        ),
      );

  Widget _buildFilterBar(bool isLoading, List<String> emplacements) {
    final deco = InputDecoration(
      labelText: 'Emplacement',
      prefixIcon: const Icon(Icons.place_outlined),
      isDense: true,
      filled: true,
      fillColor: isLoading ? Colors.grey.shade200 : Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFC5D0DE))),
    );
    if (isLoading) {
      return InputDecorator(
        decoration: deco,
        child: const Text('Chargement...', style: TextStyle(color: Colors.black54), overflow: TextOverflow.ellipsis),
      );
    }
    return DropdownButtonFormField<String>(
      value: _selectedEmplacement,
      hint: const Text('Aucun (Liste plate)'),
      isExpanded: true,
      decoration: deco,
      items: [
        const DropdownMenuItem<String>(
          value: null,
          child: Text('Aucun (Liste plate)', overflow: TextOverflow.ellipsis),
        ),
        const DropdownMenuItem<String>(
          value: _groupAllKey,
          child: Text('Tous (Groupés)', overflow: TextOverflow.ellipsis),
        ),
        ...emplacements.map((String value) {
          return DropdownMenuItem<String>(
            value: value,
            child: Text(value, overflow: TextOverflow.ellipsis),
          );
        }),
      ],
      onChanged: (String? newValue) {
        setState(() {
          _selectedEmplacement = newValue;
        });
        _applyFilters();
      },
    );
  }

  /// 5.19.0 : écran bas (paysage d'un petit terminal) : indicateurs de l'en-tête masqués.
  /// 5.27.0 : de même sur un petit écran en texte agrandi (Sunmi V2s 360 × 640, texte × 1,3) : la barre de progression
  /// (« x/y lignes ») reste ; la liste et le bandeau des quantités gardent leur place.
  static bool _ecranBas(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    return h < 480 || (h < 700 && MediaQuery.textScalerOf(context).scale(10) > 11.5);
  }

  /// 5.19.0 : écart de la ligne (compté - stock de référence) ; 0 si non contrôlée.
  int _ecart(BonLivraisonItem item, BlControlProvider provider) {
    final q = provider.checkedQuantities[item.id];
    return q == null ? 0 : q - _reference(item);
  }

  /// 5.19.0 : défile jusqu'à la ligne [id] (suggestion « Peut-être confondu avec… ») et la met en évidence 2 s. Ligne
  /// masquée par l'emplacement choisi ou la recherche : retour à « Tous (Groupés) » sans recherche d'abord.
  Future<void> _allerA(String id) async {
    if (!_affiches.any((i) => i.id == id)) {
      _searchController.clear();
      setState(() => _selectedEmplacement = _groupAllKey);
      _applyFilters();
      await WidgetsBinding.instance.endOfFrame;
    }
    for (var essai = 0; essai < 10 && mounted; essai++) {
      final ctx = _clesLignes[id]?.currentContext;
      if (ctx != null && ctx.mounted) {
        await Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 250), alignment: 0.0);
        break;
      }
      final idx = _affiches.indexWhere((i) => i.id == id);
      if (idx < 0 || !_scrollController.hasClients) break;
      final pos = _scrollController.position;
      final cible = (pos.maxScrollExtent + pos.viewportDimension) * idx / _affiches.length - pos.viewportDimension * 0.15;
      _scrollController.jumpTo(cible.clamp(0.0, pos.maxScrollExtent));
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!mounted) return;
    setState(() => _surligne = id);
    _minuteurSurligne?.cancel();
    _minuteurSurligne = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _surligne = null);
    });
  }

  String _auteur() {
    try {
      return (Provider.of<AuthProvider>(context, listen: false).user?.fullName ?? '').trim();
    } catch (_) {
      return '';
    }
  }

  /// 5.19.0 : « Expliquer l'écart » (ou modifier / supprimer l'explication) de [item].
  Future<void> _expliquer(BonLivraisonItem item, int ecart, PaireEcarts? paire) async {
    if (_saisieBloquee) {
      Constants.showSnackBar(context, 'Saisie impossible : ce BL est ouvert sur un autre terminal.', isError: true);
      return;
    }
    FocusScope.of(context).unfocus();
    final existante = _provider.explication(item.id);
    final s = await ouvrirExplicationEcart(
      context,
      item: item,
      ecart: ecart,
      lignes: _provider.items,
      ecarts: {for (final i in _provider.items) if (_provider.checkedQuantities.containsKey(i.id)) i.id: _ecart(i, _provider)},
      suggestionId: paire?.autre(item.id).id,
      existante: existante,
    );
    if (s == null || !mounted) return;
    if (_saisieBloquee) {
      Constants.showSnackBar(context, 'Explication non enregistrée : ce BL est ouvert sur un autre terminal.', isError: true);
      return;
    }
    final ResultatExplication r;
    if (s.supprimer) {
      r = await _provider.supprimerExplication(item.id);
    } else {
      r = await _provider.enregistrerExplication(ExplicationEcart(
        detailId: item.id,
        motif: s.motif!,
        detailConfonduId: s.confonduId,
        commentaire: s.commentaire,
        auteur: _auteur(),
        le: DateTime.now(),
      ));
    }
    if (!mounted) return;
    final message = switch (r.issue) {
      IssueEnregistrement.refusee => r.message ?? 'Explication non enregistrée.',
      IssueEnregistrement.enAttente => s.supprimer
          ? 'Suppression gardée sur ce terminal : envoyée au serveur dès que possible.'
          : 'Explication gardée sur ce terminal : envoyée au serveur dès que possible.',
      _ => s.supprimer ? 'Explication supprimée.' : 'Explication enregistrée.',
    };
    Constants.showSnackBar(context, message, isError: r.issue == IssueEnregistrement.refusee);
  }

  /// 5.19.0 : sous la ligne : pastilles, motif ou suggestion, « Expliquer l'écart ».
  List<Widget> _sousLaLigne(BonLivraisonItem item, BlControlProvider provider, {PaireEcarts? paire, required bool peutExpliquer}) {
    final m = ControleBlServeur.instance.mouvementsPointage ? provider.mouvement(item.id) : null;
    final ecart = _ecart(item, provider);
    final expl = ecart != 0 ? provider.explication(item.id) : null;
    final p = ecart != 0 ? paire : null;
    return [
      // Pastilles sous la quantité comptée, alignées sur elle à droite.
      if (m != null && !m.vide)
        Padding(padding: const EdgeInsets.only(top: 6), child: Align(alignment: Alignment.centerRight, child: BadgesMouvements(id: item.id, m: m))),
      if (expl != null)
        Padding(padding: const EdgeInsets.only(top: 6), child: _motif(item, expl, provider))
      else if (p != null)
        Padding(padding: const EdgeInsets.only(top: 6), child: _suggestion(item, p)),
      if (ecart != 0 && peutExpliquer)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: ValueKey('expliquer-${item.id}'),
            style: TextButton.styleFrom(foregroundColor: Pal.navy, minimumSize: const Size(48, 44), padding: const EdgeInsets.symmetric(horizontal: 8)),
            onPressed: () => _expliquer(item, ecart, paire),
            icon: const Icon(Icons.edit_note, size: 20),
            label: Text(expl == null ? 'Expliquer l\'écart' : 'Modifier l\'explication'),
          ),
        ),
    ];
  }

  Widget _suggestion(BonLivraisonItem item, PaireEcarts p) {
    final autre = p.autre(item.id);
    return Semantics(
      button: true,
      label: '${textePeutEtreConfondu(p, item.id)}, à vérifier. Toucher pour aller à la ligne.',
      excludeSemantics: true,
      child: Material(
        color: const Color(0xFFFFF4E0),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          key: ValueKey('suggestion-${item.id}'),
          borderRadius: BorderRadius.circular(10),
          onTap: () => _allerA(autre.id),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Row(children: [
                const Icon(Icons.compare_arrows, size: 18, color: Color(0xFF8A4B00)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text.rich(
                    TextSpan(children: [
                      TextSpan(text: textePeutEtreConfondu(p, item.id), style: const TextStyle(fontWeight: FontWeight.w600)),
                      const TextSpan(text: ' · à vérifier'),
                    ]),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, color: Color(0xFF6B3A00)),
                  ),
                ),
                const Icon(Icons.chevron_right, size: 18, color: Color(0xFF8A4B00)),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  /// 5.25.0 : explication sans auteur (5.24 ou avant) : envoyée seulement après une confirmation explicite.
  Future<void> _envoyerSansAuteur(BonLivraisonItem item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Envoyer sous votre nom ?'),
        content: const Text('Cette explication a été gardée sur ce terminal sans indication de la personne qui l\'a saisie. '
            'Si vous l\'envoyez, le serveur l\'enregistrera à votre nom.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Annuler')),
          ElevatedButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Envoyer sous mon nom')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _provider.envoyerExplicationSansAuteur(item.id);
  }

  Widget _motif(BonLivraisonItem item, ExplicationEcart e, BlControlProvider provider) {
    final confondu = e.detailConfonduId == null ? null : provider.items.where((i) => i.id == e.detailConfonduId).firstOrNull;
    return Container(
      key: ValueKey('motif-${item.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: const Color(0xFFEEF2F8), borderRadius: BorderRadius.circular(10)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Padding(padding: EdgeInsets.only(top: 1), child: Icon(Icons.sticky_note_2_outlined, size: 18, color: Pal.navy)),
        const SizedBox(width: 6),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Motif : ${e.motif.libelle}${confondu == null ? '' : ' (avec ${confondu.nomProduit})'}',
                maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Pal.ink)),
            if (e.commentaire.isNotEmpty)
              Text('« ${e.commentaire} »', maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: Pal.ink)),
            if (e.refus.isNotEmpty)
              Text('Non enregistrée sur le serveur : ${e.refus}',
                  key: ValueKey('motif-refus-${item.id}'),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: Color(0xFFB91C1C)))
            else if (provider.blocageExplication(item.id) case final b when b != BlocageExplication.aucun)
              // 5.25.0 : gardée sur le terminal, non envoyée (autre utilisateur, ou auteur inconnu : envoi confirmé).
              Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, children: [
                Text(b.texte, key: ValueKey('motif-blocage-${item.id}'), style: const TextStyle(fontSize: 12, color: Color(0xFF8A5A00))),
                if (b == BlocageExplication.auteurInconnu)
                  TextButton(
                    key: ValueKey('motif-envoyer-${item.id}'),
                    onPressed: () => _envoyerSansAuteur(item),
                    child: const Text('Envoyer…'),
                  ),
              ])
            else if (e.aEnvoyer)
              const Text('Gardée sur ce terminal, envoi au serveur en attente', style: TextStyle(fontSize: 12, color: Pal.muted))
            else if (ControleBlServeur.instance.explicationsEcartsV2 && auteurHeureExplication(e).isNotEmpty)
              // 5.23.0 : auteur et heure rendus par le serveur V2.
              Text(auteurHeureExplication(e),
                  key: ValueKey('motif-auteur-${item.id}'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: Pal.muted)),
          ]),
        ),
      ]),
    );
  }

  Widget _buildItemTile(BuildContext context, BonLivraisonItem item, BonLivraisonItem? nextItem, BlControlProvider provider, bool isEnabled,
      {PaireEcarts? paire, bool peutExpliquer = false}) {
    final controller = _itemControllers[item.id];
    final focusNode = _itemFocusNodes[item.id];
    if (controller == null || focusNode == null) {
      return const SizedBox();
    }

    final isChecked = provider.checkedQuantities.containsKey(item.id);
    final statusColor = isEnabled ? (isChecked ? Pal.green : const Color(0xFF8A99AD)) : Colors.grey;
    final cip = item.cip.trim().isEmpty ? '—' : item.cip;

    final qtyField = SizedBox(
      width: 84,
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        enabled: isEnabled,
        textAlign: TextAlign.center,
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.next,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)],
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Pal.ink),
        decoration: InputDecoration(
          labelText: 'Qté',
          filled: true,
          fillColor: isEnabled ? Colors.white : Colors.grey.shade100,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: isChecked ? Pal.green : const Color(0xFFC5D0DE)),
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
        ),
        // On ne sauvegarde pas à chaque chiffre tapé : l'enregistrement se fait à la perte du focus.
        onSubmitted: (_) {
          // Le fait de changer le focus ci-dessous déclenchera l'enregistrement
          // et la mise au vert de la ligne !
          if (nextItem != null && _itemFocusNodes[nextItem.id] != null) {
            FocusScope.of(context).requestFocus(_itemFocusNodes[nextItem.id]);
          } else {
            FocusScope.of(context).requestFocus(_searchFocusNode);
          }
        },
      ),
    );

    final row = Row(children: [
      Icon(isChecked ? Icons.check_circle : Icons.radio_button_unchecked, color: statusColor),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(item.nomProduit.trim().isEmpty ? '—' : item.nomProduit,
              maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Pal.ink)),
          Text('CIP: $cip | PV: ${Constants.formatNumber(item.prixVente)}',
              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: Pal.muted)),
          Text('Empl: ${item.zoneGeoName}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: Pal.muted)),
        ]),
      ),
      LineSyncMark(unsynced: provider.isUnsynced(item.id), sending: provider.isSending(item.id), autreAuteur: provider.isUnsyncedAutre(item.id)),
      const SizedBox(width: 4),
      qtyField,
    ]);
    // 5.19.0 : sous la ligne : pastilles « Vendu n » / « Entré n » (5.10.0 : « -n » / « +n » à côté de la saisie),
    // motif ou suggestion d'écart compensé, « Expliquer l'écart ».
    final sous = _sousLaLigne(item, provider, paire: paire, peutExpliquer: peutExpliquer);
    final Widget contenu = KeyedSubtree(
      key: _clesLignes.putIfAbsent(item.id, () => GlobalKey(debugLabel: 'ligne-${item.id}')),
      child: sous.isEmpty ? row : Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [row, ...sous]),
    );
    final surligne = _surligne == item.id;

    final tint = isChecked ? (isEnabled ? const Color(0xFFF2FBF5) : Colors.grey.shade200) : Colors.white;
    switch (style) {
      case ListPresentation.compact:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
              color: surligne ? const Color(0xFFFFF4E0) : tint, border: const Border(bottom: BorderSide(color: Color(0xFFEEF1F5)))),
          child: contenu,
        );
      case ListPresentation.dashboard:
      case ListPresentation.guided:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Container(
            decoration: BoxDecoration(
              color: tint,
              borderRadius: BorderRadius.circular(16),
              border: style == ListPresentation.guided
                  ? Border(left: BorderSide(color: isChecked ? Pal.green : Pal.line, width: 5))
                  : null,
              boxShadow: const [BoxShadow(color: Color(0x1214213D), blurRadius: 8, offset: Offset(0, 2))],
            ),
            // Mise en évidence posée par-dessus (aucun décalage du contenu après le défilement).
            foregroundDecoration: surligne
                ? BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFF0B45A), width: 2))
                : null,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: contenu,
          ),
        );
    }
  }
}

// ---------------------------------------------------------------------------
// FENÊTRE DE SAISIE RAPIDE (après un scan qui ne trouve qu'un produit)
// ---------------------------------------------------------------------------
class _QuantityInputDialog extends StatefulWidget {
  final BonLivraisonItem item;
  final String initialValue;

  const _QuantityInputDialog({
    required this.item,
    required this.initialValue,
  });

  @override
  State<_QuantityInputDialog> createState() => _QuantityInputDialogState();
}

class _QuantityInputDialogState extends State<_QuantityInputDialog> {
  late TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();
  String? _errorText;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focusNode.requestFocus();
      _selectAllText();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _selectAllText() {
    if (_controller.text.isNotEmpty) {
      _controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _controller.text.length,
      );
    }
  }

  void _close([int? value]) {
    if (_closing) return; // pas de double validation
    _closing = true;
    Navigator.of(context).pop(value);
  }

  void _validate() {
    final text = _controller.text.trim();

    if (text.isEmpty) {
      _close(0);
      return;
    }

    final value = int.tryParse(text);

    if (value == null || value < 0 || value > kBlMaxCountedQty) {
      setState(() {
        _errorText = "Mauvaise valeur : de 0 à $kBlMaxCountedQty";
      });
      _selectAllText();
      _focusNode.requestFocus();
    } else {
      _close(value);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(widget.item.nomProduit, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text("CIP: ${widget.item.cip}", style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.grey)),
          const SizedBox(height: 20),
          const Text("Saisir la quantité comptée :"),
          const SizedBox(height: 10),
          TextField(
            controller: _controller,
            focusNode: _focusNode,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            textAlign: TextAlign.center,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)],
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            decoration: InputDecoration(
              errorText: _errorText,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              contentPadding: const EdgeInsets.symmetric(vertical: 15),
            ),
            onChanged: (val) {
              if (_errorText != null) {
                setState(() => _errorText = null);
              }
            },
            onSubmitted: (_) => _validate(),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => _close(), child: const Text("Annuler")),
        ElevatedButton(
          style: navyButton,
          onPressed: _validate,
          child: const Text("Valider"),
        )
      ],
    );
  }
}
