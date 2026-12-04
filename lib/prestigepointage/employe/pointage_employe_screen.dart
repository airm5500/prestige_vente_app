// lib/prestigepointage/employe/pointage_employe_screen.dart
// Prestige Pointage 1.3.0 — parcours du TÉLÉPHONE DE L'EMPLOYÉ (retour du pharmacien du 30/11) :
//   1. adresse du serveur (une fois, comme Prestige Mobile) ;
//   2. connexion avec SES identifiants Prestige ;
//   3. un écran unique : nom de l'employé, heure du serveur, gros bouton selon le dernier pointage, mes pointages des
//      dernières 16 h, déconnexion.
// Rien d'autre : aucune vente, aucun menu de Prestige Mobile. 1.4.2 : plus de menu « Borne de l'officine
// (administrateur) » (l'application est uniquement celle de l'employé ; la borne reste dans Prestige Mobile).
// Chaque appui donne un message (succès, refus du serveur tel quel, réseau, attente) : aucun bouton sans réaction.
//
// 1.4.0 (retours du pharmacien du 01/12) :
//  - écrans « serveur » et « connexion » au design de Prestige Mobile V3 (connexion_employe_screen.dart), adresse par
//    défaut 192.168.1.50:8080, mot de passe retenu (coché par défaut) et CONNEXION AUTOMATIQUE à l'ouverture ; hors du
//    réseau de la pharmacie : message explicite et « Réessayer » ;
//  - après l'arrivée : « Sortie momentanée » (pause, course…) et « Pointer mon départ » ; après une sortie
//    momentanée : « Pointer mon retour » (session_employe.dart : ce qui est envoyé) ;
//  - « Se connecter à un poste (badge) » : badge de l'employé affiché tel que le web l'imprime (badge_employe_screen.dart).
//
// 1.4.1 (serveur : demandes 76 à 78 livrées) : l'historique garde les 16 h et dit « hier » / « le 28/11 » pour ce
// qui n'est pas du jour (date du serveur) ; « Sortie momentanée » d'après le motif rendu par le serveur ; le bouton
// du badge n'ouvre qu'un écran à la fois (chaque ouverture est un affichage compté par le serveur).
//
// 1.5.0 (plan du serveur du 03/12, point 21) : état de l'appareil sous le nom (ACTIF : rien ; EN_ATTENTE : bandeau
// orange avec le message du serveur tel quel, boutons de pointage grisés, « Vérifier de nouveau » ; REVOQUE : bandeau
// rouge) ; pointage possible seulement si droits.pointage ET appareil autorisé (serveur sans l'objet : comme avant) ;
// bouton « Mes demandes » avec le nombre de demandes en cours (mes_demandes_screen.dart).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:prestige_vente_app/prestigepointage/employe/badge_employe_screen.dart';
import 'package:prestige_vente_app/prestigepointage/employe/connexion_employe_screen.dart';
import 'package:prestige_vente_app/prestigepointage/employe/mes_demandes_screen.dart';
import 'package:prestige_vente_app/prestigepointage/employe/session_employe.dart';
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

  /// 1.4.0 : durée maximale d'affichage du badge (tests : raccourcie).
  static Duration dureeBadge = const Duration(seconds: 60);
}

