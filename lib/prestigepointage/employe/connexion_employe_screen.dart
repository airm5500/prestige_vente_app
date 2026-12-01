// lib/prestigepointage/employe/connexion_employe_screen.dart
// Prestige Pointage 1.4.0 — écrans de connexion du TÉLÉPHONE DE L'EMPLOYÉ, au MÊME DESIGN que l'écran de connexion
// de Prestige Mobile V3 (ConnexionScreen de lib/connexion, proposition A, non importé) : en-tête bleu nuit arrondi (logo, nom de
// l'application, nom de l'officine, état du serveur avec réessai automatique toutes les 10 s, « Changer » sous code
// administrateur), formulaire blanc (« Connexion », libellés, champs à icône, œil 48 px, case « Retenir le mot de
// passe », bouton ambre 54 px « Se connecter », erreurs icône + texte), pied (version, assistance) ; deux colonnes sur
// tablette. Widgets communs repris tels quels (Teintes, NomOfficine, IndicateurServeur, ControleServeur, MessageErreur,
// PiedConnexion, boutonAmbre, fondBleuNuit). Rien de propre à la vente (ni « Pointer » vers Prestige Pointage, ni
// licence, ni PIN personnel, ni « Qui êtes-vous ? »). Nom : « Prestige Pointage », logo : celui du lanceur (horloge).
//
//  - Étape « serveur » (première configuration seulement) : adresse pré-remplie avec la configuration par défaut de
//    Prestige Mobile (192.168.1.50, port 8080, application « prestige », HTTP) ; l'employé la modifie s'il le faut,
//    une fois. Ensuite, « Changer » demande le code administrateur de l'appareil, comme dans Prestige Mobile.
//  - Serveur qui ne répond pas : « Vous n'êtes pas sur le réseau de la pharmacie… » (encadré distinct d'un mot de
//    passe refusé et des refus du serveur) avec « Réessayer » ; nouvel essai automatique dès que le serveur répond.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:prestige_vente_app/connexion/assistance.dart';
import 'package:prestige_vente_app/connexion/connexion_commun.dart';
import 'package:prestige_vente_app/prestigepointage/employe/session_employe.dart';
import 'package:prestige_vente_app/prestigepointage/employe/telephone_employe.dart';
import 'package:prestige_vente_app/providers/settings_provider.dart';
import 'package:prestige_vente_app/serveur/panne_serveur.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:prestige_vente_app/widgets/responsive.dart';
import 'package:provider/provider.dart';

/// Nom affiché par l'application de pointage.
const nomPointage = 'Prestige Pointage';

/// Configuration par défaut du serveur : celle de Prestige Mobile V3 (SettingsProvider.loadSettings).
const adresseParDefaut = '192.168.1.50';
const portParDefaut = '8080';
const applicationParDefaut = 'prestige';

/// Couleur du logo de Prestige Pointage (fond de l'icône du lanceur, couleurs_prestigepointage.xml).
const _sarcelle = Color(0xFF0F766E);

/// Logo de Prestige Pointage dans la tuile blanche du logo de Prestige Mobile (LogoOfficine) : horloge et coche,
/// comme l'icône du lanceur (aucune image de plus dans l'application).
class LogoPointage extends StatelessWidget {
  final double taille;
  const LogoPointage({super.key, this.taille = 52});

  @override
  Widget build(BuildContext context) => Semantics(
        image: true,
        label: 'Logo $nomPointage',
        child: Container(
          key: const Key('pe_logo'),
          width: taille,
          height: taille,
          padding: EdgeInsets.all(taille * 0.12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(taille * 0.24),
            boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 12, offset: Offset(0, 4))],
          ),
          child: ExcludeSemantics(
            child: Container(
              decoration: BoxDecoration(color: _sarcelle, borderRadius: BorderRadius.circular(taille * 0.16)),
              child: Stack(children: [
                Center(child: Icon(Icons.schedule, color: Colors.white, size: taille * 0.5)),
                Positioned(
                  right: taille * 0.03,
                  bottom: taille * 0.03,
                  child: Container(
                    width: taille * 0.3,
                    height: taille * 0.3,
                    decoration: const BoxDecoration(color: Pal.amber, shape: BoxShape.circle),
                    child: Icon(Icons.check, color: Colors.white, size: taille * 0.22),
                  ),
                ),
              ]),
            ),
          ),
        ),
      );
}

