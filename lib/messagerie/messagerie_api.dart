// lib/messagerie/messagerie_api.dart
// 5.16.0 — Client des routes v1/messages-internes (session habituelle : cookie JSESSIONID du client Dio partagé,
// en-tête X-Prestige-Utilisateur et 409 « session changée » posés par les intercepteurs globaux).
//
// Lecture des réponses (vérifiée contre MessagesInternesRessource.java, branche recette du 16/12) :
//  - 200 {success:true, …} → [MsgOk] ;
//  - 200 {success:false, deconnecte:true} (session absente sur ces routes, au lieu d'un 401) et 401 / 403 « Veuillez
//    vous connecter » du filtre → [MsgSessionAbsente], JAMAIS un succès. L'intercepteur de session de l'application
//    (lib/api/session_expiree.dart) traite les deux de la même façon : reconnexion silencieuse et requête rejouée une
//    fois, sinon retour à l'écran de connexion ;
//  - 200 {success:false, interdit:true, message} ou 403 → [MsgInterdit] (ne déconnecte pas) ;
//  - 200 {success:false, message} → [MsgRefus] (message du serveur affiché tel quel) ;
//  - 404 / 405 / 501 → [MsgAbsente] (serveur sans messagerie) ;
//  - pas de réponse → [MsgReseau].
//
// L'expéditeur n'est JAMAIS envoyé : le serveur prend l'utilisateur de la session. Le texte d'un message n'est
// jamais journalisé ni recopié dans un message d'erreur.
import 'package:dio/dio.dart';
import 'package:prestige_vente_app/messagerie/messagerie_modeles.dart';

/// En-tête anti-doublon (table mobile_client_ref du serveur), envoyé à chaque envoi.
const String enteteClientRefMsg = 'X-Client-Ref';

/// En-tête d'appareil (serveur version ≥ 1 : signalement propre au téléphone, 401 au lieu de `deconnecte`).
const String enteteAppareilMsg = 'X-Appareil';

/// Préfixe des routes (relatif à l'adresse v1 du client Dio).
const String routeMessagerie = '/messages-internes';

sealed class ReponseMsg<T> {
  const ReponseMsg();
}

class MsgOk<T> extends ReponseMsg<T> {
  final T valeur;
  const MsgOk(this.valeur);
}

/// Refus métier : message du serveur tel quel.
class MsgRefus<T> extends ReponseMsg<T> {
  final String message;
  const MsgRefus(this.message);
}

/// Droit manquant (ne déconnecte pas).
class MsgInterdit<T> extends ReponseMsg<T> {
  final String message;
  const MsgInterdit(this.message);
}

/// Session absente (401, 403 « Veuillez vous connecter », ou 200 `deconnecte:true`).
class MsgSessionAbsente<T> extends ReponseMsg<T> {
  const MsgSessionAbsente();
}

/// Route absente : serveur sans messagerie.
class MsgAbsente<T> extends ReponseMsg<T> {
  const MsgAbsente();
}

/// Aucune réponse du serveur (réseau).
class MsgReseau<T> extends ReponseMsg<T> {
  const MsgReseau();
}

/// Autre erreur (code inattendu, réponse illisible).
class MsgErreur<T> extends ReponseMsg<T> {
  final String message;
  const MsgErreur(this.message);
}

/// Résultat d'un envoi accepté.
typedef EnvoiMsg = ({String id, int destinataires, String groupe});

/// Réponse de `a-signaler?canal=mobile` (version ≥ 1).
typedef SignalementMsg = ({List<SignalMsg> messages, int nonLus, int duree});

/// Page d'un fil (version ≥ 1 : `avant` / `limite`) ; `complet` : plus rien avant.
typedef PageFil = ({List<MessageFil> messages, String nomAvec, bool complet});

class MessagerieApi {
  final Dio Function() _dio;

  /// Empreinte de l'appareil (X-Appareil), envoyée seulement au serveur version ≥ 1.
  final Future<String?> Function()? empreinte;

  MessagerieApi(this._dio, {this.empreinte});

  static const _illisible = 'Réponse du serveur illisible : réessayez.';

  Options _options({Map<String, String>? entetes}) => Options(validateStatus: (_) => true, headers: entetes);

  /// Le corps est-il le refus « session absente » propre à ces routes ?
  static bool estDeconnecte(Object? corps) => corps is Map && corps['deconnecte'] == true;

  Future<ReponseMsg<T>> _appel<T>(Future<Response<dynamic>> Function(Dio d, Options o) requete, T Function(Map corps) lire,
      {Map<String, String>? entetes}) async {
    try {
      final r = await requete(_dio(), _options(entetes: entetes));
      return lireReponse(r.statusCode ?? 0, r.data, lire);
    } on DioException catch (e) {
      final r = e.response;
      if (r != null) return lireReponse(r.statusCode ?? 0, r.data, lire);
      return MsgReseau<T>();
    } catch (_) {
      return MsgErreur<T>(_illisible);
    }
  }

