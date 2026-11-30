// lib/prestigepointage/employe/session_employe.dart
// Prestige Pointage 1.3.0 — TÉLÉPHONE DE L'EMPLOYÉ (retour du pharmacien du 30/11 : « une application de pointage
// seule, installée sur le téléphone de chaque employé, juste pour pointer »).
//
// L'employé se connecte avec SES identifiants Prestige (POST v1/user/auth, session de l'application comme Prestige
// Mobile), puis pointe pour SON compte par les routes de la demande 51 (serveur RhRessource, sans droit RH
// particulier, 401 sans session) :
//   GET  v1/rh/moi             → compte, employé rattaché, droits.pointage (KEY_RH_MOBILE_POINTAGE), pointage.qr / gps ;
//   POST v1/rh/moi/pointages   → {sens?, code?} + X-Client-Ref (même clé = même réponse, un seul pointage) ; l'heure
//                                est TOUJOURS celle du serveur ; refus {success:false, message} ; 423 horlogeBloquee
//                                (heure du serveur fausse) : `msgAppli` affiché (demande 73) ;
//   GET  v1/rh/moi/pointages   → mes pointages des 16 dernières heures (heure HH:mm, sens, source).
// L'heure du serveur affichée vient de l'en-tête HTTP `Date` de ses réponses (aucune route de plus).
//
// Envoi sans réponse (réseau coupé) : le pointage reste EN ATTENTE sur le téléphone avec sa clé X-Client-Ref et il est
// renvoyé automatiquement avec la MÊME clé (jamais deux pointages). Le serveur date le pointage à la réception (la
// route n'accepte pas d'heure du téléphone) : l'attente est donc limitée à [attenteMax] et l'écran le dit ; au-delà,
// le pointage est abandonné avec un message (« pointez à nouveau »). Le refus 423 (heure du serveur fausse) garde le
// pointage en attente, comme les files de l'application (même clé, renvoyé après correction).
//
// Mot de passe : « Rester connecté sur ce téléphone » (coché par défaut) le garde dans le stockage sécurisé
// d'Android (Keystore), seulement pour rouvrir la session expirée ; jamais journalisé ; effacé à la déconnexion.
import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/api/utilisateur_session.dart';
import 'package:prestige_vente_app/rh/mobile_api.dart';
import 'package:prestige_vente_app/rh/rh_models.dart';
import 'package:prestige_vente_app/serveur/horloge_serveur.dart';
import 'package:prestige_vente_app/serveur/panne_serveur.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Identifiants gardés (« Rester connecté sur ce téléphone »).
abstract class CoffreEmploye {
  Future<({String login, String motDePasse})?> lire();
  Future<void> ecrire(String login, String motDePasse);
  Future<void> effacer();
}

class CoffreEmployeSecurise implements CoffreEmploye {
  static const _cle = 'prestigepointage_employe_v1';
  final FlutterSecureStorage _s;
  const CoffreEmployeSecurise([this._s = const FlutterSecureStorage(aOptions: AndroidOptions(encryptedSharedPreferences: true))]);

