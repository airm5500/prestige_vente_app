// lib/reserve/reserve_controle_screen.dart
// 5.6.0 — Contrôle des suggestions de réserve, comme l'onglet « Suggestions » du web (SuggestionsGrid : filtre
// « Contrôle : À contrôler / Contrôlées », colonne « Contrôle », icône « Confirmer que le déplacement a bien été
// réalisé ») :
//  - le contrôle porte sur une suggestion TRAITÉE (ses mouvements de stock sont passés) : une seconde personne constate
//    sur le terrain, en rayon et en réserve, que les boîtes ont bien été déplacées, puis le confirme, avec une
//    observation facultative (écart constaté) ; aucun stock ne bouge ;
//  - un contrôle n'est jamais remplacé : une suggestion déjà contrôlée affiche « Contrôlée par X le Y — observation »,
//    sans action ;
//  - mêmes droits que le web : voir les suggestions (P_RESERVE_SUGGESTION) et traiter la réserve (P_TRAITER_RESERVE ou
//    P_SM_RESERVE) ; un refus du serveur (403, « Seule une suggestion traitée… », « déjà contrôlée par… ») est affiché
//    tel quel, la liste est relue ;
//  - détail en lecture seule (GET {id}, aucun verrou) : quantités déplacées, état de chaque ligne, stocks actuels et
//    emplacements rayon / réserve (demande 74).
// 5.8.0 (plan du serveur du 03/12, point 2) : le contrôle devient un POINTAGE produit par produit (réel compté, écart
// au rapport, stock jamais ajusté ; reserve_pointage_screen.dart). GET {id}/pointage est relu à chaque ouverture (une
// vente entre-temps change le théorique) ; une suggestion contrôlée montre son rapport. Serveur sans la route (404) ou
// suggestion sans produit déplacé : l'ancien contrôle ci-dessous (détail en lecture, observation), inchangé.
// Aucune donnée de client, aucun texte saisi n'est journalisé.
import 'package:flutter/material.dart';
import 'package:prestige_vente_app/reserve/reserve_api.dart';
import 'package:prestige_vente_app/reserve/reserve_models.dart';
import 'package:prestige_vente_app/reception/mouvements_pointage.dart';
import 'package:prestige_vente_app/reserve/reserve_pointage.dart';
import 'package:prestige_vente_app/reserve/reserve_pointage_screen.dart';
import 'package:prestige_vente_app/reserve/reserve_widgets.dart';
import 'package:prestige_vente_app/serveur/choix_produit.dart';
import 'package:prestige_vente_app/serveur/client_prestige.dart';
import 'package:prestige_vente_app/serveur/erreur_vue.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:prestige_vente_app/widgets/responsive.dart';

/// Libellés du contrôle (repris dans les tests et la documentation).
class TextesControle {
  TextesControle._();
  static const titre = 'Contrôle des suggestions';
  static const sousTitre = 'Suggestions traitées : déplacement réalisé ?';
  static const aControler = 'À contrôler';
  static const controlees = 'Contrôlées';
  static const bouton = 'Confirmer le contrôle';
  static const titreConfirmation = 'Confirmer le contrôle';
  static const observation = 'Observation (facultative)';
  static const aideObservation = 'Écart constaté en rayon ou en réserve, par exemple.';
  static const enregistre = 'Contrôle enregistré';

  static String consigne(String ref) =>
      'Vous confirmez que le déplacement de la suggestion ${ref.isEmpty ? '' : '$ref '}a bien été réalisé (rayon et réserve vérifiés sur place).';

  static String vide(bool controlees) => controlees
      ? 'Aucune suggestion contrôlée sur cet emplacement.'
      : 'Aucune suggestion traitée à contrôler sur cet emplacement.';
}

StatusBadge badgeControle(EnteteSuggestion e) => e.controlee
    ? const StatusBadge('Contrôlée', fg: Color(0xFF0B6B45), bg: Color(0xFFDCF5E7))
    : const StatusBadge(TextesControle.aControler, fg: Color(0xFF8A5300), bg: Color(0xFFFFF1D6));

/// Liste des suggestions traitées : à contrôler (par défaut) ou contrôlées, filtrées par sens.
class ReserveControleScreen extends StatefulWidget {
  final ReserveApi api;

