// lib/horsligne/horsligne.dart
// Point d'entrée du hors ligne (étape H1) : surveillance du serveur, copie locale, synchro,
// et recherche produit des nouveaux écrans qui bascule sur la copie locale UNIQUEMENT
// quand l'état est « hors ligne » (en ligne : appel serveur inchangé).
// Étape H2 : file des ventes saisies hors ligne, envoyée automatiquement au retour du serveur.
import 'package:prestige_vente_app/ventes/reedition/ventes_du_terminal.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:prestige_vente_app/serveur/nom_appareil.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/horsligne/activite_app.dart';
import 'package:prestige_vente_app/horsligne/catalogue_sync.dart';
import 'package:prestige_vente_app/horsligne/journal/journal_interceptor.dart';
import 'package:prestige_vente_app/horsligne/journal/journal_terminal.dart';
import 'package:prestige_vente_app/horsligne/local_store.dart';
import 'package:prestige_vente_app/horsligne/routes_app_vente.dart';
import 'package:prestige_vente_app/horsligne/server_monitor.dart';
import 'package:prestige_vente_app/horsligne/synchro_officine.dart';
import 'package:prestige_vente_app/horsligne/vente_hors_ligne.dart';
import 'package:prestige_vente_app/horsligne/ventes_sync.dart';
import 'package:prestige_vente_app/images/produit_images.dart';
import 'package:prestige_vente_app/paiements/paiements_mobile.dart';
import 'package:prestige_vente_app/support/support_capture.dart';
import 'package:prestige_vente_app/support/support_centre.dart';
import 'package:prestige_vente_app/ordonnances/o4/partage_o4.dart';
import 'package:prestige_vente_app/ordonnances/o5/lecture_avancee.dart';
import 'package:prestige_vente_app/ventes/core/vente_gateway.dart';
import 'package:prestige_vente_app/ventes/core/product_lookup.dart';
import 'package:prestige_vente_app/ventes/core/vente_result.dart';
import 'package:prestige_vente_app/serveur/horloge_serveur.dart';
import 'package:prestige_vente_app/serveur/panne_serveur.dart';
import 'package:prestige_vente_app/api/utilisateur_session.dart';

class HorsLigne {
  final ServerMonitor monitor;
  final LocalStore store;
  final CatalogueSync sync;

  /// File des ventes saisies hors ligne (étape H2).
  final FileVentesHL ventes;

  /// Ventes en attente d'envoi (null : aucune, rien affiché).
  final ValueNotifier<int?> ventesEnAttente = ValueNotifier<int?>(null);

  /// Navigateur de l'appli (ouverture de l'écran « Ventes hors ligne » depuis le bandeau).
  static final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  EtatServeur _etat;

  HorsLigne._(this.monitor, this.store, this.sync, this.ventes)
      : _etat = monitor.etat,
        _horlogeBloquee = false {
    ventes.addListener(_onVentes);
    monitor.addListener(_onMonitor);
    _horlogeBloquee = HorlogeServeur.instance.bloquee;
    HorlogeServeur.instance.addListener(_onHorloge);
    _brancherSynchro();
  }

  // ---------------------------------------------------------------------------
  // 5.9.0 : synchronisations des terminaux (lib/horsligne/synchro_officine.dart)
  // ---------------------------------------------------------------------------

  SynchroOfficine? _synchro;
  String? _officineVue;

  /// File des ventes inscrite ; connexion à l'officine d'opérations gardées → confirmation proposée de nouveau.
  void _brancherSynchro() {
    final so = SynchroOfficine.instance;
    so.inscrire(ventes);
    if (identical(_synchro, so)) return;
    _synchro?.removeListener(_onSynchro);
    _synchro = so;
    _officineVue = so.courante?.id;
    so.addListener(_onSynchro);
  }

  void _onSynchro() {
    final id = _synchro?.courante?.id;
    if (id == _officineVue) return;
    _officineVue = id;
    // Connecté à une (autre) officine : les ventes gardées pour elle redeviennent envoyables (avec confirmation).
    if (id != null && monitor.etat == EtatServeur.enLigne) ventes.demanderConfirmation();
  }

