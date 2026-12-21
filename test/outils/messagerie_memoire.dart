// Client Dio EN MÉMOIRE relié au faux serveur de la messagerie (test/outils/faux_serveur_messagerie.dart) pour les tests
// d'écrans : les VRAIES routes et le VRAI décodage de MessagerieApi, sans socket ni session (compte : caisse.demo).
// Données fictives uniquement.
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:prestige_vente_app/messagerie/messagerie_service.dart';
import 'package:prestige_vente_app/messagerie/messagerie_stockage.dart';

import 'faux_serveur_messagerie.dart';
import 'faux_serveur_prestige.dart';

class AdaptateurMessagerie implements HttpClientAdapter {
  final FauxServeurMessagerie m;
  final List<RequestOptions> recues = [];

  /// Coupure : aucune réponse (erreur de connexion).
  bool coupe = false;
  AdaptateurMessagerie(this.m);

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    recues.add(options);
    final octets = <int>[];
    if (requestStream != null) {
      await for (final c in requestStream) {
        octets.addAll(c);
      }
    }
    if (coupe || (m.envoiCoupe && options.path.endsWith('/envoyer'))) {
      throw DioException.connectionError(requestOptions: options, reason: 'coupure fictive');
    }
    final route = options.uri.path.split('/messages-internes/').last;
    final q = options.uri.queryParameters;
    final corps = octets.isEmpty ? <String, dynamic>{} : Map<String, dynamic>.from(jsonDecode(utf8.decode(octets)) as Map);
    const moi = FauxServeurMessagerie.moi;
    Object? rep;
    var statut = 200;
    if (m.absente) {
      statut = 404;
      rep = '<html>404</html>';
    } else if (m.deconnecte) {
      rep = {'success': false, 'deconnecte': true, 'message': 'Vous êtes déconnecté.'};
    } else {
      switch ('${options.method} $route') {
        case 'GET profil':
          rep = {'success': true, 'moi': moi, 'nom': m.nomDe(moi), 'voitTout': false, 'tachesDroit': false, 'duree': m.duree, if (m.version >= 1) 'version': m.version};
        case 'GET destinataires':
          rep = m.destinataires(moi, q['query']);
        case 'GET conversations':
          rep = m.conversations(moi);
        case 'GET fil':
          rep = (q['avec'] ?? '').isEmpty
              ? FauxServeurMessagerie.echec('Choisissez un collègue.')
              : m.fil(moi, q['avec']!, limite: int.tryParse(q['limite'] ?? ''), avant: q['avant']);
        case 'POST envoyer':
          final ref = '${options.headers['X-Client-Ref'] ?? ''}';
          if (m.version >= 1 && ref.isNotEmpty && m.clientRefs.containsKey(ref)) {
            rep = m.clientRefs[ref];
          } else {
            final r = m.envoyer(moi, corps['destinataire'] as String?, corps['texte'] as String?);
            if (m.version >= 1 && ref.isNotEmpty && r['success'] == true) m.clientRefs[ref] = r;
            rep = r;
          }
        case 'POST lus':
          final ids = corps['ids'] is List ? [for (final x in corps['ids'] as List) '$x'] : null;
          rep = (ids?.length ?? 0) > 500 ? FauxServeurMessagerie.echec('Demande illisible.') : m.lus(moi, '${corps['avec']}', ids);
        case 'GET a-signaler':
          rep = {'success': true, 'duree': m.duree, 'messages': m.messagesASignaler(moi, mobile: m.version >= 1 && q['canal'] == 'mobile'), 'nonLus': m.nonLusDe(moi)};
        default:
          statut = 404;
          rep = '<html>404</html>';
      }
    }
    m.appels.add('${options.method} $route');
    final texte = rep is String ? rep : jsonEncode(rep);
    return ResponseBody.fromString(texte, statut, headers: {
      Headers.contentTypeHeader: [rep is String ? 'text/html; charset=utf-8' : 'application/json; charset=utf-8'],
    });
  }

  @override
  void close({bool force = false}) {}
}

/// Faux serveur prêt (collègues fictifs Koffi et Inès), client Dio en mémoire et service démarré (coffre en mémoire).
class BancMessagerie {
  final FauxServeurMessagerie m;
  final AdaptateurMessagerie adaptateur;
  final Dio dio;
  final CoffreMemoire coffre = CoffreMemoire();
  late final MessagerieService service;

  static const koffi = 'U-koffi';
  static const ines = 'U-ines';

  BancMessagerie._(this.m, this.adaptateur, this.dio);

  factory BancMessagerie() {
    final m = FauxServeurMessagerie(FauxServeurPrestige())
      ..collegue(koffi, 'Koffi Exemple')
      ..collegue(ines, 'Inès Fictive');
    final a = AdaptateurMessagerie(m);
    // Décodage JSON sur place (pas d'isolat au-delà de 50 Ko : le temps des tests de widgets est simulé).
    final dio = Dio(BaseOptions(baseUrl: 'http://messagerie.test/prestige/api/v1'))
      ..httpClientAdapter = a
      ..transformer = FusedTransformer();
    final b = BancMessagerie._(m, a, dio);
    b.service = MessagerieService(stockage: StockageMessagerie(coffre: b.coffre))..activee = true;
    return b;
  }

  Future<void> demarrer() => service.demarrer(dio: () => dio, serveur: dio.options.baseUrl, compte: FauxServeurMessagerie.moi);
}
