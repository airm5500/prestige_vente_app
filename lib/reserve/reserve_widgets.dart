// lib/reserve/reserve_widgets.dart
// Éléments communs des écrans « Réserve » : sens du mouvement, stocks rayon / réserve, saisie de quantité.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:prestige_vente_app/reserve/reserve_models.dart';
import 'package:prestige_vente_app/reserve/reserve_regles.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';

/// Couleur associée à un sens (même couleur partout pour ne pas confondre).
Color couleurSens(SensReserve s) => s == SensReserve.versRayon ? const Color(0xFF0F766E) : const Color(0xFF7C3AED);

IconData iconeSens(SensReserve s) => s == SensReserve.versRayon ? Icons.move_up : Icons.move_down;

/// Pastille « Réserve → Rayon ».
class SensBadge extends StatelessWidget {
  final SensReserve sens;
  final bool clair;
  const SensBadge(this.sens, {super.key, this.clair = false});

  @override
  Widget build(BuildContext context) {
    final c = couleurSens(sens);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: clair ? Colors.white : c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(iconeSens(sens), size: 15, color: c),
        const SizedBox(width: 4),
        // 4.11.0 : le libellé passe à la ligne plutôt que de déborder (ANO-07, fenêtres étroites, texte agrandi).
        Flexible(child: Text(sens.fleche, style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 12))),
      ]),
    );
  }
}

/// « Rayon 12 · Réserve 40 » : le stock source est mis en avant.
class StocksLigne extends StatelessWidget {
  final int rayon;
  final int reserve;
  final SensReserve sens;
  const StocksLigne({super.key, required this.rayon, required this.reserve, required this.sens});

  @override
  Widget build(BuildContext context) {
    Widget bloc(String label, int v, bool source) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: source ? const Color(0xFFFFF7E6) : const Color(0xFFF2F4F8),
            borderRadius: BorderRadius.circular(8),
            border: source ? Border.all(color: const Color(0xFFF5C26B)) : null,
          ),
          child: Text('$label $v', style: TextStyle(fontSize: 12.5, fontWeight: source ? FontWeight.w700 : FontWeight.w500, color: v < 0 ? Colors.red : Pal.ink)),
        );
    return Wrap(spacing: 6, runSpacing: 4, children: [
      bloc('Rayon', rayon, sens == SensReserve.versReserve),
      bloc('Réserve', reserve, sens == SensReserve.versRayon),
    ]);
  }
}

/// 5.6.0 : texte d'un emplacement (« Réserve : R-03 », « Rayon : A12 ») ; null : rien à afficher (champ absent).
/// Emplacement réserve envoyé mais vide : « Réserve : non renseigné » (la fiche article ne le porte pas encore).
String? texteEmplacement(String lieu, String? code) {
  if (code == null) return null;
  final c = code.trim();
  if (c.isEmpty) return lieu == 'Réserve' ? 'Réserve : non renseigné' : null;
  return '$lieu : $c';
}

/// 5.6.0 : emplacements (code géographique) du rayon et de la réserve, dans l'ordre du mouvement : d'où partent les
/// boîtes, puis où elles vont (« Réserve : R-03 → Rayon : A12 » pour Réserve → Rayon). L'emplacement de la réserve
/// n'apparaît que si le serveur l'envoie (demande 74) ; passe à la ligne sur un écran étroit (Sunmi 360 dp).
class EmplacementsLigne extends StatelessWidget {
  final String? rayon;
  final String? reserve;
  final SensReserve sens;
  const EmplacementsLigne({super.key, required this.rayon, required this.reserve, required this.sens});

