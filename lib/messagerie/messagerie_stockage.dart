// lib/messagerie/messagerie_stockage.dart
// 5.16.0 — Ce que la messagerie garde sur l'appareil : SEULEMENT les messages non envoyés et les brouillons (les fils
// sont toujours relus au serveur, aucune copie hors ligne). Stockage CHIFFRÉ (flutter_secure_storage, déjà utilisé
// pour le mot de passe : Keystore d'Android, exclu des sauvegardes), une seule entrée, rattachée au COMPTE et au
// SERVEUR (adresse et, si le serveur l'annonce, identifiant de l'officine) :
//  - lue pour un autre compte ou un autre serveur : tout est effacé (jamais envoyé à un autre serveur ni sous un autre
//    compte) ;
//  - effacée à la déconnexion et au changement de compte (EtatLocalVente, § 4 P7) ;
//  - éléments de plus de 30 jours retirés à chaque lecture (§ 12 question 10).
// Jamais journalisé : ni le texte, ni le destinataire, ni la clé.
import 'dart:async';
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:prestige_vente_app/services/identifiants_securises.dart';

/// Durée de conservation sur l'appareil.
const Duration conservationMessagerie = Duration(days: 30);

/// Un message saisi qui n'a pas été envoyé (échec réseau) : renvoyé, modifié ou supprimé à la main. Serveur
/// version ≥ 1 seulement (anti-doublon X-Client-Ref) : « En attente d'envoi » ([auto]), renvoyé tout seul.
@immutable
class MessageNonEnvoye {
  /// Clé X-Client-Ref fixée à la saisie, gardée au renvoi.
  final String ref;

  /// Destinataire « u:<id> » ou « g:<id> » et son nom.
  final String cle;
  final String nom;
  final String texte;
  final DateTime saisieLe;

  /// Renvoyé tout seul au retour du réseau (serveur version ≥ 1 seulement).
  final bool auto;

  /// Refus du serveur (message tel quel) ; null : échec réseau.
  final String? motif;

  const MessageNonEnvoye(
      {required this.ref, required this.cle, required this.nom, required this.texte, required this.saisieLe, this.auto = false, this.motif});

  MessageNonEnvoye copie({bool? auto, String? motif}) =>
      MessageNonEnvoye(ref: ref, cle: cle, nom: nom, texte: texte, saisieLe: saisieLe, auto: auto ?? this.auto, motif: motif ?? this.motif);

  Map<String, dynamic> toJson() => {
        'ref': ref,
        'cle': cle,
        'nom': nom,
        'texte': texte,
        'saisieLe': saisieLe.toUtc().toIso8601String(),
        if (auto) 'auto': true,
        if (motif != null) 'motif': motif,
      };

  static MessageNonEnvoye? depuis(Object? j) {
    if (j is! Map) return null;
    final d = DateTime.tryParse('${j['saisieLe'] ?? ''}');
    final ref = '${j['ref'] ?? ''}';
    final cle = '${j['cle'] ?? ''}';
    if (d == null || ref.isEmpty || cle.isEmpty) return null;
    return MessageNonEnvoye(
        ref: ref,
        cle: cle,
        nom: '${j['nom'] ?? ''}',
        texte: '${j['texte'] ?? ''}',
        saisieLe: d.toLocal(),
        auto: j['auto'] == true,
        motif: j['motif'] is String ? j['motif'] as String : null);
  }

  @override
  String toString() => 'MessageNonEnvoye($ref)'; // jamais le texte
}

/// Brouillon d'une conversation.
typedef BrouillonMsg = ({String texte, DateTime le});

/// Contenu gardé pour un compte sur un serveur.
class DonneesMessagerie {
  final List<MessageNonEnvoye> file;
  final Map<String, BrouillonMsg> brouillons;
  DonneesMessagerie({List<MessageNonEnvoye>? file, Map<String, BrouillonMsg>? brouillons})
      : file = file ?? [],
        brouillons = brouillons ?? {};

  bool get vide => file.isEmpty && brouillons.isEmpty;
}

class StockageMessagerie {
  /// Clé de l'entrée dans le stockage sûr.
  static const cle = 'messagerie_locale_v1';

  final CoffreIdentifiants coffre;
  StockageMessagerie({CoffreIdentifiants? coffre}) : coffre = coffre ?? const CoffreIdentifiantsSecurise();

