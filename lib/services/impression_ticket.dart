// lib/services/impression_ticket.dart
// 4.14.0 — Impression du ticket dessiné par le serveur (lib/services/ticket_serveur.dart), avant le gabarit local.
// Appelé par ReceiptService pour les tickets de vente et de prévente (comptant, assurance, carnet), après la clôture
// ou sur « Réimprimer ». Renvoie false quand le ticket doit être composé par le gabarit local (route absente, vente
// hors ligne sans identifiant serveur, refus du serveur, réseau coupé avec une route jamais vue) : rien ne change
// alors par rapport à la 4.13.1, hormis la mise en page corrigée.
//
// Échec d'impression locale (papier, capot, Bluetooth) : le motif est affiché, la vente reste telle quelle (jamais
// annulée ni recréée), « Réimprimer » rappelle la route. Réseau coupé alors que le serveur dessine les tickets :
// « Ticket non imprimé : réseau indisponible » et « Réimprimer ».
//
// 4.15.1 (réponse du serveur à la demande 63) :
//  - le PNG du serveur est en niveaux de gris : converti en 1 bit (lib/services/ticket_1bit.dart, seuil) et envoyé
//    en raster `GS v 0` à l'imprimante intégrée Sunmi (et par PrestigePOS aux imprimantes externes) ;
//  - 400 (type de ticket inconnu du serveur) : gabarit local, comme en 4.15.0 (rien n'est montré : défaut de
//    l'application, le ticket local reste juste) ;
//  - 200 `success:false` (vente inconnue ou non terminée pour le serveur) : décision SÛRE, le message du serveur est
//    affiché tel quel, avec « Réimprimer » (nouvel essai : la vente peut être en cours d'écriture), « Ticket de
//    l'application » (gabarit local, choisi par le vendeur qui voit le motif) et « Fermer » (aucun ticket). Jamais de
//    ticket local imprimé en silence pour une vente que le serveur dit inconnue ou non terminée. Aperçu (mode test)
//    et borne (aucune question) : gabarit local, comme avant.
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/services/contraste_impression.dart';
import 'package:prestige_vente_app/services/imprimante_sunmi.dart';
import 'package:prestige_vente_app/services/largeur_ticket.dart';
import 'package:prestige_vente_app/services/ticket_1bit.dart';
import 'package:prestige_vente_app/services/ticket_serveur.dart';
import 'package:provider/provider.dart';
import 'package:sunmi_printer_plus/enums.dart';
import 'package:sunmi_printer_plus/sunmi_printer_plus.dart';

/// Imprime des images de ticket ; renvoie null si imprimé, sinon le motif de l'échec (affiché tel quel).
typedef ImprimeurImages = Future<String?> Function(List<TicketImage> tickets);

class ImpressionTicket {
  ImpressionTicket._();

  /// Client HTTP de la session (null : pas de serveur → gabarit local). Remplaçable dans les tests.
  static Dio? Function(BuildContext context) dioDe = _dioDe;

  /// Imprimante des images (Sunmi intégrée par défaut). Remplaçable dans les tests et par PrestigePOS.
  static ImprimeurImages imprimeur = imprimerSunmi;

  /// Diagnostic (tests) : nombre d'images envoyées à l'imprimante.
  static int imagesImprimees = 0;

  static bool _copiesParServeur = false;

  /// Une série de copies commence (imprimerCopiesAvecPause).
  static void debutCopies() => _copiesParServeur = false;

