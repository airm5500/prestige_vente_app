// lib/screens/home/home_screen.dart
import 'package:prestige_vente_app/widgets/emplacement_messages.dart';
import 'package:prestige_vente_app/identite_appli.dart';
import 'dart:async';
import 'package:prestige_vente_app/screens/retour_frs/retour_home_screen.dart';
import 'package:prestige_vente_app/screens/reception_bl/reception_home_screen.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:prestige_vente_app/screens/depot_sale/depot_sale_list_screen.dart';
import 'package:provider/provider.dart';

import 'package:prestige_vente_app/providers/auth_provider.dart';
import 'package:prestige_vente_app/providers/bl_control_provider.dart';
import 'package:prestige_vente_app/providers/sale_provider.dart';
import 'package:prestige_vente_app/providers/settings_provider.dart';
import 'package:prestige_vente_app/utils/constants.dart';
import 'package:prestige_vente_app/providers/licence_provider.dart';
import 'package:prestige_vente_app/widgets/pin_code_dialog.dart'; // Garder pour l'Ajustement

import 'package:prestige_vente_app/screens/auth/login_screen.dart';
import 'package:prestige_vente_app/screens/auth/settings_screen.dart';
import 'package:prestige_vente_app/screens/auth/licence_registration_screen.dart';

import 'package:prestige_vente_app/ventes/ventes_version.dart';
import 'package:prestige_vente_app/screens/caisse/caisse_screen.dart';
import 'package:prestige_vente_app/screens/perimes/perime_main_screen.dart';
import 'package:prestige_vente_app/screens/product_evaluation/product_evaluation_screen.dart';
import 'package:prestige_vente_app/screens/product_search/product_search_screen.dart';
import 'package:prestige_vente_app/screens/expiration_update/expiration_update_screen.dart';
import 'package:prestige_vente_app/screens/delivery_control/delivery_list_screen.dart';
import 'package:prestige_vente_app/screens/bl_control/bl_list_screen.dart';
import 'package:prestige_vente_app/screens/product_update/ean_update_screen.dart';
import 'package:prestige_vente_app/screens/product_update/emplacement_update_screen.dart';
import 'package:prestige_vente_app/screens/stock_report/stock_report_screen.dart';
import 'package:prestige_vente_app/screens/reception_control/reception_list_screen.dart';
import 'package:prestige_vente_app/screens/proforma/proforma_list_screen.dart';
import 'package:prestige_vente_app/screens/analysis/article_analysis_screen.dart';
import 'package:prestige_vente_app/screens/ajustement/ajustement_screen.dart';
import 'package:prestige_vente_app/screens/prescription/prescription_check_screen.dart';
import 'package:prestige_vente_app/screens/pointage/pointage_home_screen.dart';
import 'package:prestige_vente_app/rh/rh_pointage_screen.dart';
import 'package:prestige_vente_app/widgets/bouton_deconnexion.dart';

class MenuItem {
  final String id;
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  MenuItem({required this.id, required this.label, required this.icon, required this.color, required this.onTap});
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final PageController _pageController = PageController();
  int _currentPage = 0;
  List<MenuItem> _displayMenuItems = [];

  late SaleProvider _saleProvider;
  late BlControlProvider _blProvider;

