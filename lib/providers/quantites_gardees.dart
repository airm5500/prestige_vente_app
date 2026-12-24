// lib/providers/quantites_gardees.dart
// 5.27.0 — Quantités « non enregistrées » gardées sur le téléphone (pointage BL, contrôle réception, contrôle des
// livraisons : mécanisme commun QuantitySync, lib/providers/quantity_sync.dart).
//
// Jusqu'à la 5.26, une quantité non enregistrée sur le serveur n'existait qu'en mémoire : perdue si l'application était
// arrêtée. Elle est maintenant gardée, avec son auteur, dans le MÊME coffre chiffré que les explications d'écart
// (flutter_secure_storage : Keystore Android ; lib/reception/explications_ecarts.dart) et selon le même schéma :
//  - une entrée par ligne ; clé = préfixe [prefixeQuantitesGardees] + écran + empreintes SHA-256 de serveur + officine +
//    bon, puis de la ligne (aucun identifiant lisible dans la clé) ;
//  - valeur JSON {serveur, officine, ecran, bon, ligne, quantite, saisiPar, ecrit} ; `saisiPar` : identifiant LOCAL de
//    l'auteur (UtilisateurSession.id à la saisie, null si personne n'était connecté) : il ne quitte jamais le
//    téléphone et n'est jamais journalisé ;
//  - effacée dès que la quantité est enregistrée (200) ou remplacée par une autre saisie de la ligne, au changement de
//    serveur, et à la lecture si elle est illisible, d'un autre serveur ou d'une autre officine, ou plus vieille que
//    [dureeConservationExplications] (60 jours : même limite que les explications) ;
//  - stockage sûr indisponible : gardée en mémoire seulement (comme les explications, comme avant la 5.27).
// Restaurées au redémarrage à l'ouverture du bon (jamais envoyées automatiquement : « Réessayer » ou fenêtre de
// sortie, mêmes règles d'auteur que la 5.25). Aucune quantité, aucun identifiant n'est journalisé.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:prestige_vente_app/horsligne/synchro_officine.dart';
import 'package:prestige_vente_app/reception/explications_ecarts.dart';

/// Préfixe des entrées du coffre (distinct de celui des explications).
const String prefixeQuantitesGardees = 'pointage_quantite_v1.';

/// Écran (mécanisme QuantitySync) d'une quantité gardée.
enum EcranQuantites {
  pointageBl('bl'),
  reception('reception'),
  livraisons('livraison');

  const EcranQuantites(this.code);
  final String code;
}

/// Serveur (adresse du client de la session) et officine (SynchroOfficine) : même contexte que les explications d'écart.
ContexteExplications contexteSession(String Function() serveur) {
  var s = '';
  try {
    s = serveur();
  } catch (_) {}
  var officine = '';
  try {
    officine = SynchroOfficine.instance.courante?.id ?? '';
  } catch (_) {}
  return (serveur: s, officine: officine);
}

/// Quantité non enregistrée lue dans le coffre.
@immutable
class QuantiteGardee {
  const QuantiteGardee({required this.bon, required this.ligne, required this.quantite, required this.saisiPar});
  final String bon;
  final String ligne;
  final int quantite;

  /// Identifiant local de l'auteur (null : saisie sans utilisateur connecté).
  final String? saisiPar;

  /// Jamais la quantité ni l'auteur (rien de saisi dans un journal).
  @override
  String toString() => 'QuantiteGardee';
}

/// Clé d'une quantité gardée : écran + serveur + officine + bon, puis ligne (empreintes).
String cleQuantiteGardee(EcranQuantites ecran, ContexteExplications ctx, String bon, String ligne) =>
    '$prefixeQuantitesGardees${ecran.code}.${empreinteCoffre('${ctx.serveur}|${ctx.officine}|$bon').substring(0, 32)}.'
    '${empreinteCoffre(ligne).substring(0, 32)}';

class QuantitesGardees {
  QuantitesGardees({CoffreExplications? coffre, DateTime Function()? horloge})
      : coffre = coffre ?? const CoffreExplicationsSecurise(CoffreExplicationsSecurise.stockageParDefaut, prefixeQuantitesGardees),
        horloge = horloge ?? DateTime.now;

  /// Instance de l'application (remplaçable dans les tests).
  static QuantitesGardees instance = QuantitesGardees();

  CoffreExplications coffre;
  DateTime Function() horloge;

  /// Stockage sûr en panne : gardées en mémoire pour la durée de l'application.
  final CoffreExplicationsMemoire _secours = CoffreExplicationsMemoire();
  bool _coffreEnPanne = false;
  bool get coffreEnPanne => _coffreEnPanne;