  @override
  Widget build(BuildContext context) {
    final tr = texteEmplacement('Rayon', rayon), tv = texteEmplacement('Réserve', reserve);
    if (tr == null && tv == null) return const SizedBox.shrink();
    Widget puce(Key key, String texte, bool source) => Container(
          key: key,
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
            color: source ? const Color(0xFFFFF7E6) : const Color(0xFFEFF4FA),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: source ? const Color(0xFFF5C26B) : const Color(0xFFC9D6E6)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.place_outlined, size: 14, color: Color(0xFF3D4B60)),
            const SizedBox(width: 3),
            Flexible(
              child: Text(texte,
                  softWrap: true,
                  style: TextStyle(fontSize: 12.5, fontWeight: source ? FontWeight.w700 : FontWeight.w600, color: Pal.ink)),
            ),
          ]),
        );
    final versRayon = sens == SensReserve.versRayon;
    final r = tr == null ? null : puce(const ValueKey('reserve-empl-rayon'), tr, !versRayon);
    final v = tv == null ? null : puce(const ValueKey('reserve-empl-reserve'), tv, versRayon);
    final ordre = [if (versRayon) v else r, if (versRayon) r else v].whereType<Widget>().toList();
    return Semantics(
      label: 'Emplacements : ${[if (versRayon) tv else tr, if (versRayon) tr else tv].whereType<String>().join(', puis ')}',
      excludeSemantics: true,
      child: Wrap(spacing: 4, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        for (var i = 0; i < ordre.length; i++) ...[
          if (i > 0) const Icon(Icons.arrow_forward, size: 14, color: Pal.muted),
          ordre[i],
        ],
      ]),
    );
  }
}

/// Saisie d'une quantité à déplacer : entier > 0, borné par le stock source. Renvoie null si annulé.
Future<int?> demanderQuantite(
  BuildContext context, {
  required String produit,
  required SensReserve sens,
  required int disponible,
  int? initiale,
  String? aide,
}) =>
    showDialog<int>(
      context: context,
      builder: (_) => _QuantiteDialog(produit: produit, sens: sens, disponible: disponible, initiale: initiale, aide: aide),
    );

class _QuantiteDialog extends StatefulWidget {
  final String produit;
  final SensReserve sens;
  final int disponible;
  final int? initiale;
  final String? aide;
  const _QuantiteDialog({required this.produit, required this.sens, required this.disponible, this.initiale, this.aide});

  @override
  State<_QuantiteDialog> createState() => _QuantiteDialogState();
}

class _QuantiteDialogState extends State<_QuantiteDialog> {
  late final TextEditingController _c = TextEditingController(text: widget.initiale == null ? '' : '${widget.initiale}');
  String? _erreur;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _valider() {
    final e = validerQuantite(_c.text, disponible: widget.disponible, sens: widget.sens);
    if (e != null) {
      setState(() => _erreur = e);
      return;
    }
    Navigator.of(context).pop(lireQuantite(_c.text));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.produit, maxLines: 2, overflow: TextOverflow.ellipsis),
        content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          SensBadge(widget.sens),
          const SizedBox(height: 8),
          Text('Stock ${widget.sens.source} disponible : ${widget.disponible}', style: const TextStyle(color: Pal.muted)),
          if (widget.aide != null && widget.aide!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(widget.aide!, style: const TextStyle(fontSize: 12, color: Pal.muted)),
          ],
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('reserve-quantite'),
            controller: _c,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
            decoration: InputDecoration(labelText: 'Quantité (boîtes)', errorText: _erreur, errorMaxLines: 3),
            onSubmitted: (_) => _valider(),
          ),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Annuler')),
          ElevatedButton(style: navyButton, onPressed: _valider, child: const Text('Valider')),
        ],
      );
}

/// 5.11.0 : réponse de la fenêtre de collecte d'une ligne.
sealed class SaisieCollecte {
  const SaisieCollecte();
}

/// Quantité validée (Entrée du clavier, « Suivant » ou bouton « Valider »).
class QuantiteCollectee extends SaisieCollecte {
  final int quantite;
  const QuantiteCollectee(this.quantite);
}

/// « Passer » : produit laissé de côté pour l'instant (quantité inchangée).
class ProduitPasse extends SaisieCollecte {
  const ProduitPasse();
}

/// Code scanné à la douchette dans le champ quantité : aller à ce produit.
class CodeScanne extends SaisieCollecte {
  final String code;
  const CodeScanne(this.code);
}

