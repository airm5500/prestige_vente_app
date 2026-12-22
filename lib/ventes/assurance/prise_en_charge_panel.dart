// lib/ventes/assurance/prise_en_charge_panel.dart
// 5.20.0 — panneau « Prise en charge » d'UNE ligne (transmission du 22/12/2026, § 5.2 et § 5.3).
//
// Ouvert depuis la fenêtre « Modifier » de la ligne (aucun bouton permanent, aucun onglet, aucun menu). Il monte du
// bas de l'écran : une ligne par assurance (prix de référence, taux), un message (refus, avertissement, confirmation),
// « Fermer » et « Enregistrer ».
//  - clavier numérique, toucher un champ sélectionne sa valeur, champs de 48 px de haut ;
//  - valeurs par défaut en gris, vraies références (et valeurs changées) en couleur ;
//  - « Enregistrer » inactif tant que rien n'a changé, et pendant l'envoi (pas de double envoi) ; seules les
//    assurances modifiées partent, l'une après l'autre ; au premier refus : arrêt, `msg` affiché, saisie gardée ;
//  - taux mis à 100 avec KEY_PRISE_EN_CHARGE_TOTALE = 1 : PAS de fenêtre, le bouton devient « Confirmer : CNAM passe
//    en premier » avec « Annuler » à côté ; rien n'est envoyé avant ; un double appui rapide ne confirme pas ;
//  - après succès : panneau fermé, lignes relues, net du serveur affiché, liste à la même place ;
//  - clavier ouvert : le contenu défile, message et boutons restent au-dessus du clavier.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:prestige_vente_app/api/models/reference_tp.dart';
import 'package:prestige_vente_app/api/models/sale.dart';
import 'package:prestige_vente_app/utils/constants.dart';
import 'package:prestige_vente_app/ventes/assurance/assurance_controller.dart';
import 'package:prestige_vente_app/ventes/assurance/prix_reference.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:provider/provider.dart';

/// Délai avant que « Confirmer » accepte un appui (un double appui rapide sur « Enregistrer » ne confirme pas).
const Duration delaiConfirmationPremier = Duration(milliseconds: 700);

Future<void> showPriseEnChargePanel(BuildContext context, AssuranceController c, String detailId) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => ChangeNotifierProvider<AssuranceController>.value(value: c, child: PriseEnChargePanel(detailId: detailId)),
    );

enum _Ton { refus, avertissement, confirmation }

class PriseEnChargePanel extends StatefulWidget {
  final String detailId;
  const PriseEnChargePanel({super.key, required this.detailId});

  @override
  State<PriseEnChargePanel> createState() => _PriseEnChargePanelState();
}

class _PriseEnChargePanelState extends State<PriseEnChargePanel> {
  final Map<String, TextEditingController> _valeurs = {};
  final Map<String, TextEditingController> _taux = {};

  /// Références affichées par le serveur à l'ouverture (puis après chaque envoi) : base de « modifié ».
  Map<String, ReferenceTp> _base = {};
  List<String> _ordre = [];

  bool _envoi = false;
  String? _message;
  _Ton _ton = _Ton.refus;

  /// Confirmation en attente (§ 5.3).
  PlanReference? _aConfirmer;
  bool _confirmationPrete = false;
  Timer? _minuterie;
  List<String> _effets = const [];
  int _demandeEffets = 0;

  AssuranceController get _c => context.read<AssuranceController>();

  @override
  void initState() {
    super.initState();
    final item = _c.ligne(widget.detailId);
    if (item != null) _rebaser(_c.referencesDe(item), premiere: true);
  }

  @override
  void dispose() {
    _minuterie?.cancel();
    for (final t in [..._valeurs.values, ..._taux.values]) {
      t.dispose();
    }
    super.dispose();
  }

  /// Nouvelles références du serveur : un champ que l'utilisateur n'a pas touché prend la nouvelle valeur ; une saisie
  /// en cours est gardée.
  void _rebaser(List<ReferenceTp> refs, {bool premiere = false}) {
    _rebaseEnCours = true;
    for (final r in refs) {
      final avant = _base[r.tpId];
      final v = _valeurs.putIfAbsent(r.tpId, () => TextEditingController()..addListener(_saisie));
      final t = _taux.putIfAbsent(r.tpId, () => TextEditingController()..addListener(_saisie));
      if (premiere || avant == null || v.text.trim() == '${avant.valeur}') v.text = '${r.valeur}';
      if (premiere || avant == null || t.text.trim() == '${avant.taux}') t.text = '${r.taux}';
    }
    _base = {for (final r in refs) r.tpId: r};
    _ordre = [for (final r in refs) r.tpId];
    _rebaseEnCours = false;
  }

  bool _rebaseEnCours = false;

