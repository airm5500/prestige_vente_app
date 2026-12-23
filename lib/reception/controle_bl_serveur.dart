// lib/reception/controle_bl_serveur.dart
// 5.7.0 — Contrôle des BL : réglages communs à tous les terminaux (retour du pharmacien du 30/11, demande 75 au
// serveur, docs/serveur/TRANSMISSION_SERVEUR_2026-10-15.md).
//
// Contrat de la demande 75 :
//   GET v1/reception/parametres → "controleBlCentralise": true (capacité) et "comparaisonStockBl": "THEORIQUE"|"MACHINE"
//     (paramètre KEY_BL_COMPARAISON_STOCK : 0 Théorique, 1 Machine) ;
//   GET v1/user/droits → P_BL_MODIFIER_CONTROLE_LIVRAISON (POST v1/commande/item/checked-quantities) et
//     P_BL_MODIFIER_POINTAGE (POST v1/commande/bon/items/checked-quantities), vérifiés par le serveur (403 + msg).
//
// Règles de l'application (tolérante) :
//  - capacité présente : la comparaison suit le serveur ; les deux « Modifier » suivent les droits du profil, DÈS QUE
//    les droits du compte sont connus (lecture réussie de GET v1/user/droits) ; les réglages du terminal sont
//    affichés en lecture seule (« Défini sur le serveur ») ;
//  - capacité absente (ancien serveur), route absente, serveur injoignable, droits pas encore lus : réglages du
//    terminal, inchangés. Aucun droit n'est retiré tant que le serveur n'a pas répondu.
// 5.10.0 (demande 81) : `mouvementsPointageBl: true` dans la même réponse annonce GET v1/commande/bon/{blId}/mouvements
//   (quantités vendue et entrée affichées à côté de la saisie du pointage, lib/reception/mouvements_pointage.dart) ;
//   absente : indicateurs masqués, comme avant.
// 5.19.0 (demande 89) : `explicationsEcarts: true` annonce GET / PUT / DELETE v1/reception/{blId}/explications
//   (explication des écarts du pointage BL gardée sur le serveur) ; absente : explications gardées sur le terminal.
// 5.22.0 (demande 88) : `reservationBl: true` annonce la réservation du BL en pointage (POST v1/reception/{blId}/
//   reservation, DELETE …/presence?appareil=…, 409 BL_OCCUPE à l'écriture des quantités : lib/reception/presence_bl.dart) ;
//   absente : règle 5.17 (présence), comme avant.
// 5.23.0 (demande 89, contrat définitif du 23/12) : SEUL `explicationsEcartsV2: true` annonce les routes des
//   explications ; `explicationsEcarts` (nom de départ, que le serveur n'annonce pas) n'active plus rien. Une lecture déjà en cours est partagée (l'écran du BL l'attend avant
//   sa première vérification) : aucune requête de plus.
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/api/session_expiree.dart';
import 'package:prestige_vente_app/droits/droits_vente.dart';

class ControleBlServeur extends ChangeNotifier {
  ControleBlServeur({DroitsVente? droits}) : _droitsSource = droits;

  static final ControleBlServeur instance = ControleBlServeur();

  static const droitControleLivraison = 'P_BL_MODIFIER_CONTROLE_LIVRAISON';
  static const droitPointageBl = 'P_BL_MODIFIER_POINTAGE';

  /// Libellé des réglages imposés par le serveur.
  static const definiSurServeur = 'Défini sur le serveur';

  /// Droits lus à la connexion : un changement sur le web vaut à la prochaine connexion.
  static const definiDroitProfil = 'Défini sur le serveur (droit du profil, relu à la connexion)';

  final DroitsVente? _droitsSource;
  DroitsVente get _droits => _droitsSource ?? DroitsVente.instance;

  bool _centralise = false;
  String _comparaison = 'theorique';
  bool _mouvements = false;
  bool _explications = false;
  bool _reservation = false;

  /// 5.22.0 (demande 88) : le serveur réserve le BL ouvert en pointage à un seul terminal (`reservationBl: true`).
  bool get reservationBl => _reservation;

  /// 5.19.0 (demande 89) : le serveur garde les explications des écarts du pointage BL ; sinon elles restent sur le
  /// terminal (lib/reception/explications_ecarts.dart). 5.23.0 : vrai seulement avec `explicationsEcartsV2: true`.
  bool get explicationsEcarts => _explications;

  /// 5.23.0 — Même valeur que [explicationsEcarts] (capacité `explicationsEcartsV2`).
  bool get explicationsEcartsV2 => _explications;

  /// Diagnostic (tests) : lectures de GET v1/reception/parametres.
  int lectures = 0;

  /// Le serveur annonce le contrôle des BL centralisé (`controleBlCentralise: true`).
  bool get centralise => _centralise;

  /// 5.10.0 (demande 81) : le serveur donne les quantités vendue et entrée des lignes du pointage BL.
  bool get mouvementsPointage => _mouvements;

