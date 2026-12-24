// lib/providers/settings_provider.dart
// Mise à jour : Ajout du mode de comparaison de stock pour le contrôle BL
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:prestige_vente_app/reception/controle_bl_serveur.dart';
import 'package:prestige_vente_app/providers/quantites_gardees.dart';
import 'package:prestige_vente_app/reception/explications_ecarts.dart';
import 'package:dio/dio.dart';
import 'package:prestige_vente_app/serveur/nom_appareil.dart';
import 'package:prestige_vente_app/services/identifiants_securises.dart';
import 'package:prestige_vente_app/services/pin_securise.dart';
import 'package:prestige_vente_app/serveur/adresse_serveur.dart';
import 'package:prestige_vente_app/serveur/panne_serveur.dart';
import 'package:prestige_vente_app/droits/droits_vente.dart';

class SettingsProvider with ChangeNotifier {
  /// 5.7.0 (demande 75) : les réglages du contrôle des BL peuvent venir du serveur (paramètre commun, droits du
  /// profil) : l'écran est prévenu quand ils changent.
  SettingsProvider() {
    ControleBlServeur.instance.addListener(_controleBlChange);
    DroitsVente.instance.addListener(_droitsChange);
  }

  bool _libere = false;
  void _controleBlChange() {
    if (!_libere) notifyListeners();
  }

  void _droitsChange() {
    if (!_libere && ControleBlServeur.instance.centralise) notifyListeners();
  }

  @override
  void dispose() {
    _libere = true;
    ControleBlServeur.instance.removeListener(_controleBlChange);
    DroitsVente.instance.removeListener(_droitsChange);
    super.dispose();
  }

  static const String _localIpKey = 'local_ip';
  static const String _remoteIpKey = 'remote_ip';
  static const String _appNameKey = 'app_name';
  static const String _portKey = 'port';
  static const String _isRemoteKey = 'is_remote';
  static const String _stayConnectedKey = 'stay_connected';
  static const String _savedLoginKey = 'saved_login';
  // Mot de passe mémorisé : stockage sécurisé, voir IdentifiantsSecurises (ancienne clé en clair
  // `saved_password` migrée puis supprimée au démarrage).
  static const String _isTestPrintModeKey = 'is_test_print_mode';
  static const String _paperWidthKey = 'paper_width';
  static const String _showQrCodeOnSaleTicketKey = 'show_qr_code_on_sale_ticket';
  static const String _canEditDeliveryControlKey = 'can_edit_delivery_control';
  static const String _canEditBlControlKey = 'can_edit_bl_control';
  static const String _enabledPaymentMethodIdsKey = 'enabled_payment_method_ids';
  static const String _numberOfTicketsKey = 'number_of_tickets';
  static const String _ticketCodeTypeKey = 'ticket_code_type';
  static const String _numberOfTicketsAssuranceKey = 'number_of_tickets_assurance';
  static const String _maxTiersPayantsKey = 'max_tiers_payants';
  static const String _menuOrderKey = 'menuOrder';
  static const String _hiddenMenuIdsKey = 'hiddenMenuIds';

  // NOUVEAU PARAMÈTRE : Mode de comparaison Stock BL
  static const String _blStockComparisonModeKey = 'bl_stock_comparison_mode';

  String _localIp = '';
  String _remoteIp = '';
  String _appName = 'prestige';
  String _port = '8080';
  bool _isRemote = false;
  bool _stayConnected = false;
  String _savedLogin = '';
  bool _isTestPrintMode = true;
  int _paperWidth = 58;
  bool _showQrCodeOnSaleTicket = true;
  bool _canEditDeliveryControl = true;
  bool _canEditBlControl = true;
  List<String> _enabledPaymentMethodIds = [];
  int _numberOfTickets = 1;
  String _ticketCodeType = 'QR_CODE';
  int _numberOfTicketsAssurance = 1;
  int _maxTiersPayants = 2;
  List<String> _menuOrder = [];
  List<String> _hiddenMenuIds = [];

  // NOUVELLE VARIABLE
  String _blStockComparisonMode = 'theorique';