  /// À chaque connexion : capacités relues si personne ne les a lues depuis 10 min (identité de l'officine ; ancien
  /// serveur : rien), puis état de la file annoncé (POST v1/app-vente/synchronisation/etat, 0 compris). Au retour du
  /// serveur ([relire] faux) : annonce seulement si l'officine est déjà connue (aucune lecture de plus). Jamais
  /// d'exception ; 400 / 404 / réseau : silencieux. true : annonce prise par le serveur.
  Future<bool> annoncerSynchro({bool relire = true}) async {
    _brancherSynchro();
    if (_api == null) return false;
    try {
      await SynchroOfficine.instance.charger();
      if (relire && !RoutesAppVente.luesRecemment(_baseUrl, const Duration(minutes: 10))) await _capacites();
      return await SynchroOfficine.instance.annoncer((corps, entetes) async {
        final x = await _dioSync.post(RoutesAppVente.synchronisationEtat(),
            data: corps, options: Options(headers: entetes, validateStatus: (_) => true));
        return (status: x.statusCode ?? 0, body: x.data);
      });
    } catch (_) {
      return false;
    }
  }

  bool _horlogeBloquee;

  /// 5.5.0 : heure du serveur corrigée (après un refus 423) : les ventes gardées en file sont de nouveau proposées à
  /// l'envoi (confirmation, comme au retour du serveur ; même X-Client-Ref : aucun doublon).
  void _onHorloge() {
    final avant = _horlogeBloquee;
    _horlogeBloquee = HorlogeServeur.instance.bloquee;
    if (avant && !_horlogeBloquee && monitor.etat == EtatServeur.enLigne) ventes.demanderConfirmation();
  }

  factory HorsLigne({ServerMonitor? monitor, LocalStore? store, CatalogueSync? sync, FileVentesHL? ventes}) {
    final s = store ?? sync?.store ?? SqfliteLocalStore();
    return HorsLigne._(monitor ?? ServerMonitor(), s, sync ?? CatalogueSync(store: s), ventes ?? FileVentesHL(store: SqfliteVentesHLStore()));
  }

  void _onVentes() {
    final n = ventes.enAttente;
    ventesEnAttente.value = n > 0 ? n : null;
  }

  /// Retour en ligne : confirmation demandée avant d'envoyer les ventes en attente.
  void _onMonitor() {
    final avant = _etat;
    _etat = monitor.etat;
    if (_etat != avant) _journalEtat(avant);
    if (_etat == EtatServeur.enLigne && avant != EtatServeur.enLigne) {
      ventes.demanderConfirmation();
      // Centre de support : anomalies gardées pendant la coupure, renvoyées au retour.
      SupportCentre.instance.renvoyer();
      // O4 : apprentissages des ordonnances en attente envoyés sans confirmation (ni stock ni caisse).
      PartageO4.instance.synchroniser();
      // 5.9.0 : état de la file annoncé (officine déjà connue seulement : aucune lecture de plus).
      annoncerSynchro(relire: false);
    }
  }

  /// Passage en / hors ligne noté dans le journal du terminal.
  void _journalEtat(EtatServeur avant) {
    final action = switch (_etat) {
      EtatServeur.enLigne => 'Retour en ligne (serveur joignable)',
      EtatServeur.injoignable => MessagesServeur.titre(monitor.panne),
      EtatServeur.horsLigne => monitor.raison == RaisonHorsLigne.manuel
          ? 'Passage hors ligne (choisi)'
          : 'Passage hors ligne (${MessagesServeur.titre(monitor.panne).toLowerCase()})',
    };
    JournalTerminal.instance.noter(
      type: TypeJournal.reseau,
      action: action,
      resultat: ResultatJournal.info,
      source: _etat == EtatServeur.enLigne ? SourceJournal.enLigne : SourceJournal.horsLigne,
    );
  }

  /// Purge de l'historique au-delà de la durée de conservation (90 jours par défaut, réglable) :
  /// journal du terminal et ventes hors ligne terminées (jamais celles en attente ou en anomalie).
  Future<void> purgerHistorique() async {
    final j = JournalTerminal.instance;
    await j.purger();
    await ventes.purger(j.limiteConservation);
  }