/// Mise en page de l'écran de connexion de Prestige Mobile (téléphone : en-tête bleu arrondi au-dessus du formulaire ;
/// tablette ≥ 900 px : deux colonnes).
class PageConnexionEmploye extends StatelessWidget {
  final String cle;
  final Widget formulaire;
  final Widget? indicateur;
  final Future<void> Function() onModeBorne;
  const PageConnexionEmploye({super.key, required this.cle, required this.formulaire, required this.onModeBorne, this.indicateur});

  Widget _identite({required bool grande}) => Row(children: [
        LogoPointage(taille: grande ? 72 : 52),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(nomPointage,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white, fontSize: grande ? 30 : 21, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            NomOfficine(taille: grande ? 18 : 14, align: TextAlign.start),
          ]),
        ),
        // Borne de l'officine : administrateur seulement (code), comme en 1.3.0.
        PopupMenuButton<String>(
          key: const Key('pe_menu'),
          tooltip: 'Administration',
          icon: const Icon(Icons.more_vert, color: Colors.white),
          onSelected: (_) => onModeBorne(),
          itemBuilder: (_) => const [PopupMenuItem(key: Key('pe_mode_borne'), value: 'borne', child: Text('Borne de l\'officine (administrateur)'))],
        ),
      ]);

  Widget _pied(BuildContext context, Color couleur) => Column(mainAxisSize: MainAxisSize.min, children: [
        PiedConnexion(couleur: couleur),
        TextButton.icon(
          key: const Key('appeler_assistance'),
          style: TextButton.styleFrom(foregroundColor: couleur, minimumSize: const Size(48, 48)),
          onPressed: () => Assistance.appeler(context),
          icon: const Icon(Icons.call_outlined, size: 18),
          label: const Text('Appeler l\'assistance', style: TextStyle(fontWeight: FontWeight.w700)),
        ),
      ]);

  @override
  Widget build(BuildContext context) {
    final t = Teintes.of(context);
    if (Responsive.isExpanded(context)) {
      return Scaffold(
        key: Key(cle),
        backgroundColor: t.fond,
        body: Row(children: [
          Expanded(
            child: Container(
              decoration: fondBleuNuit,
              child: SafeArea(
                right: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(48, 16, 48, 16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Spacer(),
                    _identite(grande: true),
                    if (indicateur != null) ...[const SizedBox(height: 28), indicateur!],
                    const Spacer(),
                    Align(alignment: Alignment.centerLeft, child: _pied(context, texteSurBleu)),
                  ]),
                ),
              ),
            ),
          ),
          Expanded(
            child: SafeArea(
              left: false,
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
                  child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440), child: formulaire),
                ),
              ),
            ),
          ),
        ]),
      );
    }
    return Scaffold(
      key: Key(cle),
      backgroundColor: t.fond,
      body: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle.light,
            child: Container(
              decoration: const BoxDecoration(color: Pal.navy, borderRadius: BorderRadius.vertical(bottom: Radius.circular(24))),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 4, 16),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        _identite(grande: false),
                        if (indicateur != null) ...[
                          const SizedBox(height: 14),
                          Padding(padding: const EdgeInsets.only(right: 12), child: indicateur!),
                        ],
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Padding(padding: const EdgeInsets.fromLTRB(16, 20, 16, 8), child: formulaire),
            ),
          ),
          SafeArea(top: false, child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 8), child: _pied(context, t.attenue))),
        ]),
      ),
    );
  }
}