  // Getters
  String get localIp => _localIp;
  String get remoteIp => _remoteIp;
  String get appName => _appName;
  String get port => _port;
  bool get isRemote => _isRemote;
  bool get stayConnected => _stayConnected;
  String get savedLogin => _savedLogin;
  bool get isTestPrintMode => _isTestPrintMode;
  int get paperWidth => _paperWidth;
  bool get showQrCodeOnSaleTicket => _showQrCodeOnSaleTicket;
  /// 5.7.0 (demande 75) : droit du profil quand le serveur centralise le contrôle des BL, sinon réglage du terminal.
  bool get canEditDeliveryControl => ControleBlServeur.instance.modifierControleLivraison ?? _canEditDeliveryControl;
  bool get canEditBlControl => ControleBlServeur.instance.modifierPointageBl ?? _canEditBlControl;

  /// 5.7.0 : réglage imposé par le serveur (affiché en lecture seule, « Défini sur le serveur »).
  bool get controleLivraisonServeur => ControleBlServeur.instance.modifierControleLivraison != null;
  bool get pointageBlServeur => ControleBlServeur.instance.modifierPointageBl != null;
  bool get comparaisonBlServeur => ControleBlServeur.instance.comparaison != null;
  List<String> get enabledPaymentMethodIds => _enabledPaymentMethodIds;
  int get numberOfTickets => _numberOfTickets;
  String get ticketCodeType => _ticketCodeType;
  int get numberOfTicketsAssurance => _numberOfTicketsAssurance;
  int get maxTiersPayants => _maxTiersPayants;
  List<String> get menuOrder => _menuOrder;
  List<String> get hiddenMenuIds => _hiddenMenuIds;

  // Pointage LOCAL (menu `empreinte`, lib/pointage) : ses pointages restent sur l'appareil, rien n'est envoyé à
  // Prestige. Menu masqué par défaut (confusion avec « Pointage présence ») ; un administrateur peut le réafficher
  // (Paramètres › Équipe). Ses données et son rapport sont toujours conservés.
  static const String pointageLocalVisibleKey = 'pointage_local_visible_v1';
  static const String pointageLocalMenuId = 'empreinte';
  bool _pointageLocalVisible = false;
  bool get pointageLocalVisible => _pointageLocalVisible;

  /// Menus à ne pas afficher : menus masqués par l'utilisateur + pointage local s'il n'est pas réactivé.
  List<String> get menusMasques => [
        ..._hiddenMenuIds,
        if (!_pointageLocalVisible && !_hiddenMenuIds.contains(pointageLocalMenuId)) pointageLocalMenuId,
      ];

  Future<void> setPointageLocalVisible(bool visible) async {
    _pointageLocalVisible = visible;
    notifyListeners();
    try {
      await (await SharedPreferences.getInstance()).setBool(pointageLocalVisibleKey, visible);
    } catch (_) {}
  }

  // NOUVEAU GETTER
  /// 5.7.0 (demande 75) : paramètre commun du serveur (KEY_BL_COMPARAISON_STOCK) s'il l'annonce, sinon réglage du terminal.
  String get blStockComparisonMode => ControleBlServeur.instance.comparaison ?? _blStockComparisonMode;

  bool get isConfigured => _localIp.isNotEmpty || _remoteIp.isNotEmpty;

  /// Adresse de l'API utilisée par TOUS les clients HTTP de l'application (Dio principal, hors ligne, images, RH,
  /// support, borne…) : « http(s)://hôte:port/application/api/v1 ». En HTTP, identique à l'adresse d'origine.
  String get baseUrl => urlServeur(_isRemote);

  /// Protocole du serveur principal (adresse locale ; distante si seule renseignée) : celui auquel s'applique le
  /// champ « Port ».
  String get protocolePrincipal => AdresseServeur.protocole(_localIp.isNotEmpty ? _localIp : _remoteIp);

  /// Protocole (« http » / « https ») du serveur local ou distant.
  String protocole(bool distant) => AdresseServeur.protocole(distant ? _remoteIp : _localIp);

  /// Port effectif pour une adresse (port écrit dans l'adresse, sinon champ « Port » si même protocole que le
  /// serveur principal, sinon 443 en https / 8080 en http).
  String portPour(String adresse) =>
      AdresseServeur.portEffectif(adresse, portChamp: _port, protocolePrincipal: protocolePrincipal);

  /// Racine de l'API du serveur local ou distant.
  String urlServeur(bool distant) {
    final ip = distant ? _remoteIp : _localIp;
    return AdresseServeur.racineApi(ip, portPour(ip), _appName);
  }