  @override
  Future<({String login, String motDePasse})?> lire() async {
    try {
      final v = await _s.read(key: _cle);
      if (v == null || v.isEmpty) return null;
      final j = jsonDecode(v);
      if (j is! Map || '${j['l'] ?? ''}'.isEmpty) return null;
      return (login: '${j['l']}', motDePasse: '${j['m'] ?? ''}');
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> ecrire(String login, String motDePasse) async {
    try {
      await _s.write(key: _cle, value: jsonEncode({'l': login, 'm': motDePasse}));
    } catch (_) {}
  }

  @override
  Future<void> effacer() async {
    try {
      await _s.delete(key: _cle);
    } catch (_) {}
  }
}

/// Pointage envoyé sans réponse, gardé pour être renvoyé avec la même clé.
class PointageEnAttente {
  final String cle;
  final SensPointage sens;
  final DateTime tapeA;
  final String? code;
  final String? motif;
  const PointageEnAttente({required this.cle, required this.sens, required this.tapeA, this.code, this.motif});

  PointageEnAttente avecMotif(String? m) => PointageEnAttente(cle: cle, sens: sens, tapeA: tapeA, code: code, motif: m);

  Map<String, dynamic> toJson() => {'cle': cle, 'sens': sens.code, 'tapeA': tapeA.toIso8601String(), if (code != null) 'code': code, if (motif != null) 'motif': motif};

  static PointageEnAttente? fromJson(Object? o) {
    if (o is! Map) return null;
    final sens = sensDepuisCode(o['sens']);
    final t = DateTime.tryParse('${o['tapeA'] ?? ''}');
    final cle = '${o['cle'] ?? ''}';
    if (sens == null || t == null || cle.isEmpty) return null;
    return PointageEnAttente(cle: cle, sens: sens, tapeA: t, code: o['code'] == null ? null : '${o['code']}', motif: o['motif'] == null ? null : '${o['motif']}');
  }
}

/// Transport de la session de l'employé : `v1/rh/<chemin>`, cookies de la session, en-têtes X-Poste et
/// X-Prestige-Utilisateur, X-Client-Ref ; lit l'heure du serveur (en-tête Date).
class TransportSessionEmploye implements TransportSession {
  final Dio dio;
  final void Function(DateTime heureServeur) surHeure;
  TransportSessionEmploye(this.dio, this.surHeure);

  @override
  Future<ReponseHttp> envoyer(String methode, String chemin, {Map<String, dynamic>? corps, String? clientRef}) async {
    try {
      final r = await dio.request<String>('/rh/$chemin',
          data: corps == null ? null : jsonEncode(corps),
          options: Options(method: methode, headers: {
            if (corps != null) 'Content-Type': 'application/json',
            if (clientRef != null) 'X-Client-Ref': clientRef,
          }));
      if (reponseIndisponible(r)) throw const MobileHorsLigne(PanneServeur.indisponible);
      SessionEmploye.lireDate(r.headers.value('date'), surHeure);
      Map<String, dynamic>? body;
      try {
        final o = jsonDecode(r.data ?? '');
        if (o is Map) body = Map<String, dynamic>.from(o);
      } catch (_) {}
      return (status: r.statusCode ?? 0, body: body);
    } on DioException catch (e) {
      if (e.response == null) throw MobileHorsLigne(panneDe(e) ?? PanneServeur.injoignable);
      if (reponseIndisponible(e.response)) throw const MobileHorsLigne(PanneServeur.indisponible);
      return (status: e.response?.statusCode ?? 0, body: null);
    }
  }
}

/// v1/mobile n'est pas utilisé par le téléphone de l'employé (session de l'application seulement).
class _SansVoieJeton implements TransportMobile {
  @override
  Future<ReponseHttp> envoyer(String methode, String chemin, {Map<String, dynamic>? corps, String? jeton}) async => (status: 404, body: null);
}

/// État de l'écran de l'employé.
enum EtatEmploye { connexion, pret }

/// Résultat d'un appui sur « Pointer ».
class IssuePointage {
  final bool ok;
  final bool enAttente;
  final String message;
  const IssuePointage(this.ok, this.message, {this.enAttente = false});
}

class SessionEmploye extends ChangeNotifier {
  SessionEmploye({required this.baseUrl, CoffreEmploye? coffre, DateTime Function()? horloge, this.attenteMax = const Duration(minutes: 30)})
      : coffre = coffre ?? const CoffreEmployeSecurise(),
        _maintenant = horloge ?? DateTime.now;

  /// Racine de l'API (…/api/v1).
  final String Function() baseUrl;
  final CoffreEmploye coffre;
  final DateTime Function() _maintenant;

  /// Au-delà, un pointage sans réponse est abandonné (le serveur le daterait à sa réception).
  final Duration attenteMax;

  static const prefAttente = 'prestigepointage_employe_attente_v1';
  static const prefLogin = 'prestigepointage_employe_login_v1';

  Dio? _dio;
  String _base = '';
  Dio get dio {
    final b = baseUrl();
    if (_dio == null || b != _base) {
      _base = b;
      final d = Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 10),
        sendTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 20),
        validateStatus: (_) => true,
        responseType: ResponseType.plain,
      ));
      d.interceptors.add(CookieManager(DioClient.cookieJar));
      IntercepteurUtilisateur.brancher(d);
      avecDeploiement(d);
      d.options.baseUrl = b;
      _dio = d;
      _api = null;
    }
    return _dio!;
  }

  MobileApi? _api;
  MobileApi get api => _api ??= MobileApi(
        transport: _SansVoieJeton(),
        coffre: CoffreJetonMemoire(),
        appareil: () => '',
        nomAppareil: () => '',
        transportSession: TransportSessionEmploye(dio, _noterHeure),
      );

  // --- heure du serveur -------------------------------------------------------------------
  Duration? _ecartServeur;

  /// Heure du serveur (en-tête Date de sa dernière réponse, avancée avec l'horloge du téléphone) ; null : inconnue.
  DateTime? get heureServeur => _ecartServeur == null ? null : _maintenant().add(_ecartServeur!);

  void _noterHeure(DateTime serveur) => _ecartServeur = serveur.difference(_maintenant());

  static void lireDate(String? date, void Function(DateTime) f) {
    if (date == null || date.isEmpty) return;
    try {
      f(HttpDateLecture.lire(date).toLocal());
    } catch (_) {}
  }

  // --- état ------------------------------------------------------------------------------
  EtatEmploye _etat = EtatEmploye.connexion;
  EtatEmploye get etat => _etat;

  SessionMobile? _moi;
  SessionMobile? get moi => _moi;

  List<PointageMobile> _pointages = const [];
  List<PointageMobile> get pointages => _pointages;

  PointageEnAttente? _attente;
  PointageEnAttente? get attente => _attente;

  String _login = '';
  String get login => _login;

  bool _occupe = false;
  bool get occupe => _occupe;

  /// Sens proposé par le gros bouton : départ si le dernier pointage (16 h) est une entrée, sinon arrivée.
  SensPointage get sensPropose {
    final a = _attente;
    if (a != null) return a.sens.inverse;
    for (final p in _pointages.reversed) {
      if (p.sens != null) return p.sens == SensPointage.entree ? SensPointage.sortie : SensPointage.entree;
    }
    return SensPointage.entree;
  }

  void _occ(bool v) {
    _occupe = v;
    notifyListeners();
  }

  /// Ouverture de l'application : identifiant mémorisé, pointage en attente, reconnexion si le mot de passe est gardé.
  Future<void> demarrer() async {
    try {
      final p = await SharedPreferences.getInstance();
      _login = p.getString(prefLogin) ?? '';
      final a = p.getString(prefAttente);
      _attente = a == null ? null : PointageEnAttente.fromJson(jsonDecode(a));
    } catch (_) {}
    final c = await coffre.lire();
    if (c != null && c.motDePasse.isNotEmpty) {
      _login = c.login;
      try {
        await connexion(c.login, c.motDePasse, garder: true);
      } catch (_) {}
    }
    notifyListeners();
  }

  /// Connexion avec les identifiants de l'employé ; null = connecté, sinon message.
  Future<String?> connexion(String login, String motDePasse, {bool garder = true}) async {
    final l = login.trim();
    if (l.isEmpty || motDePasse.isEmpty) return 'Saisissez votre identifiant et votre mot de passe Prestige.';
    _occ(true);
    try {
      await DioClient.cookieJar.deleteAll();
      UtilisateurSession.id = null;
      final Response<String> r;
      try {
        r = await dio.post<String>('/user/auth', data: jsonEncode({'login': l, 'password': motDePasse}), options: Options(contentType: 'application/json'));
      } on DioException catch (e) {
        return MessagesServeur.message(panneDe(e) ?? PanneServeur.injoignable);
      }
      if (reponseIndisponible(r)) return MessagesServeur.indisponible;
      Map<String, dynamic>? j;
      try {
        final o = jsonDecode(r.data ?? '');
        if (o is Map) j = Map<String, dynamic>.from(o);
      } catch (_) {}
      if (r.statusCode != 200 || j == null || j['success'] != true) {
        final m = '${j?['msg'] ?? j?['message'] ?? ''}'.trim();
        return m.isEmpty ? 'Identifiant ou mot de passe incorrect.' : m;
      }
      lireDate(r.headers.value('date'), _noterHeure);
      final id = '${j['str_USER_ID'] ?? ''}'.trim(); // même champ que Prestige Mobile (User.fromJson)
      UtilisateurSession.id = id.isEmpty ? null : id;
      _login = l;
      try {
        final p = await SharedPreferences.getInstance();
        await p.setString(prefLogin, l);
      } catch (_) {}
      if (garder) {
        await coffre.ecrire(l, motDePasse);
      } else {
        await coffre.effacer();
      }
      // Routes de la demande 51 (pointage sous la session) : obligatoires pour le téléphone de l'employé.
      final bool voie;
      try {
        voie = await api.sonderSession();
      } on MobileHorsLigne catch (e) {
        return e.texte;
      }
      if (!voie) {
        return 'Ce serveur Prestige ne permet pas encore de pointer avec le téléphone de l\'employé (routes v1/rh/moi absentes) : '
            'demandez la mise à jour du serveur.';
      }
      _moi = api.session;
      _etat = EtatEmploye.pret;
      await actualiser();
      unawaited(renvoyerAttente());
      return null;
    } finally {
      _occ(false);
    }
  }

  /// Relit le compte et les pointages des 16 dernières heures (jamais d'exception).
  Future<void> actualiser() async {
    try {
      _moi = await api.moi();
      _pointages = await api.mesPointages();
    } on MobileSessionExpiree {
      if (!await _reouvrir()) return;
      try {
        _moi = await api.moi();
        _pointages = await api.mesPointages();
      } catch (_) {}
    } catch (_) {
      // Réseau : dernière lecture gardée.
    }
    notifyListeners();
  }

  /// Session expirée : reconnexion avec le mot de passe gardé ; sinon retour à la connexion.
  Future<bool> _reouvrir() async {
    final c = await coffre.lire();
    if (c != null && c.motDePasse.isNotEmpty) {
      final m = await connexion(c.login, c.motDePasse, garder: true);
      if (m == null) return true;
    }
    _etat = EtatEmploye.connexion;
    notifyListeners();
    return false;
  }

  /// Appui sur le gros bouton : envoie le pointage [sens] (code du QR de l'officine si elle l'exige). Toujours une
  /// issue avec un message : jamais d'appui sans réaction.
  Future<IssuePointage> pointer(SensPointage sens, {String? code}) async {
    if (_occupe) return const IssuePointage(false, 'Envoi en cours, patientez…');
    if (_attente != null) {
      return IssuePointage(false, 'Un pointage (${_attente!.sens.label.toLowerCase()}) attend encore l\'envoi : il part dès que le réseau revient.', enAttente: true);
    }
    final a = PointageEnAttente(cle: MobileApi.nouvelleCle(), sens: sens, tapeA: _maintenant(), code: code);
    return _envoyer(a);
  }

  Future<IssuePointage> _envoyer(PointageEnAttente a, {bool deuxieme = false}) async {
    _occ(true);
    try {
      final ResultatMobile<PointageAccepte> r;
      try {
        r = await api.pointer(sens: a.sens, code: a.code, clientRef: a.cle);
      } on MobileHorsLigne catch (e) {
        await _garder(a.avecMotif(e.texte));
        return IssuePointage(false, '${e.texte} Pointage gardé : il sera envoyé dès que le serveur répond (heure retenue : celle de la réception par Prestige).', enAttente: true);
      } on MobileSessionExpiree {
        if (!deuxieme && await _reouvrir()) return await _envoyer(a, deuxieme: true);
        await _garder(a.avecMotif('Session expirée'));
        return const IssuePointage(false, 'Session expirée : reconnectez-vous. Le pointage sera envoyé après la connexion.', enAttente: true);
      } on MobileIndisponible {
        return const IssuePointage(false, MobileIndisponible.message);
      }
      if (r.ok) {
        await _garder(null);
        final v = r.valeur!;
        await actualiser();
        return IssuePointage(true, v.message);
      }
      final m = r.refus!;
      // 423 : heure du serveur fausse : gardé (même clé), comme les files de l'application.
      if (HorlogeServeur.instance.bloquee || m == messageHorlogeParDefaut) {
        await _garder(a.avecMotif(m));
        return IssuePointage(false, m, enAttente: true);
      }
      await _garder(null);
      return IssuePointage(false, m);
    } finally {
      _occ(false);
    }
  }

  /// Renvoie le pointage en attente (même clé). Plus de [attenteMax] : abandonné, message. null : rien à faire.
  Future<IssuePointage?> renvoyerAttente() async {
    final a = _attente;
    if (a == null || _occupe || _etat != EtatEmploye.pret) return null;
    if (_maintenant().difference(a.tapeA) > attenteMax) {
      await _garder(null);
      return IssuePointage(false,
          'Le pointage de ${_hm(a.tapeA)} n\'a pas pu être envoyé à temps (réseau) : il n\'est PAS enregistré. Pointez à nouveau.');
    }
    return _envoyer(a);
  }

  Future<void> _garder(PointageEnAttente? a) async {
    _attente = a;
    notifyListeners();
    try {
      final p = await SharedPreferences.getInstance();
      if (a == null) {
        await p.remove(prefAttente);
      } else {
        await p.setString(prefAttente, jsonEncode(a.toJson()));
      }
    } catch (_) {}
  }

  /// Déconnexion : session fermée, mot de passe effacé (l'identifiant reste proposé). Un pointage en attente est
  /// abandonné (il appartient à ce compte).
  Future<void> deconnecter() async {
    try {
      await dio.post<String>('/user/logout');
    } catch (_) {}
    await coffre.effacer();
    await DioClient.cookieJar.deleteAll();
    UtilisateurSession.id = null;
    await _garder(null);
    _moi = null;
    _pointages = const [];
    _etat = EtatEmploye.connexion;
    notifyListeners();
  }

  static String _hm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

/// Lecture d'une date HTTP (RFC 1123, « Mon, 30 Nov 2026 08:02:00 GMT »).
class HttpDateLecture {
  HttpDateLecture._();
  static const _mois = {'Jan': 1, 'Feb': 2, 'Mar': 3, 'Apr': 4, 'May': 5, 'Jun': 6, 'Jul': 7, 'Aug': 8, 'Sep': 9, 'Oct': 10, 'Nov': 11, 'Dec': 12};
  static DateTime lire(String s) {
    final m = RegExp(r'(\d{1,2}) (\w{3}) (\d{4}) (\d{2}):(\d{2}):(\d{2})').firstMatch(s);
    if (m == null) throw const FormatException('date HTTP');
    return DateTime.utc(int.parse(m[3]!), _mois[m[2]!] ?? (throw const FormatException('mois')), int.parse(m[1]!), int.parse(m[4]!), int.parse(m[5]!), int.parse(m[6]!));
  }
}