/// Champ au style de l'écran de connexion de Prestige Mobile.
InputDecoration decoConnexion(Teintes t, {required IconData icone, Widget? suffixe, bool erreur = false, bool occupe = false, String? aide}) => InputDecoration(
      prefixIcon: Icon(icone, color: erreur ? t.erreur : t.attenue),
      suffixIcon: suffixe,
      filled: true,
      fillColor: occupe ? t.champ.withValues(alpha: 0.6) : t.champ,
      hintText: aide,
      hintStyle: TextStyle(color: t.attenue, fontSize: 14),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: t.bordure)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: erreur ? t.erreur : t.bordure)),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: erreur ? t.erreur : (t == Teintes.sombre ? texteSurBleu : Pal.navy), width: 2)),
      errorStyle: TextStyle(color: t.erreur),
    );

Widget libelleConnexion(String texte, Teintes t, {bool erreur = false}) => Padding(
      padding: const EdgeInsets.only(bottom: 6, top: 4),
      child: Text(texte, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: erreur ? t.erreur : t.attenue)),
    );

/// Encadré « Hors du réseau de la pharmacie » (serveur qui ne répond pas) ou « Serveur indisponible » (Prestige
/// redémarre), avec « Réessayer ». Jamais pour un mot de passe refusé.
class EncadreHorsReseau extends StatelessWidget {
  final String message;
  final bool indisponible;
  final bool occupe;
  final VoidCallback onReessayer;
  final String? detail;
  const EncadreHorsReseau({super.key, required this.message, required this.onReessayer, this.indisponible = false, this.occupe = false, this.detail});

  @override
  Widget build(BuildContext context) {
    final t = Teintes.of(context);
    return Semantics(
      liveRegion: true,
      child: Container(
        key: const Key('pe_hors_reseau'),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: t.erreurFond, borderRadius: BorderRadius.circular(14), border: Border.all(color: t.erreur.withValues(alpha: 0.35))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(indisponible ? Icons.hourglass_top : Icons.wifi_off, color: t.erreur),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(indisponible ? MessagesServeur.titreIndisponible : HorsReseau.titre,
                    key: const Key('pe_hors_reseau_titre'), style: TextStyle(color: t.erreur, fontWeight: FontWeight.w800, fontSize: 15)),
                const SizedBox(height: 2),
                Text(message, key: const Key('pe_hors_reseau_message'), style: TextStyle(color: t.texte, fontSize: 13.5)),
                const SizedBox(height: 4),
                Text(detail ?? 'Votre identifiant et votre mot de passe ne sont pas en cause.', style: TextStyle(color: t.attenue, fontSize: 12.5)),
              ]),
            ),
          ]),
          const SizedBox(height: 10),
          SizedBox(
            height: 52,
            child: ElevatedButton.icon(
              key: const Key('pe_reessayer_connexion'),
              style: boutonAmbre(context),
              onPressed: occupe ? null : onReessayer,
              icon: occupe
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: Pal.onAmber))
                  : const Icon(Icons.refresh),
              label: const Text('Réessayer'),
            ),
          ),
        ]),
      ),
    );
  }
}

// =====================================================================================================================
// Étape « serveur » (première configuration)
// =====================================================================================================================

class EtapeServeurEmploye extends StatefulWidget {
  final Future<void> Function() onFait;
  final Future<void> Function() onModeBorne;
  const EtapeServeurEmploye({super.key, required this.onFait, required this.onModeBorne});

  @override
  State<EtapeServeurEmploye> createState() => _EtapeServeurEmployeState();
}

class _EtapeServeurEmployeState extends State<EtapeServeurEmploye> {
  late final SettingsProvider _s = context.read<SettingsProvider>();
  // 1.4.0 : configuration par défaut de Prestige Mobile pré-remplie (192.168.1.50:8080, « prestige »).
  late final _adresse = TextEditingController(text: _s.localIp.isEmpty ? adresseParDefaut : _s.localIp);
  late final _port = TextEditingController(text: _s.port.isEmpty ? portParDefaut : _s.port);
  late final _appli = TextEditingController(text: _s.appName.isEmpty ? applicationParDefaut : _s.appName);
  bool _occupe = false;
  String? _erreur;
  String? _horsReseau;
  bool _indisponible = false;
  bool _modifie = false;

