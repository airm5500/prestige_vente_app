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
import 'package:flutter/foundation.dart';
import 'package:prestige_vente_app/api/utilisateur_session.dart';

/// Texte affiché pour une écriture d'un autre utilisateur (jamais de nom).
const String texteSaisieAutreUtilisateur = AutreUtilisateur.message;

/// 5.25.0 — Auteur « utilisateur connecté au moment de l'appel » (valeur par défaut de [QuantitySync.sendQuantity]).
const Object auteurUtilisateurConnecte = Object();

mixin QuantitySync on ChangeNotifier {
  /// Quantités non enregistrées sur le serveur, par ligne (valeur à renvoyer).
  final Map<String, int> _unsynced = {};

  /// 5.25.0 — Auteur (identifiant local) de chaque quantité non enregistrée.
  final Map<String, String?> _auteurs = {};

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

  /// Envoie la quantité et attend la réponse ; `true` si le serveur l'a enregistrée.
  /// 5.25.0 : [auteur] (identifiant local ; par défaut l'utilisateur connecté) : rien n'est envoyé s'il n'est pas
  /// l'utilisateur connecté au moment de l'envoi (quantité gardée non enregistrée de cet auteur).
  Future<bool> sendQuantity(String detailId, int quantity, Future<bool> Function() post, {Object? auteur = auteurUtilisateurConnecte}) {
    final a = identical(auteur, auteurUtilisateurConnecte) ? utilisateurConnecte() : auteur as String?;
    final f = _send(detailId, quantity, post, a);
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

  Future<bool> _send(String detailId, int quantity, Future<bool> Function() post, String? auteur) async {
    bool ok;
    if (auteur != utilisateurConnecte()) {
      // 5.25.0 : autre utilisateur (ou session de l'auteur fermée) : gardée, rien n'est envoyé.
      ok = false;
    } else {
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
      } else {
        _unsynced[detailId] = quantity;
        _auteurs[detailId] = auteur;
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

  void clearUnsynced() {
    _unsynced.clear();
    _auteurs.clear();
    _sending.clear();
  }
}
