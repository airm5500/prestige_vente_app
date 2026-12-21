// lib/messagerie/messagerie_service.dart
// 5.16.0 — État de la messagerie de l'application (une instance) : disponibilité, profil, pastille, conversations,
// alertes (bandeaux), messages non envoyés et brouillons.
//
// MODE COMPATIBLE (serveur actuel, `profil` sans `version` ≥ 1) — obligatoire tant que le lot serveur S1 n'est pas
// livré :
//  - jamais `a-signaler` : sur ce serveur, il marque les messages « signalés » et volerait le toast du poste web ;
//  - non-lus et nouveaux messages : `GET conversations` toutes les 15 s au premier plan et au retour au premier plan ;
//    pastille = somme des `nonLus` ; un nouveau message = `nonLus` d'une conversation qui augmente depuis le tour
//    précédent (le premier tour après la connexion ne fait qu'afficher la pastille) ;
//  - session absente (`deconnecte:true`, 401) : interrogation arrêtée, reprise à la connexion suivante ;
//  - aucun envoi automatique (pas d'anti-doublon côté serveur) : un échec réseau laisse le message « Non envoyé »
//    (Renvoyer / Modifier / Supprimer à la main) ; X-Client-Ref est envoyé quand même (clé fixée à la saisie, gardée
//    au renvoi).
// SERVEUR VERSION ≥ 1 (`profil.version`, ou `messagerieVersion` des capacités) : `a-signaler?canal=mobile` (alerte
// propre au téléphone, extrait du message), fil par pages de 50 (`limite` / `avant`), messages en échec réseau « En
// attente d'envoi » renvoyés tout seuls avec la même clé. (`depuis` et `non-lus` : points d'extension, pas de copie
// locale des fils dans ce lot.)
//
// Présent seulement dans Prestige Mobile ([activerMessagerie], appelé par lib/main.dart) : jamais dans Prestige
// Pointage ni dans PrestigePOS, jamais pendant que la borne est ouverte ([BorneLauncher.bornesOuvertes]).
// Le texte d'un message n'est JAMAIS journalisé (ni journal du terminal, ni rapport d'erreur, ni annonce).
import 'dart:async';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:prestige_vente_app/borne/borne_launcher.dart';
import 'package:prestige_vente_app/horsligne/routes_app_vente.dart';
import 'package:prestige_vente_app/messagerie/messagerie_api.dart';
import 'package:prestige_vente_app/messagerie/messagerie_modeles.dart';
import 'package:prestige_vente_app/messagerie/messagerie_stockage.dart';
import 'package:uuid/uuid.dart';

/// Disponibilité de la messagerie pour la session en cours.
enum EtatMessagerie {
  /// Pas encore lue (ou serveur injoignable au moment de la lecture).
  inconnu,

  /// Serveur sans messagerie (404 sur `profil`, ou capacités `messagerie:false`) : entrée de menu masquée.
  absente,

  /// Profil lu : entrée de menu affichée.
  disponible,

  /// Session absente : interrogation arrêtée jusqu'à la connexion suivante.
  sessionAbsente,
}

/// Alerte affichée dans le bandeau (P1).
@immutable
class AlerteMsg {
  final int numero;
  final String avec;
  final String nom;

  /// Nombre de nouveaux messages de ce collègue depuis l'alerte.
  final int nombre;

  /// Extrait du message (serveur version ≥ 1, ou `extrait` des conversations) ; null : aucun texte.
  final String? extrait;

  const AlerteMsg({required this.numero, required this.avec, required this.nom, required this.nombre, this.extrait});

  /// Texte du bandeau : « Awa : Il reste du… » avec un extrait, sinon « Awa : 2 nouveaux messages ».
  String get texte {
    final e = extrait;
    if (e != null && e.isNotEmpty) return '$nom : $e';
    return '$nom : ${nombre > 1 ? '$nombre nouveaux messages' : 'nouveau message'}';
  }
}

/// Résultat d'un envoi.
sealed class ResultatEnvoi {
  const ResultatEnvoi();
}

