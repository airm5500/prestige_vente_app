// lib/services/search_mode.dart
// Recherche texte « Commence par » / « Contient » (produits, clients, tiers payants).
// Le serveur cherche « commence par » (LIKE 'texte%') et accepte le joker % : en « Contient »,
// l'appli envoie « %mot1%mot2 » (docs/PLAN_EVOLUTION_MOBILE.md §7). Les CODES scannés ou tapés
// ne passent jamais par ici (recherche exacte, voir ProductLookup.byCode).
// 5.13.0 (retour du pharmacien du 18/12 : « ajoute aussi contient dans la recherche de client à la vente à crédit,
// recherche de produit… ») : « Contient » devient le réglage PAR DÉFAUT. Un appareil où « Commence par » a été
// choisi dans les Réglages le garde. Les serveurs actuels font déjà « contient » avec ce joker : vente/search
// (SalesServiceImpl.buildSearchProduitPredicats : LIKE query + '%'), client/all (ClientServiceImpl.findClientAssurance,
// util.RechercheClient.motif). Moins de 3 caractères : toujours « commence par ».
// 5.26.0 : la puce « Début / Contient » des champs de recherche (vente, recherche de l'accueil) est retirée : elle
// cachait le texte tapé. Le choix se fait seulement dans les Réglages (interrupteur « Recherche : contient »), avec la
// MÊME préférence (clé recherche_mode_v1, que la puce et les Réglages partageaient déjà) : rien ne change à la mise à
// jour.
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum SearchMode { commencePar, contient }

extension SearchModeInfo on SearchMode {
  String get label => switch (this) {
        SearchMode.commencePar => 'Commence par',
        SearchMode.contient => 'Contient',
      };

  /// Libellé court (« Début » / « Contient »).
  String get short => switch (this) {
        SearchMode.commencePar => 'Début',
        SearchMode.contient => 'Contient',
      };

  /// « commence par » / « contient » dans une phrase.
  String get verbe => switch (this) {
        SearchMode.commencePar => 'commence par',
        SearchMode.contient => 'contient',
      };

  SearchMode get other => this == SearchMode.commencePar ? SearchMode.contient : SearchMode.commencePar;
}

/// Préférence mémorisée sur l'appareil (5.13.0 : « Contient » par défaut ; avant, « Commence par »).
class SearchModePrefs {
  SearchModePrefs._();
  static const key = 'recherche_mode_v1';

  /// 5.13.0 : mode d'un appareil où rien n'a été choisi, appliqué au démarrage par [load] (main.dart).
  static const SearchMode parDefaut = SearchMode.contient;

  /// Mode courant. Avant [load] (premier dessin, tests d'écrans isolés) : « Commence par », comme avant la 5.13.0.
  static final ValueNotifier<SearchMode> mode = ValueNotifier<SearchMode>(SearchMode.commencePar);

  static SearchMode get current => mode.value;

  static Future<SearchMode> load() async {
    try {
      final v = (await SharedPreferences.getInstance()).getString(key);
      mode.value = v == SearchMode.commencePar.name
          ? SearchMode.commencePar
          : v == SearchMode.contient.name
              ? SearchMode.contient
              : parDefaut;
    } catch (_) {}
    return mode.value;
  }

  static Future<void> save(SearchMode value) async {
    mode.value = value;
    try {
      await (await SharedPreferences.getInstance()).setString(key, value.name);
    } catch (_) {}
  }

  static Future<void> toggle() => save(current.other);

  /// 5.26.0 : interrupteur « Recherche : contient » des Réglages (activé : « Contient », désactivé : « Commence par »).
  static bool get contientActive => current == SearchMode.contient;

  static Future<void> activerContient(bool actif) => save(actif ? SearchMode.contient : SearchMode.commencePar);
}

/// « Contient » à partir de 3 caractères (comme la recherche produit des ventes) ;
/// en dessous, la recherche reste « commence par ».
const int contientMinLength = 3;

/// Mode à appliquer à [text] : le réglage ([mode], sinon celui de l'appareil), sauf texte trop court.
SearchMode modeFor(String text, [SearchMode? mode]) {
  final m = mode ?? SearchModePrefs.current;
  return m == SearchMode.contient && text.trim().length < contientMinLength ? SearchMode.commencePar : m;
}

final RegExp _jokers = RegExp(r'[%_]');
final RegExp _separators = RegExp(r'[\s%_]+');

/// Texte envoyé au serveur pour une recherche TEXTE (jamais pour un code).
/// Les jokers SQL tapés (% et _) sont neutralisés :
/// - « Commence par » : jokers du début retirés, texte coupé au premier joker restant
///   (« BETADINE 10% » → « BETADINE 10 ») : le serveur renvoie au moins tous les produits
///   dont le nom commence par le texte tapé ; sans joker, le texte est inchangé.
/// - « Contient » : % et _ comptent comme des espaces ; « doli 1000 » → « %doli%1000 ».
/// Renvoie '' s'il ne reste rien à chercher.
String serverQuery(String text, SearchMode mode) {
  final t = text.trim();
  if (mode == SearchMode.contient) {
    final words = t.split(_separators).where((w) => w.isNotEmpty).toList();
    return words.isEmpty ? '' : '%${words.join('%')}';
  }
  var q = t.replaceFirst(RegExp(r'^[\s%_]+'), '');
  final i = q.indexOf(_jokers);
  if (i >= 0) q = q.substring(0, i).trimRight();
  return q;
}

final RegExp _numeroClient = RegExp(r'^[0-9 .\-+/]+$');

/// 5.13.0 : la saisie ressemble à un numéro (téléphone, matricule) : chiffres et séparateurs, au moins 3 chiffres
/// (même règle que util.RechercheClient.chiffres du serveur).
bool ressembleNumero(String texte) {
  final t = texte.trim();
  return _numeroClient.hasMatch(t) && t.replaceAll(RegExp(r'[^0-9]'), '').length >= 3;
}

/// 5.13.0 : paramètres `query` (et `mode`) de `GET v1/client/all` (vente assurance et carnet) pour [envoye], le texte
/// rendu par [serverQuery].
/// - « Commence par » (pas de joker en tête) : inchangé, `query` seul.
/// - « Contient » : `mode=contient` en plus (serveur : ClientServiceImpl.findClientAssurance, util.RechercheClient,
///   retours du 13/10 : matricule, nom, prénom, nom complet, code interne ET téléphone « contient »). Un numéro part
///   alors SANS joker ni séparateur : avec « % » le serveur ne compare pas le téléphone (RechercheClient.chiffres).
///   Un serveur qui ignore `mode` cherche le début du numéro, comme avant ; le texte garde son joker « %nom ».
Map<String, String> parametresRechercheClient(String envoye) {
  if (!envoye.startsWith('%')) return {'query': envoye};
  final sansJoker = envoye.replaceAll('%', ' ');
  if (ressembleNumero(sansJoker)) return {'query': sansJoker.replaceAll(RegExp(r'[^0-9]'), ''), 'mode': 'contient'};
  return {'query': envoye, 'mode': 'contient'};
}
