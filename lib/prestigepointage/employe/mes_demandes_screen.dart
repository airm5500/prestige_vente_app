// lib/prestigepointage/employe/mes_demandes_screen.dart
// Prestige Pointage 1.5.0 — écrans « Mes demandes » (notice du serveur du 03/12, § 5 et § 6) :
//  - deux onglets : « En cours » (type, dates, demi-journée, motif, « En attente », « Retirer » avec confirmation DANS
//    le bouton : premier appui « Confirmer le retrait ? », second appui = retrait ; aucune fenêtre) et « Traitées »
//    (type, dates, Validée en vert / Refusée en rouge, décidée par, le) ;
//  - « Nouvelle demande » : type (Congé, Permission, Repos, Maladie, Autre), du, au, demi-journée seulement pour un seul
//    jour, motif (250 caractères au plus), « Envoyer » ; aucun choix de personne ; après l'envoi, retour à « En cours »
//    relu ;
//  - refus du serveur affichés tels quels ; route absente : « Disponible avec une version plus récente du serveur. ».
// 1.5.1 (retour d'un employé : « je ne vois pas où créer une demande, aucun bouton ») : « Nouvelle demande » est
//  TOUJOURS visible en bas de l'écran :
//  - route absente (404 / 405) : bouton désactivé, avec juste au-dessus « Les demandes RH ne sont pas encore activées
//    sur le serveur de l'officine (mise à jour du serveur nécessaire). » ;
//  - autre erreur de lecture (coupure, refus, réponse illisible) : bouton utilisable (types par défaut Congé,
//    Permission, Repos, Maladie, Autre) ; l'envoi affiche la réponse du serveur ;
//  - pendant la toute première lecture : bouton visible, désactivé.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:prestige_vente_app/prestigepointage/employe/mes_demandes.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';

const _vert = Color(0xFF166534);
const _rouge = Color(0xFFB91C1C);
const _orange = Color(0xFF7C2D12);

/// Durée de la confirmation dans le bouton « Retirer ».
const Duration dureeConfirmationRetrait = Duration(seconds: 5);

/// « 2026-10-21 11:02 » → « 21/10/2026 à 11:02 ».
String dateHeureFr(String s) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2})').firstMatch(s);
  if (m != null) return '${m[3]}/${m[2]}/${m[1]} à ${m[4]}:${m[5]}';
  return dateFr(s);
}

class MesDemandesEcran extends StatefulWidget {
  final MesDemandesApi api;
  const MesDemandesEcran({super.key, required this.api});

  @override
  State<MesDemandesEcran> createState() => _MesDemandesEcranState();
}

class _MesDemandesEcranState extends State<MesDemandesEcran> with SingleTickerProviderStateMixin {
  late final TabController _onglets = TabController(length: 2, vsync: this);
  IssueDemandes? _issue;
  bool _chargement = true;
  String? _retraitEnConfirmation;
  String? _retraitEnCours;
  Timer? _minuteur;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  @override
  void dispose() {
    _minuteur?.cancel();
    _onglets.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    setState(() => _chargement = true);
    final i = await widget.api.lire();
    if (!mounted) return;
    setState(() {
      // Lecture en échec : les dernières demandes lues restent à l'écran, avec le message.
      if (i.ok || _issue == null || !_issue!.ok) {
        _issue = i;
      } else {
        _dire(i.message);
      }
      _chargement = false;
    });
  }