class EnvoiAccepte extends ResultatEnvoi {
  final int destinataires;
  final String groupe;
  const EnvoiAccepte(this.destinataires, this.groupe);
}

/// Refus du serveur (ou du contrôle local) : rien n'est envoyé, le texte reste dans la saisie.
class EnvoiRefuse extends ResultatEnvoi {
  final String message;
  const EnvoiRefuse(this.message);
}

/// Échec réseau ou session absente : le message reste sur l'écran, « Non envoyé » (ou « En attente d'envoi »).
class EnvoiNonEnvoye extends ResultatEnvoi {
  final MessageNonEnvoye message;
  const EnvoiNonEnvoye(this.message);
}

class MessagerieService extends ChangeNotifier with WidgetsBindingObserver {
  MessagerieService({StockageMessagerie? stockage}) : stockage = stockage ?? StockageMessagerie();

  /// Instance de l'application (remplaçable dans les tests).
  static MessagerieService instance = MessagerieService();

  /// Intervalle d'interrogation au premier plan.
  static Duration intervalle = const Duration(seconds: 15);

  /// Messagerie autorisée dans cette application (Prestige Mobile) ; faux ailleurs.
  bool activee = false;

  final StockageMessagerie stockage;

  /// Empreinte de l'appareil (X-Appareil des routes de la version ≥ 1) ; null : aucun en-tête.
  Future<String?> Function()? empreinte;

  MessagerieApi? _api;
  Dio Function()? _dio;
  String? _serveur;
  String? _compte;
  String? _officine;

  EtatMessagerie _etat = EtatMessagerie.inconnu;
  EtatMessagerie get etat => _etat;

  /// Entrée de menu « Messages » affichée.
  bool get disponible => _etat == EtatMessagerie.disponible && activee && !borneOuverte;

  /// La borne est ouverte sur cet appareil : rien de la messagerie n'est affiché ni interrogé.
  bool get borneOuverte => BorneLauncher.bornesOuvertes.value > 0;

  ProfilMessagerie? _profil;
  ProfilMessagerie? get profil => _profil;

  int _version = 0;

  /// Version des évolutions du serveur (0 : mode compatible).
  int get version => _version;
  bool get modeCompatible => _version < 1;

  MessagerieApi? get api => _api;

  /// Pastille : nombre de messages non lus.
  final ValueNotifier<int> nonLus = ValueNotifier<int>(0);

  List<ConversationMsg> _conversations = const [];
  List<ConversationMsg> get conversations => _conversations;
  bool _conversationsLues = false;
  bool get conversationsLues => _conversationsLues;

  /// État du tour précédent (mode compatible) : null avant le premier tour de la session.
  Map<String, int>? _precedent;

  /// Bandeaux à afficher (le plus récent en dernier).
  final ValueNotifier<List<AlerteMsg>> alertes = ValueNotifier<List<AlerteMsg>>(const []);
  int _numero = 0;

  /// Fil affiché à l'écran (identifiant du collègue) : ses nouveaux messages rechargent le fil au lieu d'une alerte.
  String? filVisible;

  /// Augmente à chaque changement d'un fil (nouveau message reçu, envoi) : le fil affiché se recharge.
  final ValueNotifier<int> revisionFils = ValueNotifier<int>(0);

  DonneesMessagerie _local = DonneesMessagerie();

  Timer? _minuterie;
  bool _premierPlan = true;
  bool _observe = false;
  Future<void>? _tourEnCours;

  /// Diagnostic (tests) : tours d'interrogation faits.
  int tours = 0;

  // ---------------------------------------------------------------------------
  // Démarrage / arrêt
  // ---------------------------------------------------------------------------

