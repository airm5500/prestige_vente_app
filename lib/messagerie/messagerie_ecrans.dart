// lib/messagerie/messagerie_ecrans.dart
// 5.16.0 — Écrans de la messagerie (cahier § 5) :
//  - E1 [ConversationsScreen] : une ligne par collègue (nom, extrait si le serveur l'envoie, heure, pastille), tri du
//    plus récent (ordre du serveur), recherche, « Nouveau message », « Aucun message » ;
//  - E2 [FilScreen] : bulles reçues à gauche, envoyées à droite, nom du groupe sous une bulle venue d'un groupe, heure du
//    serveur, « Lu » sous mes messages lus à UNE personne, saisie fixée en bas (au-dessus du clavier), compteur
//    n / 1000 en points de code, message du serveur sous le champ en cas de refus (texte gardé) ;
//  - E3 [NouveauMessageScreen] : recherche d'un collègue ou d'un groupe (nombre de membres) puis E2 ;
//  - E4 (dans E2) : « Envoi… », « Non envoyé » (Renvoyer / Modifier / Supprimer → « Confirmer ? »), « En attente
//    d'envoi » (serveur version ≥ 1 seulement).
// Texte affiché tel quel (Text : pas de HTML, aucun lien ouvert automatiquement). Boutons de 48 px au moins.
// Chaque bulle annonce l'expéditeur, l'heure et l'état au lecteur d'écran (TalkBack / VoiceOver).
// Ouverts par-dessus l'écran courant (une vente en cours reste dessous, panier compris).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:prestige_vente_app/messagerie/messagerie_api.dart';
import 'package:prestige_vente_app/messagerie/messagerie_modeles.dart';
import 'package:prestige_vente_app/messagerie/messagerie_service.dart';
import 'package:prestige_vente_app/messagerie/messagerie_stockage.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';

/// Ouvre la liste des conversations par-dessus l'écran courant.
Future<void> ouvrirMessagerie(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ConversationsScreen(), settings: const RouteSettings(name: 'messagerie')));

/// Ouvre le fil avec un collègue (« u:<id> ») par-dessus l'écran courant.
Future<void> ouvrirFil(NavigatorState nav, {required String avec, required String nom}) =>
    nav.push(MaterialPageRoute(builder: (_) => FilScreen(cle: 'u:$avec', nom: nom), settings: const RouteSettings(name: 'messagerie-fil')));

PreferredSizeWidget _barre(String titre, {List<Widget>? actions, String? sousTitre}) => AppBar(
      backgroundColor: Pal.navy,
      foregroundColor: Colors.white,
      titleSpacing: 4,
      title: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(titre, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        if (sousTitre != null)
          Text(sousTitre, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: Pal.headerMuted)),
      ]),
      actions: actions,
    );

String _initiales(String nom) {
  final mots = nom.trim().split(RegExp(r'\s+')).where((m) => m.isNotEmpty).toList();
  if (mots.isEmpty) return '?';
  final a = String.fromCharCodes(mots.first.runes.take(1));
  final b = mots.length > 1 ? String.fromCharCodes(mots.last.runes.take(1)) : '';
  return (a + b).toUpperCase();
}

Widget _avatar(String nom, {bool groupe = false}) => CircleAvatar(
      radius: 22,
      backgroundColor: groupe ? const Color(0xFFE0F2FE) : const Color(0xFFE3ECF7),
      child: groupe
          ? const Icon(Icons.groups_outlined, color: Pal.navy)
          : Text(_initiales(nom), style: const TextStyle(color: Pal.navy, fontWeight: FontWeight.w700)),
    );

// =============================================================================
// E1. Conversations
// =============================================================================

class ConversationsScreen extends StatefulWidget {
  const ConversationsScreen({super.key});

  @override
  State<ConversationsScreen> createState() => _ConversationsScreenState();
}