  CoffreExplications get _c => _coffreEnPanne ? _secours : coffre;

  /// Écritures, effacements et lectures l'un après l'autre, dans l'ordre d'appel (une lecture voit toujours les écritures
  /// demandées avant).
  Future<void>? _enCours;

  Future<T> _enFile<T>(Future<T> Function() f) async {
    while (_enCours != null) {
      try {
        await _enCours;
      } catch (_) {}
    }
    final fin = Completer<void>();
    _enCours = fin.future;
    try {
      return await f();
    } finally {
      _enCours = null;
      fin.complete();
    }
  }

  /// Attend la fin des écritures demandées (tests, fermeture).
  Future<void> attendre() => _enFile(() async {});

  /// Garde (ou remplace) la quantité non enregistrée de la ligne.
  Future<void> garder(EcranQuantites ecran, ContexteExplications ctx, String bon, String ligne, int quantite, String? saisiPar) {
    final cle = cleQuantiteGardee(ecran, ctx, bon, ligne);
    final valeur = jsonEncode({
      'serveur': ctx.serveur,
      'officine': ctx.officine,
      'ecran': ecran.code,
      'bon': bon,
      'ligne': ligne,
      'quantite': quantite,
      'saisiPar': saisiPar,
      'ecrit': horloge().toUtc().toIso8601String(),
    });
    return _enFile(() async {
      try {
        await _c.ecrire(cle, valeur);
      } catch (_) {
        _coffreEnPanne = true;
        await _secours.ecrire(cle, valeur);
      }
    });
  }

  /// Efface la quantité gardée de la ligne (enregistrée, ou remplacée).
  Future<void> oublier(EcranQuantites ecran, ContexteExplications ctx, String bon, String ligne) {
    final cle = cleQuantiteGardee(ecran, ctx, bon, ligne);
    return _enFile(() => _effacer(cle));
  }

  Future<void> _effacer(String cle) async {
    try {
      await _c.effacer(cle);
    } catch (_) {}
    await _secours.effacer(cle);
  }

  /// Quantités gardées de [ecran] pour ce serveur et cette officine (tous les bons). Les entrées illisibles, d'un autre
  /// serveur ou d'une autre officine, ou plus vieilles que [dureeConservationExplications], sont effacées.
  Future<List<QuantiteGardee>> lire(EcranQuantites ecran, ContexteExplications ctx) => _enFile(() async {
        Map<String, String> tout;
        try {
          tout = await _c.toutLire();
        } catch (_) {
          _coffreEnPanne = true;
          tout = await _secours.toutLire();
        }
        final limite = horloge().subtract(dureeConservationExplications);
        final prefixe = '$prefixeQuantitesGardees${ecran.code}.';
        final r = <QuantiteGardee>[];
        for (final e in tout.entries) {
          if (!e.key.startsWith(prefixeQuantitesGardees)) continue;
          Map<String, dynamic>? j;
          try {
            final d = jsonDecode(e.value);
            j = d is Map ? Map<String, dynamic>.from(d) : null;
          } catch (_) {
            j = null;
          }
          final ecrit = DateTime.tryParse('${j?['ecrit'] ?? ''}');
          final q = j?['quantite'];
          final bon = '${j?['bon'] ?? ''}';
          final ligne = '${j?['ligne'] ?? ''}';
          final saisiPar = j?['saisiPar'];
          final valide = j != null && q is int && bon.isNotEmpty && ligne.isNotEmpty && (saisiPar == null || saisiPar is String);
          final memeSession = j != null && j['serveur'] == ctx.serveur && j['officine'] == ctx.officine;
          if (!valide || !memeSession || ecrit == null || ecrit.isBefore(limite)) {
            await _effacer(e.key);
            continue;
          }
          if (e.key.startsWith(prefixe) && j['ecran'] == ecran.code) {
            r.add(QuantiteGardee(bon: bon, ligne: ligne, quantite: q, saisiPar: saisiPar as String?));
          }
        }
        return r;
      });

  /// Changement de serveur : toutes les quantités gardées sont effacées (comme les explications).
  Future<void> toutEffacer() => _enFile(() async {
        Map<String, String> tout;
        try {
          tout = await _c.toutLire();
        } catch (_) {
          tout = const {};
        }
        for (final k in {...tout.keys, ...(await _secours.toutLire()).keys}) {
          if (k.startsWith(prefixeQuantitesGardees)) await _effacer(k);
        }
      });

  @visibleForTesting
  static void reinitialiser({CoffreExplications? coffre, DateTime Function()? horloge}) =>
      instance = QuantitesGardees(coffre: coffre ?? CoffreExplicationsMemoire(), horloge: horloge);
}