  /// 5.8.0 : lecture d'un code à l'appareil photo (pointage : aller au produit) ; null : scanner de l'application.
  final ScanCode? scanner;
  const ReserveControleScreen({super.key, required this.api, this.scanner});

  @override
  State<ReserveControleScreen> createState() => _ReserveControleScreenState();
}

class _ReserveControleScreenState extends State<ReserveControleScreen> {
  static const _page = 30;
  bool _controlees = false;
  SensReserve? _sens;
  List<EnteteSuggestion>? _liste;
  int _total = 0;
  Object? _erreur;
  bool _chargement = true;

  /// Numéro de la lecture en cours (un filtre changé pendant une lecture ignore l'ancienne réponse).
  int _lecture = 0;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger({bool suite = false}) async {
    final n = ++_lecture;
    setState(() {
      _chargement = true;
      _erreur = null;
      if (!suite) _liste = null;
    });
    try {
      final p = await widget.api.suggestionsControle(controlees: _controlees, sens: _sens, start: suite ? (_liste?.length ?? 0) : 0, limit: _page);
      if (!mounted || n != _lecture) return;
      setState(() {
        _liste = [...(suite ? _liste ?? const <EnteteSuggestion>[] : const <EnteteSuggestion>[]), ...p.suggestions];
        _total = p.total;
        _chargement = false;
      });
    } catch (e) {
      if (!mounted || n != _lecture) return;
      setState(() {
        _erreur = e;
        _chargement = false;
      });
    }
  }

  Future<void> _ouvrir(EnteteSuggestion e) async {
    await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => ReserveControleDetailScreen(api: widget.api, entete: e, scanner: widget.scanner)));
    // Relue au retour (contrôle fait ici ou par un autre poste entre-temps), comme la liste des suggestions à traiter.
    if (mounted) _charger();
  }

  Widget _filtres() {
    Widget choix(Key key, String libelle, bool actif, VoidCallback onTap) => ChoiceChip(
          key: key,
          label: Text(libelle),
          selected: actif,
          showCheckmark: false,
          labelStyle: TextStyle(fontWeight: FontWeight.w600, color: actif ? Colors.white : Pal.navy),
          selectedColor: Pal.navy,
          backgroundColor: Colors.white,
          side: const BorderSide(color: Color(0xFFC5D0DE)),
          materialTapTargetSize: MaterialTapTargetSize.padded,
          onSelected: _chargement && _liste == null ? null : (_) => onTap(),
        );
    void filtre(VoidCallback f) {
      setState(f);
      _charger();
    }

    // Une seule ligne qui défile (320 dp, texte agrandi : la liste garde la place).
    return SingleChildScrollView(
      key: const ValueKey('controle-filtres'),
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.fromLTRB(12 + Responsive.sideInset(context), 6, 12 + Responsive.sideInset(context), 4),
      child: Row(children: [
        choix(const ValueKey('controle-filtre-a-controler'), TextesControle.aControler, !_controlees, () => filtre(() => _controlees = false)),
        choix(const ValueKey('controle-filtre-controlees'), TextesControle.controlees, _controlees, () => filtre(() => _controlees = true)),
        choix(const ValueKey('controle-sens-tous'), 'Tous les sens', _sens == null, () => filtre(() => _sens = null)),
        for (final s in SensReserve.values)
          choix(ValueKey('controle-sens-${s.name}'), s.fleche, _sens == s, () => filtre(() => _sens = s)),
      ].expand((w) => [w, const SizedBox(width: 6)]).toList()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final liste = _liste;
    final inset = Responsive.sideInset(context);
    Widget corps;
    if (liste == null && _erreur != null) {
      corps = ErreurVue(erreur: _erreur!, onReessayer: estDroitManquant(_erreur) ? null : _charger);
    } else if (liste == null) {
      corps = const Center(child: CircularProgressIndicator());
    } else if (liste.isEmpty) {
      corps = ListView(children: [
        Padding(
          padding: const EdgeInsets.all(32),
          child: Text(TextesControle.vide(_controlees), key: const ValueKey('controle-vide'), textAlign: TextAlign.center, style: const TextStyle(color: Pal.muted)),
        ),
      ]);
    } else {
      corps = ListView(
        key: const ValueKey('controle-liste'),
        padding: EdgeInsets.fromLTRB(16 + inset, 8, 16 + inset, 24),
        children: [
          for (final e in liste) Padding(padding: const EdgeInsets.only(bottom: 10), child: CarteControle(entete: e, onTap: () => _ouvrir(e))),
          if (liste.length < _total)
            OutlinedButton(
              key: const ValueKey('controle-plus'),
              style: outlineButton,
              onPressed: _chargement ? null : () => _charger(suite: true),
              child: Text('Afficher la suite (${liste.length} sur $_total)'),
            ),
        ],
      );
    }
    return Scaffold(
      backgroundColor: Pal.page,
      body: Column(children: [
        NavyHeader(
          title: TextesControle.titre,
          subtitle: TextesControle.sousTitre,
          actions: [IconButton(tooltip: 'Actualiser', onPressed: _chargement ? null : _charger, icon: const Icon(Icons.refresh, color: Colors.white))],
        ),
        Material(color: Colors.white, child: ContentWidth(child: _filtres())),
        if (_chargement && liste != null) const LinearProgressIndicator(minHeight: 2),
        if (_erreur != null && liste != null) BandeauErreur(erreur: _erreur!, onReessayer: estDroitManquant(_erreur) ? null : _charger),
        Expanded(child: RefreshIndicator(onRefresh: _charger, child: ContentWidth(child: corps))),
      ]),
    );
  }
}

/// Carte d'une suggestion traitée (liste du contrôle).
class CarteControle extends StatelessWidget {
  final EnteteSuggestion entete;
  final VoidCallback onTap;
  const CarteControle({super.key, required this.entete, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final e = entete;
    return InkWell(
      key: ValueKey('controle-carte-${e.id}'),
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: SoftCard(
        band: couleurSens(e.sens),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(alignment: WrapAlignment.spaceBetween, spacing: 8, runSpacing: 6, children: [SensBadge(e.sens), badgeControle(e)]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(e.ref.isEmpty ? 'Suggestion' : e.ref, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Pal.ink)),
                const SizedBox(height: 2),
                Text(
                  [
                    '${e.nbProduits} produit(s)',
                    if (e.dateTraitement.isNotEmpty) 'traitée le ${e.dateTraitement}',
                    if (e.traitant.isNotEmpty) 'par ${e.traitant}',
                  ].join(' · '),
                  style: const TextStyle(fontSize: 12.5, color: Pal.muted),
                ),
                if (e.controlee)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(e.texteControle, style: const TextStyle(fontSize: 12.5, color: Color(0xFF0B6B45), fontWeight: FontWeight.w600)),
                  ),
              ]),
            ),
            const Icon(Icons.chevron_right, color: Pal.muted),
          ]),
        ]),
      ),
    );
  }
}

