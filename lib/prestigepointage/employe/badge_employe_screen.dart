// lib/prestigepointage/employe/badge_employe_screen.dart
// Prestige Pointage 1.4.0 — bouton « Se connecter à un poste (badge) » : affiche à l'écran le badge de l'employé
// EXACTEMENT tel que le web l'imprime (RhBadgeService.pourImpression / BadgePdf : QR code du contenu
// « PRESTIGE-BADGE|1|numéro|login|secret », correction d'erreur M, marge blanche ; ou Code 128 du numéro pour un badge
// imprimé en code-barres), pour le présenter au lecteur de codes-barres d'un poste de l'officine (page de connexion
// du web : « Se connecter avec mon badge », POST v1/user/auth-badge ; la connexion exige le QR).
//
// SÉCURITÉ (le code est un secret d'authentification) :
//  - lu sur le serveur à CHAQUE affichage (SessionEmploye.monBadge : GET v1/rh/moi/badge, demande 77) ; jamais écrit
//    (ni préférences, ni stockage sécurisé, ni fichier), jamais journalisé, jamais affiché en clair : seulement dessiné
//    en QR (ou Code 128 si le serveur le demande) ;
//  - écran protégé pendant l'affichage (FLAG_SECURE : ni capture, ni enregistrement, aperçu masqué) ;
//  - affiché 60 s, puis masqué et oublié ; masqué aussi dès que l'application
//    passe en arrière-plan ou que l'écran se ferme ; luminosité au maximum pendant l'affichage, rétablie ensuite.
// Serveur sans la route (actuel, 404) : « Disponible avec une version plus récente du serveur. » ; badge:false :
// « Aucun badge créé pour votre compte : demandez-le à l'administrateur. » ; success:false : message du serveur tel
// quel ; pinDemande : rappel que le code PIN sera demandé au poste.
//
// 1.4.1 (serveur : demande 77 livrée, 10 affichages en 15 min) : chaque lecture est un affichage compté par le
// serveur, donc JAMAIS de relecture automatique (ni au retour au premier plan, ni après le masquage : « Afficher de
// nouveau » reste un geste de l'employé). « Trop d'affichages du badge. Réessayez dans 30 s. » : affiché tel quel,
// « Réessayer » grisé pendant l'attente annoncée (« Réessayer dans 25 s ») ; « Badge à réimprimer par
// l'administrateur. » : affiché tel quel, sans « Réessayer » (une relecture ne changerait rien).
//
// 1.5.2 (demande 79) : badge jamais imprimé (`imprime: null`) → sous le code, « Badge pas encore imprimé : la carte
// n'a pas encore été imprimée par l'administrateur. Ce code est valable dès maintenant. » (icône info, orange foncé).
// Le format affiché reste celui de `format`.
import 'dart:async';

import 'package:barcode_widget/barcode_widget.dart';
import 'package:flutter/material.dart';
import 'package:prestige_vente_app/prestigepointage/employe/session_employe.dart';
import 'package:prestige_vente_app/prestigepointage/employe/telephone_employe.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// 1.5.2 (demande 79) : mention sous le code d'un badge dont la carte n'a encore jamais été imprimée (`imprime: null`).
/// Le serveur tire alors le secret comme à la première impression en QR : le code est accepté tout de suite par
/// auth-badge (connexion au poste) et au pointage (numéro du badge actif).
const mentionPasEncoreImprime =
    'Badge pas encore imprimé : la carte n\'a pas encore été imprimée par l\'administrateur. Ce code est valable dès maintenant.';

/// Orange foncé lisible sur fond clair (contraste > 4,5:1).
const _orangeFonce = Color(0xFF9A3412);

class EcranBadgeEmploye extends StatefulWidget {
  final SessionEmploye session;

  /// Durée maximale d'affichage (tests : raccourcie). Le serveur peut la réduire (`expireDans`).
  final Duration dureeMax;
  const EcranBadgeEmploye({super.key, required this.session, this.dureeMax = const Duration(seconds: 60)});

  @override
  State<EcranBadgeEmploye> createState() => _EcranBadgeEmployeState();
}

class _EcranBadgeEmployeState extends State<EcranBadgeEmploye> with WidgetsBindingObserver {
  /// Le code, en mémoire seulement le temps de l'affichage.
  BadgeAffiche? _badge;
  IssueBadge? _issue;
  bool _charge = false;
  bool _masque = false;
  int _reste = 0;
  Duration _duree = Duration.zero;
  Timer? _minuteur;

