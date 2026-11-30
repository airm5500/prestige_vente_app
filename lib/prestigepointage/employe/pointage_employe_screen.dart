// lib/prestigepointage/employe/pointage_employe_screen.dart
// Prestige Pointage 1.3.0 — parcours du TÉLÉPHONE DE L'EMPLOYÉ (retour du pharmacien du 30/11) :
//   1. adresse du serveur (une fois, comme Prestige Mobile) ;
//   2. connexion avec SES identifiants Prestige (« Rester connecté sur ce téléphone ») ;
//   3. un écran unique : nom de l'employé, heure du serveur, gros bouton « Pointer mon arrivée » / « Pointer mon
//      départ » selon le dernier pointage, mes pointages des dernières 16 h, déconnexion.
// Rien d'autre : aucune vente, aucun menu de Prestige Mobile. La borne de l'officine (terminal partagé) reste
// accessible par le menu « Borne de l'officine (administrateur) », derrière le code administrateur de l'appareil.
// Chaque appui donne un message (succès, refus du serveur tel quel, réseau, attente) : aucun bouton sans réaction.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:prestige_vente_app/prestigepointage/employe/session_employe.dart';
import 'package:prestige_vente_app/prestigepointage/mode_pointage.dart';
import 'package:prestige_vente_app/providers/settings_provider.dart';
import 'package:prestige_vente_app/rh/rh_models.dart';
import 'package:prestige_vente_app/screens/common/camera_scan_screen.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';

/// Points d'injection (tests).
class PointageEmployeOutils {
  PointageEmployeOutils._();
  static CoffreEmploye? coffre;
  static Future<bool> Function(BuildContext)? codeAdmin;

  /// Lecture du QR de l'officine (caméra) ; null = annulé.
  static Future<String?> Function(BuildContext)? scanner;

  /// Intervalle des nouveaux essais d'un pointage en attente.
  static Duration relance = const Duration(seconds: 20);
}

const _rouge = Color(0xFFB91C1C);
const _vertFonce = Color(0xFF166534);

class AccueilEmploye extends StatefulWidget {
  final Future<bool> Function(BuildContext) codeAdmin;
  const AccueilEmploye({super.key, required this.codeAdmin});

  /// Le serveur a été vérifié une fois sur ce téléphone.
  static const prefServeur = 'prestigepointage_employe_serveur_v1';

  @override
  State<AccueilEmploye> createState() => _AccueilEmployeState();
}