/// 5.11.0 : collecte au terminal d'une ligne de suggestion : grand champ numérique (quantité proposée sélectionnée :
/// Entrée la confirme, une frappe la remplace), « Produit 3 / 12 », emplacement d'où partent les boîtes, grands
/// boutons « Passer » et « Valider ». Un CIP / EAN scanné à la douchette dans le champ amène sur ce produit.
/// null : « Arrêter » (ou fenêtre fermée).
Future<SaisieCollecte?> demanderQuantiteCollecte(
  BuildContext context, {
  required LigneSuggestion ligne,
  required SensReserve sens,
  required int rang,
  required int total,
  int? initiale,
}) =>
    showDialog<SaisieCollecte>(
      context: context,
      builder: (_) => _CollecteDialog(ligne: ligne, sens: sens, rang: rang, total: total, initiale: initiale),
    );

class _CollecteDialog extends StatefulWidget {
  final LigneSuggestion ligne;
  final SensReserve sens;
  final int rang;
  final int total;
  final int? initiale;
  const _CollecteDialog({required this.ligne, required this.sens, required this.rang, required this.total, this.initiale});

  @override
  State<_CollecteDialog> createState() => _CollecteDialogState();
}

class _CollecteDialogState extends State<_CollecteDialog> {
  late final TextEditingController _c = TextEditingController(text: widget.initiale == null ? '' : '${widget.initiale}')
    ..selection = TextSelection(baseOffset: 0, extentOffset: widget.initiale == null ? 0 : '${widget.initiale}'.length);
  String? _erreur;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _valider() {
    if (ressembleCode(_c.text)) {
      Navigator.of(context).pop(CodeScanne(_c.text.trim()));
      return;
    }
    final l = widget.ligne;
    final e = validerQuantite(_c.text, disponible: l.disponible(widget.sens), sens: widget.sens);
    if (e != null) {
      setState(() => _erreur = e);
      _c.selection = TextSelection(baseOffset: 0, extentOffset: _c.text.length);
      return;
    }
    Navigator.of(context).pop(QuantiteCollectee(lireQuantite(_c.text)!));
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.ligne;
    final source = widget.sens == SensReserve.versRayon ? l.emplacementReserve : l.emplacementRayon;
    final lieu = texteEmplacement(widget.sens == SensReserve.versRayon ? 'Réserve' : 'Rayon', source);
    return AlertDialog(
      key: const ValueKey('reserve-collecte'),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Produit ${widget.rang} / ${widget.total}',
            key: const ValueKey('reserve-collecte-rang'), style: const TextStyle(fontSize: 13, color: Pal.muted, fontWeight: FontWeight.w600)),
        const SizedBox(height: 2),
        Text(l.nom.isEmpty ? 'Produit' : l.nom, maxLines: 2, overflow: TextOverflow.ellipsis),
      ]),
      content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('CIP ${l.cip} · proposé ${l.qteProposee}', style: const TextStyle(color: Pal.muted, fontSize: 13)),
        const SizedBox(height: 4),
        Text('Stock ${widget.sens.source} disponible : ${l.disponible(widget.sens)}', style: const TextStyle(color: Pal.muted)),
        if (lieu != null) ...[
          const SizedBox(height: 4),
          Text(lieu, style: const TextStyle(fontWeight: FontWeight.w700, color: Pal.ink)),
        ],
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('reserve-quantite'),
          controller: _c,
          autofocus: true,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.next,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: Pal.ink),
          // Chiffres seulement à la main ; un code scanné (DataMatrix compris) peut contenir autre chose.
          inputFormatters: [LengthLimitingTextInputFormatter(80)],
          decoration: InputDecoration(labelText: 'Quantité (boîtes)', errorText: _erreur, errorMaxLines: 3, border: const OutlineInputBorder()),
          onSubmitted: (_) => _valider(),
          onEditingComplete: () {},
        ),
      ])),
      // Trois actions séparées : sur un écran étroit (Sunmi 360 dp, texte agrandi), elles passent les unes sous les
      // autres au lieu de déborder.
      actionsOverflowAlignment: OverflowBarAlignment.end,
      actionsOverflowButtonSpacing: 6,
      actions: [
        TextButton(
            key: const ValueKey('reserve-collecte-arreter'),
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Arrêter')),
        OutlinedButton(
            key: const ValueKey('reserve-collecte-passer'),
            style: OutlinedButton.styleFrom(minimumSize: const Size(64, 48)),
            onPressed: () => Navigator.of(context).pop(const ProduitPasse()),
            child: const Text('Passer')),
        ElevatedButton(
            key: const ValueKey('reserve-collecte-valider'),
            style: navyButton.copyWith(minimumSize: const WidgetStatePropertyAll(Size(88, 48))),
            onPressed: _valider,
            child: const Text('Valider')),
      ],
    );
  }
}

