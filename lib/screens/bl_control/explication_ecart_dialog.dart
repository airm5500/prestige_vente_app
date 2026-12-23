// lib/screens/bl_control/explication_ecart_dialog.dart
// 5.19.0 — Pointage BL : fenêtre « Expliquer l'écart » d'une ligne en écart (demande du pharmacien du 22/12).
// Motif parmi la liste fermée (MotifEcart) ; motif « Confusion avec un autre produit » : choix d'une autre ligne du BL,
// la suggestion (écart qui se compense peut-être) en tête, recherche par nom ou CIP ; commentaire court facultatif
// (200 caractères depuis 5.20.0, « pas de nom de patient »). Modifier, supprimer. Aucune quantité n'est modifiée.
// 5.23.0 : commentaire rendu nettoyé mais jamais tronqué ici (saisie limitée à 200 par le compteur).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:prestige_vente_app/api/models/bon_livraison_item.dart';
import 'package:prestige_vente_app/reception/ecarts_compenses.dart';
import 'package:prestige_vente_app/reception/explications_ecarts.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';

/// Ce que la fenêtre renvoie : une explication à enregistrer, ou la suppression de l'explication existante.
typedef SaisieExplication = ({bool supprimer, MotifEcart? motif, String? confonduId, String commentaire});

/// Ouvre la fenêtre pour [item] (écart [ecart]) ; null : annulée.
/// [lignes] : lignes du BL (choix du produit confondu) ; [suggestionId] : ligne de la paire suggérée ;
/// [ecarts] : écart de chaque ligne contrôlée (affiché dans la liste de choix).
Future<SaisieExplication?> ouvrirExplicationEcart(
  BuildContext context, {
  required BonLivraisonItem item,
  required int ecart,
  required List<BonLivraisonItem> lignes,
  required Map<String, int> ecarts,
  String? suggestionId,
  ExplicationEcart? existante,
}) =>
    showDialog<SaisieExplication>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ExplicationEcartDialog(
          item: item, ecart: ecart, lignes: lignes, ecarts: ecarts, suggestionId: suggestionId, existante: existante),
    );

class ExplicationEcartDialog extends StatefulWidget {
  const ExplicationEcartDialog({
    super.key,
    required this.item,
    required this.ecart,
    required this.lignes,
    required this.ecarts,
    this.suggestionId,
    this.existante,
  });

  final BonLivraisonItem item;
  final int ecart;
  final List<BonLivraisonItem> lignes;
  final Map<String, int> ecarts;
  final String? suggestionId;
  final ExplicationEcart? existante;

  @override
  State<ExplicationEcartDialog> createState() => _ExplicationEcartDialogState();
}

class _ExplicationEcartDialogState extends State<ExplicationEcartDialog> {
  MotifEcart? _motif;
  String? _confondu;
  late final TextEditingController _commentaire;

  @override
  void initState() {
    super.initState();
    final e = widget.existante;
    _motif = e?.motif ?? (widget.suggestionId != null ? MotifEcart.confusion : null);
    _confondu = e?.detailConfonduId ?? widget.suggestionId;
    _commentaire = TextEditingController(text: e?.commentaire ?? '');
  }

  @override
  void dispose() {
    _commentaire.dispose();
    super.dispose();
  }

  BonLivraisonItem? _ligne(String? id) => id == null ? null : widget.lignes.where((l) => l.id == id).firstOrNull;

  bool get _valide => _motif != null && (_motif != MotifEcart.confusion || _ligne(_confondu) != null);

  Future<void> _choisirProduit() async {
    final id = await showDialog<String>(
      context: context,
      builder: (_) => ChoixProduitConfondu(
        lignes: [for (final l in widget.lignes) if (l.id != widget.item.id) l],
        ecarts: widget.ecarts,
        suggestionId: widget.suggestionId,
        selection: _confondu,
      ),
    );
    if (id != null && mounted) setState(() => _confondu = id);
  }

