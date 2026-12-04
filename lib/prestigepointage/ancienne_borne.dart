// lib/prestigepointage/ancienne_borne.dart
// Prestige Pointage 1.4.2 (décision du pharmacien du 02/12 : « cette application sera uniquement pour les employés et
// sur leur téléphone ») : plus de borne dans Prestige Pointage (la borne reste dans Prestige Mobile, inchangée).
// Migration d'un appareil enrôlé comme borne (1.0.0 à 1.4.1) ou laissé en usage « borne », SANS PERTE DE DONNÉES :
//  - identité de la borne présente (stockage sécurisé) et pointages de sa file encore « en attente » : ils sont envoyés
//    avec l'identité de la borne, par le MÊME mécanisme qu'avant (terminal lib/rh sur le client signé ClientBorne,
//    POST borne-pointage/pointages, idempotent) ; tant qu'il en reste, la file et l'identité sont gardées, un nouvel
//    essai a lieu toutes les minutes en arrière-plan et l'espace employé montre un bandeau discret
//    (« N pointage(s) de l'ancienne borne en attente d'envoi ») ; heure du serveur fausse (423) : comme avant, aucune
//    écriture rejouée tant que GET v1/horloge/public dit « bloqué » ;
//  - file vide (tout envoyé, ou refusé définitivement par le serveur) : photos de contrôle en attente envoyées une fois
//    (au mieux ; elles restent sur l'appareil sinon), puis identité de la borne EFFACÉE du stockage sécurisé et usage
//    remis à « employe » ;
//  - adresse du serveur déjà vérifiée par l'assistant de la borne : reprise, l'espace employé s'ouvre sur la connexion ;
//  - 1.4.3 (décision du pharmacien « oui efface les empreintes de l'ancienne borne ») : dès le premier lancement, sans
//    attendre la file (qui n'en a pas besoin), modèles d'empreinte des employés, état de leur partage et copie des
//    employés de la borne effacés (données de Prestige Pointage seulement) ; échec : réessayé au lancement suivant ;
//  - usage « borne » sans identité (borne retirée, ou assistant jamais terminé) : usage remis à « employe » ; une file
//    éventuelle reste sur l'appareil (rien n'est supprimé), elle ne peut plus être envoyée sans identité.
// Rien n'est jamais écrit au journal (ni debugPrint, ni journal du terminal : les envois de la migration notent dans un
// journal EN MÉMOIRE, jamais enregistré) : ni secret, ni nom d'employé, ni contenu de badge. Le secret n'est lu que par
// la signature (client_borne.dart).
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:prestige_vente_app/horsligne/journal/journal_terminal.dart';
import 'package:prestige_vente_app/prestigepointage/client_borne.dart';
import 'package:prestige_vente_app/prestigepointage/employe/pointage_employe_screen.dart';
import 'package:prestige_vente_app/prestigepointage/identite_borne.dart';
import 'package:prestige_vente_app/prestigepointage/mode_pointage.dart';
import 'package:prestige_vente_app/rh/photo_controle.dart';
import 'package:prestige_vente_app/rh/pointage_rh.dart';
import 'package:prestige_vente_app/rh/rh_models.dart';
import 'package:prestige_vente_app/rh/rh_store.dart';
import 'package:prestige_vente_app/serveur/horloge_serveur.dart';
import 'package:prestige_vente_app/serveur/nom_appareil.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AncienneBorne extends ChangeNotifier {
  final CoffreBorne coffre;
  final RhStore store;
  final PhotoControle? photos;
  final ClientBorne Function(IdentiteBorne) _client;
  final DateTime Function() maintenant;

  /// Intervalle des nouveaux essais d'envoi (remplaçable pour les tests).
  final Duration intervalle;

  AncienneBorne({
    required this.coffre,
    required this.store,
    this.photos,
    ClientBorne Function(IdentiteBorne)? client,
    DateTime Function()? maintenant,
    this.intervalle = const Duration(minutes: 1),
    Future<void> Function()? effacerEmpreintes,
  })  : _client = client ?? ((i) => ClientBorne(i)),
        _effacerEmpreintes = effacerEmpreintes ?? effacerEmpreintesSecurisees,
        maintenant = maintenant ?? DateTime.now;

  /// 1.4.3 : effacement des modèles d'empreinte de la borne (remplaçable pour les tests).
  final Future<void> Function() _effacerEmpreintes;

  /// Clé des modèles d'empreinte dans le stockage sécurisé de CETTE application (CoffreEmpreintesSecurise de lib/rh,
  /// inchangé ; garde-fou : pointage_143_garde). Prestige Mobile a ses propres données (autre application).
  static const cleEmpreintes = 'prestige_rh_empreintes_v1';

  /// État du partage des empreintes avec le serveur (EmpreintesPartagees.pref : horodatage, dernier état).
  static const prefPartageEmpreintes = 'rh_empreintes_partage_v1';

  /// Nettoyage commencé et pas encore réussi : réessayé au lancement suivant.
  static const prefNettoyage = 'prestigepointage_nettoyage_borne_v1';

  static Future<void> effacerEmpreintesSecurisees() =>
      const FlutterSecureStorage(aOptions: AndroidOptions(encryptedSharedPreferences: true)).delete(key: cleEmpreintes);

  ClientBorne? _cl;
  PointageRh? _rh;
  Timer? _essais;
  bool _envoi = false;
  bool _terminee = false;
  int _enAttente = 0;

  /// Pointages de l'ancienne borne encore en attente d'envoi (0 : rien à afficher).
  int get enAttente => _enAttente;

  /// Migration finie (identité effacée s'il y en avait une, usage remis à « employe »).
  bool get terminee => _terminee;

  /// Lancement : lecture LOCALE seulement (identité, file) ; l'envoi éventuel continue en arrière-plan.
  Future<void> charger() async {
    final ancienMode = await ModePointage.lire();
    final i = await coffre.lire();
    if (i != null || ancienMode == ModePointage.borne) await _reprendreServeur();
    // 1.4.3 (décision du pharmacien) : données des employés gardées par la borne effacées TOUT DE SUITE, sans
    // attendre l'envoi de la file (elle n'en a pas besoin : employeId, jour, heure, sens, motif seulement).
    await nettoyer(ancienneBorne: i != null || ancienMode == ModePointage.borne);
    if (i == null) {
      await _terminer(effacerIdentite: false, ancienMode: ancienMode);
      return;
    }
    final c = _cl = _client(i);
    final rh = _rh = PointageRh(
      store: store,
      serveur: c,
      photos: photos,
      clock: maintenant,
      horsLigne: () => c.horsLigne,
      nomTerminal: () => i.nom,
      journal: () => _journal,
    );
    _fileLue = await _lireFile(rh);
    _enAttente = rh.enAttente;
    _notifier();
    if (_fileLue && _enAttente == 0) {
      unawaited(essayer());
    } else {
      // L'ancien mode reste tant que la file n'est pas vide (l'appareil ne perd pas sa qualité de borne à envoyer).
      _essais = Timer.periodic(intervalle, (_) => unawaited(essayer()));
      unawaited(essayer());
    }
  }

  /// 1.4.3 : efface les modèles d'empreinte des employés (stockage sécurisé), l'état de leur partage (préférences) et
  /// la copie des employés de la borne (SQLite). Idempotent (rien à effacer : sans erreur) ; un échec laisse
  /// [prefNettoyage] posé : nouvel essai au lancement suivant. Jamais bloquant (délai borné), jamais journalisé.
  /// Renvoie vrai si tout est effacé (ou s'il n'y avait rien à faire).
  Future<bool> nettoyer({required bool ancienneBorne}) async {
    SharedPreferences? p;
    try {
      p = await SharedPreferences.getInstance();
    } catch (_) {}
    final enAttente = p?.getBool(prefNettoyage) ?? false;
    if (!ancienneBorne && !enAttente) return true; // installation neuve ou déjà fait : rien
    try {
      await p?.setBool(prefNettoyage, true);
    } catch (_) {}
    var ok = true;
    Future<void> etape(Future<void> Function() f) async {
      try {
        await f().timeout(const Duration(seconds: 5));
      } catch (_) {
        ok = false;
      }
    }

    await etape(_effacerEmpreintes);
    await etape(() async {
      await p?.remove(prefPartageEmpreintes);
    });
    await etape(store.viderEmployes);
    if (ok) {
      try {
        await p?.remove(prefNettoyage);
      } catch (_) {}
    }
    return ok;
  }

  bool _fileLue = false;

  /// La file est-elle lue pour de bon ? (PointageRh.chargerFile ne dit rien d'un échec : relue ici directement.)
  Future<bool> _lireFile(PointageRh rh) async {
    final List<PointageBadge> lue;
    try {
      lue = await store.pointages();
    } catch (_) {
      return false;
    }
    await rh.chargerFile();
    final n = lue.where((p) => p.statut == StatutPointageBadge.enAttente).length;
    return rh.enAttente >= n;
  }

    /// Adresse du serveur déjà vérifiée par l'assistant de la borne (SettingsProvider ne l'enregistre qu'après une
  /// réponse du serveur) : l'espace employé s'ouvre directement sur la connexion, sans redemander le serveur
  /// (« Changer » reste possible sous code administrateur).
  Future<void> _reprendreServeur() async {
    try {
      final p = await SharedPreferences.getInstance();
      if ((p.getString(cleAdresseServeur) ?? '').trim().isNotEmpty && p.getBool(AccueilEmploye.prefServeur) == null) {
        await p.setBool(AccueilEmploye.prefServeur, true);
      }
    } catch (_) {}
  }

  /// Clé de l'adresse du serveur enregistrée par SettingsProvider.saveSettings (lib/providers, inchangé).
  static const cleAdresseServeur = 'local_ip';

  /// Journal en mémoire : jamais enregistré ni affiché (aucune donnée personnelle conservée par la migration).
  final JournalTerminal _journal = JournalTerminal();

  /// Un essai : envoi de la file (si elle n'est pas vide), puis, file vide, fin de la migration.
  Future<void> essayer() async {
    final rh = _rh;
    if (rh == null || _envoi || _terminee) return;
    _envoi = true;
    // File illisible (base occupée…) : rien n'est effacé, nouvel essai à l'intervalle suivant.
    if (!_fileLue) _fileLue = await _lireFile(rh);
    if (!_fileLue) {
      _envoi = false;
      return;
    }
    try {
      // Heure du serveur fausse (423, Prestige Mobile 5.5.0) : comme la borne, aucune écriture rejouée pendant le
      // blocage, seulement GET v1/horloge/public ; envoi dès la correction.
      if (rh.enAttente > 0 && HorlogeServeur.instance.bloquee) await _verifierHorloge();
      if (rh.enAttente > 0 && !HorlogeServeur.instance.bloquee) await rh.envoyer();
    } catch (_) {
      // Jamais bloquant : la file reste, nouvel essai à l'intervalle suivant.
    }
    _enAttente = rh.enAttente;
    if (_enAttente == 0) {
      try {
        // Registre des photos lu avant (le lancement le lit sans l'attendre).
        await photos?.registre.charger();
        await rh.envoyerPhotos();
      } catch (_) {}
      await _terminer(effacerIdentite: true);
    } else {
      _notifier();
    }
    _envoi = false;
  }

  Future<void> _terminer({required bool effacerIdentite, String? ancienMode}) async {
    _essais?.cancel();
    _essais = null;
    if (effacerIdentite) await coffre.effacer();
    if (effacerIdentite || ancienMode == ModePointage.borne) await ModePointage.remettreEmploye();
    _rh = null;
    _cl?.dispose();
    _cl = null;
    _enAttente = 0;
    _terminee = true;
    _notifier();
  }

  Future<void> _verifierHorloge() async {
    final base = _cl?.identite.serveur;
    if (base == null) return;
    final d = IntercepteurPoste.brancher(Dio(BaseOptions(connectTimeout: const Duration(seconds: 5))));
    try {
      await HorlogeServeur.instance.verifierSiBloquee(d, baseUrl: base);
    } finally {
      d.close(force: true);
    }
  }

  bool _libere = false;
  void _notifier() {
    if (!_libere) notifyListeners();
  }

  @override
  void dispose() {
    _libere = true;
    _essais?.cancel();
    _essais = null;
    super.dispose();
  }
}