/// Détail en lecture d'une suggestion traitée et confirmation du contrôle.
class ReserveControleDetailScreen extends StatefulWidget {
  final ReserveApi api;
  final EnteteSuggestion entete;
  final ScanCode? scanner;
  const ReserveControleDetailScreen({super.key, required this.api, required this.entete, this.scanner});

  @override
  State<ReserveControleDetailScreen> createState() => _ReserveControleDetailScreenState();
}

class _ReserveControleDetailScreenState extends State<ReserveControleDetailScreen> {
  SuggestionOuverte? _s;
  Object? _erreur;
  bool _chargement = true;
  bool _envoi = false;
  bool _change = false;

  /// 5.8.0 : pointage (ou rapport) lu sur le serveur ; null tant qu'il n'est pas lu, ou ancien contrôle.
  PointageSuggestion? _p;

  /// 5.8.0 : ancien contrôle par observation (serveur sans GET {id}/pointage, ou aucun produit déplacé à pointer).
  bool _ancien = false;

  /// 5.10.0 : heure de la dernière lecture du pointage par l'application, et chargeur des mouvements de ce pointage.
  DateTime? _pointageLuLe;
  (PointageSuggestion, ChargeurMouvements)? _chargeur;

  EnteteSuggestion get _entete => _s?.entete ?? widget.entete;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    setState(() {
      _chargement = true;
      _erreur = null;
    });
    if (!_ancien) {
      try {
        // Relu juste avant d'afficher : une vente depuis la liste change le stock théorique.
        final p = await widget.api.pointage(widget.entete.id);
        if (!mounted) return;
        _pointageLuLe = DateTime.now();
        if (p.controlee || p.aPointer) {
          setState(() {
            _p = p;
            _chargement = false;
          });
          return;
        }
        // Suggestion sans produit déplacé (rien à pointer) : le serveur refuserait le pointage ; ancien contrôle.
        _ancien = true;
      } catch (e) {
        if (!mounted) return;
        if (routePointageAbsente(e)) {
          _ancien = true;
        } else {
          setState(() {
            _erreur = e;
            _chargement = false;
          });
          return;
        }
      }
    }
    try {
      final s = await widget.api.detail(widget.entete.id);
      if (!mounted) return;
      setState(() {
        _s = s;
        _chargement = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erreur = e;
        _chargement = false;
      });
    }
  }

  Future<void> _controler() async {
    if (_envoi) return;
    final e = _entete;
    final observation = await demanderObservationControle(context, e.ref);
    if (observation == null || !mounted) return;
    setState(() => _envoi = true);
    try {
      final r = await widget.api.controler(e.id, observation: observation);
      if (!mounted) return;
      _change = true;
      final qui = [if (r.controleur.isNotEmpty) 'par ${r.controleur}', if (r.date.isNotEmpty) 'le ${r.date}'].join(' ');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        key: const ValueKey('controle-enregistre'),
        content: Text('${TextesControle.enregistre}${qui.isEmpty ? '' : ' $qui'}.'),
        backgroundColor: Pal.green,
      ));
      await _charger();
    } catch (err) {
      if (!mounted) return;
      // « déjà contrôlée par… », « Seule une suggestion traitée… », 403 : message du serveur ; la suggestion est relue.
      afficherErreur(context, err);
      _change = true;
      await _charger();
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  /// 5.8.0 : validation du pointage ; true : enregistré (le rapport est relu). Refus du serveur affiché tel quel, puis
  /// la suggestion est relue (déjà contrôlée par un autre poste : son rapport) ; les saisies restent à l'écran.
  Future<bool> _controlerPointage(Map<String, int> reels, String observation) async {
    if (_envoi) return false;
    setState(() => _envoi = true);
    try {
      final r = await widget.api.controlerPointage(widget.entete.id, reels, observation: observation);
      if (!mounted) return true;
      _change = true;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        key: const ValueKey('controle-enregistre'),
        content: Text(r.message.isNotEmpty ? r.message : TextesControle.enregistre),
        backgroundColor: Pal.green,
        duration: const Duration(seconds: 6),
      ));
      await _charger();
      return true;
    } catch (err) {
      if (!mounted) return false;
      afficherErreur(context, err);
      if (err is RefusMetier || err is ErreurHttp) {
        _change = true;
        await _charger();
      }
      return false;
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  Widget _ligne(LigneSuggestion l, SensReserve sens) {
    final (fg, bg) = switch (l.etat) {
      EtatLigne.traitee => (const Color(0xFF0B6B45), const Color(0xFFDCF5E7)),
      EtatLigne.echec => (const Color(0xFF9B1C1C), const Color(0xFFFDECEC)),
      _ => (const Color(0xFF3D4B60), const Color(0xFFE6EBF2)),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SoftCard(
        key: ValueKey('controle-ligne-${l.detailId}'),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(l.nom, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, color: Pal.ink)),
              Text('CIP ${l.cip}', style: const TextStyle(fontSize: 12, color: Pal.muted)),
              const SizedBox(height: 4),
              StocksLigne(rayon: l.stockRayon, reserve: l.stockReserve, sens: sens),
              if (l.emplacementRayon != null || l.emplacementReserve != null) ...[
                const SizedBox(height: 4),
                EmplacementsLigne(rayon: l.emplacementRayon, reserve: l.emplacementReserve, sens: sens),
              ],
              const SizedBox(height: 4),
              StatusBadge(EtatLigne.libelle(l.etat), fg: fg, bg: bg),
            ]),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: const Color(0xFFF2F4F8), borderRadius: BorderRadius.circular(10)),
            child: Column(children: [
              Text('${l.etat == EtatLigne.traitee ? l.qteDeplacee : 0}',
                  key: ValueKey('controle-qte-${l.detailId}'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Pal.ink)),
              const Text('déplacé', style: TextStyle(fontSize: 10, color: Pal.muted)),
            ]),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final e = _entete;
    final s = _s;
    final inset = Responsive.sideInset(context);
    if (!_ancien) return _pointageOuRapport(e);
    Widget corps;
    if (s == null && _erreur != null) {
      corps = ErreurVue(erreur: _erreur!, onReessayer: estDroitManquant(_erreur) ? null : _charger);
    } else if (s == null) {
      corps = const Center(child: CircularProgressIndicator());
    } else {
      final visibles = [for (final l in s.lignes) if (l.etat != EtatLigne.supprimee && l.etat != EtatLigne.annulee) l];
      final boites = visibles.where((l) => l.etat == EtatLigne.traitee).fold<int>(0, (t, l) => t + l.qteDeplacee);
      corps = ListView(
        padding: EdgeInsets.fromLTRB(16 + inset, 12, 16 + inset, 24),
        children: [
          BandeauSens(e.sens),
          const SizedBox(height: 10),
          SoftCard(
            key: const ValueKey('controle-etat'),
            band: e.controlee ? Pal.green : const Color(0xFFD97F06),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                badgeControle(e),
                Text(StatutSuggestion.libelle(e.statut), style: const TextStyle(color: Pal.muted)),
              ]),
              const SizedBox(height: 6),
              Text(
                [
                  if (e.dateTraitement.isNotEmpty) 'Traitée le ${e.dateTraitement}',
                  if (e.traitant.isNotEmpty) 'par ${e.traitant}',
                ].join(' '),
                style: const TextStyle(color: Pal.ink),
              ),
              Text('$boites boîte(s) déplacée(s) · ${visibles.length} produit(s)', style: const TextStyle(color: Pal.muted)),
              if (e.controlee) ...[
                const SizedBox(height: 4),
                Text(e.texteControle, key: const ValueKey('controle-texte'), style: const TextStyle(color: Color(0xFF0B6B45), fontWeight: FontWeight.w700)),
              ] else if (e.statut == StatutSuggestion.traitee) ...[
                const SizedBox(height: 4),
                const Text('Vérifiez sur place, ligne par ligne, que les boîtes ont été déplacées, puis confirmez le contrôle.',
                    style: TextStyle(color: Color(0xFF6B3D00))),
              ],
            ]),
          ),
          const SizedBox(height: 12),
          for (final l in visibles) _ligne(l, e.sens),
        ],
      );
    }
    final peut = s != null && e.aControler;
    return PopScope(
      canPop: !_envoi,
      child: Scaffold(
        backgroundColor: Pal.page,
        body: Column(children: [
          NavyHeader(
            title: e.ref.isEmpty ? 'Suggestion' : e.ref,
            subtitle: '${e.sens.fleche} · contrôle',
            actions: [
              IconButton(
                tooltip: 'Fermer',
                onPressed: _envoi ? null : () => Navigator.of(context).pop(_change),
                icon: const Icon(Icons.close, color: Colors.white),
              ),
            ],
          ),
          if (_chargement && s != null) const LinearProgressIndicator(minHeight: 2),
          if (_erreur != null && s != null) BandeauErreur(erreur: _erreur!, onReessayer: estDroitManquant(_erreur) ? null : _charger),
          Expanded(child: ContentWidth(child: corps)),
        ]),
        bottomNavigationBar: peut
            ? BottomBarWidth(
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: SizedBox(
                      height: 50,
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        key: const ValueKey('controle-confirmer'),
                        style: navyButton,
                        onPressed: _envoi ? null : _controler,
                        icon: _envoi
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.fact_check_outlined),
                        label: const Text(TextesControle.bouton),
                      ),
                    ),
                  ),
                ),
              )
            : null,
      ),
    );
  }
}