const _rouge = Color(0xFFB91C1C);
const _rougeVif = Color(0xFFDC2626);
const _vertFonce = Color(0xFF166534);
const _orange = Color(0xFFC2410C);
const _orangeFonce = Color(0xFF7C2D12);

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
    if (!mounted) return;
    // 1.5.0 : nombre de mes demandes en cours lu une fois la session ouverte (hors de l'ouverture elle-même).
    if (_session.etat == EtatEmploye.pret && !_demandesLues) {
      _demandesLues = true;
      unawaited(_session.mesDemandes.lire());
    } else if (_session.etat == EtatEmploye.connexion) {
      _demandesLues = false;
    }
    setState(() {});
  }

  bool _demandesLues = false;

  /// 1.5.0 : « Mes demandes » ; au retour, le nombre en cours est déjà relu par l'écran.
  bool _demandesOuvertes = false;
  Future<void> _mesDemandes() async {
    if (_demandesOuvertes) return;
    _demandesOuvertes = true;
    try {
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => MesDemandesEcran(api: _session.mesDemandes)));
    } finally {
      _demandesOuvertes = false;
    }
  }

  /// 1.5.0 : « Vérifier de nouveau » (état de l'appareil relu).
  bool _verification = false;
  Future<void> _verifierAppareil() async {
    if (_verification) return;
    setState(() => _verification = true);
    await _session.verifierAppareil();
    if (!mounted) return;
    setState(() => _verification = false);
    final a = _session.appareil;
    if (a != null && a.autorise) _dire('Téléphone autorisé : vous pouvez pointer.', ok: true);
  }

  /// 1.5.0 : bandeau de l'état de l'appareil (rien s'il est autorisé ou si le serveur ne le donne pas).
  Widget? _bandeauAppareil() {
    final a = _session.appareil;
    if (a == null || a.autorise) return null;
    final retire = a.retire;
    final fond = retire ? const Color(0xFFFDECEC) : const Color(0xFFFFF4E0);
    final encre = retire ? _rouge : _orangeFonce;
    final m = a.message.isNotEmpty
        ? a.message
        : (retire ? 'Ce téléphone a été retiré par l\'officine.' : 'Votre téléphone attend l\'autorisation de l\'officine.');
    return Container(
      key: Key(retire ? 'pe_appareil_retire' : 'pe_appareil_attente'),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
      decoration: BoxDecoration(color: fond, borderRadius: BorderRadius.circular(12), border: Border.all(color: encre.withValues(alpha: 0.35))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(retire ? Icons.block : Icons.hourglass_top, color: encre),
          const SizedBox(width: 8),
          Expanded(child: Text(m, key: const Key('pe_appareil_message'), style: TextStyle(color: encre, fontWeight: FontWeight.w600, fontSize: 15))),
        ]),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            key: const Key('pe_verifier'),
            style: TextButton.styleFrom(foregroundColor: encre, minimumSize: const Size(48, 48)),
            onPressed: _verification || _session.occupe ? null : _verifierAppareil,
            icon: _verification ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.refresh),
            label: const Text('Vérifier de nouveau'),
          ),
        ),
      ]),
    );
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

  /// « Changer » (adresse du serveur) : code administrateur de l'appareil, comme dans Prestige Mobile ; l'adresse
  /// n'est modifiable librement qu'à la première configuration.
  Future<void> _changerServeur() async {
    final code = PointageEmployeOutils.codeAdmin ?? widget.codeAdmin;
    if (!await code(context) || !mounted) return;
    setState(() => _serveurOk = false);
  }

  /// 1.4.1 : un seul écran du badge à la fois (un double appui ne fait pas deux affichages comptés par le serveur).
  bool _badgeOuvert = false;
  Future<void> _badge() async {
    if (_badgeOuvert) return;
    _badgeOuvert = true;
    try {
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => EcranBadgeEmploye(session: _session, dureeMax: PointageEmployeOutils.dureeBadge),
      ));
    } finally {
      _badgeOuvert = false;
    }
  }

  Future<void> _pointer(SensPointage sens, {bool momentanee = false}) async {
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
    final etat = _session.etatJournee;
    _dire(
        momentanee
            ? 'Envoi de votre sortie momentanée…'
            : sens == SensPointage.entree
                ? (etat == EtatJournee.sortieMomentanee ? 'Envoi de votre retour…' : 'Envoi de votre arrivée…')
                : 'Envoi de votre départ…',
        attente: true);
    final r = await _session.pointer(sens, code: code, momentanee: momentanee);
    _dire(r.message, ok: r.ok, attente: r.enAttente);
  }

  @override
  Widget build(BuildContext context) {
    final ok = _serveurOk;
    if (ok == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (!ok) {
      return EtapeServeurEmploye(
        onFait: () async {
          try {
            await (await SharedPreferences.getInstance()).setBool(AccueilEmploye.prefServeur, true);
          } catch (_) {}
          if (!mounted) return;
          setState(() => _serveurOk = true);
          if (_demarre) {
            // Serveur changé après coup : nouvelle connexion (mot de passe retenu s'il y en a un).
            if (_session.motDePasseRetenu) await _session.connexionRetenue();
          } else {
            await _demarrerSession();
          }
        },
      );
    }
    if (_session.etat == EtatEmploye.connexion) {
      return EtapeConnexionEmploye(
        session: _session,
        onChangerServeur: _changerServeur,
      );
    }
    return _ecranPointage(context);
  }

  // --- écran de pointage ------------------------------------------------------------------------
  Widget _ecranPointage(BuildContext context) {
    final moi = _session.moi;
    final nom = (moi?.employeNom.isNotEmpty ?? false) ? moi!.employeNom : (moi?.nom.isNotEmpty ?? false ? moi!.nom : _session.login);
    final h = _session.heureServeur;
    final attente = _session.attente;
    final grand = MediaQuery.of(context).size.width >= 600;
    return Scaffold(
      key: const Key('pe_pointage'),
      backgroundColor: Pal.page,
      appBar: AppBar(
        title: const Text('Prestige Pointage'),
        backgroundColor: Pal.navy,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
              key: const Key('pe_actualiser'),
              tooltip: 'Actualiser',
              onPressed: _session.occupe
                  ? null
                  : () {
                      _session.actualiser();
                      unawaited(_session.mesDemandes.lire());
                    },
              icon: const Icon(Icons.refresh)),
          PopupMenuButton<String>(
            key: const Key('pe_menu'),
            onSelected: (v) async {
              if (v == 'deconnexion') await _session.deconnecter();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(key: Key('pe_deconnexion'), value: 'deconnexion', child: Text('Se déconnecter')),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            // Colonne défilante (tout est construit : quelques éléments seulement).
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(nom,
                    key: const Key('pe_nom'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Pal.ink)),
                if ((moi?.employeMatricule ?? '').isNotEmpty)
                  Text('Matricule ${moi!.employeMatricule}', textAlign: TextAlign.center, style: const TextStyle(color: Pal.muted)),
                const SizedBox(height: 10),
                Text(
                  h == null ? 'Heure du serveur : —' : 'Heure du serveur : ${_hms(h)}',
                  key: const Key('pe_heure'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: grand ? 26 : 20, fontWeight: FontWeight.w700, color: Pal.navy, fontFeatures: const [FontFeature.tabularFigures()]),
                ),
                if (_bandeauAppareil() case final b?) ...[const SizedBox(height: 12), b],
                const SizedBox(height: 16),
                ..._boutons(grand),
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
                            fontSize: 16, fontWeight: FontWeight.w600, color: _messageOk ? _vertFonce : (_messageAttente ? const Color(0xFF7C2D12) : _rouge))),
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
                          '${attente.momentanee ? 'Sortie momentanée' : attente.sens.label} touchée à ${_hm(attente.tapeA)} : en attente d\'envoi. Elle sera datée par Prestige à sa réception.',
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
                const SizedBox(height: 14),
                SizedBox(
                  height: 52,
                  child: OutlinedButton.icon(
                    key: const Key('pe_demandes'),
                    style: outlineButton,
                    onPressed: _mesDemandes,
                    icon: const Icon(Icons.event_note),
                    label: Text(_session.demandesEnCours == null || _session.demandesEnCours == 0
                        ? 'Mes demandes'
                        : 'Mes demandes (${_session.demandesEnCours} en cours)'),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 52,
                  child: OutlinedButton.icon(
                    key: const Key('pe_badge'),
                    style: outlineButton,
                    onPressed: _badge,
                    icon: const Icon(Icons.qr_code_2),
                    label: const Text('Se connecter à un poste (badge)'),
                  ),
                ),
                const SizedBox(height: 18),
                Text(_seulementDuJour ? 'MES POINTAGES DU JOUR' : 'MES POINTAGES (DERNIÈRES 16 H)',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Pal.muted)),
                const SizedBox(height: 6),
                Container(
                  key: const Key('pe_historique'),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: Pal.line)),
                  child: _historique.isEmpty
                      ? const Padding(padding: EdgeInsets.all(12), child: Text('Aucun pointage.', style: TextStyle(color: Pal.muted)))
                      : Column(children: [
                          for (final (p, libelle) in _libelles(_historique).reversed)
                            ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(p.sens == SensPointage.sortie ? Icons.logout : Icons.login,
                                  color: libelle == 'Sortie momentanée' ? _orange : (p.sens == SensPointage.sortie ? _rouge : Pal.green)),
                              title: Text(_titre(p, libelle),
                                  style: TextStyle(fontWeight: FontWeight.w600, color: _session.duJour(p) ? Pal.ink : Pal.muted)),
                              subtitle: _sousTitre(p, libelle),
                            ),
                        ]),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  /// Libellé de chaque pointage : « Entrée », « Sortie », « Sortie momentanée », « Retour » (entrée qui suit une
  /// sortie momentanée du même jour).
  List<(PointageMobile, String)> _libelles(List<PointageMobile> l) {
    final r = <(PointageMobile, String)>[];
    var apresMomentanee = false;
    var jour = '';
    for (final p in l) {
      if (p.date.isNotEmpty && jour.isNotEmpty && p.date != jour) apresMomentanee = false;
      if (p.date.isNotEmpty) jour = p.date;
      final m = _session.estMomentanee(p);
      final libelle = m ? 'Sortie momentanée' : (p.sens == SensPointage.entree && apresMomentanee ? 'Retour' : (p.sens?.label ?? 'Pointage'));
      if (p.sens != null) apresMomentanee = m;
      r.add((p, libelle));
    }
    return r;
  }

  /// « Sortie à 18:00 », « Entrée hier à 22:10 », « Sortie le 28/11 à 07:55 » (demande 76).
  String _titre(PointageMobile p, String libelle) {
    final j = _session.jourDe(p);
    return j.isEmpty ? '$libelle à ${p.heure}' : '$libelle $j à ${p.heure}';
  }

  /// Source (« téléphone »…) et, demande 78, motif rendu par le serveur quand il dit autre chose que le libellé.
  Widget? _sousTitre(PointageMobile p, String libelle) {
    final parts = [
      if (p.sourceLabel.isNotEmpty) p.sourceLabel,
      if (p.motif.isNotEmpty && p.motif.toLowerCase() != libelle.toLowerCase()) p.motif,
    ];
    return parts.isEmpty ? null : Text(parts.join(' · '), maxLines: 2, overflow: TextOverflow.ellipsis);
  }

  /// Gros boutons selon la journée : arrivée ; sortie momentanée et départ ; retour.
  List<Widget> _boutons(bool grand) {
    final etat = _session.etatJournee;
    // 1.5.0 : appareil pas (encore) autorisé : boutons grisés (le bandeau dit pourquoi).
    final bloque = _session.appareilBloque;
    void appui(SensPointage s, {bool momentanee = false}) =>
        _session.occupe ? _dire('Envoi en cours, patientez…', attente: true) : _pointer(s, momentanee: momentanee);
    Widget gros(Key cle, String texte, String? sous, IconData icone, Color couleur, VoidCallback f, {double hauteur = 96}) => SizedBox(
          height: grand ? hauteur + 24 : hauteur,
          child: ElevatedButton(
            key: cle,
            style: ElevatedButton.styleFrom(
              backgroundColor: couleur,
              foregroundColor: Colors.white,
              // 1.5.0 : grisé (appareil non autorisé) lisible.
              disabledBackgroundColor: const Color(0xFFD5DBE5),
              disabledForegroundColor: const Color(0xFF4B5563),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            ),
            // Jamais désactivé pendant un envoi (un appui dit « Envoi en cours ») ; grisé si l'appareil n'est pas autorisé.
            onPressed: bloque ? null : f,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              _session.occupe && !bloque
                  ? const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white))
                  : Icon(icone, size: 34),
              const SizedBox(width: 12),
              Flexible(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  FittedBox(fit: BoxFit.scaleDown, child: Text(texte, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold))),
                  if (sous != null)
                    Text(sous,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                ]),
              ),
            ]),
          ),
        );
    Widget autre(String texte, SensPointage s) => Align(
          child: TextButton(
            key: const Key('pe_autre_sens'),
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: bloque ? null : () => appui(s),
            child: Text(texte),
          ),
        );
    switch (etat) {
      case EtatJournee.absent:
        return [
          gros(const Key('pe_pointer'), 'Pointer mon arrivée', null, Icons.login, Pal.green, () => appui(SensPointage.entree)),
          autre('Pointer plutôt mon départ', SensPointage.sortie),
        ];
      case EtatJournee.present:
        return [
          gros(const Key('pe_sortie_momentanee'), 'Sortie momentanée', 'Pause, course… je reviens', Icons.directions_walk, _orange,
              () => appui(SensPointage.sortie, momentanee: true),
              hauteur: 88),
          const SizedBox(height: 12),
          gros(const Key('pe_pointer'), 'Pointer mon départ', 'Fin de journée', Icons.logout, _rougeVif, () => appui(SensPointage.sortie), hauteur: 88),
          autre('Pointer plutôt mon arrivée', SensPointage.entree),
        ];
      case EtatJournee.sortieMomentanee:
        final h = _session.heureSortieMomentanee;
        return [
          gros(const Key('pe_pointer'), 'Pointer mon retour', 'Fin de la sortie momentanée', Icons.login, Pal.green, () => appui(SensPointage.entree)),
          const SizedBox(height: 10),
          Container(
            key: const Key('pe_info_momentanee'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xFFFFF4E0), borderRadius: BorderRadius.circular(12)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.directions_walk, color: _orangeFonce),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${h.isEmpty ? 'Sortie momentanée en cours' : 'Sortie momentanée à $h'}. Si vous ne revenez pas aujourd\'hui, rien à faire : '
                  'elle compte comme votre départ.',
                  style: const TextStyle(color: _orangeFonce, fontWeight: FontWeight.w600),
                ),
              ),
            ]),
          ),
        ];
    }
  }

  /// Demande 76 : 1.4.1 : les 16 dernières heures, comme la route les donne ; ce qui n'est pas du jour (date du
  /// serveur) est marqué « hier » / « le 28/11 » (une garde de nuit garde son entrée de la veille). Titre « du jour »
  /// quand le serveur date les pointages et qu'ils sont tous du jour.
  bool get _seulementDuJour {
    final l = _session.pointages;
    return l.isNotEmpty && l.every((p) => p.date.isNotEmpty && _session.duJour(p));
  }

  List<PointageMobile> get _historique => _session.pointages;

  static String _hm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  static String _hms(DateTime t) => '${_hm(t)}:${t.second.toString().padLeft(2, '0')}';
}
