// lib/messagerie/messagerie_scope.dart
// 5.16.0 — Branchement de la messagerie sur l'application (Prestige Mobile seulement, lib/main.dart) :
//  - [MessagerieScope] (au-dessus du navigateur) : démarre la messagerie quand un compte est connecté, l'arrête à la
//    fin de session, efface ce qu'elle garde sur l'appareil à la déconnexion et au changement de compte
//    (EtatLocalVente), la suspend tant que la borne est ouverte ; affiche le bandeau des nouveaux messages ;
//  - [BandeauMessages] (P1) : en haut de l'écran, au premier plan seulement ; il ne prend JAMAIS le focus (la saisie
//    de la douchette continue dans le champ de la vente), ne ferme aucun écran ; 3 bandeaux au plus, puis
//    « + n nouveaux messages » ; durée `duree` du profil (0 = jusqu'à la fermeture) ; un toucher ouvre le fil par-dessus
//    l'écran courant (la vente en cours reste dessous) ;
//  - [BoutonMessages] : icône « Messages » avec la pastille des non-lus (accueil, écran de vente) ; rien tant que le
//    serveur n'a pas la messagerie (404 sur `profil`).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/borne/borne_launcher.dart';
import 'package:prestige_vente_app/connexion/changement_utilisateur.dart';
import 'package:prestige_vente_app/horsligne/horsligne.dart';
import 'package:prestige_vente_app/horsligne/synchro_officine.dart';
import 'package:prestige_vente_app/messagerie/messagerie_ecrans.dart';
import 'package:prestige_vente_app/messagerie/messagerie_service.dart';
import 'package:prestige_vente_app/providers/auth_provider.dart';
import 'package:prestige_vente_app/services/fingerprint_service.dart';
import 'package:prestige_vente_app/widgets/emplacement_messages.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:provider/provider.dart';

/// Branché une fois par lib/main.dart (Prestige Mobile seulement) : service autorisé, icône « Messages » posée dans
/// son emplacement (accueil, écran de vente).
void activerMessagerie() {
  MessagerieService.instance
    ..activee = true
    // Serveur version ≥ 1 seulement : X-Appareil (même empreinte que v1/appareil/nom et les synchronisations).
    ..empreinte = FingerprintService.empreinteAppareil;
  EmplacementMessages.fabrique = (c) => BoutonMessages(couleur: c);
}

class MessagerieScope extends StatefulWidget {
  final Widget child;

  /// Navigateur des fils ouverts depuis le bandeau (par défaut : celui de l'application).
  final GlobalKey<NavigatorState>? navigateur;
  const MessagerieScope({super.key, required this.child, this.navigateur});

  @override
  State<MessagerieScope> createState() => _MessagerieScopeState();
}

class _MessagerieScopeState extends State<MessagerieScope> {
  final MessagerieService _s = MessagerieService.instance;
  String? _session;

  void _effacer() => unawaited(_s.effacerLocal());

  @override
  void initState() {
    super.initState();
    EtatLocalVente.inscrire(_effacer);
    BorneLauncher.bornesOuvertes.addListener(_borne);
  }

  @override
  void dispose() {
    EtatLocalVente.desinscrire(_effacer);
    BorneLauncher.bornesOuvertes.removeListener(_borne);
    _s.arreter(notifier: false);
    super.dispose();
  }

  // Le compteur change pendant la construction (initState / dispose de l'hôte de la borne) : la messagerie le suit
  // juste après, hors de la construction.
  void _borne() => scheduleMicrotask(_s.borneChangee);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _suivre();
  }

  @override
  void didUpdateWidget(covariant MessagerieScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    _suivre();
  }

  void _suivre() {
    AuthProvider? auth;
    ApiService? api;
    try {
      auth = Provider.of<AuthProvider>(context);
      api = Provider.of<ApiService>(context);
    } catch (_) {
      return;
    }
    final u = auth.user;
    final connecte = auth.status == AuthStatus.Authenticated && u != null && u.userId.isNotEmpty;
    final serveur = api.dio.options.baseUrl;
    final session = connecte ? '$serveur|${u.userId}' : null;
    if (session == _session) return;
    _session = session;
    if (!connecte) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_session == null && _s.etat != EtatMessagerie.inconnu) _s.arreter();
      });
      return;
    }
    final a = api;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _session != session) return;
      unawaited(_s.demarrer(dio: () => a.dio, serveur: serveur, compte: u.userId, officine: SynchroOfficine.instance.courante?.id));
    });
  }

  @override
  Widget build(BuildContext context) => Stack(children: [
        widget.child,
        Positioned(left: 0, right: 0, top: 0, child: BandeauMessages(navigateur: widget.navigateur)),
      ]);
}

/// Nombre de bandeaux affichés au plus.
const int bandeauxMax = 3;

class BandeauMessages extends StatelessWidget {
  final GlobalKey<NavigatorState>? navigateur;
  const BandeauMessages({super.key, this.navigateur});

  NavigatorState? get _nav => (navigateur ?? HorsLigne.navigatorKey).currentState;

