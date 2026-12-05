// lib/horsligne/synchro_officine.dart
// 5.9.0 — Synchronisations des terminaux (transmission du serveur du 05/12/2026, branche PRES-/synchros-terminaux-4a2cfa,
// docs/notices/SYNCHRONISATIONS_TERMINAUX_EQUIPE_MOBILE.md, protocole `synchronisationVersion` 1).
//
// Risque traité : un téléphone saisit hors ligne à l'officine A, se déplace à l'officine B et s'y connecte ; en vidant
// sa file il enregistrerait à B des ventes et des opérations de stock saisies à A (chaque officine a son serveur : la
// clé X-Client-Ref ne protège pas, B ne l'a jamais vue).
//
// Vérifié dans le code du serveur (MobileCapacitesRessource, SynchronisationTerminalFilter, SynchroTerminalRegles,
// MobileSynchronisationRessource) :
//  - GET v1/app-vente/capacites annonce `synchronisation` (bool), `synchronisationVersion` (1) et, seulement si vrai,
//    `officine {id, nom}` (id : 32 hexadécimaux tirés à la migration ; le serveur accepte [A-Za-z0-9-]{1,40} et compare
//    en minuscules ; `nom` peut être null) ;
//  - toute ÉCRITURE (POST, PUT, DELETE, PATCH) portant `X-Officine` ou `X-Saisie-Le` est « venue d'une file » :
//    X-Officine différent (ou mal formé) → 409 {success:false, code:AUTRE_OFFICINE, garder:true, msg, msgAppli,
//    synchronisation:true}, rien d'écrit ; X-Saisie-Le plus ancien que l'âge maximal réglé → 409 {code:TROP_ANCIENNE,
//    garder:false, …}, rien d'écrit ; X-Saisie-Le lu en ISO avec décalage ou en millisecondes ;
//  - POST v1/app-vente/synchronisation/etat {enAttente, plusAncienne?, parType?} : 200 {success, officine{id},
//    memeOfficine} ; 400 REQUETE_INVALIDE ; 404 INDISPONIBLE (ignorés).
//
// Ici :
//  - [noterCapacites] : identité de l'officine lue à chaque lecture des capacités (RoutesAppVente.lireCapacites), gardée
//    sur l'appareil avec l'adresse du serveur (une opération saisie hors ligne après un redémarrage est rattachée à la
//    dernière officine CONNUE de cette adresse, jamais devinée) ; ancien serveur (sans `synchronisation`) : aucune ;
//  - [marqueMiseEnFile] : officine attachée à une opération AU MOMENT où elle est mise en file (null : comme avant) ;
//  - [decision] / [depuisFile] : envoi depuis la file : en-têtes posés seulement si le serveur est compatible ET
//    l'opération porte une officine ; opération d'une autre officine connue : gardée, pas envoyée à ce serveur ;
//  - [IntercepteurSynchro] (posé par avecDeploiement sur tous les clients de Prestige) : ajoute X-Officine, X-Saisie-Le
//    (ISO UTC), X-Officine-Nom (encodé URL), X-Appareil (empreinte de v1/appareil/nom) aux écritures lancées dans
//    [depuisFile] — JAMAIS ailleurs (une opération faite en ligne n'en porte aucun) ; X-Poste et X-Client-Ref sont déjà
//    posés (IntercepteurPoste, files) ;
//  - [refusDe] : lecture des deux refus 409 ;
//  - [annoncer] : état de la file envoyé à chaque connexion (nombres et heures seulement, jamais le contenu).
// Journal : jamais l'identifiant de l'officine, l'empreinte, ni le contenu d'une opération.
import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:prestige_vente_app/api/utilisateur_session.dart' show corpsJson;
import 'package:prestige_vente_app/services/fingerprint_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// En-têtes du protocole (SynchroTerminalRegles du serveur).
const String enteteOfficine = 'X-Officine';
const String enteteSaisieLe = 'X-Saisie-Le';
const String enteteOfficineNom = 'X-Officine-Nom';
const String enteteAppareilSynchro = 'X-Appareil';