  /// Session ouverte (Prestige Mobile, hors borne) : profil lu, puis interrogation au premier plan.
  Future<void> demarrer({required Dio Function() dio, required String serveur, required String compte, String? officine}) async {
    if (!activee || borneOuverte || compte.isEmpty) return;
    final meme = _serveur == serveur && _compte == compte;
    if (meme && _etat == EtatMessagerie.disponible) {
      _relancerMinuterie();
      return;
    }
    if (!meme) _oublierSession();
    _serveur = serveur;
    _compte = compte;
    _officine = officine;
    _dio = dio;
    _api = MessagerieApi(dio, empreinte: () async => await empreinte?.call());
    if (!_observe) {
      WidgetsBinding.instance.addObserver(this);
      _observe = true;
    }
    final annonce = AnnonceMessagerie.pour(serveur);
    if (annonce.annoncee == false) {
      _changerEtat(EtatMessagerie.absente);
      return;
    }
    final r = await _api!.profil();
    if (_compte != compte || _serveur != serveur) return; // session changée pendant la lecture
    switch (r) {
      case MsgOk(:final valeur):
        _profil = valeur;
        _version = valeur.version > annonce.version ? valeur.version : annonce.version;
        _local = await stockage.lire(serveur: serveur, compte: compte, officine: officine);
        _changerEtat(EtatMessagerie.disponible);
        await rafraichir();
        _relancerMinuterie();
      case MsgAbsente():
        _changerEtat(EtatMessagerie.absente);
      case MsgSessionAbsente():
        _sessionAbsente();
      default:
        _changerEtat(EtatMessagerie.inconnu); // nouvel essai au retour au premier plan ou à la connexion suivante
    }
  }

  /// Fin de session (déconnexion, session expirée) : interrogation arrêtée, rien d'affiché. [notifier] faux : écrans
  /// en cours de fermeture (application fermée), personne à prévenir.
  void arreter({bool notifier = true}) {
    _minuterie?.cancel();
    _minuterie = null;
    if (!notifier) {
      _etat = EtatMessagerie.inconnu;
      _api = null;
      _serveur = null;
      _compte = null;
      return;
    }
    _oublierSession();
    _changerEtat(EtatMessagerie.inconnu);
  }

  /// Déconnexion ou changement de compte (§ 4 P7) : tout ce que la messagerie garde sur l'appareil est effacé.
  Future<void> effacerLocal() async {
    _local = DonneesMessagerie();
    arreter();
    await stockage.effacer();
  }

  void _oublierSession() {
    _profil = null;
    _version = 0;
    _api = null;
    _dio = null;
    _serveur = null;
    _compte = null;
    _officine = null;
    _conversations = const [];
    _conversationsLues = false;
    _precedent = null;
    _local = DonneesMessagerie();
    nonLus.value = 0;
    alertes.value = const [];
    filVisible = null;
  }

  void _sessionAbsente() {
    _minuterie?.cancel();
    _minuterie = null;
    _changerEtat(EtatMessagerie.sessionAbsente);
    alertes.value = const [];
  }

  void _changerEtat(EtatMessagerie e) {
    if (_etat == e) return;
    _etat = e;
    notifyListeners();
  }

  /// La borne s'ouvre (ou se ferme) : interrogation suspendue (ou reprise).
  void borneChangee() {
    if (borneOuverte) {
      _minuterie?.cancel();
      _minuterie = null;
      alertes.value = const [];
    } else {
      _relancerMinuterie();
    }
    notifyListeners();
  }

