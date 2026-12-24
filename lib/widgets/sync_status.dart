// lib/widgets/sync_status.dart
// Bandeaux communs : échec de chargement (≠ liste vide) et quantités non enregistrées sur le serveur.
import 'package:flutter/material.dart';
import 'package:prestige_vente_app/reception/controle_bl_serveur.dart';
import 'package:prestige_vente_app/providers/quantity_sync.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';

/// Échec de chargement : message clair et bouton « Réessayer ».
class LoadErrorBanner extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;
  const LoadErrorBanner({super.key, required this.message, this.onRetry});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
        decoration: BoxDecoration(
          color: const Color(0xFFFDECEC),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFF5C2C2)),
        ),
        child: Row(children: [
          Icon(Icons.cloud_off, color: Colors.red.shade700),
          const SizedBox(width: 10),
          Expanded(child: Text(message, style: TextStyle(color: Colors.red.shade900, fontSize: 13))),
          if (onRetry != null) TextButton(onPressed: onRetry, child: const Text('Réessayer')),
        ]),
      );
}

/// Écran entier quand rien n'a pu être chargé (au lieu de « aucun résultat »).
class LoadErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const LoadErrorView({super.key, required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.cloud_off, size: 56, color: Colors.red.shade400),
            const SizedBox(height: 12),
            const Text('Chargement impossible', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Pal.ink)),
            const SizedBox(height: 6),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(color: Pal.muted)),
            const SizedBox(height: 16),
            ElevatedButton.icon(style: navyButton, onPressed: onRetry, icon: const Icon(Icons.refresh), label: const Text('Réessayer')),
          ]),
        ),
      );
}

/// Quantités saisies mais pas encore enregistrées sur le serveur.
/// 5.25.0 : [count] : quantités de l'utilisateur connecté (« Réessayer ») ; [autres] : quantités saisies par un autre
/// utilisateur, gardées et non envoyées (« Saisie par un autre utilisateur : non envoyée », sans bouton, jamais de nom).
/// 5.27.0 : bandeau compact : marges réduites, texte sur plusieurs lignes limité à [partMaxEcran] de la hauteur de
/// l'écran (au-delà, le texte défile dans le bandeau ; « Réessayer » reste visible) : l'écran du BL ne déborde plus à
/// 360 × 640 dp et texte × 1,3.
class UnsyncedBanner extends StatelessWidget {
  final int count;
  final int autres;
  final bool retrying;
  final VoidCallback onRetry;
  const UnsyncedBanner({super.key, required this.count, this.autres = 0, required this.retrying, required this.onRetry});

  /// Part maximale de la hauteur de l'écran occupée par le texte du bandeau.
  static const double partMaxEcran = 0.13;

  /// Hauteur minimale du bandeau (bouton « Réessayer » de 48 dp, marges comprises).
  static const double hauteurMin = 64;

  /// Texte du bandeau, défilant au-delà de [partMaxEcran] de la hauteur de l'écran, ou de la hauteur laissée par
  /// l'écran ([maxBandeau], hauteur maximale du bandeau entier).
  static Widget _texte(BuildContext context, String texte, TextStyle style, double maxBandeau) {
    var max = (MediaQuery.sizeOf(context).height * partMaxEcran).clamp(40.0, 160.0);
    if (maxBandeau.isFinite) max = max.clamp(36.0, (maxBandeau - 22).clamp(36.0, 160.0));
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: max),
      child: Scrollbar(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(right: 6),
          child: Text(texte, style: style),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (count == 0 && autres == 0) return const SizedBox.shrink();
    // 5.27.0 : hauteur laissée par l'écran (BoxConstraints de l'écran du BL), sinon seulement la part de l'écran.
    return LayoutBuilder(builder: (context, c) => _bandeau(context, c.maxHeight));
  }

  Widget _bandeau(BuildContext context, double maxBandeau) {
    if (count == 0) {
      return Container(
        key: const ValueKey('quantites-autre-utilisateur'),
        margin: const EdgeInsets.fromLTRB(12, 6, 12, 2),
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
        decoration: BoxDecoration(
          color: const Color(0xFFF1F3F6),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFD5DBE3)),
        ),
        child: Row(children: [
          const Icon(Icons.person_off_outlined, color: Pal.muted, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: _texte(
              context,
              autres == 1
                  ? '1 quantité saisie par un autre utilisateur : non envoyée.'
                  : '$autres quantités saisies par un autre utilisateur : non envoyées.',
              const TextStyle(color: Pal.ink, fontSize: 13),
              maxBandeau,
            ),
          ),
        ]),
      );
    }
    return Container(
      key: const ValueKey('quantites-non-enregistrees'),
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 2),
      padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4E0),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFF5D08A)),
      ),
      child: Row(children: [
        Icon(Icons.sync_problem, color: Colors.orange.shade900, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: _texte(
            context,
            (count == 1
                    ? '1 quantité non enregistrée sur le serveur.'
                    : '$count quantités non enregistrées sur le serveur.') +
                (autres == 0
                    ? ''
                    : autres == 1
                        ? ' 1 autre saisie par un autre utilisateur : non envoyée.'
                        : ' $autres autres saisies par un autre utilisateur : non envoyées.'),
            TextStyle(color: Colors.orange.shade900, fontSize: 13, fontWeight: FontWeight.w600),
            maxBandeau,
          ),
        ),
        retrying
            ? const Padding(
                padding: EdgeInsets.all(12),
                child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
              )
            : TextButton(
                style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8), minimumSize: const Size(48, 48)),
                onPressed: onRetry,
                child: const Text('Réessayer')),
      ]),
    );
  }
}

