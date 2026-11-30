// lib/api/models/payment_method_qr.dart
// 20/10/2025 02:40
// 5.6.0 — QR statique d'un mode de règlement (GET v1/modereglement/all, ModeReglementTDO du serveur) :
//  - [id] = `typeReglementId` (sinon `id`) : c'est l'identifiant des modes de /common/reglement (lgTYPEREGLEMENTID),
//    donc celui de l'encaissement ; [modeId] = `id` du mode (lgMODEREGLEMENTID), gardé pour la correspondance de repli ;
//  - `qrCode` : tableau d'octets (org.json : octets SIGNÉS, -128..127, ramenés à 0..255), ou texte base64 (data URI
//    comprise) ; vide ou illisible = pas de QR (jamais d'exception : un mode illisible ne fait plus perdre les autres).
// 5.7.0 — serveur du 26/11 (journal support J26-7, commit serveur 56e0e1c, intégration 3bcae89 du 28/11) : la liste
//  ne porte PLUS les octets (`qrCode` absent) mais `qrCodeUrl` = « ../api/v1/modereglement/{id du mode}/qrcode?v=<taille> »
//  (null sans QR) ; l'image est lue à part (lib/api/qr_images_modes.dart) puis rangée dans [qrCode]. Les deux formes
//  sont lues : ancien serveur (octets) et nouveau (adresse).
import 'dart:convert';
import 'dart:typed_data';

class PaymentMethodQr {
  final String id; // Cet ID correspond au typeReglementId (sinon id du mode)
  final String name;
  final Uint8List? qrCode;

  /// Identifiant du mode de règlement (lgMODEREGLEMENTID) ; '' si absent.
  final String modeId;

  /// 5.7.0 : adresse de l'image du QR (serveur du 26/11), telle que donnée par le serveur ; null : pas de QR annoncé.
  final String? qrCodeUrl;

  PaymentMethodQr({
    required this.id,
    required this.name,
    this.qrCode,
    this.modeId = '',
    this.qrCodeUrl,
  });

  /// QR annoncé par l'adresse mais image pas encore lue.
  bool get imageALire => qrCode == null && (qrCodeUrl ?? '').trim().isNotEmpty;

  /// Copie avec l'image lue.
  PaymentMethodQr avecImage(Uint8List? image) => PaymentMethodQr(id: id, name: name, qrCode: image ?? qrCode, modeId: modeId, qrCodeUrl: qrCodeUrl);

  /// Octets de l'image d'un champ `qrCode` du serveur ; null : absent, vide ou illisible.
  static Uint8List? octetsQr(Object? v) {
    try {
      if (v is List) {
        if (v.isEmpty) return null;
        final out = Uint8List(v.length);
        for (var i = 0; i < v.length; i++) {
          final e = v[i];
          if (e is! num) return null;
          out[i] = e.toInt() & 0xFF;
        }
        return out;
      }
      if (v is String) {
        var t = v.trim();
        if (t.isEmpty) return null;
        final virgule = t.indexOf(',');
        if (t.startsWith('data:') && virgule > 0) t = t.substring(virgule + 1);
        final b = base64.decode(base64.normalize(t.replaceAll(RegExp(r'\s'), '')));
        return b.isEmpty ? null : b;
      }
    } catch (_) {
      // illisible : pas de QR
    }
    return null;
  }

  static String _texte(Object? v) => v == null ? '' : '$v'.trim();

  factory PaymentMethodQr.fromJson(Map<String, dynamic> json) {
    final type = _texte(json['typeReglementId']);
    final mode = _texte(json['id']);
    return PaymentMethodQr(
      // On utilise "typeReglementId" comme ID unique (celui de /common/reglement)
      id: type.isNotEmpty ? type : mode,
      name: _texte(json['name']),
      qrCode: octetsQr(json['qrCode']),
      modeId: mode,
      qrCodeUrl: _texte(json['qrCodeUrl']).isEmpty || _texte(json['qrCodeUrl']) == 'null' ? null : _texte(json['qrCodeUrl']),
    );
  }
}

/// 5.6.0 — QR statique configuré pour le mode d'encaissement [methodId] (lgTYPEREGLEMENTID de /common/reglement).
/// Correspondance par type de règlement, puis par id du mode ; parmi plusieurs modes du même type, celui qui A un QR
/// (l'ordre du serveur — tri par nom — ne décide plus). Listes lues dans l'ordre : la première qui a un QR l'emporte
/// (lecture de la vente, puis copie de la session lue à la connexion, comme les anciens écrans).
PaymentMethodQr? qrStatiquePour(String methodId, Iterable<List<PaymentMethodQr>> listes) {
  final id = methodId.trim();
  if (id.isEmpty) return null;
  PaymentMethodQr? sansImage;
  for (final l in listes) {
    for (final parType in [true, false]) {
      for (final m in l) {
        if ((parType ? m.id : m.modeId) != id) continue;
        if (m.qrCode != null) return m;
        sansImage ??= m;
      }
    }
  }
  return sansImage;
}

/// 5.6.0 — Copie de la session des QR statiques : lue à la connexion (SaleProvider, comme les anciens écrans de
/// vente qui ne lisaient QUE celle-là) et à chaque lecture réussie d'un écran de vente. Les écrans de vente s'en
/// servent quand leur propre lecture échoue ou n'apporte pas le QR du mode : le QR configuré reste affiché.
class QrStatiquesSession {
  QrStatiquesSession._();
  static List<PaymentMethodQr> _liste = const [];
  static List<PaymentMethodQr> get liste => _liste;

  /// Retient une lecture réussie (une liste vide ne remplace jamais une liste connue).
  static void retenir(List<PaymentMethodQr> l) {
    if (l.isNotEmpty) _liste = List.unmodifiable(l);
  }

  /// Déconnexion, changement de serveur, tests.
  static void oublier() => _liste = const [];
}