  @override
  void initState() {
    super.initState();
    _s.addListener(_reprendre);
  }

  /// Réglages lus après l'ouverture : repris tant que l'employé n'a rien saisi.
  void _reprendre() {
    if (_modifie) return;
    if (_s.localIp.isNotEmpty) _adresse.text = _s.localIp;
    if (_s.port.isNotEmpty) _port.text = _s.port;
    if (_s.appName.isNotEmpty) _appli.text = _s.appName;
  }

  @override
  void dispose() {
    _s.removeListener(_reprendre);
    for (final c in [_adresse, _port, _appli]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _verifier() async {
    if (_occupe) return;
    final a = _adresse.text.trim();
    if (a.isEmpty) {
      setState(() => _erreur = 'Saisissez l\'adresse du serveur Prestige (ex. $adresseParDefaut).');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _occupe = true;
      _erreur = null;
      _horsReseau = null;
    });
    final ok = await _s.saveSettings(
        localIp: a,
        remoteIp: _s.remoteIp,
        appName: _appli.text.trim().isEmpty ? applicationParDefaut : _appli.text.trim(),
        port: _port.text.trim().isEmpty ? portParDefaut : _port.text.trim());
    if (ok) await _s.setConnectionMode(false);
    String? hors;
    if (!ok && _s.pingTls == null && _s.pingPanne == PanneServeur.injoignable) {
      hors = await HorsReseau.expliquer(Uri.tryParse(AdresseHote.de(a))?.host ?? a);
    }
    if (!mounted) return;
    setState(() {
      _occupe = false;
      _indisponible = !ok && _s.pingPanne == PanneServeur.indisponible;
      _horsReseau = hors;
      _erreur = ok || hors != null ? null : (_s.pingError.isEmpty ? MessagesServeur.injoignable : _s.pingError);
    });
    if (ok) await widget.onFait();
  }

  @override
  Widget build(BuildContext context) {
    final t = Teintes.of(context);
    return PageConnexionEmploye(
      cle: 'pe_serveur',
      onModeBorne: widget.onModeBorne,
      formulaire: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(header: true, child: Text('Serveur de la pharmacie', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: t.texte))),
        const SizedBox(height: 2),
        Text(
            'Adresse du serveur Prestige de l\'officine : celle par défaut convient le plus souvent. Elle n\'est demandée '
            'qu\'une fois.',
            style: TextStyle(fontSize: 14.5, color: t.attenue)),
        const SizedBox(height: 14),
        libelleConnexion('Adresse du serveur', t),
        TextField(
          key: const Key('pe_serveur_adresse'),
          controller: _adresse,
          enabled: !_occupe,
          autocorrect: false,
          enableSuggestions: false,
          keyboardType: TextInputType.url,
          style: TextStyle(fontSize: 16, color: t.texte),
          onChanged: (_) => _modifie = true,
          decoration: decoConnexion(t, icone: Icons.dns_outlined, occupe: _occupe, aide: adresseParDefaut),
        ),
        const SizedBox(height: 10),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              libelleConnexion('Port', t),
              TextField(
                key: const Key('pe_serveur_port'),
                controller: _port,
                enabled: !_occupe,
                keyboardType: TextInputType.number,
                style: TextStyle(fontSize: 16, color: t.texte),
                onChanged: (_) => _modifie = true,
                decoration: decoConnexion(t, icone: Icons.settings_ethernet, occupe: _occupe, aide: portParDefaut),
              ),
            ]),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              libelleConnexion('Application', t),
              TextField(
                key: const Key('pe_serveur_appli'),
                controller: _appli,
                enabled: !_occupe,
                autocorrect: false,
                style: TextStyle(fontSize: 16, color: t.texte),
                onChanged: (_) => _modifie = true,
                decoration: decoConnexion(t, icone: Icons.apps, occupe: _occupe, aide: applicationParDefaut),
              ),
            ]),
          ),
        ]),
        if (_erreur != null) ...[
          const SizedBox(height: 10),
          KeyedSubtree(key: const Key('pe_erreur'), child: MessageErreur(_erreur!)),
        ],
        const SizedBox(height: 16),
        SizedBox(
          height: 54,
          child: ElevatedButton(
            key: const Key('pe_serveur_suivant'),
            style: boutonAmbre(context).copyWith(
              backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? Pal.amber.withValues(alpha: 0.75) : Pal.amber),
              foregroundColor: const WidgetStatePropertyAll(Pal.onAmber),
            ),
            onPressed: _occupe ? null : _verifier,
            child: _occupe
                ? const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: Pal.onAmber)),
                    SizedBox(width: 12),
                    Flexible(child: Text('Vérification du serveur…', overflow: TextOverflow.ellipsis)),
                  ])
                : const Text('Vérifier et continuer', style: TextStyle(fontSize: 16.5)),
          ),
        ),
        if (_horsReseau != null || _indisponible) ...[
          const SizedBox(height: 14),
          EncadreHorsReseau(
            message: _horsReseau ?? MessagesServeur.indisponible,
            indisponible: _indisponible && _horsReseau == null,
            occupe: _occupe,
            detail: 'L\'adresse est gardée : touchez « Réessayer » une fois le téléphone sur le Wi-Fi de l\'officine.',
            onReessayer: _verifier,
          ),
        ],
      ]),
    );
  }
}

