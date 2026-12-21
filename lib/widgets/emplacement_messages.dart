// lib/widgets/emplacement_messages.dart
// 5.16.0 — Emplacement de l'icône « Messages » (messagerie entre collègues) dans l'accueil et l'écran de vente.
// Vide par défaut : seule Prestige Mobile le remplit (lib/main.dart → activerMessagerie, lib/messagerie/). Ainsi
// Prestige Pointage et PrestigePOS, qui partagent ces écrans, ne contiennent ni n'affichent la messagerie.
import 'package:flutter/widgets.dart';

class EmplacementMessages extends StatelessWidget {
  final Color? couleur;
  const EmplacementMessages({super.key, this.couleur});

  /// Contenu de l'emplacement (null : rien).
  static Widget Function(Color? couleur)? fabrique;

  @override
  Widget build(BuildContext context) => fabrique?.call(couleur) ?? const SizedBox.shrink();
}