/// Petite marque sur une ligne dont la quantité n'est pas (encore) enregistrée.
class LineSyncMark extends StatelessWidget {
  final bool unsynced;
  final bool sending;

  /// 5.25.0 : quantité non enregistrée saisie par un autre utilisateur (gardée, non envoyée).
  final bool autreAuteur;
  const LineSyncMark({super.key, required this.unsynced, required this.sending, this.autreAuteur = false});

  @override
  Widget build(BuildContext context) {
    if (sending) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 4),
        child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    if (!unsynced) return const SizedBox.shrink();
    if (autreAuteur) {
      return const Tooltip(
        message: texteSaisieAutreUtilisateur,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 4),
          child: Icon(Icons.person_off_outlined, size: 18, color: Pal.muted, semanticLabel: texteSaisieAutreUtilisateur),
        ),
      );
    }
    return Tooltip(
      message: 'Non enregistrée sur le serveur',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Icon(Icons.sync_problem, size: 18, color: Colors.orange.shade800),
      ),
    );
  }
}

/// 5.27.0 — Textes de la confirmation avant de remplacer une saisie non envoyée d'un autre utilisateur (jamais de nom,
/// jamais la quantité de l'autre).
const String titreRemplacerSaisie = 'Remplacer une saisie non envoyée ?';
const String texteRemplacerSaisie =
    'Un autre utilisateur a saisi une quantité sur cette ligne, elle n\'a pas été envoyée. Votre saisie la remplacera.';

/// 5.27.0 — Avant d'enregistrer une quantité de l'utilisateur connecté sur [detailId] : si la ligne a une quantité non
/// envoyée d'un autre utilisateur (ou d'auteur inconnu), demande confirmation. `true` : rien à remplacer, ou
/// « Remplacer » ; `false` : « Annuler » (rien ne change), ou écran fermé (aucune confirmation possible : rien n'est
/// remplacé).
Future<bool> confirmerRemplacementSaisie(BuildContext context, QuantitySync sync, String detailId) async {
  if (!sync.isUnsyncedAutre(detailId)) return true;
  if (!context.mounted) return false;
  final ok = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      key: const ValueKey('remplacer-saisie-autre'),
      icon: const Icon(Icons.person_off_outlined, color: Pal.muted),
      title: const Text(titreRemplacerSaisie),
      content: const SingleChildScrollView(child: Text(texteRemplacerSaisie)),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Annuler')),
        ElevatedButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Remplacer')),
      ],
    ),
  );
  return ok == true;
}

/// Message après un envoi refusé.
void showUnsyncedSnack(BuildContext context) {
  if (!context.mounted) return;
  // 5.7.0 (demande 75) : refus du serveur (droit du profil) : son message, tel quel.
  final refus = RefusControleBl.prendre();
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    backgroundColor: refus != null ? const Color(0xFF8B1A1A) : Colors.orange.shade900,
    content: Text(refus ?? 'Quantité non enregistrée sur le serveur (réseau ou serveur indisponible). Touchez « Réessayer ».'),
  ));
}

/// Avant de quitter un écran : attend les envois en cours puis, s'il reste des quantités non
/// enregistrées, propose de réessayer, rester ou quitter. Renvoie `true` si l'on peut quitter.
Future<bool> confirmLeaveWithUnsynced(BuildContext context, QuantitySync sync, Future<int> Function() retry) async {
  await sync.waitForPendingSends();
  if (!context.mounted) return false;
  final count = sync.unsyncedCount;
  if (count == 0) return true;
  final choice = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Quantités non enregistrées'),
      content: Text(
        count == 1
            // 5.27.0 : gardées sur le téléphone (plus perdues en quittant ni à l'arrêt de l'application).
            ? '1 quantité n\'a pas été enregistrée sur le serveur (réseau ou serveur indisponible). '
                'Elle reste gardée sur ce téléphone : « Réessayer » à la réouverture pour l\'envoyer.'
            : '$count quantités n\'ont pas été enregistrées sur le serveur (réseau ou serveur indisponible). '
                'Elles restent gardées sur ce téléphone : « Réessayer » à la réouverture pour les envoyer.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop('leave'), child: const Text('Quitter quand même')),
        TextButton(onPressed: () => Navigator.of(ctx).pop('stay'), child: const Text('Rester')),
        ElevatedButton(onPressed: () => Navigator.of(ctx).pop('retry'), child: const Text('Réessayer')),
      ],
    ),
  );
  if (choice == 'leave') return true;
  if (choice != 'retry') return false;
  final left = await retry();
  if (left == 0) return true;
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      backgroundColor: Colors.red.shade700,
      content: Text('$left quantité(s) toujours non enregistrée(s). Vérifiez le réseau.'),
    ));
  }
  return false;
}