  /// Adresse lisible du serveur local ou distant (« 192.168.1.50:8080 », « https://pharmacie.example.com »).
  String adresseAffichee(bool distant) {
    final ip = distant ? _remoteIp : _localIp;
    return AdresseServeur.affichage(ip, portPour(ip));
  }

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  Future<void> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    // Adresses : les anciens réglages (sans protocole) restent en HTTP, à l'identique (4.1.0 : migration transparente,
    // seule la forme est normalisée : « http:// » retiré, « https:// » conservé).
    _localIp = AdresseServeur.normaliser(prefs.getString(_localIpKey) ?? '192.168.1.50');
    _remoteIp = AdresseServeur.normaliser(prefs.getString(_remoteIpKey) ?? '');
    _appName = prefs.getString(_appNameKey) ?? 'prestige';
    _port = prefs.getString(_portKey) ?? '8080';
    _isRemote = prefs.getBool(_isRemoteKey) ?? false;
    _stayConnected = prefs.getBool(_stayConnectedKey) ?? false;
    _savedLogin = prefs.getString(_savedLoginKey) ?? '';
    // Ancien mot de passe en clair : déplacé dans le stockage sécurisé (jamais bloquant).
    if (prefs.containsKey(IdentifiantsSecurises.cleClaire)) {
      await IdentifiantsSecurises.instance.migrer();
    }
    // Ancien code administrateur en clair : remplacé par une empreinte du stockage sécurisé (jamais bloquant).
    if (prefs.containsKey(CodeAdmin.cleClaire)) {
      await CodeAdmin.instance.migrer();
    }
    _isTestPrintMode = prefs.getBool(_isTestPrintModeKey) ?? false;
    _paperWidth = prefs.getInt(_paperWidthKey) ?? 58;
    _showQrCodeOnSaleTicket = prefs.getBool(_showQrCodeOnSaleTicketKey) ?? false;
    _canEditDeliveryControl = prefs.getBool(_canEditDeliveryControlKey) ?? true;
    _canEditBlControl = prefs.getBool(_canEditBlControlKey) ?? true;
    _enabledPaymentMethodIds = prefs.getStringList(_enabledPaymentMethodIdsKey) ?? [];
    _numberOfTickets = prefs.getInt(_numberOfTicketsKey) ?? 1;
    _ticketCodeType = prefs.getString(_ticketCodeTypeKey) ?? 'QR_CODE';
    _numberOfTicketsAssurance = prefs.getInt(_numberOfTicketsAssuranceKey) ?? 2;
    _maxTiersPayants = prefs.getInt(_maxTiersPayantsKey) ?? 2;
    _menuOrder = prefs.getStringList(_menuOrderKey) ?? [];
    _hiddenMenuIds = prefs.getStringList(_hiddenMenuIdsKey) ?? [];
    _hideRvProducts = prefs.getBool('hide_rv_products') ?? true;
    _pointageLocalVisible = prefs.getBool(pointageLocalVisibleKey) ?? false;
    _afficherProduitsPrevente = prefs.getBool(afficherProduitsPreventeKey) ?? false;

    // CHARGEMENT DU NOUVEAU PARAMÈTRE
    _blStockComparisonMode = prefs.getString(_blStockComparisonModeKey) ?? 'theorique';

    if (prefs.containsKey('hiddenMenuIds')) {
      _hiddenMenuIds = prefs.getStringList('hiddenMenuIds') ?? [];
    } else {
      _hiddenMenuIds = [
        'evaluation',
        'search',
        'ajustement',
        'depot'
      ];
    }

