// lib/providers/quantity_sync.dart
// Suivi des quantités contrôlées envoyées au serveur : chaque envoi attend la réponse ;
// une quantité refusée ou non transmise reste marquée « non enregistrée » jusqu'à un nouvel essai réussi.
//
// 5.25.0 — Une quantité saisie par un utilisateur ne part jamais sous la session d'un autre utilisateur :
//  - chaque envoi et chaque quantité non enregistrée porte l'identifiant LOCAL de son auteur (UtilisateurSession.id au
//    moment de la saisie) : jamais envoyé au serveur, jamais journalisé ;
//  - envoi (premier envoi, envoi à la fermeture de l'écran, « Réessayer ») seulement si l'utilisateur connecté au moment
//    de l'envoi est l'auteur (vérifié ici, puis à l'envoi de la requête : UtilisateurSession.sousAuteur) ; sinon la
//    quantité est gardée « non enregistrée » de son auteur, sans rien envoyer, et repart quand il se reconnecte ;
//  - « Réessayer » n'envoie que les quantités de l'utilisateur connecté ; celles d'un autre restent, affichées
//    « Saisie par un autre utilisateur : non envoyée » ([unsyncedAutresCount], [isUnsyncedAutre]).
//
// 5.27.0 — Les quantités non enregistrées ne sont plus perdues si l'application est arrêtée : chacune est gardée sur le
// téléphone avec son auteur (lib/providers/quantites_gardees.dart : même coffre chiffré et même schéma que les
// explications d'écart), effacée dès qu'elle est enregistrée (200) ou remplacée, et restaurée à l'ouverture du bon
// ([restaurerQuantites]) : jamais envoyée automatiquement au démarrage ; mêmes règles d'auteur qu'en 5.25.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:prestige_vente_app/api/utilisateur_session.dart';
import 'package:prestige_vente_app/providers/quantites_gardees.dart';
import 'package:prestige_vente_app/reception/explications_ecarts.dart' show ContexteExplications;

/// Texte affiché pour une écriture d'un autre utilisateur (jamais de nom).
const String texteSaisieAutreUtilisateur = AutreUtilisateur.message;

/// 5.25.0 — Auteur « utilisateur connecté au moment de l'appel » (valeur par défaut de [QuantitySync.sendQuantity]).
const Object auteurUtilisateurConnecte = Object();

