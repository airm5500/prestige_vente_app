// lib/reserve/reserve_pointage_screen.dart
// 5.8.0 — Écrans du contrôle PAR POINTAGE d'une suggestion de réserve traitée (notice du serveur du 03/12, § 4 ;
// règles et routes : reserve_pointage.dart) :
//  - POINTAGE (suggestion traitée, non contrôlée) : une carte par produit (nom, CIP, « Sorti : 4 », « Théorique
//    rayon : 9 » en petit gris pour information, champ « Réel compté » numérique grand, vide au départ et sélectionné
//    quand la carte s'ouvre, écart en couleur dès la saisie : 0 ✓ vert, +n bleu, −n rouge) ; « Suivant » du clavier :
//    produit suivant ; un CIP scanné (douchette ou appareil photo, ou tapé dans « Aller au produit ») amène sur sa
//    carte ; barre du bas toujours visible (au-dessus du clavier) : « Pointés 3 / 5 · écarts 1 » et « Valider le
//    contrôle », inactif tant qu'un produit n'est pas pointé (« Valider (2 à saisir) ») ; confirmation DANS le bouton
//    (rouge « Confirmer : valider le contrôle ? » 5 s, second appui = envoi), jamais de fenêtre ; observation
//    facultative repliée sous « Ajouter une observation » ; quitter sans valider : rien n'est enregistré ;
//  - RAPPORT (suggestion contrôlée) : « Contrôlée par … le … », bilan, observation, « Le stock n'a pas été ajusté. »,
//    puis par produit sorti, théorique (figé), réel, écart et verdict ; contrôle d'avant le 03/12 (sans pointage) :
//    contrôleur, date et observation seulement.
// 5.10.0 (demande 81) : à côté du « Réel compté », quantité vendue (« -5 », rouge) et quantité entrée (« +3 », vert)
// sur le stock de la destination depuis la lecture du théorique, si le serveur les donne et seulement si elles ne sont
// pas nulles ; relues à l'ouverture, à chaque relecture du pointage et pour le produit traité (« Suivant »).
// Aucun texte saisi, aucun stock n'est journalisé.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:prestige_vente_app/reception/mouvements_pointage.dart';
import 'package:prestige_vente_app/reserve/reserve_pointage.dart';
import 'package:prestige_vente_app/reserve/reserve_widgets.dart';
import 'package:prestige_vente_app/serveur/choix_produit.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:prestige_vente_app/widgets/responsive.dart';

/// Libellés du pointage (repris dans les tests et la documentation).
class TextesPointage {
  TextesPointage._();
  static const reel = 'Réel compté';
  static const valider = 'Valider le contrôle';
  static const confirmer = 'Confirmer : valider le contrôle ?';
  static const ajouterObservation = 'Ajouter une observation';
  static const observation = 'Observation (facultative)';
  static const stockNonAjuste = 'Le stock n\'a pas été ajusté.';
  static const allerProduit = 'Aller au produit (scan ou CIP)';
  static const quitter = 'Quitter sans valider : rien n\'est enregistré.';
  static const sansPointage = 'Contrôle enregistré avant le pointage par produit : pas de rapport détaillé.';

  static String boutonValider(int aSaisir) => aSaisir > 0 ? 'Valider ($aSaisir à saisir)' : valider;
  static String compteur(int pointes, int total, int ecarts) => 'Pointés $pointes / $total · écarts $ecarts';
  static String comptez(String destination) => 'Comptez en $destination';
  static String theorique(String destination, int? v) => 'Théorique $destination : ${v ?? '—'}';
  static String horsSuggestion(String code) => 'Ce produit n\'est pas dans cette suggestion ($code).';
}

/// Couleur d'un écart : 0 vert, + bleu, − rouge.
Color couleurEcart(int ecart) => ecart == 0 ? const Color(0xFF0B6B45) : (ecart > 0 ? const Color(0xFF1D4ED8) : const Color(0xFFB91C1C));