/// Codes des deux refus 409 propres aux synchronisations.
const String codeAutreOfficine = 'AUTRE_OFFICINE';
const String codeTropAncienne = 'TROP_ANCIENNE';

/// Version du protocole comprise par l'application.
const int versionSynchronisation = 1;

/// Officine d'une opération (ou du serveur connecté) : identifiant annoncé par le serveur, nom affiché.
@immutable
class OfficineSaisie {
  final String id;
  final String nom;
  const OfficineSaisie({required this.id, this.nom = ''});

  /// Identifiant valable pour le serveur ([A-Za-z0-9-]{1,40}).
  static bool idValide(String? id) => id != null && RegExp(r'^[A-Za-z0-9-]{1,40}$').hasMatch(id.trim());

  /// Même officine (le serveur compare en minuscules).
  bool meme(String? autre) => autre != null && autre.trim().toLowerCase() == id.trim().toLowerCase();

  /// « « Pharmacie … » », ou « une autre officine » sans nom.
  String get libelle => nom.trim().isEmpty ? 'une autre officine' : '« ${nom.trim()} »';

  Map<String, dynamic> toJson() => {'id': id, 'nom': nom};

  static OfficineSaisie? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = '${j['id'] ?? ''}'.trim();
    if (!idValide(id)) return null;
    final n = j['nom'];
    return OfficineSaisie(id: id, nom: n == null ? '' : '$n'.trim());
  }

  @override
  bool operator ==(Object other) => other is OfficineSaisie && other.id == id && other.nom == nom;
  @override
  int get hashCode => Object.hash(id, nom);
}

/// Décision d'envoi d'une opération de la file.
enum DecisionEnvoi {
  /// Serveur ancien (ou inconnu) ou opération sans officine : exactement comme avant, aucun en-tête de plus.
  commeAvant,

  /// Serveur compatible, opération de cette officine : envoi avec les en-têtes.
  avecEntetes,

  /// Opération saisie dans une autre officine (connue) : gardée, pas envoyée à ce serveur.
  autreOfficine,
}

/// Refus 409 d'un envoi depuis la file.
@immutable
class RefusSynchro {
  final String code;

  /// Texte à afficher (`msgAppli`, sinon `msg`) ; jamais journalisé.
  final String message;
  const RefusSynchro(this.code, this.message);

  bool get autreOfficine => code == codeAutreOfficine;
  bool get tropAncienne => code == codeTropAncienne;
}

/// Élément en attente d'une file, pour l'annonce : type (clé du serveur), heure de saisie, officine de saisie.
typedef ElementFileSynchro = ({String type, DateTime saisieLe, String? officineId});

/// Opération sortie de la file par le serveur (TROP_ANCIENNE) : « non enregistrée, à reprendre à la main ».
/// Contenu minimal : type, référence lisible, heure de saisie, officine, motif du serveur, résumé (jamais de client).
@immutable
class OperationNonEnregistree {
  /// « vente:<id> », « stock:<id> », « rh:<id> ».
  final String id;
  final String type;
  final String reference;
  final DateTime saisieLe;
  final String officine;
  final String motif;
  final String resume;
  const OperationNonEnregistree({
    required this.id,
    required this.type,
    required this.reference,
    required this.saisieLe,
    this.officine = '',
    required this.motif,
    this.resume = '',
  });
}

/// Une file de l'application (ventes, stock, pointages RH) vue par les synchronisations.
abstract class SourceFileSynchro implements Listenable {
  /// Éléments en attente d'envoi (file chargée si besoin).
  Future<List<ElementFileSynchro>> elementsEnAttente();

  /// Opérations sorties de la file (TROP_ANCIENNE), pas encore reprises à la main.
  List<OperationNonEnregistree> get nonEnregistrees;

  /// « Reprise à la main » : l'opération quitte la liste (gardée dans l'historique).
  Future<void> marquerReprise(String id);
}

/// En-têtes posés par [IntercepteurSynchro] dans la zone de [SynchroOfficine.depuisFile].
@immutable
class EntetesSynchro {
  final Map<String, String> valeurs;
  const EntetesSynchro(this.valeurs);
}

class SynchroOfficine extends ChangeNotifier {
  SynchroOfficine();

  static SynchroOfficine instance = SynchroOfficine();