  /// Ventes hors ligne : file chargée, puis confirmation si le serveur répond (après la connexion).
  Future<void> demarrerVentes() async {
    await ventes.ensureLoaded();
    if (monitor.etat == EtatServeur.enLigne) await ventes.demanderConfirmation();
  }

  /// Instance de l'appli (remplaçable dans les tests).
  static HorsLigne instance = HorsLigne();

  bool get offline => monitor.isOffline;

  /// « 10/10 08:30 » : date du catalogue local.
  static String formatDate(DateTime d) => DateFormat('dd/MM HH:mm').format(d);

  /// « catalogue du 10/10 08:30 » (ou « aucun catalogue local »).
  String get catalogueLabel {
    final at = sync.catalogueAt;
    return at == null ? 'aucun catalogue local' : 'catalogue du ${formatDate(at)}';
  }

  // ---------------------------------------------------------------------------
  // Condition du passage hors ligne : des données sur le terminal
  // ---------------------------------------------------------------------------

  /// Refus du passage hors ligne (manuel ou après « Continuer hors ligne ») sans copie locale.
  static const String messageSansDonnees =
      'Impossible de passer hors ligne : aucune donnée sur ce terminal. Téléchargez le catalogue quand le serveur est joignable.';

  /// Données disponibles pour travailler hors ligne : copie locale du catalogue (produits et prix) lisible
  /// et non vide (même condition que la recherche hors ligne, [localPage]).
  bool get donneesDisponibles => sync.storeError == null && sync.stats.count(CatalogueCategorie.produits) > 0;

  /// Téléchargement du catalogue possible maintenant (serveur joignable, synchro branchée, aucune en cours).
  bool get telechargementPossible => monitor.etat == EtatServeur.enLigne && sync.fetch != null && !sync.running;

  /// Passe hors ligne SEULEMENT si des données sont disponibles sur le terminal ; false (rien ne change) sinon.
  /// Copie déjà lue : bascule immédiate (sans attente).
  Future<bool> passerHorsLigne({bool manuel = true}) async {
    if (monitor.isOffline) return true;
    if (!sync.statsLoaded) await sync.refreshStats();
    if (!donneesDisponibles) {
      JournalTerminal.instance.noter(
        type: TypeJournal.reseau,
        action: 'Passage hors ligne refusé : aucune donnée sur le terminal',
        resultat: ResultatJournal.info,
        source: SourceJournal.enLigne,
      );
      return false;
    }
    monitor.goOffline(manuel: manuel);
    return true;
  }

  /// Fraîcheur des données : « catalogue du 10/10 08:30 (il y a 2 h) » ; « aucune donnée sur ce terminal ».
  String fraicheurLabel([DateTime? maintenant]) {
    final at = sync.catalogueAt;
    if (at == null || !donneesDisponibles) return 'aucune donnée sur ce terminal';
    return 'catalogue du ${formatDate(at)} (${ilYa(at, maintenant ?? monitor.now)})';
  }

  /// Données de plus de [CatalogueSync.maxAge] (prix et stock peut-être changés depuis).
  bool donneesAnciennes([DateTime? maintenant]) {
    final at = sync.catalogueAt;
    return at != null && (maintenant ?? monitor.now).difference(at) > CatalogueSync.maxAge;
  }

  /// « à l'instant », « il y a 5 min », « il y a 3 h », « il y a 2 jours ».
  static String ilYa(DateTime at, DateTime maintenant) {
    final d = maintenant.difference(at);
    if (d.inMinutes < 1) return 'à l\'instant';
    if (d.inHours < 1) return 'il y a ${d.inMinutes} min';
    if (d.inDays < 1) return 'il y a ${d.inHours} h';
    return 'il y a ${d.inDays} jour${d.inDays > 1 ? 's' : ''}';
  }

  /// Recherche produit par pages dans la copie locale (même format que le serveur).
  Future<VenteResult<ProductPage>> localPage(String query, int start, int limit) async {
    try {
      if (!sync.statsLoaded) await sync.refreshStats();
      if (sync.stats.count(CatalogueCategorie.produits) == 0) {
        return const VenteFailed('Hors ligne : aucun catalogue sur cet appareil. '
            'Mettez-le à jour quand le serveur répond (Réglages › Hors ligne).');
      }
      return VenteOk(await store.searchProducts(query, start, limit));
    } catch (e) {
      return VenteFailed('Hors ligne : recherche locale impossible ($e).');
    }
  }