/// Hôte d'une adresse saisie (« 192.168.1.50 », « https://nom:8443 ») pour le message hors réseau.
class AdresseHote {
  AdresseHote._();
  static String de(String a) => a.contains('://') ? a : 'http://$a';
}

// =====================================================================================================================
// Étape « connexion »
// =====================================================================================================================

class EtapeConnexionEmploye extends StatefulWidget {
  final SessionEmploye session;
  final Future<void> Function() onModeBorne;
  final Future<void> Function() onChangerServeur;
  const EtapeConnexionEmploye({super.key, required this.session, required this.onModeBorne, required this.onChangerServeur});

  @override
  State<EtapeConnexionEmploye> createState() => _EtapeConnexionEmployeState();
}

class _EtapeConnexionEmployeState extends State<EtapeConnexionEmploye> {
  SessionEmploye get _session => widget.session;
  late final SettingsProvider _s = context.read<SettingsProvider>();
  late final ControleServeur _serveur = ControleServeur(() => _s.ping(_s.localIp, _s.portPour(_s.localIp), _s.appName), panneSonde: () => _s.pingPanne);
  final _form = GlobalKey<FormState>();
  late final _login = TextEditingController(text: _session.login);
  final _mdp = TextEditingController();
  final _focusLogin = FocusNode();
  final _focusMdp = FocusNode();
  bool _garder = true;
  bool _voir = false;

  /// Le serveur n'a pas répondu depuis l'ouverture de l'écran (ou le dernier essai réussi).
  bool _vuInjoignable = false;

