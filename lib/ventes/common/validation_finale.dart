// lib/ventes/common/validation_finale.dart
// 5.7.0 — VUE DE VALIDATION FINALE de l'encaissement (retour du pharmacien du 30/11 : « au clic sur PAIEMENT REÇU —
// VALIDER, la vente est validée directement, alors qu'avant on avait une vue de validation finale qui affichait le QR
// (ou pas, s'il n'est pas configuré) et on pouvait encore revenir »).
//
// Parcours rétabli, comme l'ancienne vente (lib/screens/pre_vente/tabs/vente_tab.dart, « Confirmation de Paiement » :
// mode, montant net, QR « Scanner pour payer » ou « Veuillez confirmer l'encaissement », RETOUR / VALIDER) et comme les
// premiers écrans de la nouvelle vente (963fcb6, showPaymentConfirmDialog), remplacés le 10/10 par l'encaissement sur
// une page (804693a) qui validait directement :
//   Encaisser → choix du mode (espèces : montant reçu) → bouton de la page → CETTE VUE → « Valider la vente ».
// Rien n'est envoyé au serveur avant « Valider la vente » ; « Retour » ramène à la page d'encaissement, intacte.
// Espèces comprises (l'ancienne vente montrait aussi cette confirmation après la saisie du montant reçu) ; QR du mode
// en grand s'il est configuré ; paiement en deux modes : chaque mode, sa part, le QR des modes qui en ont un.
import 'package:flutter/material.dart';
import 'package:prestige_vente_app/api/models/payment_method_qr.dart';
import 'package:prestige_vente_app/api/models/sale.dart';
import 'package:prestige_vente_app/paiements/mode_paiement_logo.dart';
import 'package:prestige_vente_app/utils/constants.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';

/// Une part de l'encaissement : mode, montant, et pour les espèces montant reçu / monnaie.
typedef LigneValidation = ({PaymentMethod method, int montant, int? recu, int? rendu});

/// Mode espèces (id 1, comme partout dans l'encaissement).
bool _especes(PaymentMethod m) => m.id == '1';

String _f(int v) => '${Constants.formatNumber(v)} F';

/// Vue de validation finale ; true = « Valider la vente », false = « Retour » (rien n'est envoyé).
/// [qrChargement] : lecture des QR en cours (l'image s'affiche dès qu'elle arrive).
Future<bool> showValidationFinale(
  BuildContext context, {
  required List<LigneValidation> lignes,
  required int total,
  required PaymentMethodQr? Function(String methodId) qrFor,
  Future<void>? qrChargement,
  String totalLabel = 'Total à payer',
  String? note,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => PopScope(
      canPop: true,
      child: ValidationFinale(lignes: lignes, total: total, qrFor: qrFor, qrChargement: qrChargement, totalLabel: totalLabel, note: note),
    ),
  );
  return ok ?? false;
}

class ValidationFinale extends StatelessWidget {
  final List<LigneValidation> lignes;
  final int total;
  final PaymentMethodQr? Function(String methodId) qrFor;
  final Future<void>? qrChargement;
  final String totalLabel;
  final String? note;
  const ValidationFinale({
    super.key,
    required this.lignes,
    required this.total,
    required this.qrFor,
    this.qrChargement,
    this.totalLabel = 'Total à payer',
    this.note,
  });

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final largeur = mq.size.width;
    return Dialog(
      key: const ValueKey('validation-finale'),
      insetPadding: EdgeInsets.symmetric(horizontal: largeur < 420 ? 10 : 24, vertical: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: FutureBuilder<void>(
          future: qrChargement,
          builder: (context, _) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              decoration: const BoxDecoration(color: Pal.navy, borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Validation finale', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text('$totalLabel : ${_f(total)}',
                    key: const ValueKey('validation-finale-total'),
                    style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
              ]),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (note != null) ...[
                    Text(note!, style: const TextStyle(color: Color(0xFF7C2D12), fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                  ],
                  for (final l in lignes) _ligne(context, l, largeur),
                ]),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Row(children: [
                Expanded(
                  child: SizedBox(
                    height: 52,
                    child: OutlinedButton(
                      key: const ValueKey('validation-finale-retour'),
                      style: outlineButton,
                      onPressed: () => Navigator.of(context).pop(false),
                      child: const FittedBox(fit: BoxFit.scaleDown, child: Text('RETOUR')),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: SizedBox(
                    height: 52,
                    child: ElevatedButton.icon(
                      key: const ValueKey('validation-finale-valider'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Pal.green,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      onPressed: () => Navigator.of(context).pop(true),
                      icon: const Icon(Icons.check_circle, size: 22),
                      label: const FittedBox(fit: BoxFit.scaleDown, child: Text('VALIDER LA VENTE')),
                    ),
                  ),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _ligne(BuildContext context, LigneValidation l, double largeur) {
    final m = l.method;
    final especes = _especes(m);
    final qr = especes ? null : qrFor(m.id)?.qrCode;
    // QR en grand : 260 au plus, moins sur un petit écran ; deux QR (deux modes) : plus petits.
    final nbQr = lignes.where((x) => !_especes(x.method) && qrFor(x.method.id)?.qrCode != null).length;
    final cote = ((largeur - 80).clamp(140.0, 260.0)) * (nbQr > 1 ? 0.75 : 1.0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          ModePaiementLogo(modeId: m.id, libelle: m.name, size: 30),
          const SizedBox(width: 10),
          Expanded(child: Text(m.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Pal.ink))),
          Text(_f(l.montant), key: ValueKey('validation-finale-montant-${m.id}'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Pal.ink)),
        ]),
        const SizedBox(height: 6),
        if (especes)
          Text(
            l.recu == null ? 'Encaissez ${_f(l.montant)} en espèces.' : 'Reçu ${_f(l.recu!)} · Monnaie à rendre ${_f(l.rendu ?? 0)}',
            key: ValueKey('validation-finale-especes-${m.id}'),
            style: const TextStyle(fontSize: 15, color: Pal.ink),
          )
        else if (qr != null) ...[
          const Text('Faites scanner ce QR au client', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w600, color: Pal.ink)),
          const SizedBox(height: 8),
          Center(
            child: Container(
              key: ValueKey('validation-finale-qr-${m.id}'),
              width: cote,
              height: cote,
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(color: Colors.white, border: Border.all(color: Pal.line), borderRadius: BorderRadius.circular(10)),
              child: Image.memory(qr, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Center(child: Text('QR illisible'))),
            ),
          ),
        ] else
          Text(
            'Aucun QR configuré pour ce mode : encaissez ${_f(l.montant)} par ${m.name}, puis validez.',
            key: ValueKey('validation-finale-sans-qr-${m.id}'),
            style: const TextStyle(color: Pal.muted, fontWeight: FontWeight.w600),
          ),
      ]),
    );
  }
}