/// Bandeau d'aide rappelant le sens du mouvement.
class BandeauSens extends StatelessWidget {
  final SensReserve sens;
  const BandeauSens(this.sens, {super.key});

  @override
  Widget build(BuildContext context) {
    final c = couleurSens(sens);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12), border: Border.all(color: c.withValues(alpha: 0.35))),
      child: Row(children: [
        Icon(iconeSens(sens), color: c),
        const SizedBox(width: 10),
        Expanded(
          child: Text('${sens.fleche} : ${sens.action.toLowerCase()}. Les boîtes sortent du stock ${sens.source}.',
              // Texte un peu plus foncé que l'icône : contraste ≥ 4,5:1 sur le fond teinté (ANO-05 : 4,47 auparavant).
              style: TextStyle(color: Color.lerp(c, Colors.black, 0.2), fontWeight: FontWeight.w600, fontSize: 13)),
        ),
      ]),
    );
  }
}

/// Carte cliquable d'une suggestion à traiter (liste, reprise depuis le panier).
class CarteSuggestion extends StatelessWidget {
  final EnteteSuggestion entete;
  final VoidCallback onTap;
  const CarteSuggestion({super.key, required this.entete, required this.onTap});

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: SoftCard(
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(entete.ref.isEmpty ? 'Suggestion' : entete.ref, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Pal.ink)),
                const SizedBox(height: 2),
                Text(
                  [
                    '${entete.nbProduits} produit(s)',
                    if (entete.dateCreation.isNotEmpty) 'créée le ${entete.dateCreation}',
                    if (entete.createur.isNotEmpty) 'par ${entete.createur}',
                  ].join(' · '),
                  style: const TextStyle(fontSize: 12.5, color: Pal.muted),
                ),
                if (entete.motifLibelle.isNotEmpty) Text(entete.motifLibelle, style: const TextStyle(fontSize: 12.5, color: Pal.muted)),
              ]),
            ),
            const SizedBox(width: 8),
            entete.statut == StatutSuggestion.enCours ? StatusBadge.enCours() : StatusBadge.aCommencer(),
            const Icon(Icons.chevron_right, color: Pal.muted),
          ]),
        ),
      );
}

/// 4.11.0 (plan du 08/11) : confirmation du sens avant de créer une suggestion manuelle (texte du pharmacien).
Future<bool?> confirmerSensSuggestion(BuildContext context, SensReserve sens, {required int produits, required int boites}) => showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const ValueKey('reserve-confirmer-sens'),
        title: const Text('Créer la suggestion ?'),
        content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(sens == SensReserve.versRayon
              ? 'Vous allez créer une demande (suggestion) de sortie de la réserve, vous confirmez le sens ?'
              : 'Vous allez créer une demande (suggestion) de rangement en réserve, vous confirmez le sens ?'),
          const SizedBox(height: 12),
          SensBadge(sens),
          const SizedBox(height: 6),
          Text(sens.fleche, key: const ValueKey('reserve-confirmer-sens-fleche'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Pal.ink)),
          const SizedBox(height: 4),
          Text('$produits produit(s), $boites boîte(s)', style: const TextStyle(color: Pal.muted)),
        ])),
        actions: [
          TextButton(key: const ValueKey('reserve-confirmer-sens-non'), onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          ElevatedButton(
              key: const ValueKey('reserve-confirmer-sens-oui'), style: navyButton, onPressed: () => Navigator.pop(ctx, true), child: const Text('Oui, créer')),
        ],
      ),
    );