  /// Comparaison imposée par le serveur ('theorique' | 'machine'), ou null (réglage du terminal).
  String? get comparaison => _centralise ? _comparaison : null;

  bool? _droit(String d) => _centralise && _droits.connus ? _droits.droits.contains(d) : null;

  /// « Modifier le contrôle livraison » imposé par le profil, ou null (réglage du terminal).
  bool? get modifierControleLivraison => _droit(droitControleLivraison);

  /// « Modifier le pointage BL » imposé par le profil, ou null (réglage du terminal).
  bool? get modifierPointageBl => _droit(droitPointageBl);

  /// Relit GET v1/reception/parametres avec [dio] (client de la session). Jamais d'exception. 404 / 405 / 501 : ancien
  /// serveur (réglages du terminal) ; 401, 5xx, réseau : dernière lecture gardée.
  Future<void> actualiser(Dio dio) async {
    lectures++;
    try {
      final r = await dio.get<dynamic>('/reception/parametres',
          options: Options(
              validateStatus: (_) => true,
              receiveTimeout: const Duration(seconds: 8),
              sendTimeout: const Duration(seconds: 8),
              // Lecture d'information : un 401 ne déclenche jamais de reconnexion.
              extra: {IntercepteurSession.cleRejouee: true}));
      final s = r.statusCode ?? 0;
      final j = r.data;
      if (s == 200 && j is Map) {
        _appliquer(j['controleBlCentralise'] == true, '${j['comparaisonStockBl'] ?? ''}',
            mouvements: j['mouvementsPointageBl'] == true,
            // 5.23.0 : `explicationsEcartsV2` seulement (`explicationsEcarts` seul : rien).
            explications: j['explicationsEcartsV2'] == true,
            reservation: j['reservationBl'] == true);
      } else if (s == 404 || s == 405 || s == 501) {
        _appliquer(false, '', mouvements: false, explications: false, reservation: false);
      }
    } catch (_) {}
  }

  DateTime? _derniere;
  Future<void>? _lectureEnCours;

  /// Relit à l'ouverture des écrans du contrôle des BL et des réglages Stock (client de la session) ; pas plus d'une
  /// fois par [intervalle]. La connexion n'en fait aucune requête de plus. 5.22.0 : une lecture encore en cours est
  /// rendue (sa fin est attendue), sans nouvelle requête.
  Future<void> relire({Dio? dio, Duration intervalle = const Duration(seconds: 60)}) {
    final d = _derniere;
    if (d != null && DateTime.now().difference(d) < intervalle) return _lectureEnCours ?? Future.value();
    _derniere = DateTime.now();
    final f = actualiser(dio ?? DioClient.session);
    _lectureEnCours = f;
    f.whenComplete(() {
      if (identical(_lectureEnCours, f)) _lectureEnCours = null;
    });
    return f;
  }

  void _appliquer(bool centralise, String comparaison, {bool? mouvements, bool? explications, bool? reservation}) {
    final c = comparaison.trim().toUpperCase() == 'MACHINE' ? 'machine' : 'theorique';
    final m = mouvements ?? _mouvements;
    final x = explications ?? _explications;
    final r = reservation ?? _reservation;
    if (centralise == _centralise && c == _comparaison && m == _mouvements && x == _explications && r == _reservation) return;
    _centralise = centralise;
    _comparaison = c;
    _mouvements = m;
    _explications = x;
    _reservation = r;
    notifyListeners();
  }

  /// 5.10.0 : la route des mouvements a répondu 404 / 405 / 501 : plus demandée jusqu'à la prochaine lecture.
  void mouvementsAbsents() {
    if (!_mouvements) return;
    _mouvements = false;
    notifyListeners();
  }

  /// 5.19.0 : les routes de la demande 89 ont répondu 404 / 405 / 501 : explications gardées sur le terminal jusqu'à la
  /// prochaine lecture des paramètres.
  void explicationsAbsentes() {
    if (!_explications) return;
    _explications = false;
    notifyListeners();
  }

  /// Changement de serveur.
  void oublier() {
    _derniere = null;
    _lectureEnCours = null;
    _appliquer(false, '', mouvements: false, explications: false, reservation: false);
  }

  /// Tests : état fixé sans serveur.
  @visibleForTesting
  void fixer(
      {required bool centralise, String comparaison = 'THEORIQUE', bool mouvements = false, bool explications = false, bool reservation = false}) {
    _derniere = DateTime.now();
    _appliquer(centralise, comparaison, mouvements: mouvements, explications: explications, reservation: reservation);
  }
}

/// 5.7.0 : dernier refus 403 du serveur sur une écriture du contrôle des BL (`msg` affiché tel quel), lu une fois.
class RefusControleBl {
  RefusControleBl._();
  static String? _dernier;
  static void noter(String? msg) => _dernier = (msg ?? '').trim().isEmpty ? null : msg!.trim();
  static String? prendre() {
    final m = _dernier;
    _dernier = null;
    return m;
  }
}