  /// Diagnostic (tests) : la dernière copie imprimée venait du serveur (route image).
  ///
  /// 5.4.0 — N'ARRÊTE PLUS les copies. Jusqu'à la 5.3.0, cet indicateur interrompait la série après la 1ʳᵉ copie
  /// (« le serveur décide du nombre d'exemplaires », 4.14.0) : faux, la route image est la RÉIMPRESSION du poste et
  /// rend UN exemplaire de la vente (GenerateTicketServiceImpl.lunchPrinterForTicketVo(id) : « la reimpression sort
  /// le ticket de cette vente en un exemplaire ») ; le nombre de tickets choisi sur l'appareil (2 en assurance) n'était
  /// donc plus respecté dès que le serveur dessinait le ticket (serveur 76aa5fc1 déployé en officine le 19/11) : plus
  /// de question « Ticket suivant (2/2) », plus de 2ᵉ ticket. Chaque copie redemande les images au serveur.
  static bool get copiesParServeur => _copiesParServeur;

  static Dio? _dioDe(BuildContext context) {
    try {
      return Provider.of<ApiService>(context, listen: false).dio;
    } catch (_) {
      return null;
    }
  }

  @visibleForTesting
  static void reinitialiser() {
    dioDe = _dioDe;
    imprimeur = imprimerSunmi;
    imagesImprimees = 0;
    _copiesParServeur = false;
    delaiPreparation = const Duration(milliseconds: 300);
  }

  /// 5.10.0 : le serveur de la session dessine le ticket de prévente assurance / carnet AVEC le total de la vente
  /// (capacité `ticketPreventeTotal`) ; sinon ce ticket est composé par le gabarit local (qui porte le total).
  static bool preventeTiersPayantParServeur(BuildContext context) {
    final dio = dioDe(context);
    return dio != null && TicketServeur.preventeAvecTotal(dio.options.baseUrl);
  }

  /// Essaie le ticket du serveur. true : traité (imprimé, affiché ou échec expliqué avec « Réimprimer ») ;
  /// false : à composer avec le gabarit local.
  static Future<bool> parServeur(
    BuildContext context, {
    required TypeTicketServeur type,
    required String venteId,
    required int largeur,
    required bool apercu,
  }) async {
    if (venteId.trim().isEmpty) return false;
    final dio = dioDe(context);
    if (dio == null) return false;
    final avant = TicketServeur.etat(dio.options.baseUrl);
    if (avant == EtatRouteTicket.absente) return false;
    while (true) {
      // 5.1.0 : « Préparation du ticket… » pendant que le serveur dessine le ticket (jusqu'à 20 s sur un serveur
      // chargé) : avant, rien ne s'affichait entre la fin de la vente et l'impression.
      final r = await avecPreparation(context, () => TicketServeur.lire(dio, type: type, id: venteId, largeur: largeur));
      if (!context.mounted) return true;
      switch (r) {
        case RouteTicketAbsente():
          return false;
        case TicketRefuseVente(:final message):
          if (apercu) return false;
          switch (await _refusVente(context, message)) {
            case _ChoixRefus.reimprimer:
              break;
            case _ChoixRefus.ticketLocal:
              return false;
            case _ChoixRefus.fermer:
              return true;
          }
        case TicketRefuse():
          return false;
        case TicketReseauIndisponible():
          // Route jamais vue : ticket local (comme avant). Route déjà vue : pas de ticket recomposé.
          if (TicketServeur.etat(dio.options.baseUrl) != EtatRouteTicket.presente) return false;
          if (!await _reimprimer(context, TicketServeur.messageReseau)) return true;
        case TicketsServeur(:final tickets):
          _copiesParServeur = true;
          if (apercu) {
            await _apercu(context, tickets);
            return true;
          }
          final echec = await imprimeur(tickets);
          if (echec == null) {
            imagesImprimees += tickets.length;
            return true;
          }
          if (!context.mounted) return true;
          if (!await _reimprimer(context, 'Ticket non imprimé : $echec')) return true;
      }
      if (!context.mounted) return true;
    }
  }

  /// Délai avant d'afficher « Préparation du ticket… » (aucun clignotement quand le serveur répond tout de suite).
  static Duration delaiPreparation = const Duration(milliseconds: 300);

  /// Texte de l'indicateur (5.1.0).
  static const String textePreparation = 'Préparation du ticket…';