  /// Opérations sérialisées (une seule à la fois, dans l'ordre) ; chaque attente est créée au moment de l'appel.
  Future<void>? _derniere;

  Future<T> _enFile<T>(Future<T> Function() f) async {
    final avant = _derniere;
    final fin = Completer<void>();
    _derniere = fin.future;
    try {
      if (avant != null) await avant;
      return await f();
    } finally {
      fin.complete();
      if (identical(_derniere, fin.future)) _derniere = null;
    }
  }

  static String normeServeur(String s) => s.trim().replaceAll(RegExp(r'/+$'), '').toLowerCase();

  /// Contenu gardé pour [compte] sur [serveur] (officine [officine] si connue). Autre compte, autre serveur ou autre
  /// officine : l'entrée est effacée et rien n'est rendu. Éléments de plus de 30 jours retirés (et l'entrée réécrite).
  Future<DonneesMessagerie> lire({required String serveur, required String compte, String? officine}) => _enFile(() async {
        String? brut;
        try {
          brut = await coffre.lire(cle);
        } catch (_) {
          return DonneesMessagerie();
        }
        if (brut == null || brut.isEmpty) return DonneesMessagerie();
        Map j;
        try {
          j = jsonDecode(brut) as Map;
        } catch (_) {
          await _effacer();
          return DonneesMessagerie();
        }
        final memeServeur = j['serveur'] == normeServeur(serveur);
        final memeCompte = j['compte'] == compte && compte.isNotEmpty;
        final off = '${j['officine'] ?? ''}';
        final memeOfficine = off.isEmpty || officine == null || officine.isEmpty || off.toLowerCase() == officine.toLowerCase();
        if (!memeServeur || !memeCompte || !memeOfficine) {
          await _effacer();
          return DonneesMessagerie();
        }
        final limite = clock.now().subtract(conservationMessagerie);
        final file = <MessageNonEnvoye>[];
        var retires = false;
        for (final x in (j['file'] as List? ?? const [])) {
          final m = MessageNonEnvoye.depuis(x);
          if (m == null || m.saisieLe.isBefore(limite)) {
            retires = true;
          } else {
            file.add(m);
          }
        }
        final brouillons = <String, BrouillonMsg>{};
        final b = j['brouillons'];
        if (b is Map) {
          for (final e in b.entries) {
            final v = e.value;
            final le = v is Map ? DateTime.tryParse('${v['le'] ?? ''}') : null;
            final t = v is Map ? '${v['texte'] ?? ''}' : '';
            if (le == null || le.toLocal().isBefore(limite) || t.isEmpty) {
              retires = true;
            } else {
              brouillons['${e.key}'] = (texte: t, le: le.toLocal());
            }
          }
        }
        final d = DonneesMessagerie(file: file, brouillons: brouillons);
        if (retires) await _ecrire(serveur: serveur, compte: compte, officine: officine, d: d);
        return d;
      });

  /// Enregistre [d] pour [compte] sur [serveur] (vide : l'entrée est effacée).
  Future<void> ecrire({required String serveur, required String compte, String? officine, required DonneesMessagerie d}) =>
      _enFile(() => _ecrire(serveur: serveur, compte: compte, officine: officine, d: d));

  Future<void> _ecrire({required String serveur, required String compte, String? officine, required DonneesMessagerie d}) async {
    if (d.vide || compte.isEmpty) return _effacer();
    final j = {
      'serveur': normeServeur(serveur),
      'compte': compte,
      if (officine != null && officine.isNotEmpty) 'officine': officine,
      'file': [for (final m in d.file) m.toJson()],
      'brouillons': {for (final e in d.brouillons.entries) e.key: {'texte': e.value.texte, 'le': e.value.le.toUtc().toIso8601String()}},
    };
    try {
      await coffre.ecrire(cle, jsonEncode(j));
    } catch (_) {}
  }

  /// Efface tout (déconnexion, changement de compte ou de serveur).
  Future<void> effacer() => _enFile(_effacer);

  Future<void> _effacer() async {
    try {
      await coffre.effacer(cle);
    } catch (_) {}
  }
}

/// Coffre en mémoire (tests).
class CoffreMemoire implements CoffreIdentifiants {
  final Map<String, String> valeurs = {};
  @override
  Future<String?> lire(String cle) async => valeurs[cle];
  @override
  Future<void> ecrire(String cle, String valeur) async => valeurs[cle] = valeur;
  @override
  Future<void> effacer(String cle) async => valeurs.remove(cle);
}
