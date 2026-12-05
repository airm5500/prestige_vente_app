// lib/horsligne/non_enregistrees_screen.dart
// 5.9.0 — Synchronisations des terminaux : opérations « non enregistrées, à reprendre à la main ».
//
// Une opération de la file refusée par le serveur parce que trop ancienne (409 TROP_ANCIENNE, rien d'écrit) sort de la
// file : elle n'est plus envoyée et apparaît ici (ventes, stock, pointages RH), avec le minimum pour la reprendre à la
// main : type, référence lisible (HL-0007, BL…, pointage), heure de saisie, officine, motif du serveur. Le détail d'une
// vente reste dans « Ventes hors ligne » (statut « Non enregistrée »). « Reprise à la main » la retire de la liste
// (gardée dans l'historique : vente « traitée », opération de stock « ressaisie », pointage « traité »).
//
// [BandeauSynchroOfficine] : rappel discret dans les écrans des files (lien vers cette liste ; `memeOfficine:false`
// signalé par le serveur à l'annonce de la file).
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:prestige_vente_app/horsligne/synchro_officine.dart';

/// Ouvre la liste des opérations non enregistrées.
Future<void> ouvrirNonEnregistrees(BuildContext context, {SynchroOfficine? synchro}) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => NonEnregistreesScreen(synchro: synchro)));

const Color _rouge = Color(0xFF7F1D1D);
const Color _ambre = Color(0xFF7C2D12);

/// Rappel discret : opérations non enregistrées (lien) ; file signalée par le serveur comme venant d'une autre officine.
class BandeauSynchroOfficine extends StatelessWidget {
  final SynchroOfficine? synchro;
  const BandeauSynchroOfficine({super.key, this.synchro});

  @override
  Widget build(BuildContext context) {
    final so = synchro ?? SynchroOfficine.instance;
    return ListenableBuilder(
      listenable: so,
      builder: (context, _) {
        final n = so.nonEnregistrees.length;
        if (n == 0 && !so.autreOfficineSignalee) return const SizedBox.shrink();
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          if (n > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Material(
                color: const Color(0xFFFDECEC),
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  key: const Key('lien_non_enregistrees'),
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => ouvrirNonEnregistrees(context, synchro: so),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      child: Row(children: [
                        const Icon(Icons.edit_note, color: _rouge, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text('$n opération(s) non enregistrée(s) : à reprendre à la main',
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _rouge)),
                        ),
                        const Icon(Icons.chevron_right, color: _rouge),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          if (so.autreOfficineSignalee)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text('Le serveur signale dans la file de ce terminal des opérations saisies dans une autre officine : '
                  'elles sont gardées et partiront depuis cette officine.',
                  key: Key('synchro_autre_officine_serveur'), style: TextStyle(fontSize: 12.5, color: _ambre)),
            ),
        ]);
      },
    );
  }
}

class NonEnregistreesScreen extends StatelessWidget {
  final SynchroOfficine? synchro;
  const NonEnregistreesScreen({super.key, this.synchro});

  static final _date = DateFormat('dd/MM/yyyy HH:mm');

  @override
  Widget build(BuildContext context) {
    final so = synchro ?? SynchroOfficine.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('Non enregistrées')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: so,
          builder: (context, _) {
            final list = so.nonEnregistrees;
            return ListView(padding: const EdgeInsets.all(12), children: [
              const Text(
                  'Ces opérations saisies hors ligne ont été refusées par le serveur parce qu\'elles étaient trop anciennes. '
                  'Rien n\'a été enregistré : reprenez-les à la main dans Prestige, puis « Reprise à la main ».',
                  style: TextStyle(fontSize: 13, color: _ambre)),
              const SizedBox(height: 10),
              if (list.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Text('Aucune opération à reprendre.', key: Key('aucune_non_enregistree'), textAlign: TextAlign.center),
                ),
              for (final o in list)
                Card(
                  key: Key('non_enregistree_${o.id}'),
                  margin: const EdgeInsets.only(bottom: 8),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${o.type} — ${o.reference}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                      const SizedBox(height: 2),
                      Text('Saisie le ${_date.format(o.saisieLe)}${o.officine.isEmpty ? '' : ' · ${o.officine}'}',
                          style: const TextStyle(fontSize: 12.5)),
                      if (o.resume.isNotEmpty) Text(o.resume, style: const TextStyle(fontSize: 12.5)),
                      const SizedBox(height: 4),
                      Text(o.motif, style: const TextStyle(fontSize: 12.5, color: _rouge)),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          key: Key('reprise_${o.id}'),
                          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                          onPressed: () => so.marquerReprise(o.id),
                          icon: const Icon(Icons.task_alt),
                          label: const Text('Reprise à la main'),
                        ),
                      ),
                    ]),
                  ),
                ),
            ]);
          },
        ),
      ),
    );
  }
}