  /// Pour les tests : instance neuve.
  @visibleForTesting
  static void reinitialiser() => instance = SynchroOfficine();

  /// Préférence : {serveur, compatible, officine{id, nom}} de la dernière lecture des capacités.
  static const pref = 'synchro_officine_v1';

  /// Clé de zone des en-têtes d'un envoi depuis la file.
  static const Symbol cleZone = #prestigeSynchroFile;

  /// Adresse du serveur courant (posée par HorsLigne.bind) ; null : contrôle d'adresse ignoré (tests).
  String Function()? serveur;

  /// Empreinte de l'appareil (64 hexadécimaux, celle de v1/appareil/nom) ; remplaçable pour les tests.
  Future<String?> Function() empreinte = FingerprintService.empreinteAppareil;

  /// Horloge (tests).
  DateTime Function() maintenant = DateTime.now;

  /// Sources des files (ventes, stock, pointages RH), inscrites au branchement des modules.
  final List<SourceFileSynchro> sources = [];

  void inscrire(SourceFileSynchro s) {
    if (!sources.contains(s)) {
      sources.add(s);
      s.addListener(notifyListeners);
    }
  }

  String? _serveurCapacites;
  bool _compatible = false;
  OfficineSaisie? _officine;
  bool _charge = false;

  /// Dernière réponse de l'annonce : `memeOfficine:false` (la file contient des opérations d'une autre officine).
  bool autreOfficineSignalee = false;

  static String _norme(String s) => s.trim().replaceAll(RegExp(r'/+$'), '');

  bool _memeServeur(String? s) {
    final f = serveur;
    if (f == null) return true;
    final c = _norme(f());
    return s != null && c.isNotEmpty && _norme(s) == c;
  }

  /// Le serveur connecté annonce le protocole (et son officine).
  bool get compatible => _compatible && _officine != null && _memeServeur(_serveurCapacites);

  /// Officine du serveur connecté (null : ancien serveur, ou capacités pas encore lues pour cette adresse).
  OfficineSaisie? get courante => compatible ? _officine : null;

  /// Lit la dernière officine connue (redémarrage de l'application hors ligne).
  Future<void> charger() async {
    if (_charge) return;
    _charge = true;
    try {
      final p = await SharedPreferences.getInstance();
      final s = p.getString(pref);
      if (s == null || s.isEmpty || _serveurCapacites != null) return;
      final j = corpsJson(s);
      if (j == null) return;
      _serveurCapacites = '${j['serveur'] ?? ''}';
      _compatible = j['compatible'] == true;
      _officine = OfficineSaisie.fromJson(j['officine']);
      notifyListeners();
    } catch (_) {}
  }

  /// Capacités lues ([corps] d'une réponse 200 ; {} pour un serveur sans capacités) : officine retenue si le serveur
  /// annonce `synchronisation: true` en version 1 ou plus avec un identifiant valable ; aucune sinon (ancien serveur).
  void noterCapacites(String adresse, Object? corps) {
    final j = corps is Map ? corps : const {};
    final v = j['synchronisationVersion'];
    final version = v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;
    final o = j['synchronisation'] == true && version >= versionSynchronisation ? OfficineSaisie.fromJson(j['officine']) : null;
    final avant = (_serveurCapacites, _compatible, _officine);
    _charge = true;
    _serveurCapacites = adresse;
    _compatible = o != null;
    _officine = o;
    if (avant == (_serveurCapacites, _compatible, _officine)) return;
    autreOfficineSignalee = false;
    notifyListeners();
    unawaited(_enregistrer());
  }