/// Durée de la confirmation dans le bouton.
const Duration dureeConfirmationPointage = Duration(seconds: 5);

/// 5.10.0 : lecture des quantités vendue et entrée (toutes les lignes, ou la seule [detailId]) ; null : échec.
typedef ChargeurMouvements = Future<Map<String, MouvementsLigne>?> Function({String? detailId});

/// Pointage d'une suggestion traitée. [onValider] envoie le contrôle (true : enregistré) ; le parent relit ensuite.
class PointageControleVue extends StatefulWidget {
  final PointageSuggestion pointage;
  final Future<bool> Function(Map<String, int> reels, String observation) onValider;
  final ScanCode? scanner;

  /// Envoi en cours (bouton bloqué, saisie figée).
  final bool envoi;

  /// 5.10.0 (demande 81) : quantités vendue et entrée ; null : serveur sans la route (rien n'est affiché).
  final ChargeurMouvements? chargerMouvements;
  const PointageControleVue(
      {super.key, required this.pointage, required this.onValider, this.scanner, this.envoi = false, this.chargerMouvements});

  @override
  State<PointageControleVue> createState() => PointageControleVueState();
}

class PointageControleVueState extends State<PointageControleVue> {
  final _saisies = <String, TextEditingController>{};
  final _focus = <String, FocusNode>{};
  final _cartes = <String, GlobalKey>{};
  final _observation = TextEditingController();
  final _code = TextEditingController();
  final _codeFocus = FocusNode();
  final _scroll = ScrollController();
  bool _observationOuverte = false;
  bool _confirmation = false;
  Timer? _minuteur;

  /// 5.10.0 : quantités vendue et entrée par ligne (vide : rien à afficher).
  final _mouvements = <String, MouvementsLigne>{};

  List<LignePointage> get _lignes => widget.pointage.lignes;