    if (prefs.containsKey(_enabledPaymentMethodIdsKey)) {
      _enabledPaymentMethodIds = List<String>.from(prefs.getStringList(_enabledPaymentMethodIdsKey) ?? []);
    } else {
      _enabledPaymentMethodIds = [
        '10', // WAVE
        '7',  // ORANGE
        '9',  // MTN
        '8',  // MOOV
        '3'   // CARTE BANCAIRE
      ];
    }
    notifyListeners();
  }

  // --- NOUVEAU SETTER POUR LE BL ---
  Future<void> setBlStockComparisonMode(String mode) async {
    _blStockComparisonMode = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_blStockComparisonModeKey, mode);
    notifyListeners();
  }

  Future<void> togglePaymentMethod(String methodId, bool isEnabled) async {
    if (isEnabled) {
      if (!_enabledPaymentMethodIds.contains(methodId)) {
        _enabledPaymentMethodIds.add(methodId);
      }
    } else {
      _enabledPaymentMethodIds.remove(methodId);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_enabledPaymentMethodIdsKey, _enabledPaymentMethodIds);
    notifyListeners();
  }

  Future<void> setNumberOfTickets(int count) async {
    _numberOfTickets = count;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_numberOfTicketsKey, _numberOfTickets);
    notifyListeners();
  }

  Future<void> setNumberOfTicketsAssurance(int count) async {
    _numberOfTicketsAssurance = count;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_numberOfTicketsAssuranceKey, _numberOfTicketsAssurance);
    notifyListeners();
  }

  Future<void> setMaxTiersPayants(int count) async {
    _maxTiersPayants = count;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_maxTiersPayantsKey, _maxTiersPayants);
    notifyListeners();
  }

  Future<void> setTicketCodeType(String codeType) async {
    _ticketCodeType = codeType;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_ticketCodeTypeKey, _ticketCodeType);
    notifyListeners();
  }

  Future<void> setCanEditDeliveryControl(bool canEdit) async {
    _canEditDeliveryControl = canEdit;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_canEditDeliveryControlKey, canEdit);
    notifyListeners();
  }

  Future<void> setCanEditBlControl(bool canEdit) async {
    _canEditBlControl = canEdit;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_canEditBlControlKey, canEdit);
    notifyListeners();
  }

  Future<void> setShowQrCodeOnSaleTicket(bool show) async {
    _showQrCodeOnSaleTicket = show;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_showQrCodeOnSaleTicketKey, show);
    notifyListeners();
  }

  Future<void> setPaperWidth(int width) async {
    _paperWidth = width;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_paperWidthKey, _paperWidth);
    notifyListeners();
  }

  Future<void> setTestPrintMode(bool isTestMode) async {
    _isTestPrintMode = isTestMode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_isTestPrintModeKey, isTestMode);
    notifyListeners();
  }

  Future<void> saveMenuConfig(List<String> newOrder, List<String> newHiddenIds) async {
    _menuOrder = newOrder;
    _hiddenMenuIds = newHiddenIds;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_menuOrderKey, newOrder);
    await prefs.setStringList(_hiddenMenuIdsKey, newHiddenIds);
    notifyListeners();
  }

  Future<void> resetMenuConfig() async {
    _menuOrder = [];
    _hiddenMenuIds = [];
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_menuOrderKey);
    await prefs.remove(_hiddenMenuIdsKey);
    notifyListeners();
  }

  Future<String> getSavedPassword() async {
    return await IdentifiantsSecurises.instance.lire() ?? '';
  }

  Future<void> saveCredentials(String login, String password, bool stayConnected) async {
    _stayConnected = stayConnected;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_stayConnectedKey, _stayConnected);

    if (_stayConnected) {
      await prefs.setString(_savedLoginKey, login);
      await IdentifiantsSecurises.instance.ecrire(password);
      _savedLogin = login;
    } else {
      await prefs.remove(_savedLoginKey);
      await IdentifiantsSecurises.instance.effacer();
      _savedLogin = '';
    }
    notifyListeners();
  }

  Future<void> setConnectionMode(bool isRemote) async {
    _isRemote = isRemote;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_isRemoteKey, isRemote);
    notifyListeners();
  }

  Future<bool> saveSettings({
    required String localIp,
    required String remoteIp,
    required String appName,
    required String port,
  }) async {
    _setLoading(true);
    localIp = AdresseServeur.normaliser(localIp);
    remoteIp = AdresseServeur.normaliser(remoteIp);
    // Le champ « Port » est celui du serveur principal (adresse locale) : port effectif de l'adresse locale.
    final isPingSuccessful = await ping(
        localIp, AdresseServeur.portEffectif(localIp, portChamp: port, protocolePrincipal: AdresseServeur.protocole(localIp)), appName);
    if (!isPingSuccessful) {
      _setLoading(false);
      return false;
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_localIpKey, localIp);
    await prefs.setString(_remoteIpKey, remoteIp);
    await prefs.setString(_appNameKey, appName);
    await prefs.setString(_portKey, port);

    _localIp = localIp;
    _remoteIp = remoteIp;
    _appName = appName;
    _port = port;
    // 4.6.0 : contrôles de droits constatés sur l'ancien serveur oubliés (ils appartiennent au serveur).
    DroitsVente.instance.oublierControles();
    // 5.7.0 : réglages du contrôle des BL de l'ancien serveur oubliés (relus à la connexion).
    ControleBlServeur.instance.oublier();
    // 5.19.0 : explications des écarts du pointage BL gardées sur le terminal pour l'ancien serveur : effacées.
    unawaited(ExplicationsEcarts.instance.toutEffacer().catchError((_) {}));
    // 5.27.0 : quantités non enregistrées gardées sur le téléphone pour l'ancien serveur : effacées (même règle).
    unawaited(QuantitesGardees.instance.toutEffacer().catchError((_) {}));

    _setLoading(false);
    return true;
  }

  /// Raison du dernier échec de [ping] (affichée à l'écran Configuration).
  String _pingError = '';
  String get pingError => _pingError;

  /// Vérifie que l'application Prestige répond à l'adresse saisie (IP ou nom, avec « https:// » éventuel et port
  /// éventuel dans l'adresse ; sinon [port]), nom d'application.
  /// Un serveur qui répond 404 n'est pas un serveur Prestige : c'est un échec. Un certificat refusé est signalé
  /// comme tel (jamais contourné), distinct d'un serveur injoignable.
  Future<bool> ping(String ip, String port, String appName) async {
    _pingError = '';
    _pingTls = null;
    _pingPanne = null;
    if (ip.trim().isEmpty) {
      _pingError = 'Adresse IP vide.';
      return false;
    }
    final url = '${AdresseServeur.racineApi(ip, port, appName)}/user/auth';
    final adresse = AdresseServeur.affichage(ip, port);
    try {
      final dio = IntercepteurPoste.brancher(Dio(BaseOptions(connectTimeout: const Duration(seconds: 8), receiveTimeout: const Duration(seconds: 8))));
      await dio.post(url, data: {}, options: Options(receiveDataWhenStatusError: true));
      return true;
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      // 4.3.3 : /user/auth existe sur tout serveur Prestige : un 404 (ou 502/503/504) = Prestige non déployé à cette
      // adresse — en démarrage / redéploiement, ou nom d'application / port erroné.
      if (code == 404 || codePasserelle(code)) {
        _pingPanne = PanneServeur.indisponible;
        _pingError = '${MessagesServeur.indisponible} ($adresse ; si cela persiste, vérifiez le nom de l\'application '
            '« $appName » et le port.)';
        return false;
      }
      if (e.response != null) return true; // 400/401/500 : l'application Prestige répond
      final tls = ErreurTls.de(e);
      if (tls != null) {
        _pingTls = tls;
        _pingError = '${tls.explication} ($adresse)';
        return false;
      }
      _pingPanne = PanneServeur.injoignable;
      _pingError = '${MessagesServeur.injoignable} ($adresse)';
      return false;
    } catch (e) {
      final tls = ErreurTls.de(e);
      if (tls != null) {
        _pingTls = tls;
        _pingError = '${tls.explication} ($adresse)';
        return false;
      }
      _pingPanne = PanneServeur.injoignable;
      _pingError = '${MessagesServeur.injoignable} ($adresse)';
      return false;
    }
  }

  /// 4.3.3 : panne constatée au dernier [ping] (injoignable ≠ Prestige indisponible), ou null.
  PanneServeur? _pingPanne;
  PanneServeur? get pingPanne => _pingPanne;

  /// Échec TLS du dernier [ping] (certificat refusé, port non HTTPS), ou null.
  ErreurTls? _pingTls;
  ErreurTls? get pingTls => _pingTls;

  bool _hideRvProducts = true;
  bool get hideRvProducts => _hideRvProducts;

  // 4.1.1 — Ticket de PRÉVENTE du comptoir (comptant, assurance, carnet) : lignes produits imprimées ou non.
  // Désactivé par défaut : ticket de prévente d'origine (sans produits). Ne concerne ni les tickets de vente
  // encaissée ni la borne (réglage « Ticket discret » propre à la borne).
  static const String afficherProduitsPreventeKey = 'afficher_produits_ticket_prevente_v1';
  bool _afficherProduitsPrevente = false;
  bool get afficherProduitsPrevente => _afficherProduitsPrevente;

  Future<void> setAfficherProduitsPrevente(bool value) async {
    _afficherProduitsPrevente = value;
    notifyListeners();
    try {
      await (await SharedPreferences.getInstance()).setBool(afficherProduitsPreventeKey, value);
    } catch (_) {}
  }

  Future<void> setHideRvProducts(bool value) async {
    _hideRvProducts = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('hide_rv_products', value);
    notifyListeners();
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }
}