class _ConversationsScreenState extends State<ConversationsScreen> {
  final MessagerieService _s = MessagerieService.instance;
  final TextEditingController _recherche = TextEditingController();
  bool _chargement = false;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _s.addListener(_maj);
    // Après la première image : le bandeau se reconstruit hors de la construction de l'écran.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _s.fermerToutesAlertes();
      if (mounted) _charger();
    });
  }

  @override
  void dispose() {
    _s.removeListener(_maj);
    _recherche.dispose();
    super.dispose();
  }

  void _maj() {
    if (mounted) setState(() {});
  }

  Future<void> _charger() async {
    setState(() => _chargement = true);
    final r = await _s.chargerConversations();
    if (!mounted) return;
    setState(() {
      _chargement = false;
      _erreur = r == null ? null : messageErreurMsg(r);
    });
  }

  Future<void> _nouveau() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NouveauMessageScreen()));
    if (mounted) unawaited(_charger());
  }

  Future<void> _ouvrir(ConversationMsg c) async {
    await ouvrirFil(Navigator.of(context), avec: c.avec, nom: c.nom);
    if (mounted) unawaited(_charger());
  }

  @override
  Widget build(BuildContext context) {
    final q = normaliserRecherche(_recherche.text);
    final liste = [for (final c in _s.conversations) if (q.isEmpty || normaliserRecherche(c.nom).contains(q)) c];
    final nonEnvoyes = _s.tousNonEnvoyes;
    return Scaffold(
      key: const ValueKey('msg-conversations'),
      backgroundColor: Pal.page,
      appBar: _barre('Messages', actions: [
        IconButton(
            key: const ValueKey('msg-actualiser'),
            tooltip: 'Actualiser',
            onPressed: _chargement ? null : _charger,
            icon: const Icon(Icons.refresh)),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('msg-nouveau'),
        backgroundColor: Pal.amber,
        foregroundColor: Pal.onAmber,
        onPressed: _nouveau,
        icon: const Icon(Icons.edit_outlined),
        label: const Text('Nouveau message', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: TextField(
            key: const ValueKey('msg-recherche'),
            controller: _recherche,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: Colors.white,
              prefixIcon: const Icon(Icons.search),
              hintText: 'Rechercher un collègue',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Pal.line)),
            ),
          ),
        ),
        if (_erreur != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
            child: Text(_erreur!, key: const ValueKey('msg-conversations-erreur'), style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 14)),
          ),
        if (nonEnvoyes.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
            child: Text('${nonEnvoyes.length} message(s) non envoyé(s) : ouvrez la conversation pour les renvoyer.',
                key: const ValueKey('msg-non-envoyes-total'), style: const TextStyle(color: Color(0xFF92400E), fontSize: 14)),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _charger,
            child: liste.isEmpty
                ? ListView(physics: const AlwaysScrollableScrollPhysics(), children: [
                    const SizedBox(height: 48),
                    Center(
                      child: _chargement && !_s.conversationsLues
                          ? const CircularProgressIndicator()
                          : Text(q.isEmpty ? 'Aucun message' : 'Aucun collègue trouvé',
                              key: const ValueKey('msg-aucun'), style: const TextStyle(fontSize: 16, color: Pal.muted)),
                    ),
                  ])
                : ListView.separated(
                    key: const ValueKey('msg-liste-conversations'),
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 96),
                    itemCount: liste.length,
                    separatorBuilder: (_, __) => const Divider(height: 1, color: Pal.line),
                    itemBuilder: (_, i) => _ligne(liste[i]),
                  ),
          ),
        ),
      ]),
    );
  }

  Widget _ligne(ConversationMsg c) {
    final heure = heureAffichee(c.dernier);
    final gras = c.nonLus > 0;
    final etiquette = 'Conversation avec ${c.nom}${c.nonLus > 0 ? ', ${c.nonLus} non lu${c.nonLus > 1 ? 's' : ''}' : ''}'
        '${heure.isEmpty ? '' : ', dernier message $heure'}';
    return Semantics(
      key: ValueKey('msg-conversation-${c.avec}'),
      button: true,
      label: etiquette,
      excludeSemantics: true,
      child: Material(
        color: Colors.white,
        child: InkWell(
          onTap: () => _ouvrir(c),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(children: [
                _avatar(c.nom),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text(c.nom.isEmpty ? 'Collègue' : c.nom,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 16, color: Pal.ink, fontWeight: gras ? FontWeight.w800 : FontWeight.w600)),
                    if (c.extrait != null)
                      Text(c.extrait!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, color: Pal.muted))
                    else
                      Text('${c.total} message${c.total > 1 ? 's' : ''}', style: const TextStyle(fontSize: 14, color: Pal.muted)),
                  ]),
                ),
                const SizedBox(width: 8),
                Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
                  Text(heure, style: TextStyle(fontSize: 13, color: gras ? Pal.navy : Pal.muted, fontWeight: gras ? FontWeight.w700 : FontWeight.w400)),
                  if (c.nonLus > 0) ...[
                    const SizedBox(height: 4),
                    Container(
                      key: ValueKey('msg-pastille-${c.avec}'),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: const Color(0xFFDC2626), borderRadius: BorderRadius.circular(999)),
                      child: Text('${c.nonLus}', style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
                    ),
                  ],
                ]),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Message affiché pour une réponse qui n'est pas un succès (null : succès).