  Future<void> _enregistrer() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(pref, jsonEncode({'serveur': _serveurCapacites ?? '', 'compatible': _compatible, 'officine': _officine?.toJson()}));
    } catch (_) {}
  }

  // ---------------------------------------------------------------------------
  // Mise en file et envoi
  // ---------------------------------------------------------------------------

  /// Officine à attacher à une opération mise en file maintenant (null : serveur ancien ou inconnu → comme avant).
  OfficineSaisie? marqueMiseEnFile() => courante;

  /// Décision d'envoi d'une opération saisie à [officineId] ([refuseePar] : officine qui l'a déjà refusée
  /// AUTRE_OFFICINE).
  DecisionEnvoi decision(String? officineId, {String? refuseePar}) {
    final c = courante;
    if (c == null || officineId == null || officineId.isEmpty) return DecisionEnvoi.commeAvant;
    if (!c.meme(officineId) || c.meme(refuseePar)) return DecisionEnvoi.autreOfficine;
    return DecisionEnvoi.avecEntetes;
  }

  /// L'opération peut partir vers le serveur connecté (sinon : gardée pour son officine).
  bool envoyable(String? officineId, {String? refuseePar}) => decision(officineId, refuseePar: refuseePar) != DecisionEnvoi.autreOfficine;

  /// Identité retenue pour « ne pas relancer vers ce serveur » après un refus AUTRE_OFFICINE.
  String? get identiteRefus => courante?.id;

  String? _empreinte;
  bool _empreinteLue = false;

  Future<String?> _lireEmpreinte() async {
    if (_empreinteLue) return _empreinte;
    try {
      // Future<String?> explicite : un Future<String> refuserait le null du délai dépassé.
      Future<String?> lire() async => await empreinte();
      final e = await lire().timeout(const Duration(seconds: 3), onTimeout: () => null);
      if (e != null && RegExp(r'^[0-9a-fA-F]{12,64}$').hasMatch(e)) _empreinte = e.toLowerCase();
    } catch (_) {}
    _empreinteLue = true;
    return _empreinte;
  }

  /// « 2026-12-05T08:15:30Z » : heure de saisie en UTC, à la seconde.
  static String isoUtc(DateTime d) {
    final u = d.toUtc();
    String z(int v, [int n = 2]) => v.toString().padLeft(n, '0');
    return '${z(u.year, 4)}-${z(u.month)}-${z(u.day)}T${z(u.hour)}:${z(u.minute)}:${z(u.second)}Z';
  }

  /// En-têtes d'une opération de [officine] saisie à [saisieLe] ([appareil] : empreinte, facultative).
  static Map<String, String> entetes(OfficineSaisie officine, DateTime saisieLe, {String? appareil}) => {
        enteteOfficine: officine.id,
        enteteSaisieLe: isoUtc(saisieLe),
        if (officine.nom.trim().isNotEmpty) enteteOfficineNom: Uri.encodeComponent(officine.nom.trim()),
        if (appareil != null && appareil.isNotEmpty) enteteAppareilSynchro: appareil,
      };

  /// Exécute l'envoi [f] d'une opération de la file : avec les en-têtes si [decision] le permet, sinon tel quel.
  Future<T> depuisFile<T>(OfficineSaisie? officine, DateTime saisieLe, Future<T> Function() f) async {
    if (officine == null || decision(officine.id) != DecisionEnvoi.avecEntetes) return f();
    final e = entetes(officine, saisieLe, appareil: await _lireEmpreinte());
    return runZoned(f, zoneValues: {cleZone: EntetesSynchro(e)});
  }

  /// En-têtes de la zone courante (null : opération faite en ligne).
  static Map<String, String>? entetesDeLaZone() {
    final z = Zone.current[cleZone];
    return z is EntetesSynchro ? z.valeurs : null;
  }

  /// Refus 409 AUTRE_OFFICINE / TROP_ANCIENNE (texte, octets ou objet), null sinon.
  static RefusSynchro? refusDe(int? statut, Object? corps) {
    if (statut != 409) return null;
    final j = corpsJson(corps is List<int> ? utf8.decode(corps, allowMalformed: true) : corps);
    if (j == null) return null;
    final code = '${j['code'] ?? ''}';
    if (code != codeAutreOfficine && code != codeTropAncienne) return null;
    final a = '${j['msgAppli'] ?? ''}'.trim();
    final m = a.isNotEmpty ? a : '${j['msg'] ?? j['message'] ?? ''}'.trim();
    return RefusSynchro(
        code,
        m.isNotEmpty
            ? m
            : code == codeAutreOfficine
                ? messageAutreOfficineParDefaut
                : messageTropAncienneParDefaut);
  }

  static const messageAutreOfficineParDefaut =
      'Opération saisie dans une autre officine : elle n\'a pas été enregistrée ici. Elle est gardée et sera envoyée depuis l\'officine où elle a été saisie.';
  static const messageTropAncienneParDefaut =
      'Opération trop ancienne : elle n\'a pas été enregistrée. Reprenez-la à la main.';

  // ---------------------------------------------------------------------------
  // Annonce de la file à la connexion
  // ---------------------------------------------------------------------------

  /// Éléments en attente de toutes les files.
  Future<List<ElementFileSynchro>> elementsEnAttente() async {
    final out = <ElementFileSynchro>[];
    for (final s in List.of(sources)) {
      try {
        out.addAll(await s.elementsEnAttente());
      } catch (_) {}
    }
    return out;
  }

  /// Opérations en attente saisies dans une autre officine que celle du serveur connecté.
  Future<int> enAttenteAutreOfficine() async {
    final c = courante;
    if (c == null) return 0;
    return (await elementsEnAttente()).where((e) => e.officineId != null && !c.meme(e.officineId)).length;
  }

  /// Corps de l'annonce : enAttente (0 compris), plusAncienne (UTC), parType (20 types au plus).
  static Map<String, dynamic> corpsAnnonce(List<ElementFileSynchro> elements) {
    final parType = <String, int>{};
    DateTime? plusAncienne;
    for (final e in elements) {
      parType[e.type] = (parType[e.type] ?? 0) + 1;
      if (plusAncienne == null || e.saisieLe.isBefore(plusAncienne)) plusAncienne = e.saisieLe;
    }
    final types = parType.entries.take(20);
    return {
      'enAttente': elements.length > 100000 ? 100000 : elements.length,
      if (plusAncienne != null) 'plusAncienne': isoUtc(plusAncienne),
      if (types.isNotEmpty) 'parType': {for (final t in types) t.key: t.value},
    };
  }

  /// POST v1/app-vente/synchronisation/etat (serveur compatible seulement) ; [poster] renvoie code et corps.
  /// 400 / 404 / réseau : rien (silencieux). Renvoie true si le serveur a pris l'annonce.
  Future<bool> annoncer(Future<({int status, Object? body})> Function(Map<String, dynamic> corps, Map<String, String> entetes) poster) async {
    final c = courante;
    if (c == null) return false;
    try {
      final corps = corpsAnnonce(await elementsEnAttente());
      final a = await _lireEmpreinte();
      final r = await poster(corps, {enteteOfficine: c.id, if (a != null) enteteAppareilSynchro: a});
      if (r.status != 200) return false;
      final j = corpsJson(r.body);
      final signale = j != null && j['memeOfficine'] == false;
      if (signale != autreOfficineSignalee) {
        autreOfficineSignalee = signale;
        notifyListeners();
      }
      return j != null && j['success'] == true;
    } catch (_) {
      return false;
    }
  }

  /// Opérations non enregistrées (TROP_ANCIENNE) de toutes les files, les plus anciennes d'abord.
  List<OperationNonEnregistree> get nonEnregistrees =>
      [for (final s in sources) ...s.nonEnregistrees]..sort((a, b) => a.saisieLe.compareTo(b.saisieLe));

  Future<void> marquerReprise(String id) async {
    for (final s in List.of(sources)) {
      if (s.nonEnregistrees.any((o) => o.id == id)) await s.marquerReprise(id);
    }
  }
}

/// Ajoute les en-têtes de synchronisation aux ÉCRITURES lancées dans [SynchroOfficine.depuisFile] (rien ailleurs).
class IntercepteurSynchro extends Interceptor {
  static Dio brancher(Dio d) {
    if (!d.interceptors.any((i) => i is IntercepteurSynchro)) d.interceptors.add(IntercepteurSynchro());
    return d;
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    try {
      final e = SynchroOfficine.entetesDeLaZone();
      if (e != null && !const {'GET', 'HEAD', 'OPTIONS'}.contains(options.method.toUpperCase())) {
        for (final x in e.entries) {
          options.headers.putIfAbsent(x.key, () => x.value);
        }
      }
    } catch (_) {}
    handler.next(options);
  }
}