  Timer? _licenceWatchdogTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _saleProvider = Provider.of<SaleProvider>(context, listen: false);
    _blProvider = Provider.of<BlControlProvider>(context, listen: false);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<AuthProvider>(context, listen: false).loadOfficineInfo();
      Provider.of<LicenceProvider>(context, listen: false).checkReminders(context);
    });

    _licenceWatchdogTimer = Timer.periodic(const Duration(minutes: 15), (timer) {
      _performSecurityCheck();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _buildDynamicMenu();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _licenceWatchdogTimer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _performSecurityCheck();
    }
  }

  bool _securityCheckRunning = false;

  void _performSecurityCheck() async {
    if (_securityCheckRunning) return;
    _securityCheckRunning = true;
    final licenceProvider = Provider.of<LicenceProvider>(context, listen: false);
    // Vérification auprès du serveur (licence supprimée ou expirée pendant l'utilisation)
    bool isExpired;
    try {
      isExpired = await licenceProvider.mustBlockAccess();
    } finally {
      _securityCheckRunning = false;
    }

    if (isExpired) {
      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const LicenceRegistrationScreen()),
              (route) => false,
        );
      }
    }
  }

  void navigate(Widget screen) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }

  // Navigation Sécurisée (Utilisée UNIQUEMENT pour Ajustement)
  Future<void> _secureNavigate(Widget screen) async {
    bool authorized = await PinCodeDialog.show(context);
    if (authorized) {
      if (!mounted) return;
      navigate(screen);
    }
  }

  void _buildDynamicMenu() {
    final Map<String, MenuItem> allAvailableMenus = {
      'prevente': MenuItem(id: 'prevente', label: 'Pre/Vente', icon: Icons.point_of_sale, color: Colors.blue.shade700, onTap: () => navigate(VentesVersion.preVente())),
      'assurance': MenuItem(id: 'assurance', label: 'Pre/Vente Assurance', icon: Icons.health_and_safety, color: Colors.red.shade700, onTap: () => navigate(VentesVersion.assurance())),
      'carnet': MenuItem(id: 'carnet', label: 'Vente Carnet', icon: Icons.book, color: Colors.green.shade800, onTap: () => navigate(VentesVersion.carnet())),
      'caisse': MenuItem(id: 'caisse', label: 'Gestion Caisse', icon: Icons.calculate, color: Colors.lime.shade700, onTap: () => navigate(const CaisseScreen())),
      'perimes': MenuItem(id: 'perimes', label: 'Gestion Périmés', icon: Icons.dangerous, color: Colors.deepOrange.shade600, onTap: () => navigate(const PerimeMainScreen())),
      'evaluation': MenuItem(id: 'evaluation', label: 'Évaluation Vente', icon: Icons.bar_chart, color: Colors.green.shade700, onTap: () => navigate(const ProductEvaluationScreen())),
      'search': MenuItem(id: 'search', label: 'Recherche Article', icon: Icons.search, color: Colors.orange.shade700, onTap: () => navigate(const ProductSearchScreen())),
      'update_perim': MenuItem(id: 'update_perim', label: 'Mise à jour Péremption', icon: Icons.date_range, color: Colors.purple.shade700, onTap: () => navigate(const ExpirationUpdateScreen())),
      'delivery': MenuItem(id: 'delivery', label: 'Contrôle Livraison', icon: Icons.inventory_2, color: Colors.teal.shade700, onTap: () => navigate(const DeliveryListScreen())),
      'bl_control': MenuItem(id: 'bl_control', label: 'Pointage BL Stock', icon: Icons.checklist, color: Colors.cyan.shade700, onTap: () => navigate(const BlListScreen())),
      'reception': MenuItem(id: 'reception', label: 'Contrôle Réception', icon: Icons.inventory_2_outlined, color: Colors.indigo.shade700, onTap: () => navigate(const ReceptionListScreen())),
      'update_ean': MenuItem(id: 'update_ean', label: 'Mise à jour EAN', icon: Icons.qr_code_scanner, color: Colors.indigo.shade400, onTap: () => navigate(const EanUpdateScreen())),
      'update_emplacement': MenuItem(id: 'update_emplacement', label: 'Mise à jour Emplacement', icon: Icons.location_on, color: Colors.brown.shade400, onTap: () => navigate(const EmplacementUpdateScreen())),
      'stock': MenuItem(id: 'stock', label: 'État de Stock', icon: Icons.inventory, color: Colors.blueGrey.shade600, onTap: () => navigate(const StockReportScreen())),
      'depot': MenuItem(id: 'depot', label: 'Vente Dépôt', icon: Icons.store_mall_directory, color: Colors.brown.shade600, onTap: () => navigate(const DepotSaleListScreen())),
      'proforma': MenuItem(id: 'proforma', label: 'Proforma / Devis', icon: Icons.description, color: Colors.purple.shade600, onTap: () => navigate(const ProformaListScreen())),
      'analyse_article': MenuItem(id: 'analyse_article', label: 'Analyse Article', icon: Icons.analytics, color: Colors.blueGrey.shade700, onTap: () => navigate(const ArticleAnalysisScreen())),
      // SÉCURITÉ MAINTENUE ICI
      'ajustement': MenuItem(id: 'ajustement', label: 'Ajustement Stock', icon: Icons.inventory_2, color: Colors.orange.shade700, onTap: () => _secureNavigate(const AjustementScreen())),
      'ordonnance': MenuItem(id: 'ordonnance', label: 'Vérification Ordonnance', icon: Icons.receipt_long, color: Colors.teal.shade600, onTap: () => navigate(const PrescriptionCheckScreen())),
      'reception_bl': MenuItem(id: 'reception_bl', label: 'Réception BL', icon: Icons.local_shipping, color: Colors.teal.shade700, onTap: () => navigate(const ReceptionHomeScreen())),
      'retour_frs': MenuItem(id: 'retour_frs', label: 'Retour Fournisseur', icon: Icons.assignment_return, color: Colors.red.shade400, onTap: () => navigate(const RetourHomeScreen())),
      'empreinte': MenuItem(id: 'empreinte', label: 'Pointage local (non envoyé)', icon: Icons.fingerprint, color: Colors.deepPurple.shade400, onTap: () => navigate(const PointageHomeScreen())),
      'pointage_rh': MenuItem(id: 'pointage_rh', label: 'Pointage présence', icon: Icons.how_to_reg, color: Colors.indigo.shade500, onTap: () => navigate(const RhPointageScreen())),
    };

    final settings = Provider.of<SettingsProvider>(context);
    List<String> order = settings.menuOrder;
    List<String> hidden = settings.menusMasques; // + pointage local s'il n'est pas réactivé

    List<MenuItem> newList = [];

    for (String id in order) {
      if (allAvailableMenus.containsKey(id) && !hidden.contains(id)) {
        newList.add(allAvailableMenus[id]!);
        allAvailableMenus.remove(id);
      }
    }

    allAvailableMenus.forEach((id, item) {
      if (!hidden.contains(id)) {
        newList.add(item);
      }
    });

    bool changed = false;
    if (_displayMenuItems.length != newList.length) {
      changed = true;
    } else {
      for (int i = 0; i < newList.length; i++) {
        if (_displayMenuItems[i].id != newList[i].id) {
          changed = true;
          break;
        }
      }
    }

    if (changed) {
      _displayMenuItems = newList;
    }
  }

  Future<void> _showInfoPopup() async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const AlertDialog(
        content: Row(children: [CircularProgressIndicator(), SizedBox(width: 24), Text("Mise à jour...")]),
      ),
    );

    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    await Future.wait([
      _saleProvider.fetchPreventes(),
      _blProvider.fetchBonsLivraison(dtStart: today, dtEnd: today, query: '')
    ]);

    if (!mounted) return;
    Navigator.of(context).pop();

    showDialog(
      context: context,
      builder: (ctx) {
        final preventesCount = _saleProvider.preventes.length;
        final blCount = _blProvider.bonsLivraison.where((b) => b.statutTraitement != "TERMINE").length;

        return AlertDialog(
          title: const Text('Tâches en attente'),
          contentPadding: const EdgeInsets.symmetric(vertical: 8.0),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ListTile(
                leading: Icon(Icons.history_toggle_off, color: Colors.orange.shade700),
                title: Text('$preventesCount Prévente(s) en attente'),
                onTap: () { Navigator.of(ctx).pop(); navigate(VentesVersion.preVente(initialTabIndex: 2)); },
              ),
              ListTile(
                leading: Icon(Icons.checklist, color: Colors.cyan.shade700),
                title: Text('$blCount BL(s) à pointer'),
                onTap: () { Navigator.of(ctx).pop(); navigate(const BlListScreen(initialFilter: 'A_TRAITER')); },
              ),
            ],
          ),
          actions: [ TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Fermer')) ],
        );
      },
    );
  }

  Widget _buildLicenceStatusBanner() {
    return Consumer<LicenceProvider>(
      builder: (context, provider, child) {
        if (provider.status != LicenceStatus.valid || provider.licence == null) {
          return const SizedBox.shrink();
        }

        final days = provider.remainingDays;
        Color bgColor;
        String text;

        if (days <= 7) {
          bgColor = Colors.redAccent;
          text = "URGENT : Licence expire dans $days jour(s)";
        } else if (days <= 30) {
          bgColor = Colors.orange;
          text = "Attention : Licence expire dans $days jours";
        } else {
          bgColor = Colors.green.shade600;
          text = "Licence valide : $days jours restants";
        }

        return Container(
          width: double.infinity,
          color: bgColor,
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.timer, color: Colors.white, size: 16),
              const SizedBox(width: 8),
              Text(text, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final size = MediaQuery.of(context).size;
    final bool isTablet = size.width > 600;
    final int cols = isTablet ? 4 : 2;
    final int rows = 3;
    final int itemsPerPage = cols * rows;

    List<List<MenuItem>> pages = [];
    for (var i = 0; i < _displayMenuItems.length; i += itemsPerPage) {
      pages.add(_displayMenuItems.sublist(
          i, i + itemsPerPage > _displayMenuItems.length ? _displayMenuItems.length : i + itemsPerPage));
    }
    if (pages.isEmpty) pages.add([]);

    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        title: const Text(nomAppli),
        actions: [
          IconButton(icon: const Icon(Icons.info_outline), onPressed: _showInfoPopup, tooltip: 'Tâches en attente'),
          // 5.16.0 : « Messages » avec la pastille des non-lus (rien si le serveur n'a pas la messagerie).
          const EmplacementMessages(),

          // CORRECTION ICI : Accès direct SANS Code PIN aux Settings
          IconButton(
              icon: const Icon(Icons.settings),
              onPressed: () => navigate(const SettingsScreen()),
              tooltip: 'Configuration'
          ),

          // 4.4.0 : même bouton que l'en-tête de Prestige web (rond rouge, icône « power off »).
          BoutonDeconnexion(
            key: const Key('ancien_accueil_deconnexion'),
            tooltip: 'Déconnexion',
            onPressed: () {
              authProvider.logout();
              Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const LoginScreen()), (route) => false);
            },
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            _buildLicenceStatusBanner(),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildWelcomeCard(),
                    const SizedBox(height: 12),
                    Expanded(
                      child: PageView.builder(
                        controller: _pageController,
                        itemCount: pages.length,
                        onPageChanged: (index) => setState(() => _currentPage = index),
                        itemBuilder: (context, pageIndex) {
                          final pageItems = pages[pageIndex];
                          if (pageItems.isEmpty) return const Center(child: Text("Aucun menu disponible"));
                          return Column(
                            children: List.generate(rows, (rowIndex) {
                              return Expanded(
                                child: Row(
                                  children: List.generate(cols, (colIndex) {
                                    final itemIndex = rowIndex * cols + colIndex;
                                    if (itemIndex < pageItems.length) {
                                      return Expanded(child: Padding(padding: const EdgeInsets.all(6.0), child: _buildMenuCard(pageItems[itemIndex], isTablet)));
                                    } else {
                                      return const Expanded(child: SizedBox());
                                    }
                                  }),
                                ),
                              );
                            }),
                          );
                        },
                      ),
                    ),
                    if (pages.length > 1) _buildPageIndicator(pages.length),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWelcomeCard() {
    return Card(
      color: AppColors.primary,
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Consumer<AuthProvider>(
          builder: (context, auth, child) {
            return Row(
              children: [
                Icon(Icons.storefront, size: 40, color: Colors.white.withAlpha(204)),
                const SizedBox(width: 15),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Bienvenu(e) à ${auth.officine?.nomComplet ?? ''}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white), overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 4),
                      Text(auth.officine?.fullName ?? '', style: TextStyle(fontSize: 16, color: Colors.white.withAlpha(204)), overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildMenuCard(MenuItem item, bool isTablet) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        onTap: item.onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(4.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: item.color.withValues(alpha: 0.1), shape: BoxShape.circle),
                child: Icon(item.icon, size: 48, color: item.color),
              ),
              const SizedBox(height: 10),
              Flexible(
                child: Text(item.label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.black87), maxLines: 2, overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPageIndicator(int pageCount) {
    return Container(
      height: 30,
      alignment: Alignment.center,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(pageCount, (index) {
          return Container(
            width: 8.0, height: 8.0,
            margin: const EdgeInsets.symmetric(horizontal: 4.0),
            decoration: BoxDecoration(shape: BoxShape.circle, color: _currentPage == index ? AppColors.primary : AppColors.primary.withAlpha(77)),
          );
        }),
      ),
    );
  }
}