String? messageErreurMsg(ReponseMsg<Object?> r) {
  if (r is MsgOk) return null;
  if (r is MsgReseau) return 'Serveur injoignable : l\'affichage n\'est pas à jour.';
  if (r is MsgSessionAbsente) return 'Session expirée : reconnectez-vous.';
  if (r is MsgAbsente) return 'Messagerie absente de ce serveur.';
  if (r is MsgRefus) return r.message;
  if (r is MsgInterdit) return r.message;
  if (r is MsgErreur) return r.message;
  return null;
}

/// Texte simplifié pour la recherche locale : minuscules, sans accents.
String normaliserRecherche(String s) {
  const de = 'àâäáãåçéèêëíìîïñóòôöõúùûüýÿœ';
  const a = 'aaaaaaceeeeiiiinooooouuuuyyo';
  final b = StringBuffer();
  for (final r in s.toLowerCase().trim().runes) {
    final c = String.fromCharCode(r);
    final i = de.indexOf(c);
    b.write(i >= 0 ? a[i] : c);
  }
  return b.toString();
}

// =============================================================================
// E3. Nouveau message
// =============================================================================

class NouveauMessageScreen extends StatefulWidget {
  const NouveauMessageScreen({super.key});

  @override
  State<NouveauMessageScreen> createState() => _NouveauMessageScreenState();
}