  void _relancerMinuterie() {
    _minuterie?.cancel();
    _minuterie = null;
    if (!disponible || !_premierPlan) return;
    _minuterie = Timer.periodic(intervalle, (_) => rafraichir());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _premierPlan = true;
      if (_etat == EtatMessagerie.disponible) {
        unawaited(rafraichir());
        _relancerMinuterie();
      } else if (_etat == EtatMessagerie.inconnu && _dio != null && _serveur != null && _compte != null) {
        // Profil non lu (serveur injoignable) : nouvel essai.
        final d = _dio!;
        final s = _serveur!, c = _compte!, o = _officine;
        unawaited(demarrer(dio: d, serveur: s, compte: c, officine: o));
      }
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden || state == AppLifecycleState.detached) {
      _premierPlan = false;
      _minuterie?.cancel();
      _minuterie = null;
    }
  }

  @visibleForTesting
  void reinitialiserPourTests() {
    _minuterie?.cancel();
    _minuterie = null;
    if (_observe) {
      WidgetsBinding.instance.removeObserver(this);
      _observe = false;
    }
    _oublierSession();
    _etat = EtatMessagerie.inconnu;
    _premierPlan = true;
    tours = 0;
    activee = false;
  }

  // ---------------------------------------------------------------------------
  // Interrogation
  // ---------------------------------------------------------------------------

  /// Un tour : mode compatible → `conversations` ; version ≥ 1 → `a-signaler?canal=mobile` (+ file renvoyée).
  /// Un tour déjà en cours est partagé (jamais deux requêtes en même temps).
  Future<void> rafraichir() {
    final api = _api;
    if (api == null || !disponible) return Future.value();
    return _tourEnCours ??= _tour(api).whenComplete(() => _tourEnCours = null);
  }

  /// Durée maximale d'un tour : au-delà, le tour suivant peut repartir (jamais d'interrogation bloquée).
  static const Duration tourMax = Duration(seconds: 60);

  Future<void> _tour(MessagerieApi api) async {
    tours++;
    try {
      await (modeCompatible ? _tourCompatible(api) : _tourVersion1(api)).timeout(tourMax);
    } on TimeoutException {
      // réseau bloqué : la pastille reste, nouvel essai au tour suivant
    }
  }

  Future<void> _tourCompatible(MessagerieApi api) async {
    final compte = _compte;
    final r = await api.conversations();
    if (compte != _compte) return;
    switch (r) {
      case MsgOk(:final valeur):
        _appliquerConversations(valeur, alerter: true);
      case MsgSessionAbsente():
        _sessionAbsente();
      default:
        break; // réseau : pastille gardée, nouvel essai au tour suivant
    }
  }

  void _appliquerConversations(List<ConversationMsg> liste, {required bool alerter}) {
    final avant = _precedent;
    final nouvelles = <AlerteMsg>[];
    var filChange = false;
    if (avant != null) {
      for (final c in liste) {
        final delta = c.nonLus - (avant[c.avec] ?? 0);
        if (delta <= 0) continue;
        if (c.avec == filVisible) {
          filChange = true;
        } else if (alerter) {
          nouvelles.add(AlerteMsg(numero: ++_numero, avec: c.avec, nom: c.nom, nombre: delta, extrait: c.extrait));
        }
      }
    }
    _precedent = {for (final c in liste) c.avec: c.nonLus};
    _conversations = liste;
    _conversationsLues = true;
    nonLus.value = liste.fold<int>(0, (s, c) => s + c.nonLus);
    if (nouvelles.isNotEmpty) _ajouterAlertes(nouvelles);
    if (filChange) revisionFils.value++;
    notifyListeners();
  }

  Future<void> _tourVersion1(MessagerieApi api) async {
    final compte = _compte;
    final r = await api.aSignalerMobile();
    if (compte != _compte) return;
    switch (r) {
      case MsgOk(:final valeur):
        nonLus.value = valeur.nonLus;
        final nouvelles = <AlerteMsg>[];
        var filChange = false;
        for (final m in valeur.messages) {
          if (m.de == filVisible) {
            filChange = true;
          } else {
            nouvelles.add(AlerteMsg(numero: ++_numero, avec: m.de, nom: m.deNom, nombre: 1, extrait: m.extrait));
          }
        }
        if (nouvelles.isNotEmpty) _ajouterAlertes(nouvelles);
        if (filChange) revisionFils.value++;
        notifyListeners();
        await _renvoyerFileAuto();
      case MsgSessionAbsente():
        _sessionAbsente();
      default:
        break;
    }
  }

  /// Conversations relues (écran E1 ouvert, tirer pour actualiser) : sans alerte (la pastille suit).
  Future<ReponseMsg<List<ConversationMsg>>?> chargerConversations() async {
    final api = _api;
    if (api == null || !disponible) return null;
    final compte = _compte;
    final r = await api.conversations();
    if (compte != _compte) return null;
    switch (r) {
      case MsgOk(:final valeur):
        if (modeCompatible) {
          // Les alertes restent celles du tour régulier : l'état précédent est mis à jour sans alerter.
          _appliquerConversations(valeur, alerter: _precedent != null);
        } else {
          _conversations = valeur;
          _conversationsLues = true;
          notifyListeners();
        }
      case MsgSessionAbsente():
        _sessionAbsente();
      default:
        break;
    }
    return r;
  }

  // ---------------------------------------------------------------------------
  // Alertes (bandeaux)
  // ---------------------------------------------------------------------------

  void _ajouterAlertes(List<AlerteMsg> nouvelles) {
    final l = List<AlerteMsg>.of(alertes.value);
    for (final n in nouvelles) {
      final i = l.indexWhere((a) => a.avec == n.avec);
      if (i >= 0) {
        final a = l.removeAt(i);
        l.add(AlerteMsg(numero: a.numero, avec: a.avec, nom: n.nom, nombre: a.nombre + n.nombre, extrait: n.extrait ?? a.extrait));
      } else {
        l.add(n);
      }
    }
    alertes.value = l;
  }

  /// Bandeau fermé (croix, durée écoulée, ou toucher qui ouvre le fil).
  void fermerAlerte(int numero) => alertes.value = [for (final a in alertes.value) if (a.numero != numero) a];

  /// Toutes les alertes d'un collègue (son fil s'ouvre).
  void fermerAlertesDe(String avec) => alertes.value = [for (final a in alertes.value) if (a.avec != avec) a];

  void fermerToutesAlertes() => alertes.value = const [];

  // ---------------------------------------------------------------------------
  // Fil : lecture, marquage lu
  // ---------------------------------------------------------------------------

  /// Fil avec [avec] : serveur actuel → 500 derniers ; version ≥ 1 → 50 par page ([avant] : page précédente).
  Future<ReponseMsg<PageFil>?> lireFil(String avec, {String? avant}) async {
    final api = _api;
    if (api == null) return null;
    final r = modeCompatible ? await api.fil(avec) : await api.fil(avec, limite: 50, avant: avant);
    if (r is MsgSessionAbsente) _sessionAbsente();
    return r;
  }

  /// Marque lus les messages reçus de [avec] RÉELLEMENT affichés ([ids]) ; pastille mise à jour.
  Future<void> marquerLus(String avec, List<String> ids) async {
    final api = _api;
    if (api == null || ids.isEmpty) return;
    final compte = _compte;
    final r = await api.lus(avec, ids);
    if (compte != _compte) return;
    switch (r) {
      case MsgOk(:final valeur):
        nonLus.value = valeur;
        fermerAlertesDe(avec);
        if (_precedent != null) {
          // Conversations relues au tour suivant ; la pastille suit tout de suite la réponse du serveur.
          unawaited(chargerConversations());
        }
      case MsgSessionAbsente():
        _sessionAbsente();
      default:
        break;
    }
  }

  // ---------------------------------------------------------------------------
  // Envoi, messages non envoyés, brouillons
  // ---------------------------------------------------------------------------

  /// Nouvelle clé X-Client-Ref (fixée à la saisie).
  static String nouvelleRef() => 'MSG-${const Uuid().v4()}';

  /// Messages non envoyés pour [cle] (« u:<id> » / « g:<id> »), du plus ancien au plus récent.
  List<MessageNonEnvoye> nonEnvoyes(String cle) => [for (final m in _local.file) if (m.cle == cle) m];

  /// Tous les messages non envoyés de ce compte sur ce serveur.
  List<MessageNonEnvoye> get tousNonEnvoyes => List.unmodifiable(_local.file);

  /// Envoi de [texte] à [cle]. [ref] : clé d'un message déjà saisi (renvoi) ; sinon une nouvelle clé.
  Future<ResultatEnvoi> envoyer({required String cle, required String nom, required String texte, String? ref}) async {
    final refus = refusTexteLocal(texte);
    if (refus != null) return EnvoiRefuse(refus);
    final cleRef = ref ?? nouvelleRef();
    final existant = _local.file.where((m) => m.ref == cleRef).firstOrNull;
    final saisie = existant ?? MessageNonEnvoye(ref: cleRef, cle: cle, nom: nom, texte: texte, saisieLe: clock.now());
    final api = _api;
    if (api == null) return EnvoiNonEnvoye(await _garder(saisie.copie(auto: false)));
    final r = await api.envoyer(destinataire: cle, texte: texte, clientRef: cleRef);
    switch (r) {
      case MsgOk(:final valeur):
        _local.file.removeWhere((m) => m.ref == cleRef);
        _local.brouillons.remove(cle);
        await _enregistrer();
        revisionFils.value++;
        unawaited(rafraichir());
        return EnvoiAccepte(valeur.destinataires, valeur.groupe);
      case MsgRefus(:final message):
        // Refus métier : rien n'est envoyé ; le message sort de la file (le texte revient dans la saisie).
        _local.file.removeWhere((m) => m.ref == cleRef);
        await _enregistrer();
        return EnvoiRefuse(message);
      case MsgInterdit(:final message):
        _local.file.removeWhere((m) => m.ref == cleRef);
        await _enregistrer();
        return EnvoiRefuse(message);
      case MsgSessionAbsente():
        _sessionAbsente();
        return EnvoiNonEnvoye(await _garder(saisie.copie(auto: false)));
      case MsgAbsente():
        return EnvoiNonEnvoye(await _garder(saisie.copie(auto: false)));
      case MsgErreur():
      case MsgReseau():
        // Serveur actuel : pas d'anti-doublon → jamais d'envoi automatique ; version ≥ 1 : renvoyé tout seul.
        return EnvoiNonEnvoye(await _garder(saisie.copie(auto: !modeCompatible)));
    }
  }

  Future<MessageNonEnvoye> _garder(MessageNonEnvoye m) async {
    final i = _local.file.indexWhere((x) => x.ref == m.ref);
    if (i >= 0) {
      _local.file[i] = m;
    } else {
      _local.file.add(m);
    }
    await _enregistrer();
    notifyListeners();
    return m;
  }

  /// « Supprimer » (ou « Modifier » : le texte revient dans la saisie, une nouvelle clé sera tirée).
  Future<void> retirerNonEnvoye(String ref) async {
    _local.file.removeWhere((m) => m.ref == ref);
    await _enregistrer();
    notifyListeners();
  }

  /// Version ≥ 1 : messages « En attente d'envoi » renvoyés dans l'ordre de saisie, avec la même clé.
  Future<void> _renvoyerFileAuto() async {
    if (modeCompatible) return;
    for (final m in List.of(_local.file.where((m) => m.auto))) {
      final r = await envoyer(cle: m.cle, nom: m.nom, texte: m.texte, ref: m.ref);
      if (r is EnvoiRefuse) {
        // Refusé (groupe supprimé, session d'un autre compte) : « Non envoyé », gardé à l'écran avec le motif.
        await _garder(m.copie(auto: false, motif: r.message));
      }
      if (r is EnvoiNonEnvoye) break; // toujours pas de réseau : on attend le tour suivant
    }
  }

  String brouillon(String cle) => _local.brouillons[cle]?.texte ?? '';

  /// Brouillon de [cle] gardé (chiffré) ; vide : retiré.
  Future<void> enregistrerBrouillon(String cle, String texte) async {
    if (texte.trim().isEmpty) {
      if (_local.brouillons.remove(cle) == null) return;
    } else {
      _local.brouillons[cle] = (texte: texte, le: clock.now());
    }
    await _enregistrer();
  }

  Future<void> _enregistrer() async {
    final s = _serveur, c = _compte;
    if (s == null || c == null) return;
    await stockage.ecrire(serveur: s, compte: c, officine: _officine, d: _local);
  }
}
