// lib/reception/reception_logic.dart
// Règles de la réception mobile : contrôles d'une saisie de lot, bilan avant validation, réglages.
import 'dart:convert';

import 'package:prestige_vente_app/reception/reception_models.dart';
import 'package:prestige_vente_app/services/datamatrix_parser.dart';
import 'package:prestige_vente_app/services/recherche_contient.dart';
import 'package:prestige_vente_app/services/saisie_peremption.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ReceptionSettings {
  /// Péremption courte en dessous de ce nombre de mois.
  final int shortExpiryMonths;

  /// Ce terminal peut valider l'entrée en stock (le serveur vérifie en plus le droit de l'utilisateur).
  final bool terminalValidation;

  const ReceptionSettings({this.shortExpiryMonths = 6, this.terminalValidation = false});

  static const _key = 'reception_bl_settings_v1';

  ReceptionSettings copyWith({int? shortExpiryMonths, bool? terminalValidation}) => ReceptionSettings(
        shortExpiryMonths: shortExpiryMonths ?? this.shortExpiryMonths,
        terminalValidation: terminalValidation ?? this.terminalValidation,
      );

  static Future<ReceptionSettings> load() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_key);
      if (raw == null) return const ReceptionSettings();
      final j = jsonDecode(raw) as Map<String, dynamic>;
      return ReceptionSettings(
        shortExpiryMonths: (j['shortExpiryMonths'] as num?)?.toInt() ?? 6,
        terminalValidation: j['terminalValidation'] == true,
      );
    } catch (_) {
      return const ReceptionSettings();
    }
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode({'shortExpiryMonths': shortExpiryMonths, 'terminalValidation': terminalValidation}));
  }
}

/// Codes à chercher dans le BL pour un scan : DataMatrix -> EAN-13 puis CIP7 ; sinon le code lu tel quel.
({List<String> queries, DataMatrixData? dataMatrix}) scanQueries(String raw) {
  final value = raw.trim();
  final dm = DataMatrixParser.parse(value);
  if (dm != null && dm.productSearchQueries.isNotEmpty) {
    return (queries: dm.productSearchQueries, dataMatrix: dm);
  }
  final cleaned = value.replaceAll(RegExp(r'[\x00-\x1F]'), '');
  return (queries: cleaned.isEmpty ? const <String>[] : [cleaned], dataMatrix: dm);
}

final RegExp _lettre = RegExp(r'[A-Za-zÀ-ÖØ-öø-ÿŒœ]');
final RegExp _codeCourt = RegExp(r'^\d{1,6}$');

/// 5.13.0 (retour du pharmacien du 18/12) : lignes du BL pour une saisie du champ de scan.
/// - Codes (douchette, DataMatrix, CIP ou EAN tapé) : comme avant, `GET v1/commande/bon/items/{id}?query=` pour
///   chaque code, le premier qui trouve. Le serveur cherche le DÉBUT du CIP, de l'EAN ou du nom
///   (OrderServiceImpl.fetchListBonsDetails : `LIKE 'x%'`).
/// - NOM tapé (au moins une lettre, sans DataMatrix), ou partie de code (1 à 6 chiffres) que le serveur n'a pas
///   trouvée : toutes les lignes du BL (`query` vide, déjà lues sans limite par l'écran) filtrées « contient » sur le
///   nom et le code, sans casse ni accents, plusieurs mots tous présents ; code identique en tête.
Future<List<ReceptionLine>> chercherLignesBl(Future<List<ReceptionLine>> Function(String query) lire, List<String> queries,
    {bool dataMatrix = false}) async {
  final saisie = queries.length == 1 && !dataMatrix ? queries.single.trim() : '';
  if (saisie.isEmpty || !_lettre.hasMatch(saisie)) {
    for (final q in queries) {
      final found = await lire(q);
      if (found.isNotEmpty) return found;
    }
    if (!_codeCourt.hasMatch(saisie)) return const [];
  }
  return filtrerContient(await lire(''), saisie, (l) => [l.name, l.code], code: (l) => l.code);
}

/// Date saisie à la main (4.11.0) : règle commune de « Mise à jour péremption » (lib/services/saisie_peremption.dart) :
/// 0128 = 01/01/2028, 010128 = 01/01/2028, 01012028, JJ/MM/AAAA, JJ/MM/AA, MM/AAAA ou MM/AA (1er du mois).
DateTime? parseExpiryInput(String input) => lireDatePeremption(input);