mixin QuantitySync on ChangeNotifier {
  /// Quantités non enregistrées sur le serveur, par ligne (valeur à renvoyer).
  final Map<String, int> _unsynced = {};

  /// 5.25.0 — Auteur (identifiant local) de chaque quantité non enregistrée.
  final Map<String, String?> _auteurs = {};

  /// 5.27.0 — Bon (BL, bon de réception, commande) de chaque quantité non enregistrée (clé du coffre).
  final Map<String, String> _bons = {};

  /// Lignes dont l'envoi est en cours.
  final Set<String> _sending = {};

  bool _retrying = false;

  /// Envois en cours (pour les attendre avant de quitter un écran).
  final Set<Future<bool>> _inFlight = {};

  /// 5.25.0 — Utilisateur connecté (identifiant local) ; remplaçable dans les tests.
  String? Function() utilisateurConnecte = () => UtilisateurSession.id;

  bool _deLUtilisateur(String detailId) => _auteurs[detailId] == utilisateurConnecte();

  /// Toutes les quantités non enregistrées (de tous les auteurs).
  Map<String, int> get unsyncedQuantities => Map.unmodifiable(_unsynced);

  /// 5.25.0 : quantités non enregistrées de l'utilisateur connecté (celles que « Réessayer » envoie).
  int get unsyncedCount => _unsynced.keys.where(_deLUtilisateur).length;

  /// 5.25.0 : quantités non enregistrées d'un autre utilisateur (gardées, non envoyées).
  int get unsyncedAutresCount => _unsynced.length - unsyncedCount;

  bool isUnsynced(String detailId) => _unsynced.containsKey(detailId);

  /// 5.25.0 : quantité non enregistrée saisie par un autre utilisateur.
  bool isUnsyncedAutre(String detailId) => _unsynced.containsKey(detailId) && !_deLUtilisateur(detailId);
  bool isSending(String detailId) => _sending.contains(detailId);
  bool get isRetrying => _retrying;

  /// Valeur locale actuelle d'une ligne (pour ignorer la réponse d'un envoi dépassé).
  int? localQuantity(String detailId);

  /// 5.27.0 — Écran (clé du coffre des quantités gardées).
  EcranQuantites get ecranQuantites;

  /// 5.27.0 — Serveur et officine de la session (clé du coffre, comme les explications d'écart).
  ContexteExplications get contexteQuantites;

  /// 5.27.0 — Remet la quantité non enregistrée [quantite] comme valeur locale de la ligne (restauration, ou bon relu
  /// sur le serveur : la saisie non enregistrée reste affichée).
  void restaurerQuantiteLocale(String bon, String ligne, int quantite);

  /// 5.27.0 — Coffre des quantités gardées ; remplaçable dans les tests.
  QuantitesGardees Function() quantitesGardees = () => QuantitesGardees.instance;

  void _garder(String detailId, int quantity, String? auteur) {
    final bon = _bons[detailId];
    if (bon == null || bon.isEmpty) return;
    try {
      unawaited(quantitesGardees().garder(ecranQuantites, contexteQuantites, bon, detailId, quantity, auteur).catchError((_) {}));
    } catch (_) {}
  }

  void _oublier(String detailId, String? bon) {
    if (bon == null || bon.isEmpty) return;
    try {
      unawaited(quantitesGardees().oublier(ecranQuantites, contexteQuantites, bon, detailId).catchError((_) {}));
    } catch (_) {}
  }

  /// 5.27.0 — Quantités gardées sur le téléphone (arrêt de l'application) : reprises en mémoire, avec leur auteur, sans
  /// rien envoyer ; puis chaque quantité non enregistrée redevient la valeur locale de sa ligne. Jamais d'exception.
  Future<void> restaurerQuantites() async {
    List<QuantiteGardee> lues;
    try {
      lues = await quantitesGardees().lire(ecranQuantites, contexteQuantites);
    } catch (_) {
      lues = const [];
    }
    for (final q in lues) {
      if (_unsynced.containsKey(q.ligne) || _sending.contains(q.ligne)) continue;
      // Une saisie plus récente de la ligne (enregistrée depuis) l'emporte ; sinon la quantité gardée est reprise.
      _unsynced[q.ligne] = q.quantite;
      _auteurs[q.ligne] = q.saisiPar;
      _bons[q.ligne] = q.bon;
    }
    for (final e in _unsynced.entries) {
      final bon = _bons[e.key];
      if (bon != null) restaurerQuantiteLocale(bon, e.key, e.value);
    }
    notifyListeners();
  }

  /// Envoie la quantité et attend la réponse ; `true` si le serveur l'a enregistrée.
  /// 5.25.0 : [auteur] (identifiant local ; par défaut l'utilisateur connecté) : rien n'est envoyé s'il n'est pas
  /// l'utilisateur connecté au moment de l'envoi (quantité gardée non enregistrée de cet auteur).
  /// 5.27.0 : [bon] : bon de la ligne (clé de la quantité gardée sur le téléphone ; par défaut celui déjà connu).
  Future<bool> sendQuantity(String detailId, int quantity, Future<bool> Function() post,
      {Object? auteur = auteurUtilisateurConnecte, String? bon}) {
    final f = _send(detailId, quantity, post, auteur, bon ?? _bons[detailId]);
    _inFlight.add(f);
    f.whenComplete(() => _inFlight.remove(f));
    return f;
  }

  /// Attend la fin des envois en cours.
  Future<void> waitForPendingSends() async {
    while (_inFlight.isNotEmpty) {
      await Future.wait(List.of(_inFlight));
    }
  }

  Future<bool> _send(String detailId, int quantity, Future<bool> Function() post, Object? auteurDemande, String? bon) async {
    // 5.27.0 : relecture du compte en cours (409 sessionChangee, identifiant vide) : la règle d'auteur n'est appliquée
    // qu'à la fin de la relecture (utilisateur relu).
    // Relecture échouée (ou trop longue) : rien n'est envoyé, la quantité est gardée.
    final relue = !UtilisateurSession.relectureEnCours || await UtilisateurSession.attendreRelecture();
    final auteur = identical(auteurDemande, auteurUtilisateurConnecte) ? utilisateurConnecte() : auteurDemande as String?;
    bool ok;
    final ancienBon = _bons[detailId];
    if (!relue || auteur != utilisateurConnecte()) {
      // 5.25.0 : autre utilisateur (ou session de l'auteur fermée) : gardée, rien n'est envoyé.
      ok = false;
    } else {
      // 5.27.0 : la ligne a déjà une quantité gardée (remplacée par cette saisie) : la quantité gardée devient celle-ci
      // pendant l'envoi (un arrêt de l'application ne fait jamais renvoyer l'ancienne valeur).
      if (_unsynced.containsKey(detailId) && bon != null) {
        if (ancienBon != null && ancienBon != bon) _oublier(detailId, ancienBon);
        _bons[detailId] = bon;
        _garder(detailId, quantity, auteur);
      }
      _sending.add(detailId);
      notifyListeners();
      try {
        ok = await UtilisateurSession.sousAuteur(auteur, post);
      } catch (_) {
        ok = false;
      }
      _sending.remove(detailId);
    }
    // Une saisie plus récente sur la même ligne décide de l'état : on ignore une réponse dépassée.
    if (localQuantity(detailId) == quantity) {
      if (ok) {
        _unsynced.remove(detailId);
        _auteurs.remove(detailId);
        // 5.27.0 : enregistrée : effacée du téléphone.
        final b = _bons.remove(detailId);
        if (b != null) _oublier(detailId, b);
      } else {
        _unsynced[detailId] = quantity;
        _auteurs[detailId] = auteur;
        // 5.27.0 : gardée sur le téléphone avec son auteur (remplace l'ancienne de la ligne).
        final avant = _bons[detailId];
        if (bon != null) _bons[detailId] = bon;
        if (avant != null && avant != _bons[detailId]) _oublier(detailId, avant);
        _garder(detailId, quantity, auteur);
      }
    }
    notifyListeners();
    return ok;
  }

  /// Renvoie les quantités non enregistrées de l'utilisateur connecté ; renvoie le nombre de SES quantités restant en
  /// échec (5.25.0 : celles d'un autre utilisateur ne sont ni envoyées ni comptées).
  Future<int> retryUnsynced(Future<bool> Function(String detailId, int quantity) post) async {
    if (_retrying || unsyncedCount == 0) return unsyncedCount;
    _retrying = true;
    notifyListeners();
    try {
      // 5.27.0 : pas de décision pendant une relecture du compte.
      if (UtilisateurSession.relectureEnCours && !await UtilisateurSession.attendreRelecture()) return unsyncedCount;
      final moi = utilisateurConnecte();
      for (final e in Map.of(_unsynced).entries) {
        if (!_unsynced.containsKey(e.key) || _auteurs[e.key] != moi) continue;
        await sendQuantity(e.key, e.value, () => post(e.key, e.value), auteur: moi);
      }
    } finally {
      _retrying = false;
      notifyListeners();
    }
    return unsyncedCount;
  }

  /// Oublie les quantités non enregistrées en mémoire (5.27.0 : celles gardées sur le téléphone restent).
  void clearUnsynced() {
    _unsynced.clear();
    _auteurs.clear();
    _bons.clear();
    _sending.clear();
  }
}