class _NouveauMessageScreenState extends State<NouveauMessageScreen> {
  final MessagerieService _s = MessagerieService.instance;
  final TextEditingController _q = TextEditingController();
  Timer? _attente;
  List<DestinataireMsg> _liste = const [];
  bool _chargement = false;
  String? _erreur;
  int _demande = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _chercher();
    });
  }

  @override
  void dispose() {
    _attente?.cancel();
    _q.dispose();
    super.dispose();
  }

  void _tape(String _) {
    _attente?.cancel();
    _attente = Timer(const Duration(milliseconds: 300), _chercher);
  }

  Future<void> _chercher() async {
    final api = _s.api;
    if (api == null) return;
    final n = ++_demande;
    setState(() => _chargement = true);
    final r = await api.destinataires(_q.text);
    if (!mounted || n != _demande) return;
    setState(() {
      _chargement = false;
      switch (r) {
        case MsgOk(:final valeur):
          _liste = valeur;
          _erreur = null;
        default:
          _erreur = messageErreurMsg(r);
      }
    });
  }

  void _choisir(DestinataireMsg d) {
    Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) => FilScreen(cle: d.cle, nom: d.nom, membres: d.groupe ? d.membres : null), settings: const RouteSettings(name: 'messagerie-fil')));
  }

  @override
  Widget build(BuildContext context) {
    final groupes = [for (final d in _liste) if (d.groupe) d];
    final collegues = [for (final d in _liste) if (!d.groupe) d];
    return Scaffold(
      key: const ValueKey('msg-nouveau-ecran'),
      backgroundColor: Pal.page,
      appBar: _barre('Nouveau message'),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: TextField(
            key: const ValueKey('msg-dest-recherche'),
            controller: _q,
            autofocus: true,
            onChanged: _tape,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: Colors.white,
              prefixIcon: const Icon(Icons.search),
              hintText: 'Collègue ou groupe',
              suffixIcon: _chargement ? const Padding(padding: EdgeInsets.all(12), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))) : null,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Pal.line)),
            ),
          ),
        ),
        if (_erreur != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
            child: Text(_erreur!, key: const ValueKey('msg-dest-erreur'), style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 14)),
          ),
        Expanded(
          child: _liste.isEmpty && !_chargement
              ? const Center(child: Text('Aucun collègue ni groupe trouvé', style: TextStyle(fontSize: 16, color: Pal.muted)))
              : ListView(key: const ValueKey('msg-dest-liste'), children: [
                  if (groupes.isNotEmpty) _titre('Groupes'),
                  for (final d in groupes) _ligne(d),
                  if (collegues.isNotEmpty) _titre('Collègues'),
                  for (final d in collegues) _ligne(d),
                ]),
        ),
      ]),
    );
  }

  Widget _titre(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Text(t, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Pal.muted)));

  Widget _ligne(DestinataireMsg d) => Semantics(
        key: ValueKey('msg-dest-${d.cle}'),
        button: true,
        label: d.groupe ? '${d.nom}, ${d.detailGroupe}' : d.nom,
        excludeSemantics: true,
        child: Material(
          color: Colors.white,
          child: InkWell(
            onTap: () => _choisir(d),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Row(children: [
                  _avatar(d.nom, groupe: d.groupe),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(d.nom, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, color: Pal.ink, fontWeight: FontWeight.w600)),
                  ),
                  if (d.groupe) Text(d.detailGroupe, style: const TextStyle(fontSize: 14, color: Pal.muted)),
                ]),
              ),
            ),
          ),
        ),
      );
}

// =============================================================================
// E2 + E4. Fil
// =============================================================================

enum _EtatLocal { envoi, envoye }

class _EnvoiLocal {
  final String ref;
  final String texte;
  _EtatLocal etat = _EtatLocal.envoi;
  int destinataires = 0;
  _EnvoiLocal(this.ref, this.texte);
}

/// Élément affiché dans le fil (message du serveur, envoi en cours, message non envoyé).
sealed class _Element {
  const _Element();
}

class _ElServeur extends _Element {
  final MessageFil m;
  const _ElServeur(this.m);
}

class _ElLocal extends _Element {
  final _EnvoiLocal e;
  const _ElLocal(this.e);
}

class _ElNonEnvoye extends _Element {
  final MessageNonEnvoye m;
  const _ElNonEnvoye(this.m);
}

class FilScreen extends StatefulWidget {
  /// « u:<id> » (fil avec un collègue) ou « g:<id> » (message à un groupe : aucun fil, chaque membre le reçoit dans
  /// son fil avec moi).
  final String cle;
  final String nom;

  /// Membres actifs d'un groupe (E3).
  final int? membres;

  const FilScreen({super.key, required this.cle, required this.nom, this.membres});

  @override
  State<FilScreen> createState() => FilScreenState();
}

class FilScreenState extends State<FilScreen> {
  final MessagerieService _s = MessagerieService.instance;
  final TextEditingController _saisie = TextEditingController();
  final FocusNode _focus = FocusNode();
  Timer? _brouillon;
  Timer? _lecture;