extension on _ReserveControleDetailScreenState {
  /// 5.10.0 : chargeur des quantités vendue et entrée de [p], depuis la lecture du théorique (`dt_LECTURE` du serveur,
  /// sinon l'heure de la lecture par l'application). Le même chargeur tant que le pointage n'est pas relu.
  ChargeurMouvements _chargeurMouvements(PointageSuggestion p) {
    final c = _chargeur;
    if (c != null && identical(c.$1, p)) return c.$2;
    final depuis = p.lecture.isNotEmpty ? p.lecture : heureIso(_pointageLuLe ?? DateTime.now());
    Future<Map<String, MouvementsLigne>?> f({String? detailId}) => widget.api.mouvements(p.id.isEmpty ? widget.entete.id : p.id, depuis: depuis, detailId: detailId);
    _chargeur = (p, f);
    return f;
  }

  /// 5.8.0 : écran de pointage (suggestion à contrôler) ou rapport (contrôlée).
  Widget _pointageOuRapport(EnteteSuggestion e) {
    final p = _p;
    Widget corps;
    if (p == null && _erreur != null) {
      corps = ErreurVue(erreur: _erreur!, onReessayer: estDroitManquant(_erreur) ? null : _charger);
    } else if (p == null) {
      corps = const Center(child: CircularProgressIndicator());
    } else if (p.controlee) {
      corps = ContentWidth(child: RapportControleVue(pointage: p));
    } else {
      corps = PointageControleVue(
        key: ValueKey('pointage-vue-${widget.entete.id}'),
        pointage: p,
        envoi: _envoi,
        scanner: widget.scanner,
        onValider: _controlerPointage,
        // 5.10.0 (demande 81) : seulement si l'entête du pointage annonce la route.
        chargerMouvements: p.mouvements ? _chargeurMouvements(p) : null,
      );
    }
    final ref = p?.ref.isNotEmpty ?? false ? p!.ref : e.ref;
    final sens = p?.sens ?? e.sens;
    return PopScope(
      canPop: !_envoi,
      child: Scaffold(
        backgroundColor: Pal.page,
        body: Column(children: [
          // Clavier ouvert (saisie du réel) : en-tête réduit à une ligne, pour garder la carte et la barre du bas.
          if (MediaQuery.viewInsetsOf(context).bottom > 0)
            Material(
              key: const ValueKey('pointage-entete-reduit'),
              color: Pal.navy,
              child: SafeArea(
                bottom: false,
                child: Row(children: [
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(ref.isEmpty ? 'Suggestion' : ref,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
                  ),
                  IconButton(
                    tooltip: 'Fermer',
                    onPressed: _envoi ? null : () => Navigator.of(context).pop(_change),
                    icon: const Icon(Icons.close, color: Colors.white),
                  ),
                ]),
              ),
            )
          else
            NavyHeader(
              title: ref.isEmpty ? 'Suggestion' : ref,
              subtitle: '${sens.fleche} · ${p != null && p.controlee ? 'rapport du contrôle' : 'contrôle par pointage'}',
              actions: [
                IconButton(
                  tooltip: 'Fermer',
                  onPressed: _envoi ? null : () => Navigator.of(context).pop(_change),
                  icon: const Icon(Icons.close, color: Colors.white),
                ),
              ],
            ),
          if (_chargement && p != null) const LinearProgressIndicator(minHeight: 2),
          if (_erreur != null && p != null) BandeauErreur(erreur: _erreur!, onReessayer: estDroitManquant(_erreur) ? null : _charger),
          Expanded(child: corps),
        ]),
      ),
    );
  }
}

/// Fenêtre « Confirmer le contrôle » (observation facultative) ; null : annulé.
Future<String?> demanderObservationControle(BuildContext context, String ref) => showDialog<String>(
      context: context,
      builder: (_) => _ObservationDialog(ref: ref),
    );

class _ObservationDialog extends StatefulWidget {
  final String ref;
  const _ObservationDialog({required this.ref});

  @override
  State<_ObservationDialog> createState() => _ObservationDialogState();
}

class _ObservationDialogState extends State<_ObservationDialog> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        key: const ValueKey('controle-dialogue'),
        title: const Text(TextesControle.titreConfirmation),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(TextesControle.consigne(widget.ref)),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('controle-observation'),
              controller: _c,
              maxLength: 500,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(labelText: TextesControle.observation, helperText: TextesControle.aideObservation, helperMaxLines: 2),
            ),
          ]),
        ),
        actions: [
          TextButton(key: const ValueKey('controle-annuler'), onPressed: () => Navigator.of(context).pop(), child: const Text('Annuler')),
          ElevatedButton(
            key: const ValueKey('controle-valider'),
            style: navyButton,
            onPressed: () => Navigator.of(context).pop(_c.text.trim()),
            child: const Text('Confirmer'),
          ),
        ],
      );
}