  @override
  void initState() {
    super.initState();
    _synchroniser();
    _chargerMouvements();
    _codeFocus.addListener(() {
      if (mounted) setState(() {});
    });
    // Carte du premier produit ouverte : son champ est sélectionné (clavier numérique).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _lignes.isNotEmpty) _focus[_lignes.first.detailId]?.requestFocus();
    });
  }

  @override
  void didUpdateWidget(PointageControleVue oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Relecture (refus, autre poste) : les saisies déjà faites sont gardées, le théorique est celui relu.
    _synchroniser();
    if (!identical(oldWidget.pointage, widget.pointage) || oldWidget.chargerMouvements == null) {
      if (widget.chargerMouvements == null) {
        _mouvements.clear();
      } else {
        _chargerMouvements();
      }
    }
  }

  /// 5.10.0 : relit les quantités vendue et entrée (toutes les lignes, ou la seule [detailId]) ; échec : inchangées.
  Future<void> _chargerMouvements([String? detailId]) async {
    final c = widget.chargerMouvements;
    if (c == null) return;
    final m = await c(detailId: detailId);
    if (!mounted || m == null || !identical(c, widget.chargerMouvements)) return;
    setState(() {
      if (detailId == null) {
        _mouvements
          ..clear()
          ..addAll(m);
      } else if (m[detailId] case final l?) {
        _mouvements[detailId] = l;
      } else {
        _mouvements.remove(detailId);
      }
    });
  }

  void _synchroniser() {
    for (final l in _lignes) {
      final id = l.detailId;
      _saisies.putIfAbsent(id, () => TextEditingController());
      _cartes.putIfAbsent(id, () => GlobalKey(debugLabel: 'pointage-$id'));
      _focus.putIfAbsent(id, () {
        final f = FocusNode(debugLabel: 'reel-$id');
        f.addListener(() {
          if (!f.hasFocus) return;
          // Carte ouverte : la saisie est sélectionnée (une frappe la remplace) et la carte amenée à l'écran.
          final c = _saisies[id]!;
          c.selection = TextSelection(baseOffset: 0, extentOffset: c.text.length);
          _montrer(id);
        });
        return f;
      });
    }
  }

  @override
  void dispose() {
    _minuteur?.cancel();
    for (final c in _saisies.values) {
      c.dispose();
    }
    for (final f in _focus.values) {
      f.dispose();
    }
    _observation.dispose();
    _code.dispose();
    _codeFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Amène la carte à l'écran seulement si elle n'y est pas entière (la liste ne bouge pas pour une carte visible).
  Future<void> _montrer(String id) async {
    final ctx = _cartes[id]?.currentContext;
    if (ctx == null) return;
    await Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 150), alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
    final c = _cartes[id]?.currentContext;
    if (c == null || !c.mounted) return;
    await Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 150), alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
  }

  /// Saisies valides (détail → réel).
  Map<String, int> get reels => {
        for (final l in _lignes)
          if (lireReel(_saisies[l.detailId]?.text ?? '').$1 case final v?) l.detailId: v,
      };

  int get _ecarts {
    var n = 0;
    final r = reels;
    for (final l in _lignes) {
      final v = r[l.detailId];
      if (v != null && v != (l.theorique ?? 0)) n++;
    }
    return n;
  }

  /// Ouvre la carte [i] : champ sélectionné, carte à l'écran. La liste ne construit que les cartes proches de l'écran
  /// (grosses suggestions) : une carte lointaine est d'abord approchée (hauteur moyenne des cartes construites).
  void _ouvrir(int i, {int essais = 4}) {
    final id = _lignes[i].detailId;
    if (_cartes[id]?.currentContext != null) {
      _focus[id]?.requestFocus();
      _montrer(id);
      return;
    }
    if (essais <= 0 || !_scroll.hasClients) return;
    final hauteurs = [
      for (final k in _cartes.values)
        if (k.currentContext?.findRenderObject() case final RenderBox b when b.hasSize) b.size.height,
    ];
    final h = hauteurs.isEmpty ? 140.0 : hauteurs.reduce((a, b) => a + b) / hauteurs.length;
    final entete = (_entete.currentContext?.findRenderObject() as RenderBox?)?.size.height ?? 200.0;
    final pos = _scroll.position;
    _scroll.jumpTo((entete + i * h).clamp(pos.minScrollExtent, pos.maxScrollExtent));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _ouvrir(i, essais: essais - 1);
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  final _entete = GlobalKey(debugLabel: 'pointage-entete');

  /// Tests : saisie du réel d'une ligne (carte construite ou non).
  @visibleForTesting
  void saisir(String detailId, String texte) => setState(() => _saisies[detailId]?.text = texte);

  /// « Suivant » : produit suivant ; après le dernier, le clavier se ferme (la barre du bas reste visible).
  void _suivant(int i) {
    if (i + 1 < _lignes.length) return _ouvrir(i + 1);
    FocusScope.of(context).unfocus();
  }

  /// Saisie validée sur une carte (« Suivant », Entrée de la douchette).
  void _valide(int i) {
    final c = _saisies[_lignes[i].detailId]!;
    final scan = c.text.trim().length >= 7 || RegExp(r'[^\d\s]').hasMatch(c.text.trim()) ? scanDansSaisie(c.text, _lignes) : null;
    if (scan != null) {
      // Douchette : le CIP scanné s'est ajouté à la saisie ; la saisie d'avant est rendue, la carte du produit s'ouvre.
      c.text = scan.$2;
      setState(() {});
      _ouvrir(scan.$1);
      return;
    }
    if (c.text.trim().length >= 7) {
      // Code d'un produit hors de la suggestion : rien n'est gardé dans ce champ.
      final t = c.text.trim();
      c.clear();
      setState(() {});
      _dire(TextesPointage.horsSuggestion(t.length > 20 ? '${t.substring(0, 20)}…' : t));
      return;
    }
    // 5.10.0 : produit traité : ses quantités vendue et entrée sont relues.
    if (lireReel(c.text).$1 != null) _chargerMouvements(_lignes[i].detailId);
    _suivant(i);
  }

  void _dire(String m) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m), duration: const Duration(seconds: 4)));
  }

  /// Code tapé ou scanné dans « Aller au produit ».
  void allerAuCode(String brut) {
    final t = brut.trim();
    if (t.isEmpty) return;
    final i = indexDuCode(t, _lignes);
    _code.clear();
    if (i == null) {
      _dire(TextesPointage.horsSuggestion(t.length > 20 ? '${t.substring(0, 20)}…' : t));
      _codeFocus.requestFocus();
      return;
    }
    _ouvrir(i);
  }

  Future<void> _scanner() async {
    final s = widget.scanner ?? scannerCodeParDefaut;
    final code = await s(context);
    if (!mounted || code == null) return;
    allerAuCode(code);
  }

  Future<void> _appui() async {
    if (widget.envoi || reels.length < _lignes.length) return;
    if (!_confirmation) {
      setState(() => _confirmation = true);
      _minuteur?.cancel();
      _minuteur = Timer(dureeConfirmationPointage, () {
        if (mounted) setState(() => _confirmation = false);
      });
      return;
    }
    _minuteur?.cancel();
    setState(() => _confirmation = false);
    FocusScope.of(context).unfocus();
    await widget.onValider(reels, _observation.text);
  }

  Widget _carte(int i) {
    final l = _lignes[i];
    final id = l.detailId;
    final c = _saisies[id]!;
    final (valeur, erreur) = lireReel(c.text);
    final ecart = valeur == null ? null : valeur - (l.theorique ?? 0);
    final pointe = valeur != null;
    return Padding(
      key: _cartes[id],
      padding: const EdgeInsets.only(bottom: 10),
      child: SoftCard(
        key: ValueKey('pointage-carte-$id'),
        band: pointe ? couleurEcart(ecart!) : const Color(0xFFC5D0DE),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(l.nom.isEmpty ? 'Produit' : l.nom, style: const TextStyle(fontWeight: FontWeight.w700, color: Pal.ink, fontSize: 15)),
          Text('CIP ${l.cip}', style: const TextStyle(fontSize: 12, color: Pal.muted)),
          const SizedBox(height: 8),
          Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Sorti : ${l.qteSortie}', key: ValueKey('pointage-sorti-$id'), style: const TextStyle(fontWeight: FontWeight.w600, color: Pal.ink)),
                const SizedBox(height: 2),
                Text(TextesPointage.theorique(widget.pointage.destination, l.theorique),
                    key: ValueKey('pointage-theorique-$id'), style: const TextStyle(fontSize: 12, color: Pal.muted)),
                const SizedBox(height: 6),
                if (ecart != null)
                  Text('Écart ${texteEcart(ecart)}',
                      key: ValueKey('pointage-ecart-$id'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: couleurEcart(ecart))),
              ]),
            ),
            // 5.10.0 : « -5 » (vendu) et « +3 » (entré) depuis la lecture du théorique ; rien sans mouvement.
            IndicateursMouvements(id: id, m: widget.chargerMouvements == null ? null : _mouvements[id], taille: 16),
            const SizedBox(width: 10),
            SizedBox(
              width: 140,
              child: TextField(
                key: ValueKey('pointage-reel-$id'),
                controller: c,
                focusNode: _focus[id],
                enabled: !widget.envoi,
                keyboardType: TextInputType.number,
                textInputAction: i == _lignes.length - 1 ? TextInputAction.done : TextInputAction.next,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: Pal.ink),
                decoration: InputDecoration(
                  labelText: TextesPointage.reel,
                  errorText: erreur,
                  errorMaxLines: 2,
                  isDense: true,
                  border: const OutlineInputBorder(),
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _valide(i),
              ),
            ),
          ]),
        ]),
      ),
    );
  }

  Widget _barre() {
    final total = _lignes.length;
    final pointes = reels.length;
    final aSaisir = total - pointes;
    final pret = aSaisir == 0 && !widget.envoi;
    final rouge = _confirmation && pret;
    return Material(
      key: const ValueKey('pointage-barre'),
      elevation: 8,
      color: Colors.white,
      child: BottomBarWidth(
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(TextesPointage.compteur(pointes, total, _ecarts),
                  key: const ValueKey('pointage-compteur'), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700, color: Pal.ink)),
              const SizedBox(height: 6),
              SizedBox(
                height: 52,
                child: ElevatedButton.icon(
                  key: const ValueKey('pointage-valider'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: rouge ? const Color(0xFFB91C1C) : Pal.navy,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: const Color(0xFFD5DBE5),
                    disabledForegroundColor: const Color(0xFF3D4B60),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: pret ? _appui : null,
                  icon: widget.envoi
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : Icon(rouge ? Icons.warning_amber_rounded : Icons.fact_check_outlined),
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(rouge ? TextesPointage.confirmer : TextesPointage.boutonValider(aSaisir),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.pointage;
    final inset = Responsive.sideInset(context);
    final enTete = Column(key: _entete, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      BandeauSens(p.sens),
      const SizedBox(height: 8),
      Text(TextesPointage.comptez(p.destination),
          key: const ValueKey('pointage-destination'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Pal.navy)),
      const Text('Comptez les boîtes sur place et saisissez le réel. Le théorique est le stock de Prestige, pour information.',
          style: TextStyle(fontSize: 12.5, color: Pal.muted)),
      const SizedBox(height: 12),
    ]);
    final pied = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!_observationOuverte)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const ValueKey('pointage-ajouter-observation'),
            style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: Pal.navy),
            onPressed: () => setState(() => _observationOuverte = true),
            icon: const Icon(Icons.add_comment_outlined),
            label: const Text(TextesPointage.ajouterObservation),
          ),
        )
      else
        TextField(
          key: const ValueKey('pointage-observation'),
          controller: _observation,
          autofocus: true,
          enabled: !widget.envoi,
          maxLength: 500,
          minLines: 1,
          maxLines: 3,
          decoration: const InputDecoration(labelText: TextesPointage.observation, border: OutlineInputBorder()),
        ),
      const SizedBox(height: 6),
      const Text(TextesPointage.quitter, style: TextStyle(fontSize: 12, color: Pal.muted)),
    ]);
    final n = _lignes.length;
    // « Aller au produit » fixe au-dessus de la liste (scan possible à tout moment) ; masqué clavier ouvert pour une
    // autre saisie (la douchette saisit alors dans « Réel compté », reconnue aussi).
    final clavier = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Column(children: [
      if (!clavier || _codeFocus.hasFocus)
        Material(
          color: Pal.page,
          child: Padding(
            padding: EdgeInsets.fromLTRB(16 + inset, 10, 16 + inset, 0),
            child: TextField(
              key: const ValueKey('pointage-code'),
              controller: _code,
              focusNode: _codeFocus,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                isDense: true,
                prefixIcon: const Icon(Icons.search),
                hintText: TextesPointage.allerProduit,
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  key: const ValueKey('pointage-scanner'),
                  tooltip: 'Scanner',
                  onPressed: widget.envoi ? null : _scanner,
                  icon: const Icon(Icons.qr_code_scanner),
                ),
              ),
              onSubmitted: allerAuCode,
            ),
          ),
        ),
      Expanded(
        // Liste paresseuse : seules les cartes proches de l'écran sont construites (suggestions de 200 produits).
        child: ListView.builder(
          key: const ValueKey('pointage-liste'),
          controller: _scroll,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
          padding: EdgeInsets.fromLTRB(16 + inset, 12, 16 + inset, 16),
          cacheExtent: 800,
          itemCount: n + 2,
          itemBuilder: (_, k) => k == 0 ? enTete : (k == n + 1 ? pied : _carte(k - 1)),
        ),
      ),
      _barre(),
    ]);
  }
}