  // ---------------------------------------------------------------------------
  // Branchement sur l'appli (serveur réel)
  // ---------------------------------------------------------------------------

  ApiService? _api;
  Dio? _pingDio;
  Dio? _syncDio;

  /// Relie la surveillance et la synchro à l'[ApiService] courant (adresse du serveur, session).
  void bind(ApiService api) {
    _api = api;
    final dio = api.dio;
    if (!dio.interceptors.any((i) => i is ServerMonitorInterceptor)) {
      dio.interceptors.add(ServerMonitorInterceptor(() => monitor));
    }
    // Requêtes de l'utilisateur en cours : la mise à jour automatique de la copie se met en pause.
    if (!dio.interceptors.any((i) => i is ActiviteInterceptor)) dio.interceptors.add(ActiviteInterceptor());
    // Journal du terminal : écritures connues (vente, encaissement, stock…) et anti-doublon.
    if (!dio.interceptors.any((i) => i is JournalInterceptor)) {
      dio.interceptors.add(JournalInterceptor(fileEnCours: () => HorsLigne.instance.ventes.running));
    }
    // 5.4.0 : ventes clôturées sur ce terminal (identifiants seulement), pour la réédition des tickets.
    if (!dio.interceptors.any((i) => i is VentesDuTerminalInterceptor)) dio.interceptors.add(VentesDuTerminalInterceptor());
    JournalTerminal.instance.horsLigne = () => HorsLigne.instance.offline;
    _bindSupport(dio);
    monitor.ping ??= _ping;
    monitor.pingBranche();
    sync.fetch ??= _fetch;
    // H5 : mise à jour différentielle du catalogue si le serveur l'annonce (GET /app-vente/capacites, repli /mobile/).
    sync.capacites ??= _capacites;
    sync.serveur ??= () => _baseUrl;
    // 5.9.0 : adresse du serveur courant pour les synchronisations (officine retenue par adresse) ; file chargée.
    final so = SynchroOfficine.instance;
    so.serveur ??= () => _baseUrl;
    so.charger();
    _brancherSynchro();
    // B2 : images des produits (API existante du serveur, même session ; hors ligne : cache seulement).
    final images = ProduitImages.instance;
    images.api ??= DioProduitImagesApi(() => _baseUrl);
    images.horsLigne = () => HorsLigne.instance.offline;
    // B3 : paiements mobile money (module serveur, même session) ; hors ligne : indisponibles.
    final pm = PaiementsMobile.instance;
    pm.api ??= DioPaiementsMobileApi(() => _api!.dio);
    pm.horsLigne = () => HorsLigne.instance.offline;
    // Mêmes appels que la vente en ligne (session de l'appli).
    if (ventes.gateway == null || ventes.gateway is DioVenteGateway) ventes.gateway = DioVenteGateway(api);
    // O4 : partage des apprentissages des ordonnances (si le serveur l'annonce), même session.
    PartageO4.instance.brancher(api, enLigne: () => HorsLigne.instance.monitor.etat == EtatServeur.enLigne);
    // O5 : lecture avancée (si activée et annoncée par le serveur), même session, en ligne seulement.
    LectureAvancee.instance.brancher(api, enLigne: () => HorsLigne.instance.monitor.etat == EtatServeur.enLigne);
  }

  String get _baseUrl => _api?.dio.options.baseUrl ?? '';

  DioSupportEnvoi? _supportEnvoi;
  String? _supportUrl;

  /// Centre de support (s'il est en service) : fil d'Ariane / échecs HTTP de l'app, envoi par la session de l'app.
  void _bindSupport(Dio dio) {
    final support = SupportCentre.instance;
    if (!support.actif) return;
    if (!dio.interceptors.any((i) => i is SupportInterceptor)) dio.interceptors.add(SupportInterceptor());
    support.horsLigne = () => HorsLigne.instance.offline;
    final url = _baseUrl;
    if (_supportUrl != null && _supportUrl != url) support.serveurChange();
    _supportUrl = url;
    final envoi = _supportEnvoi ??= DioSupportEnvoi(() => _baseUrl);
    support.envoi ??= envoi.call;
    support.contact ??= envoi.contacter;
  }