  @override
  Widget build(BuildContext context) {
    final confondu = _ligne(_confondu);
    return AlertDialog(
      key: const Key('explication_dialog'),
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: const Text('Expliquer l\'écart'),
      content: SizedBox(
        width: 480,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.item.nomProduit.trim().isEmpty ? '—' : widget.item.nomProduit,
              maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, color: Pal.ink)),
          Text('Écart ${ecartSigne(widget.ecart)}', style: const TextStyle(color: Pal.muted)),
          const SizedBox(height: 8),
          const Text('Motif', style: TextStyle(fontWeight: FontWeight.w600, color: Pal.ink)),
          RadioGroupMotif(valeur: _motif, onChanged: (m) => setState(() => _motif = m)),
          if (_motif == MotifEcart.confusion) ...[
            const SizedBox(height: 4),
            OutlinedButton.icon(
              key: const Key('explication_choix_produit'),
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), alignment: Alignment.centerLeft),
              onPressed: _choisirProduit,
              icon: const Icon(Icons.swap_horiz),
              label: Text(
                confondu == null ? 'Choisir le produit confondu' : 'Avec : ${confondu.nomProduit}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            key: const Key('explication_commentaire'),
            controller: _commentaire,
            maxLength: longueurMaxCommentaireEcart,
            maxLines: 2,
            minLines: 1,
            keyboardType: TextInputType.text,
            textInputAction: TextInputAction.done,
            inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'[\x00-\x1F\x7F]'))],
            decoration: const InputDecoration(
              labelText: 'Commentaire',
              helperText: indicationCommentaireEcart,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 4),
          const Text('À vérifier : aucune quantité n\'est modifiée.', style: TextStyle(fontSize: 12, color: Pal.muted)),
        ]),
      ),
      actions: [
        if (widget.existante != null)
          TextButton(
            key: const Key('explication_supprimer'),
            style: TextButton.styleFrom(foregroundColor: const Color(0xFFB91C1C)),
            onPressed: () => Navigator.of(context).pop((supprimer: true, motif: null, confonduId: null, commentaire: '')),
            child: const Text('Supprimer'),
          ),
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Annuler')),
        ElevatedButton(
          key: const Key('explication_enregistrer'),
          style: navyButton,
          onPressed: !_valide
              ? null
              : () => Navigator.of(context).pop((
                    supprimer: false,
                    motif: _motif,
                    confonduId: _motif == MotifEcart.confusion ? _confondu : null,
                    // 5.23.0 : nettoyé sans troncature (la saisie est limitée à 200, compteur) ; le service tronque
                    // encore sans serveur V2 (5.22), le serveur V2 refuse un commentaire trop long (400, message affiché).
                    commentaire: nettoyerCommentaireEcart(_commentaire.text),
                  )),
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

/// Choix du motif (boutons radio, cibles de 48 dp).
class RadioGroupMotif extends StatelessWidget {
  const RadioGroupMotif({super.key, required this.valeur, required this.onChanged});
  final MotifEcart? valeur;
  final ValueChanged<MotifEcart> onChanged;

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        for (final m in MotifEcart.values)
          RadioListTile<MotifEcart>(
            key: Key('motif_${m.code}'),
            value: m,
            groupValue: valeur,
            dense: true,
            contentPadding: EdgeInsets.zero,
            visualDensity: VisualDensity.compact,
            title: Text(m.libelle),
            onChanged: (v) {
              if (v != null) onChanged(v);
            },
          ),
      ]);
}

/// Choix du produit confondu parmi les lignes du BL : suggestion en tête, recherche par nom ou CIP.
class ChoixProduitConfondu extends StatefulWidget {
  const ChoixProduitConfondu({super.key, required this.lignes, required this.ecarts, this.suggestionId, this.selection});
  final List<BonLivraisonItem> lignes;
  final Map<String, int> ecarts;
  final String? suggestionId;
  final String? selection;

  @override
  State<ChoixProduitConfondu> createState() => _ChoixProduitConfonduState();
}

class _ChoixProduitConfonduState extends State<ChoixProduitConfondu> {
  final _recherche = TextEditingController();

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  /// Suggestion d'abord, puis lignes en écart, puis les autres, chacune par nom.
  List<BonLivraisonItem> get _liste {
    final q = _recherche.text.trim().toLowerCase();
    final l = [
      for (final i in widget.lignes)
        if (q.isEmpty || i.nomProduit.toLowerCase().contains(q) || i.cip.contains(q)) i,
    ];
    int rang(BonLivraisonItem i) => i.id == widget.suggestionId ? 0 : ((widget.ecarts[i.id] ?? 0) != 0 ? 1 : 2);
    l.sort((a, b) {
      final r = rang(a).compareTo(rang(b));
      return r != 0 ? r : a.nomProduit.compareTo(b.nomProduit);
    });
    return l;
  }

  @override
  Widget build(BuildContext context) {
    final liste = _liste;
    return AlertDialog(
      key: const Key('choix_produit_confondu'),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: const Text('Produit confondu'),
      content: SizedBox(
        width: 480,
        height: 420,
        child: Column(children: [
          TextField(
            key: const Key('choix_produit_recherche'),
            controller: _recherche,
            maxLength: 64,
            onChanged: (_) => setState(() {}),
            inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'[\x00-\x1F\x7F]'))],
            decoration: const InputDecoration(
                hintText: 'Rechercher (nom, CIP)', prefixIcon: Icon(Icons.search), counterText: '', isDense: true, border: OutlineInputBorder()),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: liste.isEmpty
                ? const Center(child: Text('Aucune ligne du BL ne correspond.', textAlign: TextAlign.center))
                : ListView.builder(
                    itemCount: liste.length,
                    itemBuilder: (_, i) {
                      final l = liste[i];
                      final e = widget.ecarts[l.id] ?? 0;
                      final suggestion = l.id == widget.suggestionId;
                      return ListTile(
                        key: Key('choix_${l.id}'),
                        dense: true,
                        selected: l.id == widget.selection,
                        leading: Icon(suggestion ? Icons.lightbulb_outline : Icons.inventory_2_outlined),
                        title: Text(l.nomProduit.trim().isEmpty ? '—' : l.nomProduit, maxLines: 2, overflow: TextOverflow.ellipsis),
                        subtitle: Text([
                          if (suggestion) 'Suggestion',
                          if (e != 0) 'écart ${ecartSigne(e)}',
                          l.zoneGeoName,
                        ].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis),
                        onTap: () => Navigator.of(context).pop(l.id),
                      );
                    },
                  ),
          ),
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Annuler'))],
    );
  }
}