  /// Exécute [lecture] en affichant, au-dessus de l'écran et sans bloquer la navigation, « Préparation du ticket… »
  /// si elle dure plus de [delaiPreparation]. L'indicateur est toujours retiré (réponse, erreur ou écran fermé).
  static Future<T> avecPreparation<T>(BuildContext context, Future<T> Function() lecture) async {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    OverlayEntry? entree;
    final minuteur = overlay == null
        ? null
        : Timer(delaiPreparation, () {
            entree = OverlayEntry(builder: (_) => const _PreparationTicket());
            overlay.insert(entree!);
          });
    try {
      return await lecture();
    } finally {
      minuteur?.cancel();
      entree?.remove();
    }
  }

  /// Motif + « Réimprimer » ; true si l'utilisateur veut réimprimer. La vente n'est jamais touchée.
  static Future<bool> _reimprimer(BuildContext context, String message) async {
    final r = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        key: const ValueKey('ticket-non-imprime'),
        title: const Text('Ticket non imprimé'),
        content: Text('$message\n\nLa vente est enregistrée, elle n\'a pas changé.'),
        actions: [
          TextButton(
            key: const ValueKey('ticket-non-imprime-fermer'),
            style: TextButton.styleFrom(minimumSize: const Size(64, 48)),
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Fermer'),
          ),
          ElevatedButton.icon(
            key: const ValueKey('ticket-reimprimer'),
            style: ElevatedButton.styleFrom(minimumSize: const Size(96, 48)),
            onPressed: () => Navigator.of(ctx).pop(true),
            icon: const Icon(Icons.print, size: 18),
            label: const Text('Réimprimer'),
          ),
        ],
      ),
    );
    return r == true;
  }

  /// 4.15.1 : 200 `success:false` de la route image : message du serveur tel quel et choix du vendeur.
  static Future<_ChoixRefus> _refusVente(BuildContext context, String message) async {
    final r = await showDialog<_ChoixRefus>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        key: const ValueKey('ticket-refuse-serveur'),
        title: const Text('Ticket non imprimé'),
        content: Text('Le serveur n\'a pas rendu le ticket : $message'),
        actions: [
          TextButton(
            key: const ValueKey('ticket-refuse-fermer'),
            style: TextButton.styleFrom(minimumSize: const Size(64, 48)),
            onPressed: () => Navigator.of(ctx).pop(_ChoixRefus.fermer),
            child: const Text('Fermer'),
          ),
          TextButton(
            key: const ValueKey('ticket-refuse-local'),
            style: TextButton.styleFrom(minimumSize: const Size(64, 48)),
            onPressed: () => Navigator.of(ctx).pop(_ChoixRefus.ticketLocal),
            child: const Text('Ticket de l\'application'),
          ),
          ElevatedButton.icon(
            key: const ValueKey('ticket-reimprimer'),
            style: ElevatedButton.styleFrom(minimumSize: const Size(96, 48)),
            onPressed: () => Navigator.of(ctx).pop(_ChoixRefus.reimprimer),
            icon: const Icon(Icons.print, size: 18),
            label: const Text('Réimprimer'),
          ),
        ],
      ),
    );
    return r ?? _ChoixRefus.fermer;
  }

  /// Mode test d'impression : les images du serveur à l'écran.
  static Future<void> _apercu(BuildContext context, List<TicketImage> tickets) => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          key: const ValueKey('ticket-serveur-apercu'),
          title: const Text('Aperçu du ticket (serveur)'),
          content: SizedBox(
            width: tickets.first.largeurPoints >= 576 ? 420 : 300,
            child: SingleChildScrollView(
              child: Column(children: [
                for (final t in tickets) ...[
                  Image.memory(t.png, width: double.infinity, fit: BoxFit.fitWidth, filterQuality: FilterQuality.none),
                  const Divider(),
                ],
              ]),
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Fermer'))],
        ),
      );

  /// Motif lisible d'un état d'imprimante Sunmi bloquant (null : on peut imprimer).
  static String? motifSunmi(PrinterStatus s) => switch (s) {
        PrinterStatus.OUT_OF_PAPER => 'plus de papier.',
        PrinterStatus.OPEN_THE_LID => 'capot de l\'imprimante ouvert.',
        PrinterStatus.OVERHEATED => 'imprimante trop chaude, attendez un moment.',
        PrinterStatus.NO_PRINTER_DETECTED => 'imprimante intégrée introuvable.',
        PrinterStatus.PAPER_CUTTER_ABNORMAL => 'couteau de l\'imprimante bloqué.',
        _ => null,
      };

  /// 4.15.1 : tickets du serveur en raster 1 bit (`GS v 0`) pour une imprimante de [points] points ; null si une
  /// image est illisible ou plus large que le papier (motif dans [motif]).
  /// 5.4.0 : contraste du réglage « Contraste d'impression » (renforcé par défaut), ou [contraste] s'il est donné.
  static List<Raster1Bit>? rasters(List<TicketImage> tickets, int points, {ContrasteImpression? contraste}) {
    final out = <Raster1Bit>[];
    final c = contraste ?? ReglageContraste.courant.value;
    for (final t in tickets) {
      final r = Ticket1Bit.depuisPng(t.png, largeurMax: points, contraste: c);
      if (r == null) return null;
      out.add(r);
    }
    return out;
  }

  /// Imprimante intégrée Sunmi : chaque image convertie en 1 bit (4.15.1), envoyée en raster `GS v 0`, largeur exacte
  /// du rouleau, coupe entre deux tickets.
  static Future<String?> imprimerSunmi(List<TicketImage> tickets) async {
    try {
      // 5.1.0 : terminal Sunmi → attente de la connexion réelle du service (premier ticket après le lancement).
      if (!await ImprimanteSunmi.pret()) {
        return await ImprimanteSunmi.estSunmi() ? ImprimanteSunmi.motifNonConnectee : 'imprimante non connectée.';
      }
      final motif = motifSunmi(await SunmiPrinter.getPrinterStatus());
      if (motif != null) return motif;
      final mm = await LargeurTicket.integree();
      if (mm == null) return 'aucune imprimante intégrée sur cet appareil.';
      final images = rasters(tickets, LargeurTicket.points(mm));
      if (images == null) return 'image du ticket illisible ou plus large que le papier.';
      await SunmiPrinter.initPrinter();
      for (var i = 0; i < images.length; i++) {
        await SunmiPrinter.startTransactionPrint(true);
        await SunmiPrinter.setAlignment(SunmiPrintAlign.LEFT);
        await SunmiPrinter.printRawData(images[i].gsV0());
        await SunmiPrinter.lineWrap(3);
        await SunmiPrinter.cut();
        await SunmiPrinter.exitTransactionPrint(true);
      }
      return null;
    } catch (e) {
      return 'erreur de l\'imprimante ($e).';
    }
  }
}

enum _ChoixRefus { reimprimer, ticketLocal, fermer }

/// Bandeau « Préparation du ticket… » (5.1.0) : en bas de l'écran, au-dessus de tout, sans capter les touchers.
class _PreparationTicket extends StatelessWidget {
  const _PreparationTicket();

  @override
  Widget build(BuildContext context) => Positioned(
        left: 16,
        right: 16,
        bottom: 24 + MediaQuery.viewPaddingOf(context).bottom,
        child: IgnorePointer(
          child: Material(
            key: const ValueKey('ticket-preparation'),
            color: const Color(0xFF1E3A5F),
            elevation: 6,
            borderRadius: BorderRadius.circular(12),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(children: [
                SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)),
                SizedBox(width: 14),
                Expanded(
                  child: Text(
                    ImpressionTicket.textePreparation,
                    style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                ),
              ]),
            ),
          ),
        ),
      );
}