  void _dire(String m, {bool ok = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m), backgroundColor: ok ? _vert : _rouge, duration: const Duration(seconds: 6)));
  }

  Future<void> _retirer(DemandeRh d) async {
    if (_retraitEnCours != null) return;
    if (_retraitEnConfirmation != d.id) {
      _minuteur?.cancel();
      setState(() => _retraitEnConfirmation = d.id);
      _minuteur = Timer(dureeConfirmationRetrait, () {
        if (mounted) setState(() => _retraitEnConfirmation = null);
      });
      return;
    }
    _minuteur?.cancel();
    setState(() {
      _retraitEnConfirmation = null;
      _retraitEnCours = d.id;
    });
    final r = await widget.api.retirer(d.id);
    if (!mounted) return;
    setState(() => _retraitEnCours = null);
    _dire(r.message, ok: r.ok);
    await _charger();
  }

  Future<void> _nouvelle() async {
    final types = _issue?.types.isNotEmpty ?? false ? _issue!.types : libellesTypesDemande.keys.toList();
    final envoyee = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => NouvelleDemandeEcran(api: widget.api, types: types)));
    if (!mounted || envoyee == null) return;
    _onglets.animateTo(0);
    _dire(envoyee, ok: true);
    await _charger();
  }

  Widget _carte(DemandeRh d, {required bool enCours}) {
    final couleur = enCours ? _orange : (d.validee ? _vert : (d.refusee ? _rouge : Pal.muted));
    final fond = enCours ? const Color(0xFFFFF4E0) : (d.validee ? const Color(0xFFE7F6EC) : (d.refusee ? const Color(0xFFFDECEC) : const Color(0xFFF2F4F8)));
    final confirmer = _retraitEnConfirmation == d.id;
    return Container(
      key: Key('pd_demande_${d.id}'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: Pal.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(libelleType(d.type), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Pal.ink))),
          Container(
            key: Key('pd_resultat_${d.id}'),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: fond, borderRadius: BorderRadius.circular(999)),
            child: Text(enCours ? 'En attente' : d.texteResultat, style: TextStyle(color: couleur, fontWeight: FontWeight.w700, fontSize: 13)),
          ),
        ]),
        const SizedBox(height: 4),
        Text(
          [d.texteDates, if (d.demiJournee.isNotEmpty) libelleDemiJournee(d.demiJournee).toLowerCase()].join(' · '),
          style: const TextStyle(color: Pal.ink, fontSize: 14),
        ),
        if (d.motif.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text('Motif : ${d.motif}', style: const TextStyle(color: Pal.muted, fontSize: 13)),
        ],
        if (!enCours && (d.decidePar.isNotEmpty || d.decideLe.isNotEmpty)) ...[
          const SizedBox(height: 4),
          Text(
            [
              if (d.decidePar.isNotEmpty) '${d.refusee ? 'Refusée' : 'Décidée'} par ${d.decidePar}',
              if (d.decideLe.isNotEmpty) 'le ${dateHeureFr(d.decideLe)}',
            ].join(' '),
            key: Key('pd_decision_${d.id}'),
            style: TextStyle(color: couleur, fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ],
        if (enCours) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              height: 48,
              child: confirmer
                  ? ElevatedButton.icon(
                      key: Key('pd_retirer_${d.id}'),
                      style: ElevatedButton.styleFrom(backgroundColor: _rouge, foregroundColor: Colors.white),
                      onPressed: () => _retirer(d),
                      icon: const Icon(Icons.warning_amber_rounded),
                      label: const Text('Confirmer le retrait ?'),
                    )
                  : OutlinedButton.icon(
                      key: Key('pd_retirer_${d.id}'),
                      style: OutlinedButton.styleFrom(foregroundColor: _rouge, side: const BorderSide(color: _rouge)),
                      onPressed: _retraitEnCours != null ? null : () => _retirer(d),
                      icon: _retraitEnCours == d.id
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.undo),
                      label: const Text('Retirer'),
                    ),
            ),
          ),
        ],
      ]),
    );
  }

  Widget _liste(List<DemandeRh> l, {required bool enCours}) {
    if (l.isEmpty) {
      return ListView(children: [
        Padding(
          padding: const EdgeInsets.all(32),
          child: Text(enCours ? 'Aucune demande en cours.' : 'Aucune demande traitée sur l\'année écoulée.',
              key: Key(enCours ? 'pd_vide_encours' : 'pd_vide_traitees'), textAlign: TextAlign.center, style: const TextStyle(color: Pal.muted)),
        ),
      ]);
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [for (final d in l) _carte(d, enCours: enCours)],
    );
  }

  @override
  Widget build(BuildContext context) {
    final i = _issue;
    Widget corps;
    if (i == null) {
      corps = const Center(child: CircularProgressIndicator());
    } else if (!i.ok) {
      final absente = i.type == IssueDemandesType.routeAbsente;
      corps = ListView(children: [
        Padding(
          padding: const EdgeInsets.all(24),
          child: Column(children: [
            Icon(absente ? Icons.update : Icons.error_outline, size: 40, color: Pal.muted),
            const SizedBox(height: 12),
            // Route absente : l'explication est juste au-dessus du bouton « Nouvelle demande » (pas deux fois).
            Text(absente ? 'Aucune demande à afficher.' : i.message,
                key: const Key('pd_message'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, color: Pal.ink)),
            if (!absente) ...[
              const SizedBox(height: 12),
              OutlinedButton(key: const Key('pd_reessayer'), onPressed: _chargement ? null : _charger, child: const Text('Réessayer')),
            ],
          ]),
        ),
      ]);
    } else {
      corps = TabBarView(controller: _onglets, children: [
        RefreshIndicator(onRefresh: _charger, child: _liste(i.enCours, enCours: true)),
        RefreshIndicator(onRefresh: _charger, child: _liste(i.traitees, enCours: false)),
      ]);
    }
    // 1.5.1 : bouton toujours visible ; désactivé seulement pendant la première lecture et si la route est absente.
    final routeAbsente = i?.type == IssueDemandesType.routeAbsente;
    final peutDemander = i != null && !routeAbsente;
    return Scaffold(
      key: const Key('pd_ecran'),
      backgroundColor: Pal.page,
      appBar: AppBar(
        title: const Text('Mes demandes'),
        backgroundColor: Pal.navy,
        foregroundColor: Colors.white,
        actions: [
          IconButton(key: const Key('pd_actualiser'), tooltip: 'Actualiser', onPressed: _chargement ? null : _charger, icon: const Icon(Icons.refresh))
        ],
        bottom: TabBar(
          controller: _onglets,
          labelColor: Colors.white,
          unselectedLabelColor: const Color(0xFFC9D6E8),
          indicatorColor: Colors.white,
          tabs: [
            Tab(key: const Key('pd_onglet_encours'), text: i?.ok ?? false ? 'En cours (${i!.enCours.length})' : 'En cours'),
            const Tab(key: Key('pd_onglet_traitees'), text: 'Traitées'),
          ],
        ),
      ),
      body: Column(children: [
        if (_chargement && i != null) const LinearProgressIndicator(minHeight: 2),
        Expanded(child: corps),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (routeAbsente) ...[
              Container(
                key: const Key('pd_route_absente'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: const Color(0xFFFFF4E0), borderRadius: BorderRadius.circular(12)),
                child: const Row(children: [
                  Icon(Icons.info_outline, color: _orange),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(IssueDemandes.routeAbsente, style: TextStyle(color: _orange, fontWeight: FontWeight.w600)),
                  ),
                ]),
              ),
              const SizedBox(height: 8),
            ],
            SizedBox(
              height: 52,
              child: ElevatedButton.icon(
                key: const Key('pd_nouvelle'),
                style: navyButton,
                onPressed: peutDemander ? _nouvelle : null,
                icon: const Icon(Icons.add),
                label: const Text('Nouvelle demande'),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Nouvelle demande (aucun choix de personne).
class NouvelleDemandeEcran extends StatefulWidget {
  final MesDemandesApi api;
  final List<String> types;

  /// Aujourd'hui (tests) ; null : horloge du téléphone.
  final DateTime Function()? maintenant;
  const NouvelleDemandeEcran({super.key, required this.api, required this.types, this.maintenant});

  @override
  State<NouvelleDemandeEcran> createState() => _NouvelleDemandeEcranState();
}

class _NouvelleDemandeEcranState extends State<NouvelleDemandeEcran> {
  String? _type;
  late DateTime _du;
  late DateTime _au;
  String? _demi;
  final _motif = TextEditingController();
  bool _envoi = false;
  String? _message;

  /// Clé X-Client-Ref de CETTE demande : gardée pour un nouvel essai après une coupure, changée si la saisie change.
  String? _cle;

  @override
  void initState() {
    super.initState();
    final m = (widget.maintenant ?? DateTime.now)();
    _du = DateTime(m.year, m.month, m.day);
    _au = _du;
    _motif.addListener(_saisieChangee);
  }

  @override
  void dispose() {
    _motif.dispose();
    super.dispose();
  }

  String _dernierMotif = '';
  void _saisieChangee() {
    if (_motif.text == _dernierMotif) return;
    _dernierMotif = _motif.text;
    _cle = null;
  }

  void _changer(VoidCallback f) => setState(() {
        f();
        _cle = null;
        _message = null;
        if (_au.isBefore(_du)) _au = _du;
        if (dateIso(_du) != dateIso(_au)) _demi = null;
      });

  NouvelleDemande get _demande =>
      NouvelleDemande(type: _type ?? '', debut: _du, fin: _au, demiJournee: dateIso(_du) == dateIso(_au) ? _demi : null, motif: _motif.text);

  Future<void> _envoyer() async {
    if (_envoi) return;
    final d = _demande;
    final err = d.erreur;
    if (err != null) {
      setState(() => _message = err);
      return;
    }
    _cle ??= MesDemandesApi.nouvelleCle();
    setState(() {
      _envoi = true;
      _message = null;
    });
    final r = await widget.api.demander(d, _cle!);
    if (!mounted) return;
    setState(() => _envoi = false);
    if (r.ok) {
      Navigator.of(context).pop(r.message);
      return;
    }
    // Refus du serveur : nouvelle clé au prochain envoi (le serveur ne garde pas une clé refusée) ; coupure : la même.
    if (!r.horsReseau) _cle = null;
    setState(() => _message = r.message);
  }

  Future<void> _date(bool debut) async {
    final m = (widget.maintenant ?? DateTime.now)();
    final d = await choisirDateFr(context,
        initiale: debut ? _du : _au,
        premiere: debut ? DateTime(m.year - 1, m.month, m.day) : _du,
        derniere: DateTime(m.year + 1, m.month, m.day),
        titre: debut ? 'Du' : 'Au');
    if (d == null || !mounted) return;
    _changer(() => debut ? _du = d : _au = d);
  }

  Widget _champDate(String libelle, DateTime d, bool debut) => Expanded(
        child: InkWell(
          key: Key(debut ? 'pd_du' : 'pd_au'),
          onTap: _envoi ? null : () => _date(debut),
          borderRadius: BorderRadius.circular(12),
          child: InputDecorator(
            decoration: InputDecoration(labelText: libelle, border: const OutlineInputBorder(), suffixIcon: const Icon(Icons.calendar_month)),
            child: Text(DateFormat('EEE d MMM y', 'fr_FR').format(d), style: const TextStyle(fontSize: 15, color: Pal.ink)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final unJour = dateIso(_du) == dateIso(_au);
    return Scaffold(
      key: const Key('pd_nouvelle_ecran'),
      backgroundColor: Pal.page,
      appBar: AppBar(title: const Text('Nouvelle demande'), backgroundColor: Pal.navy, foregroundColor: Colors.white),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('TYPE', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Pal.muted)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final t in widget.types)
                ChoiceChip(
                  key: Key('pd_type_$t'),
                  label: Text(libelleType(t)),
                  selected: _type == t,
                  showCheckmark: false,
                  labelStyle: TextStyle(fontWeight: FontWeight.w600, color: _type == t ? Colors.white : Pal.navy),
                  selectedColor: Pal.navy,
                  backgroundColor: Colors.white,
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  onSelected: _envoi ? null : (_) => _changer(() => _type = t),
                ),
            ]),
            const SizedBox(height: 16),
            Row(children: [
              _champDate('Du', _du, true),
              const SizedBox(width: 10),
              _champDate('Au', _au, false),
            ]),
            if (unJour) ...[
              const SizedBox(height: 16),
              const Text('DEMI-JOURNÉE (FACULTATIF)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Pal.muted)),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final (k, v) in [(null, 'Journée entière'), ('MATIN', 'Matin'), ('APRES_MIDI', 'Après-midi')])
                  ChoiceChip(
                    key: Key('pd_demi_${k ?? 'aucune'}'),
                    label: Text(v),
                    selected: _demi == k,
                    showCheckmark: false,
                    labelStyle: TextStyle(fontWeight: FontWeight.w600, color: _demi == k ? Colors.white : Pal.navy),
                    selectedColor: Pal.navy,
                    backgroundColor: Colors.white,
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    onSelected: _envoi ? null : (_) => _changer(() => _demi = k),
                  ),
              ]),
            ],
            const SizedBox(height: 16),
            TextField(
              key: const Key('pd_motif'),
              controller: _motif,
              enabled: !_envoi,
              maxLength: motifMax,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'Motif (facultatif)', border: OutlineInputBorder()),
            ),
            if (_message != null) ...[
              const SizedBox(height: 8),
              Container(
                key: const Key('pd_message_envoi'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: const Color(0xFFFDECEC), borderRadius: BorderRadius.circular(12)),
                child: Text(_message!, style: const TextStyle(color: _rouge, fontWeight: FontWeight.w600)),
              ),
            ],
            const SizedBox(height: 12),
            SizedBox(
              height: 52,
              child: ElevatedButton.icon(
                key: const Key('pd_envoyer'),
                style: navyButton,
                onPressed: _envoi || _type == null ? null : _envoyer,
                icon: _envoi
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.send),
                label: Text(_type == null ? 'Choisissez le type' : 'Envoyer'),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Calendrier en français (l'application n'embarque pas les traductions de Material) ; null : annulé.
Future<DateTime?> choisirDateFr(BuildContext context,
        {required DateTime initiale, required DateTime premiere, required DateTime derniere, String titre = ''}) =>
    showDialog<DateTime>(
      context: context,
      builder: (_) => _CalendrierFr(initiale: initiale, premiere: premiere, derniere: derniere, titre: titre),
    );

class _CalendrierFr extends StatefulWidget {
  final DateTime initiale;
  final DateTime premiere;
  final DateTime derniere;
  final String titre;
  const _CalendrierFr({required this.initiale, required this.premiere, required this.derniere, required this.titre});

  @override
  State<_CalendrierFr> createState() => _CalendrierFrState();
}

class _CalendrierFrState extends State<_CalendrierFr> {
  late DateTime _mois = DateTime(widget.initiale.year, widget.initiale.month);

  bool _permis(DateTime d) => !d.isBefore(DateTime(widget.premiere.year, widget.premiere.month, widget.premiere.day)) && !d.isAfter(widget.derniere);

  @override
  Widget build(BuildContext context) {
    final premierJour = DateTime(_mois.year, _mois.month);
    final decalage = premierJour.weekday - 1; // lundi = 0
    final jours = DateTime(_mois.year, _mois.month + 1, 0).day;
    final precedent = DateTime(_mois.year, _mois.month - 1);
    final suivant = DateTime(_mois.year, _mois.month + 1);
    final choisi = dateIso(widget.initiale);
    return AlertDialog(
      key: const Key('pd_calendrier'),
      titlePadding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
      contentPadding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      title: Row(children: [
        IconButton(
          key: const Key('pd_cal_precedent'),
          tooltip: 'Mois précédent',
          onPressed: DateTime(_mois.year, _mois.month, 0).isBefore(widget.premiere) ? null : () => setState(() => _mois = precedent),
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(
          child: Text(
            '${widget.titre.isEmpty ? '' : '${widget.titre} · '}${DateFormat('MMMM y', 'fr_FR').format(_mois)}',
            key: const Key('pd_cal_mois'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
        IconButton(
          key: const Key('pd_cal_suivant'),
          tooltip: 'Mois suivant',
          onPressed: suivant.isAfter(widget.derniere) ? null : () => setState(() => _mois = suivant),
          icon: const Icon(Icons.chevron_right),
        ),
      ]),
      content: SizedBox(
        width: 300,
        child: GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (final j in const ['L', 'M', 'M', 'J', 'V', 'S', 'D'])
              Center(child: Text(j, style: const TextStyle(fontWeight: FontWeight.w700, color: Pal.muted))),
            for (var i = 0; i < decalage; i++) const SizedBox.shrink(),
            for (var d = 1; d <= jours; d++)
              Builder(builder: (_) {
                final date = DateTime(_mois.year, _mois.month, d);
                final actif = _permis(date);
                final sel = dateIso(date) == choisi;
                return InkWell(
                  key: Key('pd_jour_${dateIso(date)}'),
                  customBorder: const CircleBorder(),
                  onTap: actif ? () => Navigator.of(context).pop(date) : null,
                  child: Container(
                    alignment: Alignment.center,
                    decoration: sel ? const BoxDecoration(color: Pal.navy, shape: BoxShape.circle) : null,
                    child: Text('$d', style: TextStyle(color: sel ? Colors.white : (actif ? Pal.ink : const Color(0xFFB0B8C4)), fontWeight: FontWeight.w600)),
                  ),
                );
              }),
          ],
        ),
      ),
      actions: [TextButton(key: const Key('pd_cal_annuler'), onPressed: () => Navigator.of(context).pop(), child: const Text('Annuler'))],
    );
  }
}