  @override
  void initState() {
    super.initState();
    _serveur.addListener(_serveurChange);
    _serveur.verifier();
    _session.addListener(_sessionChange);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      (_login.text.isEmpty ? _focusLogin : _focusMdp).requestFocus();
    });
  }

  void _sessionChange() {
    if (!mounted) return;
    // Identifiant connu après la lecture des réglages (ouverture).
    if (_login.text.isEmpty && _session.login.isNotEmpty) _login.text = _session.login;
    setState(() {});
  }

  /// Le serveur répond de nouveau alors que la connexion automatique a échoué faute de réseau : nouvel essai seul.
  void _serveurChange() {
    final e = _serveur.etat;
    if (e == EtatServeur.injoignable) _vuInjoignable = true;
    if (e != EtatServeur.connecte || !_vuInjoignable) return;
    _vuInjoignable = false;
    final p = _session.echec?.panne;
    if (_session.occupe || (p != PanneConnexionEmploye.horsReseau && p != PanneConnexionEmploye.indisponible)) return;
    if (_session.motDePasseRetenu) {
      _session.connexionRetenue();
    } else {
      _session.oublierEchec(); // le serveur répond : il reste à saisir le mot de passe
    }
  }

  @override
  void dispose() {
    _serveur.removeListener(_serveurChange);
    _serveur.dispose();
    _session.removeListener(_sessionChange);
    _login.dispose();
    _mdp.dispose();
    _focusLogin.dispose();
    _focusMdp.dispose();
    super.dispose();
  }

  /// Mot de passe retenu pour cet identifiant : « Se connecter » sans le ressaisir.
  bool get _retenuPourCeCompte => _session.motDePasseRetenu && _login.text.trim() == _session.login;

  Future<void> _connecter() async {
    if (_session.occupe) return;
    if (!(_form.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    final String? m;
    if (_mdp.text.isEmpty && _retenuPourCeCompte) {
      m = await _session.connexionRetenue();
    } else {
      m = await _session.connexion(_login.text, _mdp.text, garder: _garder);
    }
    _mdp.clear(); // jamais gardé dans le champ
    if (!mounted) return;
    if (m != null) {
      final p = _session.echec?.panne;
      if (p == PanneConnexionEmploye.horsReseau || p == PanneConnexionEmploye.indisponible) {
        _serveur.signalerInjoignable(p == PanneConnexionEmploye.indisponible ? PanneServeur.indisponible : PanneServeur.injoignable);
      } else if (p == PanneConnexionEmploye.identifiants) {
        _focusMdp.requestFocus();
      }
    }
    setState(() {});
  }

  Future<void> _reessayer() async {
    if (_mdp.text.isNotEmpty || _retenuPourCeCompte) return _connecter();
    await _serveur.verifier();
    if (mounted && _serveur.etat == EtatServeur.connecte) {
      // Le serveur répond : il reste à saisir le mot de passe.
      _session.oublierEchec();
      _focusMdp.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Teintes.of(context);
    final occupe = _session.occupe;
    final echec = _session.echec;
    final reseau = echec != null && (echec.panne == PanneConnexionEmploye.horsReseau || echec.panne == PanneConnexionEmploye.indisponible);
    final erreurMdp = echec != null && echec.panne == PanneConnexionEmploye.identifiants;
    final autre = echec != null && !reseau && !erreurMdp;
    final retenu = _retenuPourCeCompte;
    return PageConnexionEmploye(
      cle: 'pe_connexion_ecran',
      onModeBorne: widget.onModeBorne,
      indicateur: IndicateurServeur(controle: _serveur, onChanger: widget.onChangerServeur),
      formulaire: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Semantics(header: true, child: Text('Connexion', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: t.texte))),
          const SizedBox(height: 2),
          Text('Saisissez vos identifiants Prestige.', style: TextStyle(fontSize: 14.5, color: t.attenue)),
          if (erreurMdp && echec.automatique) ...[
            const SizedBox(height: 12),
            Container(
              key: const Key('pe_info_auto'),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0xFFFFF7E0), borderRadius: BorderRadius.circular(12)),
              child: const Row(children: [
                Icon(Icons.info_outline, color: Color(0xFF9A3412)),
                SizedBox(width: 8),
                Expanded(
                  child: Text('La connexion automatique a été refusée par le serveur (mot de passe changé ?) : saisissez votre mot de passe.',
                      style: TextStyle(color: Color(0xFF3B2A06), fontSize: 13.5)),
                ),
              ]),
            ),
          ],
          if (reseau) ...[
            const SizedBox(height: 12),
            EncadreHorsReseau(
              message: echec.message,
              indisponible: echec.panne == PanneConnexionEmploye.indisponible,
              occupe: occupe,
              detail: retenu
                  ? 'Votre mot de passe est retenu : la connexion se fera seule dès que le serveur répondra.'
                  : 'Votre identifiant et votre mot de passe ne sont pas en cause.',
              onReessayer: _reessayer,
            ),
          ],
          const SizedBox(height: 14),
          libelleConnexion('Identifiant', t),
          TextFormField(
            key: const Key('pe_login'),
            controller: _login,
            focusNode: _focusLogin,
            enabled: !occupe,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.username],
            inputFormatters: [LengthLimitingTextInputFormatter(60)],
            style: TextStyle(fontSize: 16, color: t.texte),
            decoration: decoConnexion(t, icone: Icons.person_outline, occupe: occupe),
            onChanged: (_) => setState(() {}),
            validator: (v) => (v ?? '').trim().isEmpty ? 'Saisissez votre identifiant' : null,
            onFieldSubmitted: (_) => _focusMdp.requestFocus(),
          ),
          const SizedBox(height: 10),
          libelleConnexion('Mot de passe', t, erreur: erreurMdp),
          TextFormField(
            key: const Key('pe_mdp'),
            controller: _mdp,
            focusNode: _focusMdp,
            enabled: !occupe,
            obscureText: !_voir,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.password],
            inputFormatters: [LengthLimitingTextInputFormatter(128)],
            style: TextStyle(fontSize: 16, color: t.texte),
            decoration: decoConnexion(
              t,
              icone: Icons.lock_outline,
              erreur: erreurMdp,
              occupe: occupe,
              aide: retenu ? 'Retenu sur ce téléphone' : null,
              suffixe: IconButton(
                key: const Key('voir_mdp'),
                tooltip: _voir ? 'Masquer le mot de passe' : 'Afficher le mot de passe',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: Icon(_voir ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: t.attenue),
                onPressed: () => setState(() => _voir = !_voir),
              ),
            ),
            validator: (v) => (v ?? '').isEmpty && !_retenuPourCeCompte ? 'Saisissez votre mot de passe' : null,
            onFieldSubmitted: (_) => _connecter(),
          ),
          if (erreurMdp) ...[
            const SizedBox(height: 8),
            KeyedSubtree(key: const Key('pe_erreur'), child: MessageErreur(echec.message, icone: Icons.warning_amber_rounded)),
          ],
          const SizedBox(height: 6),
          MergeSemantics(
            child: InkWell(
              key: const Key('pe_garder'),
              borderRadius: BorderRadius.circular(10),
              onTap: occupe ? null : () => setState(() => _garder = !_garder),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 52),
                child: Row(children: [
                  Checkbox(value: _garder, activeColor: Pal.navy, onChanged: occupe ? null : (v) => setState(() => _garder = v ?? true)),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text('Retenir le mot de passe', style: TextStyle(fontSize: 15, color: t.texte)),
                      Text('Sur ce téléphone uniquement : connexion automatique à l\'ouverture', style: TextStyle(fontSize: 12.5, color: t.attenue)),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 54,
            child: ElevatedButton(
              key: const Key('pe_connexion'),
              style: boutonAmbre(context).copyWith(
                backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? Pal.amber.withValues(alpha: 0.75) : Pal.amber),
                foregroundColor: const WidgetStatePropertyAll(Pal.onAmber),
              ),
              onPressed: occupe ? null : _connecter,
              child: occupe
                  ? Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: Pal.onAmber)),
                      const SizedBox(width: 12),
                      Flexible(child: Text(retenu ? 'Connexion automatique…' : 'Connexion en cours…', overflow: TextOverflow.ellipsis)),
                    ])
                  : const Text('Se connecter', style: TextStyle(fontSize: 16.5)),
            ),
          ),
          if (autre) ...[
            const SizedBox(height: 10),
            KeyedSubtree(key: const Key('pe_erreur'), child: MessageErreur(echec.message)),
          ],
        ]),
      ),
    );
  }
}
