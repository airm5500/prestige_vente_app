// lib/api/qr_images_modes.dart
// 5.7.0 — Images des QR statiques des modes de règlement (retour du pharmacien du 30/11 : « plus aucun QR »).
//
// Depuis le serveur du 26/11 (journal support J26-7, commit serveur 56e0e1c, fusionné dans l'intégration le 28/11 par
// 3bcae89), `GET v1/modereglement/all` ne porte plus les octets de l'image (`qrCode`) mais son adresse :
// `qrCodeUrl` = « ../api/v1/modereglement/{id du mode}/qrcode?v=<taille> » (null sans QR). L'image est servie par
// `GET v1/modereglement/{id}/qrcode` (image/png, cache privé 24 h, 404 sans image, 401 sans session :
// ModeReglementRessource.qrCode). L'adresse est relative à une page du web (« ../api/v1/… ») : elle est ramenée à
// la racine de l'API de l'application (`…/api/v1`), puis lue avec le client de la session (mêmes cookies, mêmes
// intercepteurs). Adresse inattendue : route par l'id du mode.
//
// - cache en mémoire par (serveur, id du mode, v) : une image n'est lue qu'une fois par session et par version ;
// - 404 = pas de QR, retenu ; réponse qui n'est pas une image (signature) ou panne : pas de QR cette fois, relue plus tard ;
// - lectures en parallèle, [parallele] au plus ;
// - jamais d'octet d'image ni d'adresse dans un journal.
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:prestige_vente_app/api/models/payment_method_qr.dart';

class QrImagesModes {
  QrImagesModes._();

  /// Lectures simultanées au plus.
  static int parallele = 3;

  /// Attente maximale d'une image (réponse coupée au milieu, réseau qui ne répond plus) : au-delà, pas de QR cette
  /// fois (relu plus tard) ; la liste des modes n'attend jamais davantage.
  static Duration delaiMax = const Duration(seconds: 20);

  /// Images connues : clé (serveur|mode|v) → octets, ou null (pas de QR sur le serveur).
  static final Map<String, Uint8List?> _cache = {};

  /// Diagnostic (tests) : images demandées au serveur.
  static int lectures = 0;

  /// Déconnexion, changement de serveur, tests.
  static void oublier() {
    _cache.clear();
    lectures = 0;
  }

  /// Chemin relatif à la racine de l'API (`/modereglement/{id}/qrcode`) et paramètre `v` de [m] ; null : pas d'image
  /// à lire.
  static ({String chemin, Map<String, String> query})? cheminDe(PaymentMethodQr m) {
    final url = (m.qrCodeUrl ?? '').trim();
    if (url.isEmpty) return null;
    Uri? u;
    try {
      u = Uri.parse(url);
    } catch (_) {
      u = null;
    }
    final query = <String, String>{...?u?.queryParameters};
    final p = u?.path ?? '';
    const repere = 'api/v1/';
    final i = p.indexOf(repere);
    if (i >= 0) {
      final reste = p.substring(i + repere.length);
      if (RegExp(r'^modereglement/[^/]+/qrcode$').hasMatch(reste)) return (chemin: '/$reste', query: query);
    }
    // Forme inattendue : route de l'image par l'id du mode (jamais une adresse d'un autre serveur).
    final id = m.modeId.trim();
    if (id.isEmpty) return null;
    return (chemin: '/modereglement/${Uri.encodeComponent(id)}/qrcode', query: query);
  }

  static String _cle(Dio dio, ({String chemin, Map<String, String> query}) c) => '${dio.options.baseUrl}|${c.chemin}|${c.query['v'] ?? ''}';

  /// Liste [modes] dont les images annoncées par adresse sont lues (les modes déjà pourvus d'octets — ancien serveur —
  /// sont rendus tels quels). Jamais d'exception.
  static Future<List<PaymentMethodQr>> completer(Dio dio, List<PaymentMethodQr> modes) async {
    final aLire = <int>[for (var i = 0; i < modes.length; i++) if (modes[i].imageALire && cheminDe(modes[i]) != null) i];
    if (aLire.isEmpty) return modes;
    final out = List<PaymentMethodQr>.of(modes);
    var prochain = 0;
    Future<void> travailleur() async {
      while (prochain < aLire.length) {
        final i = aLire[prochain++];
        out[i] = out[i].avecImage(await _image(dio, out[i]));
      }
    }

    await Future.wait([for (var k = 0; k < parallele.clamp(1, aLire.length); k++) travailleur()]);
    return out;
  }

  static Future<Uint8List?> _image(Dio dio, PaymentMethodQr m) async {
    final c = cheminDe(m);
    if (c == null) return null;
    final cle = _cle(dio, c);
    if (_cache.containsKey(cle)) return _cache[cle];
    try {
      lectures++;
      final r = await dio
          .get<List<int>>(
            c.chemin,
            queryParameters: c.query.isEmpty ? null : c.query,
            options: Options(responseType: ResponseType.bytes, receiveTimeout: delaiMax),
          )
          .timeout(delaiMax);
      final b = r.data;
      final image = r.statusCode == 200 && b != null && estImage(b, r.headers.value('content-type')) ? Uint8List.fromList(b) : null;
      // Une réponse qui n'est pas une image (page d'un proxy, réponse tronquée) n'est pas retenue : relue plus tard.
      if (image != null) _cache[cle] = image;
      return image;
    } on DioException catch (e) {
      // 404 : pas d'image sur le serveur (retenu). Autre (réseau, 401, 5xx) : pas de QR cette fois, relu plus tard.
      if (e.response?.statusCode == 404) _cache[cle] = null;
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Octets d'une image (PNG, JPEG, GIF, WebP, BMP), reconnue à sa signature (le type annoncé ne suffit pas : une
  /// réponse tronquée ou la page d'un proxy n'est jamais affichée comme un QR).
  static bool estImage(List<int> b, String? type) {
    if (b.isEmpty) return false;
    bool debut(List<int> sig) => b.length >= sig.length && Iterable<int>.generate(sig.length).every((i) => b[i] == sig[i]);
    if (debut(const [0x89, 0x50, 0x4E, 0x47]) || debut(const [0xFF, 0xD8, 0xFF]) || debut(const [0x47, 0x49, 0x46]) || debut(const [0x42, 0x4D])) {
      return true;
    }
    return debut(const [0x52, 0x49, 0x46, 0x46]) && b.length > 12 && b[8] == 0x57 && b[9] == 0x45;
  }
}