  @override
  Widget build(BuildContext context) {
    final s = MessagerieService.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([s, s.alertes]),
      builder: (context, _) {
        final alertes = s.alertes.value;
        if (!s.disponible || alertes.isEmpty) return const SizedBox.shrink();
        final visibles = alertes.length > bandeauxMax ? alertes.sublist(alertes.length - bandeauxMax) : alertes;
        final enPlus = alertes.length - visibles.length;
        final duree = s.profil?.duree ?? 45;
        // Jamais de focus : la saisie (douchette) reste dans le champ qui l'avait.
        return ExcludeFocus(
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
              child: Column(key: const ValueKey('msg-bandeaux'), mainAxisSize: MainAxisSize.min, children: [
                for (final a in visibles.reversed)
                  _Bandeau(
                    key: ValueKey('msg-bandeau-${a.numero}'),
                    alerte: a,
                    duree: duree,
                    onOuvrir: () {
                      s.fermerAlertesDe(a.avec);
                      final nav = _nav;
                      if (nav != null) unawaited(ouvrirFil(nav, avec: a.avec, nom: a.nom));
                    },
                    onFermer: () => s.fermerAlerte(a.numero),
                  ),
                if (enPlus > 0)
                  Material(
                    color: Pal.navy,
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      key: const ValueKey('msg-bandeau-plus'),
                      canRequestFocus: false,
                      borderRadius: BorderRadius.circular(10),
                      onTap: () {
                        s.fermerToutesAlertes();
                        final nav = _nav;
                        if (nav != null) {
                          unawaited(nav.push(MaterialPageRoute(builder: (_) => const ConversationsScreen(), settings: const RouteSettings(name: 'messagerie'))));
                        }
                      },
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 36),
                        child: Center(
                          child: Text('+ $enPlus nouveau${enPlus > 1 ? 'x' : ''} message${enPlus > 1 ? 's' : ''}',
                              style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ),
                  ),
              ]),
            ),
          ),
        );
      },
    );
  }
}

class _Bandeau extends StatefulWidget {
  final AlerteMsg alerte;
  final int duree;
  final VoidCallback onOuvrir;
  final VoidCallback onFermer;
  const _Bandeau({super.key, required this.alerte, required this.duree, required this.onOuvrir, required this.onFermer});

  @override
  State<_Bandeau> createState() => _BandeauState();
}

class _BandeauState extends State<_Bandeau> {
  Timer? _fin;

  @override
  void initState() {
    super.initState();
    // 0 : jusqu'à la fermeture.
    if (widget.duree > 0) _fin = Timer(Duration(seconds: widget.duree), widget.onFermer);
  }

  @override
  void dispose() {
    _fin?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.alerte;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Semantics(
        liveRegion: true,
        label: 'Nouveau message. ${a.texte}',
        child: Material(
          elevation: 6,
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            canRequestFocus: false,
            borderRadius: BorderRadius.circular(12),
            onTap: widget.onOuvrir,
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: const Border(left: BorderSide(color: Pal.amber, width: 5)),
              ),
              padding: const EdgeInsets.only(left: 10),
              child: Row(children: [
                const Icon(Icons.chat_bubble_outline, color: Pal.navy, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(a.texte,
                      key: ValueKey('msg-bandeau-texte-${a.numero}'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15, color: Pal.ink, fontWeight: FontWeight.w600)),
                ),
                // Le bandeau est posé au-dessus du navigateur (aucun Overlay) : pas d'infobulle, un libellé lu par
                // TalkBack / VoiceOver à la place.
                Semantics(
                  button: true,
                  label: 'Fermer',
                  child: InkResponse(
                    key: ValueKey('msg-bandeau-fermer-${a.numero}'),
                    canRequestFocus: false,
                    onTap: widget.onFermer,
                    radius: 24,
                    child: const SizedBox(width: 48, height: 48, child: Icon(Icons.close, color: Pal.muted)),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Icône « Messages » avec la pastille des non-lus ; rien si la messagerie n'est pas disponible.
class BoutonMessages extends StatelessWidget {
  final Color? couleur;
  const BoutonMessages({super.key, this.couleur});

  @override
  Widget build(BuildContext context) {
    final s = MessagerieService.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([s, s.nonLus]),
      builder: (context, _) {
        if (!s.disponible) return const SizedBox.shrink();
        final n = s.nonLus.value;
        return IconButton(
          key: const ValueKey('bouton-messages'),
          tooltip: n > 0 ? 'Messages : $n non lu${n > 1 ? 's' : ''}' : 'Messages',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          onPressed: () => ouvrirMessagerie(context),
          icon: Badge(
            key: const ValueKey('bouton-messages-pastille'),
            isLabelVisible: n > 0,
            backgroundColor: const Color(0xFFDC2626),
            label: Text(n > 99 ? '99+' : '$n'),
            child: Icon(n > 0 ? Icons.mark_chat_unread_outlined : Icons.chat_bubble_outline, color: couleur),
          ),
        );
      },
    );
  }
}