  /// 1.4.1 : secondes avant de pouvoir réessayer après « Trop d'affichages » (0 : bouton actif).
  int _attente = 0;
  Timer? _minuteurAttente;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(EcranTelephone.proteger(true));
    _demander();
  }

  Future<void> _demander() async {
    if (_attente > 0) return;
    setState(() {
      _charge = false;
      _masque = false;
      _issue = null;
    });
    final r = await widget.session.monBadge();
    if (!mounted) return;
    final b = r.badge;
    setState(() {
      _charge = true;
      _issue = r;
      _badge = b;
    });
    final attente = r.type == IssueBadgeType.tropDAffichages ? r.attente : null;
    if (attente != null && attente > Duration.zero) _attendre(attente);
    if (b != null) {
      _duree = b.duree < widget.dureeMax ? b.duree : widget.dureeMax;
      _reste = _duree.inSeconds;
      unawaited(EcranTelephone.luminosite(1.0));
      _minuteur?.cancel();
      _minuteur = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) return;
        setState(() => _reste--);
        if (_reste <= 0) _masquer();
      });
    }
  }

  /// 1.4.1 : « Réessayer » grisé pendant l'attente annoncée par le serveur (aucune relecture automatique).
  void _attendre(Duration d) {
    _minuteurAttente?.cancel();
    setState(() => _attente = d.inSeconds);
    _minuteurAttente = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _attente--);
      if (_attente <= 0) {
        t.cancel();
        _minuteurAttente = null;
      }
    });
  }

  /// Badge masqué et oublié ; luminosité rendue au téléphone.
  void _masquer() {
    _minuteur?.cancel();
    _minuteur = null;
    unawaited(EcranTelephone.luminosite(null));
    if (!mounted) {
      _badge = null;
      return;
    }
    setState(() {
      _badge = null;
      _masque = true;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _badge != null) _masquer();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _minuteur?.cancel();
    _minuteurAttente?.cancel();
    _badge = null;
    unawaited(EcranTelephone.luminosite(null));
    unawaited(EcranTelephone.proteger(false));
    super.dispose();
  }

  Widget _code(BadgeAffiche b, double cote) {
    if (b.symbologie == 'CODE128') {
      return BarcodeWidget(
        key: const Key('pe_badge_code'),
        barcode: Barcode.code128(),
        data: b.contenu,
        drawText: false,
        width: cote,
        height: cote * 0.45,
      );
    }
    // Comme BadgePdf (BarcodeQRCode, ErrorCorrectionLevel.M) : même contenu, même correction ; marge blanche.
    return QrImageView(
      key: const Key('pe_badge_code'),
      data: b.contenu,
      size: cote,
      padding: EdgeInsets.all(cote * 0.06),
      backgroundColor: Colors.white,
      errorCorrectionLevel: QrErrorCorrectLevel.M,
      semanticsLabel: 'Badge de connexion',
    );
  }

  Widget _message(IconData icone, String texte, {Color couleur = Pal.ink, Widget? action}) => Column(
        key: const Key('pe_badge_message'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icone, size: 56, color: couleur),
          const SizedBox(height: 12),
          Text(texte,
              key: const Key('pe_badge_texte'), textAlign: TextAlign.center, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: couleur)),
          if (action != null) ...[const SizedBox(height: 18), action],
        ],
      );

  Widget _bouton(String texte, Key cle, VoidCallback f, {IconData icone = Icons.refresh}) => SizedBox(
        height: 52,
        child: ElevatedButton.icon(key: cle, style: navyButton, onPressed: f, icon: Icon(icone), label: Text(texte)),
      );

  Widget _contenu(BoxConstraints c) {
    if (!_charge) {
      return const Column(mainAxisSize: MainAxisSize.min, children: [
        CircularProgressIndicator(),
        SizedBox(height: 14),
        Text('Lecture du badge sur le serveur…', style: TextStyle(color: Pal.muted)),
      ]);
    }
    final b = _badge;
    if (b != null) {
      final cote = (c.maxWidth - 48).clamp(160.0, 320.0);
      return Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('Présentez votre badge au lecteur du poste',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: Pal.ink)),
        const SizedBox(height: 4),
        const Text('Page de connexion : « Se connecter avec mon badge ».', textAlign: TextAlign.center, style: TextStyle(color: Pal.muted)),
        if (b.numero.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text('Badge n° ${b.numero}', key: const Key('pe_badge_numero'), style: const TextStyle(fontWeight: FontWeight.w700, color: Pal.navy)),
        ],
        if (b.pinDemande) ...[
          const SizedBox(height: 4),
          const Text('Le code PIN de votre badge sera demandé au poste.',
              key: Key('pe_badge_pin'), textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF7C2D12))),
        ],
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: Pal.line)),
          child: _code(b, cote),
        ),
        if (b.pasEncoreImprime) ...[
          const SizedBox(height: 10),
          // 1.5.2 (demande 79) : mention seulement, SOUS le code (ne le pousse jamais hors de l'écran) ; disparaît avec
          // le badge (60 s, arrière-plan, « Masquer maintenant »).
          SizedBox(
            key: const Key('pe_badge_pas_imprime'),
            width: cote + 28,
            child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(padding: EdgeInsets.only(top: 1), child: Icon(Icons.info_outline, size: 18, color: _orangeFonce)),
              SizedBox(width: 6),
              Expanded(
                child: Text(mentionPasEncoreImprime, style: TextStyle(fontSize: 13, height: 1.3, fontWeight: FontWeight.w600, color: _orangeFonce)),
              ),
            ]),
          ),
        ],
        const SizedBox(height: 14),
        SizedBox(
          width: cote + 28,
          child: LinearProgressIndicator(
            value: _duree.inSeconds == 0 ? 0 : _reste / _duree.inSeconds,
            minHeight: 6,
            borderRadius: BorderRadius.circular(3),
            color: Pal.amber,
            backgroundColor: Pal.line,
          ),
        ),
        const SizedBox(height: 6),
        Text('Masqué dans $_reste s', key: const Key('pe_badge_reste'), style: const TextStyle(fontWeight: FontWeight.w700, color: Pal.navy)),
        const SizedBox(height: 10),
        TextButton.icon(
          key: const Key('pe_badge_masquer'),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: _masquer,
          icon: const Icon(Icons.visibility_off_outlined),
          label: const Text('Masquer maintenant'),
        ),
      ]);
    }
    if (_masque) {
      return _message(Icons.visibility_off_outlined, 'Badge masqué. Affichez-le de nouveau pour vous connecter.',
          action: _bouton('Afficher de nouveau', const Key('pe_badge_nouveau'), _demander, icone: Icons.qr_code_2));
    }
    final i = _issue!;
    return switch (i.type) {
      IssueBadgeType.pasDeBadge => _message(Icons.badge_outlined, i.message),
      IssueBadgeType.routeAbsente => _message(Icons.system_update_alt, i.message, couleur: Pal.navy),
      IssueBadgeType.horsReseau =>
        _message(Icons.wifi_off, i.message, couleur: const Color(0xFFB91C1C), action: _bouton('Réessayer', const Key('pe_badge_reessayer'), _demander)),
      // Message du serveur tel quel ; une relecture ne changerait rien (et compterait dans la limite).
      IssueBadgeType.refusServeur => _message(Icons.error_outline, i.message, couleur: const Color(0xFFB91C1C)),
      // « Trop d'affichages du badge. Réessayez dans 30 s. » tel quel ; « Réessayer » grisé pendant l'attente.
      IssueBadgeType.tropDAffichages => _message(Icons.hourglass_top, i.message,
          couleur: const Color(0xFF7C2D12),
          action: SizedBox(
            height: 52,
            child: ElevatedButton.icon(
              key: const Key('pe_badge_reessayer'),
              style: navyButton,
              onPressed: _attente > 0 ? null : _demander,
              icon: const Icon(Icons.refresh),
              label: Text(_attente > 0 ? 'Réessayer dans $_attente s' : 'Réessayer'),
            ),
          )),
      _ => _message(Icons.error_outline, i.message, couleur: const Color(0xFFB91C1C), action: _bouton('Réessayer', const Key('pe_badge_reessayer'), _demander)),
    };
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        key: const Key('pe_badge_ecran'),
        backgroundColor: Pal.page,
        appBar: AppBar(
          title: const Text('Se connecter à un poste'),
          backgroundColor: Pal.navy,
          foregroundColor: Colors.white,
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, c) => SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: c.maxHeight - 40),
                child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 480), child: _contenu(c))),
              ),
            ),
          ),
        ),
      );
}