  /// Interprétation d'une réponse (publique pour les tests).
  static ReponseMsg<T> lireReponse<T>(int code, Object? corps, T Function(Map corps) lire) {
    if (code == 401 || (code == 403 && corps is String && corps.toLowerCase().contains('vous connecter'))) return MsgSessionAbsente<T>();
    if (estDeconnecte(corps)) return MsgSessionAbsente<T>();
    if (code == 404 || code == 405 || code == 501) return MsgAbsente<T>();
    final message = corps is Map ? '${corps['message'] ?? corps['msg'] ?? ''}'.trim() : '';
    if (code == 403 || (corps is Map && corps['interdit'] == true)) {
      return MsgInterdit<T>(message.isEmpty ? 'Accès refusé.' : message);
    }
    if (code == 409) return MsgErreur<T>(message.isEmpty ? 'Session d\'un autre compte : rien n\'a été envoyé.' : message);
    if (code != 200) return MsgErreur<T>('Erreur du serveur (code $code) : réessayez.');
    if (corps is! Map) return MsgErreur<T>(_illisible);
    if (corps['success'] == false) return MsgRefus<T>(message.isEmpty ? 'Le serveur a refusé : rien n\'a été modifié.' : message);
    try {
      return MsgOk<T>(lire(corps));
    } catch (_) {
      return MsgErreur<T>(_illisible);
    }
  }

  static List<Map> _data(Map c) => [for (final x in (c['data'] as List? ?? const [])) if (x is Map) x];

  Future<ReponseMsg<ProfilMessagerie>> profil() =>
      _appel((d, o) => d.get('$routeMessagerie/profil', options: o), ProfilMessagerie.depuis);

  Future<ReponseMsg<List<DestinataireMsg>>> destinataires(String recherche) => _appel(
      (d, o) => d.get('$routeMessagerie/destinataires', queryParameters: {'query': recherche.trim()}, options: o),
      (c) => [for (final x in _data(c)) DestinataireMsg.depuis(x)]);

  Future<ReponseMsg<List<ConversationMsg>>> conversations() =>
      _appel((d, o) => d.get('$routeMessagerie/conversations', options: o), (c) => [for (final x in _data(c)) ConversationMsg.depuis(x)]);

  /// Fil avec [avec]. Serveur actuel : les 500 derniers, sans pagination. Version ≥ 1 : [limite] et [avant].
  Future<ReponseMsg<PageFil>> fil(String avec, {int? limite, String? avant}) => _appel(
      (d, o) => d.get('$routeMessagerie/fil', queryParameters: {'avec': avec, if (limite != null) 'limite': limite, if (avant != null) 'avant': avant}, options: o),
      (c) {
        final l = [for (final x in _data(c)) MessageFil.depuis(x)];
        return (messages: l, nomAvec: '${c['nomAvec'] ?? ''}', complet: limite == null || l.length < limite);
      });

  /// Envoi à « u:<id> » ou « g:<id> ». [clientRef] : clé fixée à la saisie, gardée au renvoi.
  Future<ReponseMsg<EnvoiMsg>> envoyer({required String destinataire, required String texte, required String clientRef}) => _appel(
      (d, o) => d.post('$routeMessagerie/envoyer', data: {'destinataire': destinataire, 'texte': texte}, options: o),
      (c) => (id: '${c['id'] ?? ''}', destinataires: (c['destinataires'] as num?)?.toInt() ?? 0, groupe: '${c['groupe'] ?? ''}'),
      entetes: {enteteClientRefMsg: clientRef});

  /// Marque lus les messages reçus de [avec] parmi [ids] (ceux réellement affichés, 500 au plus).
  Future<ReponseMsg<int>> lus(String avec, List<String> ids) => _appel(
      (d, o) => d.post('$routeMessagerie/lus', data: {'avec': avec, 'ids': ids.take(500).toList()}, options: o),
      (c) => (c['nonLus'] as num?)?.toInt() ?? 0);

  // --- Serveur version ≥ 1 (lot serveur S1, § 6.2 / 6.3) ---

  Future<Map<String, String>> _appareil() async {
    try {
      final e = await empreinte?.call();
      return e == null || e.isEmpty ? const {} : {enteteAppareilMsg: e};
    } catch (_) {
      return const {};
    }
  }

  /// Messages à signaler SUR CE TÉLÉPHONE (sans toucher au toast du poste) et nombre de non-lus.
  Future<ReponseMsg<SignalementMsg>> aSignalerMobile() async => _appel(
      (d, o) => d.get('$routeMessagerie/a-signaler', queryParameters: {'canal': 'mobile'}, options: o),
      (c) => (
            messages: [for (final x in (c['messages'] as List? ?? const [])) if (x is Map) SignalMsg.depuis(x)],
            nonLus: (c['nonLus'] as num?)?.toInt() ?? 0,
            duree: (c['duree'] as num?)?.toInt() ?? 45,
          ),
      entetes: await _appareil());

  /// Nombre de non-lus seulement (rien n'est marqué signalé).
  Future<ReponseMsg<int>> nonLus() => _appel((d, o) => d.get('$routeMessagerie/non-lus', options: o), (c) => (c['nonLus'] as num?)?.toInt() ?? 0);
}


/// Chemin d'une route de la messagerie (pour l'intercepteur de session).
bool routeDeMessagerie(String chemin) => chemin.contains('$routeMessagerie/');