  void _saisie() {
    if (!mounted || _rebaseEnCours) return;
    setState(() {
      // Une saisie changée annule une confirmation en attente (rien n'a été envoyé).
      if (_aConfirmer != null) _annulerConfirmation();
    });
  }

  Map<String, SaisieTp> get _saisies => {for (final id in _ordre) id: (valeur: _valeurs[id]!.text, taux: _taux[id]!.text)};

  List<ReferenceTp> get _refs => [for (final id in _ordre) _base[id]!];

  bool get _modifie => _refs.any((r) => saisieModifiee(r, _saisies[r.tpId]!));

  void _annulerConfirmation() {
    _aConfirmer = null;
    _confirmationPrete = false;
    _minuterie?.cancel();
    _effets = const [];
    _demandeEffets++;
    if (_ton == _Ton.confirmation) _message = null;
  }

  Future<void> _enregistrer(SaleItemDetail item) async {
    if (_envoi || _aConfirmer != null) return;
    final plan = planReference(_refs, _saisies, prixVente: item.intPRICEUNITAIR, priseEnChargeTotale: _c.reglagesPrixReference.priseEnChargeTotale);
    if (plan.refus != null) {
      setState(() {
        _message = plan.refus;
        _ton = _Ton.refus;
      });
      return;
    }
    if (plan.etapes.isEmpty) return; // rien de changé : rien n'est envoyé
    final choisie = plan.aConfirmer;
    if (choisie != null) {
      // § 5.3 : pas de fenêtre, le bouton devient la confirmation ; rien n'est envoyé avant.
      setState(() {
        _aConfirmer = plan;
        _confirmationPrete = false;
        _message = '${choisie.nom} paiera 100 % de sa base sur cette ligne, avant les autres assurances '
            '(cette vente seulement).';
        _ton = _Ton.confirmation;
      });
      _minuterie = Timer(delaiConfirmationPremier, () {
        if (mounted && _aConfirmer == plan) setState(() => _confirmationPrete = true);
      });
      final demande = ++_demandeEffets;
      final valeur = int.tryParse(_saisies[choisie.tpId]!.valeur.trim()) ?? choisie.valeur;
      final parts = await _c.partsSiPremier(widget.detailId, choisie, valeur);
      final effets = effetsPremier(parts, choisie, _refs);
      if (mounted && demande == _demandeEffets && _aConfirmer == plan && effets.isNotEmpty) setState(() => _effets = effets);
      return;
    }
    await _envoyer(plan);
  }

  Future<void> _confirmer() async {
    final plan = _aConfirmer;
    if (plan == null || !_confirmationPrete || _envoi) return;
    await _envoyer(plan);
  }