enum LotIssueKind {
  // Bloquants
  quantityInvalid,
  quantityTooHigh,
  lotMissing,
  expiryMissing,
  expired,
  expiryIncoherent,
  // À confirmer
  shortExpiry,
  lotAlreadyEntered,
  expiryMissingOptional,
}

class LotIssue {
  final LotIssueKind kind;
  final String message;
  const LotIssue(this.kind, this.message);

  bool get blocking => kind.index <= LotIssueKind.expiryIncoherent.index;
}

/// Contrôle une saisie avant l'envoi. Les problèmes bloquants empêchent l'envoi ;
/// les autres demandent une confirmation.
List<LotIssue> checkLotEntry({
  required ReceptionLine line,
  required String lot,
  required DateTime? expiry,
  required int quantity,
  required int freeQty,
  required DateTime now,
  required int shortExpiryMonths,
  required bool peremptionRequired,
}) {
  final issues = <LotIssue>[];
  final today = DateTime(now.year, now.month, now.day);
  if (quantity <= 0 || freeQty < 0) {
    issues.add(const LotIssue(LotIssueKind.quantityInvalid, 'Quantité nulle ou négative.'));
  } else if (quantity > line.remaining) {
    issues.add(LotIssue(
      LotIssueKind.quantityTooHigh,
      line.remaining == 0
          ? 'Ligne déjà complète (${line.entered}/${line.ordered}). Effacez ses lots pour ressaisir.'
          : 'Quantité supérieure au reste à saisir (${line.remaining}).',
    ));
  }
  if (lot.trim().isEmpty) issues.add(const LotIssue(LotIssueKind.lotMissing, 'Numéro de lot obligatoire.'));
  if (expiry == null) {
    issues.add(peremptionRequired
        ? const LotIssue(LotIssueKind.expiryMissing, 'Date de péremption obligatoire.')
        : const LotIssue(LotIssueKind.expiryMissingOptional, 'Pas de date de péremption.'));
  } else if (!expiry.isAfter(today)) {
    issues.add(const LotIssue(LotIssueKind.expired, 'LOT PÉRIMÉ : réception refusée.'));
  } else if (expiry.isAfter(DateTime(now.year + 15, now.month, now.day))) {
    issues.add(const LotIssue(LotIssueKind.expiryIncoherent, 'Année de péremption incohérente.'));
  } else {
    final limit = DateTime(now.year, now.month + shortExpiryMonths, now.day);
    if (expiry.isBefore(limit)) {
      final days = expiry.difference(today).inDays;
      issues.add(LotIssue(LotIssueKind.shortExpiry, 'PÉREMPTION COURTE : ce lot expire dans $days jours.'));
    }
  }
  final norm = lot.trim().toUpperCase();
  if (norm.isNotEmpty && line.lots.any((l) => l.toUpperCase() == norm)) {
    issues.add(LotIssue(
      LotIssueKind.lotAlreadyEntered,
      'DÉJÀ SAISI : le lot $norm est déjà enregistré sur cette ligne (${line.entered} boîte(s) saisie(s) au total).',
    ));
  }
  return issues;
}

/// Bilan d'un BL avant validation.
class ReceptionSummary {
  final List<ReceptionLine> lines;
  final List<ReceptionLine> notEntered;
  final List<ReceptionLine> partial;
  final List<ReceptionLine> complete;
  final List<ReceptionLine> missingExpiry;
  final List<({ReceptionLine line, DateTime expiry})> shortExpiries;

  ReceptionSummary._(this.lines, this.notEntered, this.partial, this.complete, this.missingExpiry, this.shortExpiries);

  factory ReceptionSummary.of(List<ReceptionLine> lines, {required DateTime now, required int shortExpiryMonths}) {
    final limit = DateTime(now.year, now.month + shortExpiryMonths, now.day);
    return ReceptionSummary._(
      lines,
      lines.where((l) => l.isEmpty).toList(),
      lines.where((l) => l.isPartial).toList(),
      lines.where((l) => l.isComplete).toList(),
      lines.where((l) => !l.isEmpty && l.expiries.isEmpty).toList(),
      [
        for (final l in lines)
          for (final e in l.expiries)
            if (e.isBefore(limit)) (line: l, expiry: e),
      ],
    );
  }

  int get orderedBoxes => lines.fold(0, (s, l) => s + l.ordered);
  int get enteredBoxes => lines.fold(0, (s, l) => s + l.entered);

  /// Prestige refuse l'entrée en stock tant qu'une ligne commencée n'est pas complète.
  bool get serverWillRefuse => partial.isNotEmpty;
}
