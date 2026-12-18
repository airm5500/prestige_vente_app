// lib/api/message_serveur.dart
// 5.13.0 — Message lisible d'une réponse en erreur du serveur, pour l'afficher tel quel (Mise à jour Emplacement,
// Mise à jour EAN : POST v1/fichearticle/produit/update-lite-info ; demande serveur 84 : 403 {success:false, msg},
// 404 « Ce produit n'existe plus. », 400 « Emplacement inconnu. »).
//  - corps JSON (objet, ou texte JSON) : `msg`, puis `message`, puis `errors` (liste ou objet de textes), puis
//    `error` (texte, ou objet avec msg / message) ;
//  - texte brut COURT (une phrase, pas de page HTML, pas de JSON) : tel quel.
// Le texte est nettoyé (balises, caractères de contrôle, espaces) et coupé à [longueurMaxMessageServeur]. Rien n'est
// journalisé ici : le message ne sert qu'à l'affichage.
import 'package:prestige_vente_app/api/utilisateur_session.dart';

const int longueurMaxMessageServeur = 200;

String? _propre(Object? v) {
  if (v is! String) return null;
  var t = v.replaceAll(RegExp(r'<[^>]*>'), ' ').replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (t.isEmpty || t == 'null') return null;
  if (t.length > longueurMaxMessageServeur) t = '${t.substring(0, longueurMaxMessageServeur - 1).trimRight()}…';
  return t;
}

String? _deListe(Iterable<Object?> valeurs) {
  final textes = <String>[];
  for (final v in valeurs) {
    final t = v is Map ? (_propre(v['msg']) ?? _propre(v['message'])) : _propre(v);
    if (t != null && !textes.contains(t)) textes.add(t);
    if (textes.length == 3) break;
  }
  return textes.isEmpty ? null : _propre(textes.join(' '));
}

/// Message du serveur porté par [corps] (Map, texte JSON ou texte brut court), null s'il n'y en a pas.
String? messageServeur(Object? corps) {
  final j = corpsJson(corps);
  if (j != null) {
    final m = _propre(j['msg']) ?? _propre(j['message']);
    if (m != null) return m;
    final errs = j['errors'];
    final e = errs is List
        ? _deListe(errs)
        : errs is Map
            ? _deListe(errs.values)
            : _propre(errs);
    if (e != null) return e;
    final err = j['error'];
    return err is Map ? (_propre(err['msg']) ?? _propre(err['message'])) : _propre(err);
  }
  if (corps is String) {
    final t = corps.trim();
    if (t.isEmpty || t.length > longueurMaxMessageServeur || t.startsWith('<') || t.startsWith('{') || t.startsWith('[')) {
      return null;
    }
    return _propre(t);
  }
  return null;
}