/// Rapport d'une suggestion contrôlée (lecture seule).
class RapportControleVue extends StatelessWidget {
  final PointageSuggestion pointage;
  const RapportControleVue({super.key, required this.pointage});

  Widget _chiffre(String libelle, String valeur, {Color couleur = Pal.ink, Key? key}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(color: const Color(0xFFF2F4F8), borderRadius: BorderRadius.circular(10)),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(valeur, key: key, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: couleur)),
          Text(libelle, style: const TextStyle(fontSize: 10.5, color: Pal.muted)),
        ]),
      );

  Widget _ligne(LignePointage l, String destination) {
    final e = l.ecartRapport;
    final conforme = e == 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SoftCard(
        key: ValueKey('rapport-ligne-${l.detailId}'),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l.nom.isEmpty ? 'Produit' : l.nom, style: const TextStyle(fontWeight: FontWeight.w600, color: Pal.ink)),
                Text('CIP ${l.cip}', style: const TextStyle(fontSize: 12, color: Pal.muted)),
              ]),
            ),
            if (e != null)
              StatusBadge(l.verdict.isNotEmpty ? l.verdict : (conforme ? 'Conforme' : 'Écart'),
                  fg: conforme ? const Color(0xFF0B6B45) : const Color(0xFF9B1C1C), bg: conforme ? const Color(0xFFDCF5E7) : const Color(0xFFFDECEC)),
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            _chiffre('sorti', '${l.qteSortie}'),
            _chiffre('théorique $destination', l.theorique == null ? '—' : '${l.theorique}'),
            _chiffre('réel', l.reel == null ? '—' : '${l.reel}', key: ValueKey('rapport-reel-${l.detailId}')),
            if (e != null) _chiffre('écart', texteEcart(e), couleur: couleurEcart(e), key: ValueKey('rapport-ecart-${l.detailId}')),
          ]),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = pointage;
    final inset = Responsive.sideInset(context);
    final b = p.bilan;
    // Tout est construit (quelques dizaines de produits au plus) : le rapport se lit d'un bout à l'autre.
    return SingleChildScrollView(
      key: const ValueKey('rapport-liste'),
      padding: EdgeInsets.fromLTRB(16 + inset, 12, 16 + inset, 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        BandeauSens(p.sens),
        const SizedBox(height: 10),
        SoftCard(
          key: const ValueKey('rapport-entete'),
          band: Pal.green,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.texteControleur, key: const ValueKey('rapport-controleur'), style: const TextStyle(color: Color(0xFF0B6B45), fontWeight: FontWeight.w800)),
            if (p.pointage && b != null) ...[
              const SizedBox(height: 4),
              Text(b.texte, key: const ValueKey('rapport-bilan'), style: const TextStyle(color: Pal.ink, fontWeight: FontWeight.w700)),
            ],
            if (p.observation.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text('Observation : ${p.observation}', key: const ValueKey('rapport-observation'), style: const TextStyle(color: Pal.ink)),
            ],
            const SizedBox(height: 6),
            if (p.pointage)
              const Row(children: [
                Icon(Icons.info_outline, size: 18, color: Color(0xFF8A5300)),
                SizedBox(width: 6),
                Expanded(
                  child: Text(TextesPointage.stockNonAjuste,
                      key: ValueKey('rapport-stock-non-ajuste'), style: TextStyle(color: Color(0xFF8A5300), fontWeight: FontWeight.w700)),
                ),
              ])
            else
              const Text(TextesPointage.sansPointage, key: ValueKey('rapport-sans-pointage'), style: TextStyle(color: Pal.muted)),
          ]),
        ),
        const SizedBox(height: 12),
        if (p.pointage)
          for (final l in p.lignes) _ligne(l, p.destination),
      ]),
    );
  }
}