class _AccueilEmployeState extends State<AccueilEmploye> with WidgetsBindingObserver {
  late final SettingsProvider _s = context.read<SettingsProvider>();
  late final SessionEmploye _session = SessionEmploye(baseUrl: () => _s.baseUrl, coffre: PointageEmployeOutils.coffre);
  bool? _serveurOk;
  bool _demarre = false;
  Timer? _horloge;
  Timer? _relance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _session.addListener(_change);
    _lancer();
  }

  Future<void> _lancer() async {
    var ok = false;
    try {
      ok = (await SharedPreferences.getInstance()).getBool(AccueilEmploye.prefServeur) ?? false;
    } catch (_) {}
    if (!mounted) return;
    setState(() => _serveurOk = ok);
    if (ok) await _demarrerSession();
  }

  Future<void> _demarrerSession() async {
    if (_demarre) return;
    _demarre = true;
    // Adresse enregistrée lue avant la première requête.
    await _s.loadSettings();
    await _session.demarrer();
    _horloge ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _session.heureServeur != null) setState(() {});
    });
    _relance ??= Timer.periodic(PointageEmployeOutils.relance, (_) => _renvoyer(silencieux: true));
  }

  void _change() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _session.etat == EtatEmploye.pret) {
      _session.actualiser();
      _renvoyer(silencieux: true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _horloge?.cancel();
    _relance?.cancel();
    _session.removeListener(_change);
    _session.dispose();
    super.dispose();
  }

  // --- messages -------------------------------------------------------------------------
  String? _message;
  bool _messageOk = false;
  bool _messageAttente = false;

  void _dire(String m, {bool ok = false, bool attente = false}) {
    if (!mounted) return;
    setState(() {
      _message = m;
      _messageOk = ok;
      _messageAttente = attente;
    });
  }

  Future<void> _renvoyer({bool silencieux = false}) async {
    final r = await _session.renvoyerAttente();
    if (r == null) {
      if (!silencieux) _dire('Aucun pointage en attente.', ok: true);
      return;
    }
    if (r.ok || !silencieux || !r.enAttente) _dire(r.message, ok: r.ok, attente: r.enAttente);
  }

  Future<void> _modeBorne() async {
    final code = PointageEmployeOutils.codeAdmin ?? widget.codeAdmin;
    if (!await code(context) || !mounted) return;
    await ModePointage.choisir(ModePointage.borne);
  }

  Future<void> _pointer(SensPointage sens) async {
    final moi = _session.moi;
    if (moi != null && !moi.aEmploye) {
      _dire('Votre compte n\'est rattaché à aucun employé actif : voyez le responsable RH.');
      return;
    }
    if (moi != null && !moi.droitPointage) {
      _dire('Le pointage par téléphone est désactivé par l\'officine.');
      return;
    }
    String? code;
    if (moi?.qr ?? false) {
      final lire = PointageEmployeOutils.scanner ?? (ctx) => CameraScanScreen.open(ctx, title: 'Scannez le QR de l\'officine');
      code = await lire(context);
      if (!mounted) return;
      if (code == null || code.trim().isEmpty) {
        _dire('Pointage annulé : l\'officine exige le QR code affiché à l\'officine. Touchez de nouveau le bouton pour le scanner.');
        return;
      }
    }
    _dire(sens == SensPointage.entree ? 'Envoi de votre arrivée…' : 'Envoi de votre départ…', attente: true);
    final r = await _session.pointer(sens, code: code);
    _dire(r.message, ok: r.ok, attente: r.enAttente);
  }

  @override
  Widget build(BuildContext context) {
    final ok = _serveurOk;
    if (ok == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (!ok) {
      return _EtapeServeur(
        onModeBorne: _modeBorne,
        onFait: () async {
          try {
            await (await SharedPreferences.getInstance()).setBool(AccueilEmploye.prefServeur, true);
          } catch (_) {}
          if (!mounted) return;
          setState(() => _serveurOk = true);
          await _demarrerSession();
        },
      );
    }
    if (_session.etat == EtatEmploye.connexion) {
      return _EtapeConnexion(
        session: _session,
        onModeBorne: _modeBorne,
        onChangerServeur: () => setState(() => _serveurOk = false),
        apres: (m) {
          if (m != null && m.isNotEmpty) _dire(m, ok: true);
        },
      );
    }
    return _ecranPointage(context);
  }

  // --- écran de pointage ------------------------------------------------------------------------
  Widget _ecranPointage(BuildContext context) {
    final moi = _session.moi;
    final nom = (moi?.employeNom.isNotEmpty ?? false) ? moi!.employeNom : (moi?.nom.isNotEmpty ?? false ? moi!.nom : _session.login);
    final sens = _session.sensPropose;
    final h = _session.heureServeur;
    final attente = _session.attente;
    final couleur = sens == SensPointage.entree ? Pal.green : const Color(0xFFDC2626);
    final grand = MediaQuery.of(context).size.width >= 600;
    return Scaffold(
      key: const Key('pe_pointage'),
      backgroundColor: Pal.page,
      appBar: AppBar(
        title: const Text('Prestige Pointage'),
        backgroundColor: Pal.navy,
        foregroundColor: Colors.white,
        actions: [
          IconButton(key: const Key('pe_actualiser'), tooltip: 'Actualiser', onPressed: _session.occupe ? null : () => _session.actualiser(), icon: const Icon(Icons.refresh)),
          PopupMenuButton<String>(
            key: const Key('pe_menu'),
            onSelected: (v) async {
              if (v == 'deconnexion') {
                await _session.deconnecter();
                _dire('Vous êtes déconnecté.', ok: true);
              } else if (v == 'borne') {
                await _modeBorne();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(key: Key('pe_deconnexion'), value: 'deconnexion', child: Text('Se déconnecter')),
              PopupMenuItem(key: Key('pe_mode_borne'), value: 'borne', child: Text('Borne de l\'officine (administrateur)')),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(padding: const EdgeInsets.all(16), children: [
              Text(nom, key: const Key('pe_nom'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Pal.ink)),
              if ((moi?.employeMatricule ?? '').isNotEmpty)
                Text('Matricule ${moi!.employeMatricule}', textAlign: TextAlign.center, style: const TextStyle(color: Pal.muted)),
              const SizedBox(height: 10),
              Text(
                h == null ? 'Heure du serveur : —' : 'Heure du serveur : ${_hms(h)}',
                key: const Key('pe_heure'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: grand ? 26 : 20, fontWeight: FontWeight.w700, color: Pal.navy, fontFeatures: const [FontFeature.tabularFigures()]),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: grand ? 120 : 96,
                child: ElevatedButton.icon(
                  key: const Key('pe_pointer'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: couleur,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  ),
                  // Jamais désactivé : un appui pendant un envoi dit « Envoi en cours ».
                  onPressed: () => _session.occupe ? _dire('Envoi en cours, patientez…', attente: true) : _pointer(sens),
                  icon: _session.occupe
                      ? const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white))
                      : Icon(sens == SensPointage.entree ? Icons.login : Icons.logout, size: 36),
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(sens == SensPointage.entree ? 'Pointer mon arrivée' : 'Pointer mon départ',
                        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                  ),
                ),
              ),
              Align(
                child: TextButton(
                  key: const Key('pe_autre_sens'),
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: () => _session.occupe ? _dire('Envoi en cours, patientez…', attente: true) : _pointer(sens.inverse),
                  child: Text(sens == SensPointage.entree ? 'Pointer plutôt mon départ' : 'Pointer plutôt mon arrivée'),
                ),
              ),
              if (_message != null) ...[
                const SizedBox(height: 8),
                Container(
                  key: const Key('pe_message'),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _messageOk ? const Color(0xFFE7F6EC) : (_messageAttente ? const Color(0xFFFFF4E0) : const Color(0xFFFDECEC)),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(_message!,
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: _messageOk ? _vertFonce : (_messageAttente ? const Color(0xFF7C2D12) : _rouge))),
                ),
              ],
              if (attente != null) ...[
                const SizedBox(height: 8),
                Container(
                  key: const Key('pe_attente'),
                  padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                  decoration: BoxDecoration(color: const Color(0xFFFFF4E0), borderRadius: BorderRadius.circular(12)),
                  child: Row(children: [
                    const Icon(Icons.cloud_upload_outlined, color: Color(0xFF7C2D12)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${attente.sens.label} touchée à ${_hm(attente.tapeA)} : en attente d\'envoi. Elle sera datée par Prestige à sa réception.',
                        style: const TextStyle(color: Color(0xFF7C2D12)),
                      ),
                    ),
                    TextButton(key: const Key('pe_reessayer'), onPressed: () => _renvoyer(), child: const Text('Réessayer')),
                  ]),
                ),
              ],
              if (moi != null && moi.gps) ...[
                const SizedBox(height: 8),
                const Text(
                  'Votre officine exige la position du téléphone pour pointer : Prestige Pointage ne la demande pas. '
                  'Si le pointage est refusé, voyez le responsable RH.',
                  style: TextStyle(color: Pal.muted, fontSize: 13),
                ),
              ],
              const SizedBox(height: 18),
              Text(_duJour ? 'MES POINTAGES DU JOUR' : 'MES POINTAGES (DERNIÈRES 16 H)',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Pal.muted)),
              const SizedBox(height: 6),
              Container(
                key: const Key('pe_historique'),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: Pal.line)),
                child: _historique.isEmpty
                    ? const Padding(padding: EdgeInsets.all(12), child: Text('Aucun pointage.', style: TextStyle(color: Pal.muted)))
                    : Column(children: [
                        for (final p in _historique.reversed)
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(p.sens == SensPointage.sortie ? Icons.logout : Icons.login, color: p.sens == SensPointage.sortie ? _rouge : Pal.green),
                            title: Text('${p.sens?.label ?? 'Pointage'} à ${p.heure}', style: const TextStyle(fontWeight: FontWeight.w600)),
                            subtitle: p.sourceLabel.isEmpty ? null : Text(p.sourceLabel),
                          ),
                      ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  /// Demande 76 (facultatif) : le serveur date chaque pointage → seuls ceux du jour (jour du serveur) ; sinon les
  /// 16 dernières heures, comme la route les donne.
  bool get _duJour => _session.pointages.any((p) => p.date.isNotEmpty);
  List<PointageMobile> get _historique {
    if (!_duJour) return _session.pointages;
    final j = _session.heureServeur ?? DateTime.now();
    final jour = '${j.year.toString().padLeft(4, '0')}-${j.month.toString().padLeft(2, '0')}-${j.day.toString().padLeft(2, '0')}';
    return [for (final p in _session.pointages) if (p.date == jour) p];
  }

  static String _hm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  static String _hms(DateTime t) => '${_hm(t)}:${t.second.toString().padLeft(2, '0')}';
}

// =====================================================================================================================
// Étape 1 : serveur
// =====================================================================================================================

class _EtapeServeur extends StatefulWidget {
  final Future<void> Function() onFait;
  final Future<void> Function() onModeBorne;
  const _EtapeServeur({required this.onFait, required this.onModeBorne});

  @override
  State<_EtapeServeur> createState() => _EtapeServeurState();
}

class _EtapeServeurState extends State<_EtapeServeur> {
  late final SettingsProvider _s = context.read<SettingsProvider>();
  late final _adresse = TextEditingController(text: _s.localIp == '192.168.1.50' ? '' : _s.localIp);
  late final _port = TextEditingController(text: _s.port);
  late final _appli = TextEditingController(text: _s.appName);
  bool _occupe = false;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _s.addListener(_reprendre);
  }

  void _reprendre() {
    if (_adresse.text.isEmpty && _s.localIp != '192.168.1.50') _adresse.text = _s.localIp;
    if (_port.text.isEmpty) _port.text = _s.port;
    if (_appli.text.isEmpty) _appli.text = _s.appName;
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
      setState(() => _erreur = 'Saisissez l\'adresse du serveur Prestige (ex. 192.168.1.50).');
      return;
    }
    setState(() {
      _occupe = true;
      _erreur = null;
    });
    final ok = await _s.saveSettings(
        localIp: a,
        remoteIp: _s.remoteIp,
        appName: _appli.text.trim().isEmpty ? 'prestige' : _appli.text.trim(),
        port: _port.text.trim().isEmpty ? '8080' : _port.text.trim());
    if (ok) await _s.setConnectionMode(false);
    if (!mounted) return;
    setState(() {
      _occupe = false;
      _erreur = ok ? null : (_s.pingError.isEmpty ? 'Serveur injoignable : vérifiez l\'adresse et le Wi-Fi.' : _s.pingError);
    });
    if (ok) await widget.onFait();
  }

  @override
  Widget build(BuildContext context) => _PageEmploye(
        cle: 'pe_serveur',
        titre: '1. Serveur Prestige',
        texte: 'Adresse du serveur Prestige de l\'officine (demandez-la au responsable). Elle n\'est demandée qu\'une fois.',
        onModeBorne: widget.onModeBorne,
        enfants: [
          TextField(
              key: const Key('pe_serveur_adresse'),
              controller: _adresse,
              decoration: const InputDecoration(labelText: 'Adresse du serveur', hintText: '192.168.1.50', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
                child: TextField(
                    key: const Key('pe_serveur_port'),
                    controller: _port,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Port', border: OutlineInputBorder()))),
            const SizedBox(width: 12),
            Expanded(child: TextField(controller: _appli, decoration: const InputDecoration(labelText: 'Application', border: OutlineInputBorder()))),
          ]),
          if (_erreur != null) ...[
            const SizedBox(height: 12),
            Text(_erreur!, key: const Key('pe_erreur'), style: const TextStyle(color: _rouge, fontWeight: FontWeight.w600)),
          ],
          const SizedBox(height: 20),
          SizedBox(
            height: 52,
            child: ElevatedButton(
              key: const Key('pe_serveur_suivant'),
              style: navyButton,
              onPressed: _occupe ? null : _verifier,
              child: _occupe
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Vérifier et continuer'),
            ),
          ),
        ],
      );
}

// =====================================================================================================================
// Étape 2 : connexion de l'employé
// =====================================================================================================================

class _EtapeConnexion extends StatefulWidget {
  final SessionEmploye session;
  final VoidCallback onChangerServeur;
  final Future<void> Function() onModeBorne;
  final void Function(String? message) apres;
  const _EtapeConnexion({required this.session, required this.onChangerServeur, required this.onModeBorne, required this.apres});

  @override
  State<_EtapeConnexion> createState() => _EtapeConnexionState();
}

class _EtapeConnexionState extends State<_EtapeConnexion> {
  late final _login = TextEditingController(text: widget.session.login);
  final _mdp = TextEditingController();
  bool _garder = true;
  bool _voir = false;
  String? _erreur;

  @override
  void dispose() {
    _login.dispose();
    _mdp.dispose();
    super.dispose();
  }

  Future<void> _connecter() async {
    if (widget.session.occupe) return;
    setState(() => _erreur = null);
    final m = await widget.session.connexion(_login.text, _mdp.text, garder: _garder);
    _mdp.clear(); // jamais gardé dans le champ
    if (!mounted) return;
    if (m != null) {
      setState(() => _erreur = m);
      return;
    }
    widget.apres(null);
  }

  @override
  Widget build(BuildContext context) {
    final occupe = widget.session.occupe;
    return _PageEmploye(
      cle: 'pe_connexion_ecran',
      titre: '2. Connexion',
      texte: 'Connectez-vous avec VOS identifiants Prestige : vos pointages sont enregistrés à votre nom.',
      onModeBorne: widget.onModeBorne,
      enfants: [
        TextField(
            key: const Key('pe_login'),
            controller: _login,
            autocorrect: false,
            enableSuggestions: false,
            decoration: const InputDecoration(labelText: 'Identifiant', border: OutlineInputBorder())),
        const SizedBox(height: 12),
        TextField(
          key: const Key('pe_mdp'),
          controller: _mdp,
          obscureText: !_voir,
          enableSuggestions: false,
          autocorrect: false,
          onSubmitted: (_) => _connecter(),
          decoration: InputDecoration(
            labelText: 'Mot de passe',
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              tooltip: _voir ? 'Masquer' : 'Afficher',
              onPressed: () => setState(() => _voir = !_voir),
              icon: Icon(_voir ? Icons.visibility_off : Icons.visibility),
            ),
          ),
        ),
        CheckboxListTile(
          key: const Key('pe_garder'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _garder,
          onChanged: (v) => setState(() => _garder = v ?? true),
          title: const Text('Rester connecté sur ce téléphone'),
        ),
        if (_erreur != null) ...[
          const SizedBox(height: 4),
          Text(_erreur!, key: const Key('pe_erreur'), style: const TextStyle(color: _rouge, fontWeight: FontWeight.w600)),
        ],
        const SizedBox(height: 16),
        SizedBox(
          height: 52,
          child: ElevatedButton(
            key: const Key('pe_connexion'),
            style: navyButton,
            onPressed: occupe ? null : _connecter,
            child: occupe
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Text('Se connecter'),
          ),
        ),
        TextButton(key: const Key('pe_changer_serveur'), onPressed: occupe ? null : widget.onChangerServeur, child: const Text('Changer de serveur')),
      ],
    );
  }
}

/// Mise en page commune des deux étapes (titre, texte, champs, menu de l'administrateur).
class _PageEmploye extends StatelessWidget {
  final String cle;
  final String titre;
  final String texte;
  final List<Widget> enfants;
  final Future<void> Function() onModeBorne;
  const _PageEmploye({required this.cle, required this.titre, required this.texte, required this.enfants, required this.onModeBorne});

  @override
  Widget build(BuildContext context) => Scaffold(
        key: Key(cle),
        appBar: AppBar(
          title: const Text('Prestige Pointage'),
          automaticallyImplyLeading: false,
          actions: [
            PopupMenuButton<String>(
              key: const Key('pe_menu'),
              onSelected: (_) => onModeBorne(),
              itemBuilder: (_) => const [PopupMenuItem(key: Key('pe_mode_borne'), value: 'borne', child: Text('Borne de l\'officine (administrateur)'))],
            ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListView(padding: const EdgeInsets.all(16), children: [
                Text(titre, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Pal.navy)),
                const SizedBox(height: 8),
                Text(texte, style: const TextStyle(color: Pal.muted)),
                const SizedBox(height: 16),
                ...enfants,
              ]),
            ),
          ),
        ),
      );
}