  /// GET /officine, délai court, sans journal ni session.
  Future<bool> _ping() async {
    final d = _pingDio ??= IntercepteurPoste.brancher(Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 5),
      sendTimeout: const Duration(seconds: 5),
      receiveTimeout: const Duration(seconds: 5),
      validateStatus: (_) => true,
    )));
    d.options.baseUrl = _baseUrl;
    try {
      final r = await d.get('/officine');
      final code = r.statusCode ?? 0;
      // 4.3.3 : /officine existe sur tout serveur Prestige : 404 (page de Payara), 502/503/504 = Prestige en
      // démarrage / redéploiement (avant : un 404 comptait comme « serveur joignable »).
      if (code == 404 || code >= 500) {
        monitor.noterPanne(PanneServeur.indisponible);
        return false;
      }
      // 5.5.0 : après un refus « heure du serveur fausse », GET horloge/public à la même cadence (30 s) pour
      // constater la correction ; aucune écriture n'est rejouée sans l'accord de l'utilisateur.
      if (code > 0) await HorlogeServeur.instance.verifierSiBloquee(d);
      return code > 0;
    } catch (_) {
      monitor.noterPanne(PanneServeur.injoignable);
      return false;
    }
  }

  Dio get _dioSync {
    // BackgroundTransformer (défaut de Dio 5, rendu explicite) : grosses réponses JSON décodées hors du thread UI.
    final d = _syncDio ??= (Dio(BaseOptions(connectTimeout: const Duration(seconds: 10), receiveTimeout: const Duration(seconds: 60)))
      ..transformer = BackgroundTransformer()
      ..interceptors.add(CookieManager(DioClient.cookieJar))
      ..interceptors.add(IntercepteurUtilisateur()));
    avecDeploiement(d);
    d.options.baseUrl = _baseUrl;
    return d;
  }

  /// H5 : GET /app-vente/capacites, repli sur l'ancien /mobile/capacites (code et corps, 401 / 404 compris ; le
  /// préfixe trouvé est retenu par RoutesAppVente pour ce serveur) ; lève une exception si le serveur ne répond pas.
  Future<({int status, Object? body})> _capacites() async {
    final r = await RoutesAppVente.lireCapacites(_baseUrl, (chemin) async {
      final x = await _dioSync.get(chemin, options: Options(validateStatus: (_) => true));
      return (status: x.statusCode ?? 0, body: x.data);
    });
    return (status: r.status, body: r.body);
  }

  /// GET pour la synchro : même session (cookies) que l'appli, sans le journal des réponses.
  Future<Map<String, dynamic>> _fetch(String path, Map<String, dynamic> query) async {
    final d = _dioSync;
    try {
      final r = await d.get(path, queryParameters: query);
      monitor.signalReachable();
      final body = r.data;
      if (body is Map) return Map<String, dynamic>.from(body);
      throw CatalogueSyncException('Réponse inattendue du serveur ($path). La session a peut-être expiré : reconnectez-vous.');
    } on DioException catch (e) {
      if (ServerMonitor.isNetworkError(e)) {
        monitor.signalNetworkFailure();
        throw const CatalogueSyncException(MessagesServeur.injoignable, network: true);
      }
      // 4.3.3 : Prestige en démarrage / redéploiement : à réessayer (comme une panne réseau).
      if (reponseIndisponible(e.response)) throw const CatalogueSyncException(MessagesServeur.indisponible, network: true);
      final code = e.response?.statusCode ?? 0;
      if (code == 401 || code == 403) throw const CatalogueSyncException('Session expirée : reconnectez-vous.');
      if (e.type == DioExceptionType.receiveTimeout) throw const CatalogueSyncException('Le serveur met trop de temps à répondre.', network: true);
      throw CatalogueSyncException('Erreur du serveur${code > 0 ? ' (code $code)' : ''}.');
    }
  }
}

/// Recherche par pages des nouveaux écrans : copie locale si hors ligne, sinon [online] (inchangé).
ProductPageSearch offlineAware(ProductPageSearch online) =>
    (query, start, limit) => HorsLigne.instance.offline ? HorsLigne.instance.localPage(query, start, limit) : online(query, start, limit);