  List<MessageFil> _messages = const [];
  String _nomAvec = '';
  bool _chargement = false;
  bool _complet = true;
  bool _anciensEnCours = false;
  String? _erreurFil;
  String? _erreurSaisie;
  final List<_EnvoiLocal> _locaux = [];
  final Set<String> _aMarquer = {};
  final Set<String> _marques = {};
  String? _confirmer;

  bool get _groupe => widget.cle.startsWith('g:');
  String get _avec => widget.cle.length > 2 ? widget.cle.substring(2) : '';

  /// Identifiants des messages reçus non lus déjà envoyés à `lus` (tests).
  @visibleForTesting
  Set<String> get marques => _marques;

  @override
  void initState() {
    super.initState();
    _saisie.text = _s.brouillon(widget.cle);
    _s.addListener(_maj);
    if (!_groupe) {
      _s.filVisible = _avec;
      _s.revisionFils.addListener(_recharger);
      _chargement = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _s.fermerAlertesDe(_avec);
        if (mounted) _charger();
      });
    }
  }

  @override
  void dispose() {
    _brouillon?.cancel();
    if (_brouillon != null) unawaited(_s.enregistrerBrouillon(widget.cle, _saisie.text));
    _lecture?.cancel();
    _s.removeListener(_maj);
    _s.revisionFils.removeListener(_recharger);
    if (_s.filVisible == _avec) _s.filVisible = null;
    _saisie.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _maj() {
    if (mounted) setState(() {});
  }

  void _recharger() {
    if (mounted && !_chargement) unawaited(_charger(silencieux: true));
  }

  Future<void> _charger({bool silencieux = false}) async {
    if (!silencieux && mounted) setState(() => _chargement = true);
    _chargement = true;
    final r = await _s.lireFil(_avec);
    if (!mounted) return;
    setState(() {
      _chargement = false;
      switch (r) {
        case MsgOk(:final valeur):
          _messages = valeur.messages;
          _complet = valeur.complet;
          if (valeur.nomAvec.isNotEmpty) _nomAvec = valeur.nomAvec;
          _erreurFil = null;
          // Les envois acceptés sont maintenant dans le fil du serveur.
          _locaux.removeWhere((e) => e.etat == _EtatLocal.envoye);
        case null:
          break;
        default:
          _erreurFil = messageErreurMsg(r);
      }
    });
  }

  /// Version ≥ 1 : page précédente du fil (50 messages).
  Future<void> _anciens() async {
    if (_messages.isEmpty || _anciensEnCours) return;
    setState(() => _anciensEnCours = true);
    final r = await _s.lireFil(_avec, avant: _messages.first.id);
    if (!mounted) return;
    setState(() {
      _anciensEnCours = false;
      if (r case MsgOk(:final valeur)) {
        final connus = {for (final m in _messages) m.id};
        _messages = [for (final m in valeur.messages) if (!connus.contains(m.id)) m, ..._messages];
        _complet = valeur.complet;
      }
    });
  }

  /// Un message reçu non lu a été construit à l'écran : il sera marqué lu (seulement ceux réellement affichés).
  void _vu(MessageFil m) {
    if (m.envoye || m.lu || _marques.contains(m.id) || !_aMarquer.add(m.id)) return;
    _lecture?.cancel();
    _lecture = Timer(const Duration(milliseconds: 400), _envoyerLus);
  }

  Future<void> _envoyerLus() async {
    if (!mounted || _aMarquer.isEmpty) return;
    final ids = _aMarquer.take(500).toList();
    _aMarquer.removeAll(ids);
    _marques.addAll(ids);
    await _s.marquerLus(_avec, ids);
    if (_aMarquer.isNotEmpty && mounted) unawaited(_envoyerLus());
  }

  void _saisieChangee(String t) {
    if (_erreurSaisie != null) setState(() => _erreurSaisie = null);
    setState(() {});
    _brouillon?.cancel();
    _brouillon = Timer(const Duration(milliseconds: 600), () {
      _brouillon = null;
      unawaited(_s.enregistrerBrouillon(widget.cle, _saisie.text));
    });
  }

  Future<void> _envoyer() async {
    final texte = _saisie.text;
    final refus = refusTexteLocal(texte);
    if (refus != null) {
      setState(() => _erreurSaisie = refus);
      return;
    }
    final e = _EnvoiLocal(MessagerieService.nouvelleRef(), texte);
    setState(() {
      _locaux.add(e);
      _saisie.clear();
      _erreurSaisie = null;
    });
    _brouillon?.cancel();
    _brouillon = null;
    await _executer(e.ref, texte, local: e);
  }

  Future<void> _executer(String ref, String texte, {_EnvoiLocal? local}) async {
    final r = await _s.envoyer(cle: widget.cle, nom: widget.nom, texte: texte, ref: ref);
    if (!mounted) return;
    setState(() {
      switch (r) {
        case EnvoiAccepte(:final destinataires):
          if (local != null) {
            local.etat = _EtatLocal.envoye;
            local.destinataires = destinataires;
          }
        case EnvoiRefuse(:final message):
          if (local != null) _locaux.remove(local);
          // Le texte reste dans la saisie, le message du serveur sous le champ (pas de fenêtre).
          if (_saisie.text.trim().isEmpty) _saisie.text = texte;
          _erreurSaisie = message;
        case EnvoiNonEnvoye():
          if (local != null) _locaux.remove(local);
      }
    });
    if (r is EnvoiAccepte && !_groupe) unawaited(_charger(silencieux: true));
  }

  Future<void> _renvoyer(MessageNonEnvoye m) => _executer(m.ref, m.texte);

  Future<void> _modifier(MessageNonEnvoye m) async {
    await _s.retirerNonEnvoye(m.ref);
    if (!mounted) return;
    setState(() => _saisie.text = m.texte);
    _focus.requestFocus();
  }

  Future<void> _supprimer(MessageNonEnvoye m) async {
    if (_confirmer != m.ref) {
      setState(() => _confirmer = m.ref);
      return;
    }
    _confirmer = null;
    await _s.retirerNonEnvoye(m.ref);
  }

  List<_Element> get _elements => [
        for (final m in _messages) _ElServeur(m),
        for (final m in _s.nonEnvoyes(widget.cle)) _ElNonEnvoye(m),
        for (final e in _locaux) _ElLocal(e),
      ];

  @override
  Widget build(BuildContext context) {
    final elements = _elements;
    final titre = _groupe ? widget.nom : (_nomAvec.isNotEmpty ? _nomAvec : widget.nom);
    final n = longueurMessage(_saisie.text);
    final trop = n > longueurMaxMessage;
    return Scaffold(
      key: const ValueKey('msg-fil'),
      backgroundColor: Pal.page,
      appBar: _barre(titre,
          sousTitre: _groupe ? 'Groupe · ${widget.membres ?? 0} membre${(widget.membres ?? 0) > 1 ? 's' : ''}' : null,
          actions: [
            if (!_groupe)
              IconButton(key: const ValueKey('msg-fil-actualiser'), tooltip: 'Actualiser', onPressed: _chargement ? null : _charger, icon: const Icon(Icons.refresh)),
          ]),
      body: SafeArea(
        child: Column(children: [
          if (_erreurFil != null)
            Container(
              width: double.infinity,
              color: const Color(0xFFFEF3C7),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Text(_erreurFil!, key: const ValueKey('msg-fil-erreur'), style: const TextStyle(color: Color(0xFF92400E), fontSize: 14)),
            ),
          if (_groupe)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text('Message au groupe : chaque membre actif le reçoit dans son fil avec vous.',
                  key: ValueKey('msg-groupe-info'), style: TextStyle(color: Pal.muted, fontSize: 14)),
            ),
          Expanded(
            child: _chargement && _messages.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : elements.isEmpty
                    ? Center(
                        child: Text(_groupe ? 'Écrivez votre message ci-dessous.' : 'Aucun message : écrivez le premier.',
                            key: const ValueKey('msg-fil-vide'), style: const TextStyle(fontSize: 16, color: Pal.muted)))
                    : ListView.builder(
                        key: const ValueKey('msg-fil-liste'),
                        reverse: true,
                        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                        itemCount: elements.length + (!_complet && !_groupe ? 1 : 0),
                        itemBuilder: (_, i) {
                          if (i == elements.length) return _boutonAnciens();
                          return _element(elements[elements.length - 1 - i]);
                        },
                      ),
          ),
          _zoneSaisie(n, trop),
        ]),
      ),
    );
  }

  Widget _boutonAnciens() => Center(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: OutlinedButton.icon(
            key: const ValueKey('msg-anciens'),
            style: outlineButton.copyWith(minimumSize: const WidgetStatePropertyAll(Size(0, 48))),
            onPressed: _anciensEnCours ? null : _anciens,
            icon: const Icon(Icons.history),
            label: const Text('Messages plus anciens'),
          ),
        ),
      );

  Widget _element(_Element e) => switch (e) {
        _ElServeur(:final m) => _bulleServeur(m),
        _ElLocal(:final e) => _bulle(
            cle: ValueKey('msg-local-${e.ref}'),
            envoye: true,
            texte: e.texte,
            dessous: [
              Text(
                  e.etat == _EtatLocal.envoi
                      ? 'Envoi…'
                      : (_groupe ? 'Envoyé à ${e.destinataires} personne${e.destinataires > 1 ? 's' : ''}' : 'Envoyé'),
                  key: ValueKey('msg-etat-${e.ref}'),
                  style: const TextStyle(fontSize: 13, color: Pal.muted)),
            ],
            semantique: 'Vous, ${e.etat == _EtatLocal.envoi ? 'envoi en cours' : 'envoyé'}',
          ),
        _ElNonEnvoye(:final m) => _bulleNonEnvoye(m),
      };

  Widget _bulleServeur(MessageFil m) {
    _vu(m);
    final heure = heureAffichee(m.creeLe);
    final etat = m.afficherLu ? 'lu' : (m.envoye ? 'envoyé' : (m.lu || _marques.contains(m.id) ? 'lu' : 'non lu'));
    return _bulle(
      cle: ValueKey('msg-${m.id}'),
      envoye: m.envoye,
      texte: m.texte,
      dessous: [
        if (m.deGroupe) Text('Groupe ${m.groupe}', key: ValueKey('msg-groupe-${m.id}'), style: const TextStyle(fontSize: 13, color: Pal.navy, fontWeight: FontWeight.w600)),
        Text(heure, style: const TextStyle(fontSize: 13, color: Pal.muted)),
        if (m.afficherLu) Text('Lu', key: ValueKey('msg-lu-${m.id}'), style: const TextStyle(fontSize: 13, color: Pal.green, fontWeight: FontWeight.w700)),
      ],
      semantique: '${m.envoye ? 'Vous' : (m.de.isEmpty ? 'Collègue' : m.de)}${m.deGroupe ? ', groupe ${m.groupe}' : ''}, $heure, $etat',
    );
  }

  Widget _bulleNonEnvoye(MessageNonEnvoye m) {
    final attente = m.auto;
    final confirmer = _confirmer == m.ref;
    return _bulle(
      cle: ValueKey('msg-non-envoye-${m.ref}'),
      envoye: true,
      texte: m.texte,
      alerte: !attente,
      dessous: [
        Text(attente ? 'En attente d\'envoi' : 'Non envoyé',
            key: ValueKey('msg-etat-${m.ref}'),
            style: TextStyle(fontSize: 13, color: attente ? Pal.muted : const Color(0xFFB91C1C), fontWeight: FontWeight.w700)),
        if (m.motif != null) Text(m.motif!, style: const TextStyle(fontSize: 13, color: Color(0xFFB91C1C))),
      ],
      actions: attente
          ? null
          : Wrap(alignment: WrapAlignment.end, spacing: 4, children: [
              TextButton(
                  key: ValueKey('msg-renvoyer-${m.ref}'),
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: () => _renvoyer(m),
                  child: const Text('Renvoyer')),
              TextButton(
                  key: ValueKey('msg-modifier-${m.ref}'),
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: () => _modifier(m),
                  child: const Text('Modifier')),
              TextButton(
                  key: ValueKey('msg-supprimer-${m.ref}'),
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: const Color(0xFFB91C1C)),
                  onPressed: () => _supprimer(m),
                  child: Text(confirmer ? 'Confirmer ?' : 'Supprimer')),
            ]),
      semantique: 'Vous, ${attente ? 'en attente d\'envoi' : 'non envoyé'}',
    );
  }

  Widget _bulle(
      {required Key cle, required bool envoye, required String texte, required List<Widget> dessous, required String semantique, Widget? actions, bool alerte = false}) {
    final largeur = MediaQuery.sizeOf(context).width;
    final max = largeur * (largeur > 700 ? 0.62 : 0.8);
    return Semantics(
      key: cle,
      container: true,
      label: '$semantique.',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Align(
          alignment: envoye ? Alignment.centerRight : Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: max),
            child: Column(crossAxisAlignment: envoye ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: alerte ? const Color(0xFFFEE2E2) : (envoye ? const Color(0xFFDCE8F7) : Colors.white),
                  border: Border.all(color: alerte ? const Color(0xFFFCA5A5) : Pal.line),
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(14),
                    topRight: const Radius.circular(14),
                    bottomLeft: Radius.circular(envoye ? 14 : 4),
                    bottomRight: Radius.circular(envoye ? 4 : 14),
                  ),
                ),
                // Texte brut : aucun lien cliquable, aucun HTML ; un mot très long se replie dans la bulle.
                child: Text(texte, style: const TextStyle(fontSize: 16, color: Pal.ink, height: 1.3)),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 2, left: 4, right: 4),
                child: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: dessous),
              ),
              if (actions != null) actions,
            ]),
          ),
        ),
      ),
    );
  }

  Widget _zoneSaisie(int n, bool trop) => Material(
        color: Colors.white,
        elevation: 6,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('msg-saisie'),
                  controller: _saisie,
                  focusNode: _focus,
                  minLines: 1,
                  maxLines: 5,
                  keyboardType: TextInputType.multiline,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: _saisieChangee,
                  style: const TextStyle(fontSize: 16),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: _groupe ? 'Message au groupe' : 'Votre message',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton.filled(
                key: const ValueKey('msg-envoyer'),
                tooltip: 'Envoyer',
                style: IconButton.styleFrom(backgroundColor: Pal.navy, foregroundColor: Colors.white, minimumSize: const Size(48, 48)),
                onPressed: n == 0 ? null : _envoyer,
                icon: const Icon(Icons.send),
              ),
            ]),
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 4, right: 52),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: _erreurSaisie == null
                      ? const SizedBox.shrink()
                      : Text(_erreurSaisie!, key: const ValueKey('msg-erreur'), style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 14)),
                ),
                Text('$n/$longueurMaxMessage',
                    key: const ValueKey('msg-compteur'),
                    style: TextStyle(fontSize: 13, color: trop ? const Color(0xFFB91C1C) : Pal.muted, fontWeight: trop ? FontWeight.w700 : FontWeight.w400)),
              ]),
            ),
          ]),
        ),
      );
}