  Future<void> _envoyer(PlanReference plan) async {
    final nav = Navigator.of(context);
    setState(() {
      _envoi = true;
      _message = null;
    });
    final r = await _c.enregistrerPriseEnCharge(widget.detailId, plan.etapes, avecNom: _ordre.length > 1);
    if (!mounted) return;
    final item = _c.ligne(widget.detailId);
    setState(() {
      _envoi = false;
      _aConfirmer = null;
      _confirmationPrete = false;
      _minuterie?.cancel();
      _effets = const [];
      if (item != null) _rebaser(_c.referencesDe(item));
      _message = r.message;
      _ton = r.avertissement ? _Ton.avertissement : _Ton.refus;
    });
    if (r.fermer || (r.succes && r.message == null) || item == null) nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<AssuranceController>();
    final item = c.ligne(widget.detailId);
    final refs = item == null ? const <ReferenceTp>[] : c.referencesDe(item);
    if (item == null || refs.isEmpty || !c.prixReferenceActif) {
      // Ligne retirée, fonction coupée : le panneau n'a plus d'objet.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_envoi) Navigator.of(context).maybePop();
      });
      return const SizedBox(height: 1);
    }
    if (!_envoi && _differentes(refs)) {
      // Lignes relues par ailleurs (quantité, assurance) : références du serveur reprises après cette image.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_envoi) setState(() => _rebaser(refs));
      });
    }
    final indisponible = c.priseEnChargeIndisponible;
    final clavier = MediaQuery.viewInsetsOf(context).bottom;
    final enregistrable = !_envoi && indisponible == null && _modifie && !c.finished;
    final confirmation = _aConfirmer?.aConfirmer;
    return Padding(
      padding: EdgeInsets.only(bottom: clavier),
      child: Column(key: const ValueKey('pec-panneau'), mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // En-tête et assurances défilent ; message et boutons restent fixes, au-dessus du clavier.
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Prise en charge', style: TextStyle(fontSize: 13, color: Pal.muted, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(item.strNAME, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Pal.ink)),
                  Text('prix de vente ${Constants.formatNumber(item.intPRICEUNITAIR)} · qté ${item.intQUANTITY}',
                      key: const ValueKey('pec-entete'), style: const TextStyle(fontSize: 13, color: Pal.muted)),
                ]),
              ),
              const Divider(height: 1, color: Pal.line),
              const SizedBox(height: 8),
              for (final r in _refs)
                Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: _ligne(r, item, enabled: !_envoi && indisponible == null)),
            ]),
          ),
        ),
        const Divider(height: 1, color: Pal.line),
        if (indisponible != null) _bandeau(indisponible, _Ton.refus, const ValueKey('pec-indisponible')),
        if (_message != null) _bandeau([_message!, ..._effets].join('\n'), _ton, const ValueKey('pec-message')),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(children: [
            Expanded(
              flex: 2,
              child: SizedBox(
                height: 50,
                child: OutlinedButton(
                  key: ValueKey(confirmation == null ? 'pec-fermer' : 'pec-annuler'),
                  style: outlineButton,
                  onPressed: _envoi
                      ? null
                      : confirmation == null
                          ? () => Navigator.of(context).pop()
                          : () => setState(_annulerConfirmation),
                  child: Text(confirmation == null ? 'Fermer' : 'Annuler'),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 3,
              child: SizedBox(
                height: 50,
                child: ElevatedButton(
                  key: ValueKey(confirmation == null ? 'pec-enregistrer' : 'pec-confirmer'),
                  style: navyButton,
                  onPressed: confirmation == null
                      ? (enregistrable ? () => _enregistrer(item) : null)
                      : (_confirmationPrete && !_envoi ? _confirmer : null),
                  child: _envoi
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(confirmation == null ? 'Enregistrer' : 'Confirmer : ${confirmation.nom} passe en premier', maxLines: 1),
                        ),
                ),
              ),
            ),
          ]),
        ),
      ]),
    );
  }

  bool _differentes(List<ReferenceTp> refs) {
    if (refs.length != _ordre.length) return true;
    for (final r in refs) {
      final b = _base[r.tpId];
      if (b == null || b.valeur != r.valeur || b.taux != r.taux || b.defaut != r.defaut || b.premier != r.premier) return true;
    }
    return false;
  }

  Widget _bandeau(String texte, _Ton ton, Key key) {
    final (fond, encre, icone) = switch (ton) {
      _Ton.refus => (const Color(0xFFFEF2F2), const Color(0xFF991B1B), Icons.error_outline),
      _Ton.avertissement => (const Color(0xFFFFF7ED), const Color(0xFF9A3412), Icons.warning_amber_rounded),
      _Ton.confirmation => (const Color(0xFFEFF6FF), Pal.navy, Icons.help_outline),
    };
    return Container(
      key: key,
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: fond, borderRadius: BorderRadius.circular(10)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icone, size: 18, color: encre),
        const SizedBox(width: 8),
        Expanded(child: Text(texte, style: TextStyle(fontSize: 13, color: encre, height: 1.3))),
      ]),
    );
  }

  /// Une assurance : nom (sur toute la largeur, les noms longs passent à la ligne), prix de référence et taux.
  Widget _ligne(ReferenceTp r, SaleItemDetail item, {required bool enabled}) {
    final s = _saisies[r.tpId]!;
    final change = saisieModifiee(r, s);
    // Valeurs par défaut en gris, vraies références et valeurs changées en couleur (comme le web).
    final couleur = r.defaut && !change ? Pal.muted : Pal.navy;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(r.nom, key: ValueKey('pec-nom-${r.tpId}'), maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Pal.ink)),
          ),
          if (r.premier)
            Container(
              key: ValueKey('pec-premier-${r.tpId}'),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: const Color(0xFFE0ECFF), borderRadius: BorderRadius.circular(8)),
              child: const Text('passe en premier', style: TextStyle(fontSize: 11.5, color: Pal.navy, fontWeight: FontWeight.w600)),
            )
          else if (r.defaut)
            const Text('par défaut', style: TextStyle(fontSize: 11.5, color: Pal.muted)),
        ]),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(flex: 3, child: _champ(_valeurs[r.tpId]!, 'Prix de référence', ValueKey('pec-valeur-${r.tpId}'), couleur, enabled, 9)),
          const SizedBox(width: 10),
          Expanded(flex: 2, child: _champ(_taux[r.tpId]!, 'Taux', ValueKey('pec-taux-${r.tpId}'), couleur, enabled, 3, suffixe: '%')),
        ]),
      ]),
    );
  }

  Widget _champ(TextEditingController ctrl, String label, Key key, Color couleur, bool enabled, int longueur, {String? suffixe}) => SizedBox(
        height: 52,
        child: TextField(
          key: key,
          controller: ctrl,
          enabled: enabled,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.next,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(longueur)],
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: couleur),
          // Toucher un champ sélectionne sa valeur.
          onTap: () => ctrl.selection = TextSelection(baseOffset: 0, extentOffset: ctrl.text.length),
          decoration: InputDecoration(
            labelText: label,
            suffixText: suffixe,
            isDense: false,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      );
}
