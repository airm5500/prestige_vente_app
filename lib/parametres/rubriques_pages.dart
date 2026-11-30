// lib/parametres/rubriques_pages.dart
// Réglages : pages des rubriques (Impression, Ventes, Stock & contrôles, Apparence, Équipe & pointage,
// Sécurité, Licence & appareil). Les interrupteurs et choix s'appliquent immédiatement (mêmes clés
// de stockage que la Configuration d'origine).
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:prestige_vente_app/api/models/officine.dart';
import 'package:prestige_vente_app/api/models/sale.dart';
import 'package:prestige_vente_app/paiements/mode_paiement_logo.dart';
import 'package:prestige_vente_app/api/models/user.dart';
import 'package:prestige_vente_app/connexion/reglages_connexion.dart';
import 'package:prestige_vente_app/interface_version.dart';
import 'package:prestige_vente_app/ordonnances/banc_essai/banc_essai_screen.dart';
import 'package:prestige_vente_app/ordonnances/o2/lecture_o2.dart';
import 'package:prestige_vente_app/ordonnances/o4/apprentissages_screen.dart';
import 'package:prestige_vente_app/ordonnances/o4/partage_o4.dart';
import 'package:prestige_vente_app/ordonnances/o5/lecture_avancee.dart';
import 'package:prestige_vente_app/ordonnances/o5/lecture_avancee_screen.dart';
import 'package:prestige_vente_app/parametres/parametres_logic.dart';
import 'package:prestige_vente_app/parametres/largeur_ticket_reglage.dart';
import 'package:prestige_vente_app/parametres/nom_appareil_reglage.dart';
import 'package:prestige_vente_app/parametres/parametres_widgets.dart';
import 'package:prestige_vente_app/reception/controle_bl_serveur.dart';
import 'package:prestige_vente_app/parametres/taille_ecran_reglage.dart';
import 'package:prestige_vente_app/pointage/pointage_logic.dart';
import 'package:prestige_vente_app/pointage/pointage_models.dart';
import 'package:prestige_vente_app/pointage/pointage_repository.dart';
import 'package:prestige_vente_app/providers/auth_provider.dart';
import 'package:prestige_vente_app/providers/licence_provider.dart';
import 'package:prestige_vente_app/providers/sale_provider.dart';
import 'package:prestige_vente_app/providers/settings_provider.dart';
import 'package:prestige_vente_app/reception/reception_logic.dart';
import 'package:prestige_vente_app/rh/empreintes_partagees.dart';
import 'package:prestige_vente_app/rh/identification.dart';
import 'package:prestige_vente_app/rh/confirmation_empreinte.dart';
import 'package:prestige_vente_app/rh/photo_controle.dart';
import 'package:prestige_vente_app/rh/pointage_rh.dart';
import 'package:prestige_vente_app/rh/photo_controle_screen.dart';
import 'package:prestige_vente_app/screens/auth/qr_code_preview_screen.dart';
import 'package:prestige_vente_app/screens/pointage/employees_screen.dart';
import 'package:prestige_vente_app/screens/pointage/fingerprint_diagnostic_screen.dart';
import 'package:prestige_vente_app/screens/pointage/pointage_report_screen.dart';
import 'package:prestige_vente_app/services/contraste_impression.dart';
import 'package:prestige_vente_app/services/receipt_service.dart';
import 'package:prestige_vente_app/services/ticket_1bit.dart' show ContrasteImpression;
import 'package:prestige_vente_app/services/ticket_prevente.dart';
import 'package:prestige_vente_app/services/search_mode.dart';
import 'package:prestige_vente_app/ventes/ventes_version.dart';
import 'package:prestige_vente_app/widgets/pin_code_dialog.dart';
import 'package:prestige_vente_app/accueil/accueil_metro.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:provider/provider.dart';
import 'package:prestige_vente_app/services/imprimante_sunmi.dart';

const _verified = 'Code administrateur vérifié';

// ---------------------------------------------------------------------------
// Impression
// ---------------------------------------------------------------------------

/// Ticket d'essai : aperçu en mode test, sinon imprimante Sunmi (message clair si absente).
Future<void> imprimerTicketEssai(BuildContext context) async {
  final settings = context.read<SettingsProvider>();
  final auth = context.read<AuthProvider>();
  final messenger = ScaffoldMessenger.of(context);
  if (!settings.isTestPrintMode) {
    bool connected = false;
    try {
      // 5.1.0 : terminal Sunmi → service d'impression réellement connecté.
      connected = await ImprimanteSunmi.pret();
    } catch (_) {
      connected = false;
    }
    if (!context.mounted) return;
    if (!connected) {
      messenger.showSnackBar(const SnackBar(
        backgroundColor: Color(0xFFDC2626),
        content: Text('Aucune imprimante Sunmi détectée sur cet appareil. Activez le mode test pour voir un aperçu à l\'écran.'),
      ));
      return;
    }
  }
  final now = DateTime.now();
  final ref = 'ESSAI${DateFormat('yyMMddHHmm').format(now)}';
  try {
    await ReceiptService().printSaleTicket(
      context: context,
      officine: auth.officine ?? Officine(fullName: 'Ticket d\'essai', nomComplet: 'PRESTIGE VENTE'),
      saleSummary: SaleSummary(montant: 1000, montantNet: 1000, reference: ref),
      items: [
        SaleItemDetail(
          lgPREENREGISTREMENTDETAILID: 'essai',
          lgFAMILLEID: 'essai',
          strNAME: 'ARTICLE D\'ESSAI',
          intCIP: '0000000',
          intQUANTITY: 1,
          intPRICEUNITAIR: 1000,
          intPRICE: 1000,
          strREF: ref,
        ),
      ],
      paymentMethod: PaymentMethod(id: 'essai', name: 'Espèces'),
      currentUser: auth.user ?? User(userId: '', login: '', firstName: 'Essai', lastName: '', officineName: ''),
      isTestMode: settings.isTestPrintMode,
      paperWidth: settings.paperWidth,
      showQrCode: settings.showQrCodeOnSaleTicket,
      ticketCodeType: settings.ticketCodeType,
    );
  } catch (_) {
    messenger.showSnackBar(const SnackBar(backgroundColor: Color(0xFFDC2626), content: Text('Impression impossible. Vérifiez l\'imprimante.')));
  }
}

class ImpressionPage extends StatefulWidget {
  final Future<void> Function(BuildContext) printTest;
  const ImpressionPage({super.key, required this.printTest});

  @override
  State<ImpressionPage> createState() => _ImpressionPageState();
}

class _ImpressionPageState extends State<ImpressionPage> {
  bool _printing = false;

  Future<void> _print() async {
    if (_printing) return;
    setState(() => _printing = true);
    await widget.printTest(context);
    if (!mounted) return;
    setState(() => _printing = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SettingsProvider>();
    return RubriquePage(
      title: Rubrique.impression.title,
      subtitle: 'Appliqué immédiatement',
      bottom: BottomBar(children: [
        SizedBox(
          height: 48,
          child: ElevatedButton.icon(
            style: navyButton,
            onPressed: _printing ? null : _print,
            icon: const Icon(Icons.print),
            label: const FittedBox(child: Text('IMPRIMER UN TICKET D\'ESSAI')),
          ),
        ),
      ]),
      children: [
        const SectionLabel('Largeur du ticket'),
        // 4.14.0 : largeur imposée par l'imprimante intégrée ; page de test.
        const ChoixLargeurTicket(),
        // 5.4.0 : libellés fins et pâles sur le ticket du serveur (SUNMI V3) → contraste renforcé par défaut.
        const SectionLabel('Contraste d\'impression'),
        ValueListenableBuilder<ContrasteImpression>(
          valueListenable: ReglageContraste.courant,
          builder: (context, c, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Segmented<ContrasteImpression>(
              key: const ValueKey('contraste-impression'),
              options: const [(ContrasteImpression.normal, 'Normal'), (ContrasteImpression.renforce, 'Renforcé')],
              value: c,
              onChanged: ReglageContraste.choisir,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
              child: Text(
                c == ContrasteImpression.renforce
                    ? 'Traits fins épaissis, noir pur : textes plus lisibles sur le papier thermique.'
                    : 'Rendu d\'avant la 5.4.0 (textes fins plus pâles).',
                style: const TextStyle(fontSize: 13, color: Color(0xFF475569)),
              ),
            ),
          ]),
        ),
        const SectionLabel('Type de code sur le ticket'),
        Segmented<String>(
          options: const [('QR_CODE', 'QR code'), ('BARCODE', 'Code-barres')],
          value: s.ticketCodeType,
          onChanged: s.setTicketCodeType,
        ),
        const SizedBox(height: 12),
        SwitchCard(
          title: 'Afficher le QR / code-barres (vente)',
          subtitle: 'Sur le ticket de vente comptant',
          value: s.showQrCodeOnSaleTicket,
          onChanged: s.setShowQrCodeOnSaleTicket,
        ),
        CounterCard(
          key: const Key('tickets_vente'),
          title: 'Tickets par vente',
          subtitle: 'Vente simple',
          value: s.numberOfTickets,
          min: 1,
          max: 3,
          onChanged: s.setNumberOfTickets,
        ),
        CounterCard(
          key: const Key('tickets_assurance'),
          title: 'Tickets par vente assurance',
          value: s.numberOfTicketsAssurance,
          min: 1,
          max: 3,
          onChanged: s.setNumberOfTicketsAssurance,
        ),
        // 4.1.1 : produits sur le ticket de prévente du comptoir (désactivé par défaut : ticket d'origine).
        SwitchCard(
          key: const Key('afficher_produits_prevente'),
          title: TicketPrevente.libelleReglage,
          subtitle: TicketPrevente.aideReglage,
          value: s.afficherProduitsPrevente,
          onChanged: s.setAfficherProduitsPrevente,
        ),
        SwitchCard(
          title: 'Mode test d\'impression',
          subtitle: 'Aperçu à l\'écran au lieu d\'imprimer',
          value: s.isTestPrintMode,
          onChanged: s.setTestPrintMode,
        ),
        ResetDefaultsButton(
          rubrique: 'Impression',
          detail: '58 mm, contraste renforcé, QR code, code non affiché sur la vente, produits non affichés sur la prévente, '
              '1 ticket (2 en assurance), mode test désactivé.',
          onReset: () async {
            await ReglageContraste.choisir(ReglageContraste.parDefaut);
            await s.setPaperWidth(58);
            await s.setTicketCodeType('QR_CODE');
            await s.setShowQrCodeOnSaleTicket(false);
            await s.setAfficherProduitsPrevente(false);
            await s.setNumberOfTickets(1);
            await s.setNumberOfTicketsAssurance(2);
            await s.setTestPrintMode(false);
          },
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Ventes
// ---------------------------------------------------------------------------

class VentesPage extends StatefulWidget {
  const VentesPage({super.key});

  @override
  State<VentesPage> createState() => _VentesPageState();
}

class _VentesPageState extends State<VentesPage> {
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!mounted || context.read<SettingsProvider>().localIp.isEmpty) return;
    setState(() => _loading = true);
    await context.read<SaleProvider>().fetchPaymentMethodsWithQr();
    if (!mounted) return;
    setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SettingsProvider>();
    final methods = context.watch<SaleProvider>().paymentMethodsWithQr;
    return RubriquePage(
      title: Rubrique.ventes.title,
      subtitle: _verified,
      children: [
        const SettingCard(padding: EdgeInsets.symmetric(vertical: 4), child: VentesVersionTile()),
        const SectionLabel('Modes de paiement proposés'),
        if (s.localIp.isEmpty)
          const InfoBanner.warning('Veuillez d\'abord configurer l\'IP du serveur.')
        else if (_loading)
          const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()))
        else if (methods.isEmpty)
          SettingCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('Modes de paiement non chargés : le serveur n\'a pas répondu (Wifi, IP, serveur éteint).',
                  style: TextStyle(color: Color(0xFF7F1D1D))),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('Réessayer')),
              ),
            ]),
          )
        else ...[
          for (final m in methods)
            SettingCard(
              padding: EdgeInsets.zero,
              child: CheckboxListTile(
                controlAffinity: ListTileControlAffinity.leading,
                activeColor: Pal.navy,
                secondary: ModePaiementLogo(modeId: m.id, libelle: m.name, size: 32),
                title: Text(m.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: m.qrCode != null ? const Text('QR configuré') : (m.imageALire ? const Text('QR configuré (image non lue)') : null),
                value: s.enabledPaymentMethodIds.contains(m.id),
                onChanged: (v) {
                  if (v != null) s.togglePaymentMethod(m.id, v);
                },
              ),
            ),
          LinkCard(
            icon: Icons.qr_code_2,
            title: 'Aperçu des QR codes de paiement',
            subtitle: 'Modes de paiement activés',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const QrCodePreviewScreen())),
          ),
        ],
        const SectionLabel('Assurance et produits'),
        CounterCard(
          key: const Key('max_tiers'),
          title: 'Tiers payants max (assurance)',
          value: s.maxTiersPayants,
          min: 1,
          max: 3,
          onChanged: s.setMaxTiersPayants,
        ),
        SwitchCard(title: 'Masquer les produits « RV »', value: s.hideRvProducts, onChanged: s.setHideRvProducts),
        const SectionLabel('Ordonnances'),
        const LectureO2Reglages(),
        const ApprentissagesReglages(),
        const LectureAvanceeReglages(),
        LinkCard(
          key: const Key('banc_essai_ordonnances'),
          icon: Icons.science_outlined,
          title: 'Banc d\'essai ordonnances',
          subtitle: 'Mesure de la lecture sur vos images (rien n\'est envoyé)',
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BancEssaiScreen())),
        ),
        ResetDefaultsButton(
          rubrique: 'Ventes',
          detail: '2 tiers payants max, produits « RV » masqués (la version des ventes et les modes de paiement ne changent pas).',
          onReset: () async {
            await s.setMaxTiersPayants(2);
            await s.setHideRvProducts(true);
          },
        ),
      ],
    );
  }
}

/// Interrupteurs de la nouvelle lecture des ordonnances (O2), désactivés par défaut.
class LectureO2Reglages extends StatefulWidget {
  const LectureO2Reglages({super.key});

  @override
  State<LectureO2Reglages> createState() => _LectureO2ReglagesState();
}

class _LectureO2ReglagesState extends State<LectureO2Reglages> {
  @override
  void initState() {
    super.initState();
    LectureO2.charger();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ModeLecture>(
        valueListenable: LectureO2.mode,
        builder: (context, mode, _) => ValueListenableBuilder<bool>(
          valueListenable: LectureO2.ameliorerImage,
          builder: (context, image, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SettingCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const SettingText('Lecture des ordonnances'),
                const SizedBox(height: 6),
                Segmented<ModeLecture>(
                  key: const Key('lecture_mode'),
                  options: const [(ModeLecture.actuelle, 'Actuelle'), (ModeLecture.o2, 'O2'), (ModeLecture.o3, 'O3'), (ModeLecture.o3Fragments, 'O3+')],
                  value: mode,
                  onChanged: LectureO2.definirMode,
                ),
                const SizedBox(height: 6),
                Text(
                  switch (mode) {
                    ModeLecture.actuelle => 'Lecture d\'origine.',
                    ModeLecture.o2 => 'Photo guidée de la page, zone des médicaments, lignes numérotées.',
                    ModeLecture.o3 => 'O2 + correspondance catalogue améliorée (3 propositions avec confiance).',
                    ModeLecture.o3Fragments => 'O3 + propositions par fragments sûrs (« …PHOS… »), toujours à vérifier.',
                  } +
                      (mode == ModeLecture.actuelle ? '' : ' À garder seulement si le banc d\'essai donne un meilleur score.'),
                  style: const TextStyle(fontSize: 12.5, color: Pal.muted),
                ),
              ]),
            ),
            if (mode != ModeLecture.actuelle)
              SwitchCard(
                key: const Key('lecture_o2_image'),
                title: 'Améliorer l\'image (contraste, ombres)',
                subtitle: 'Mesurez-le aussi au banc d\'essai avant de l\'activer.',
                value: image,
                onChanged: LectureO2.definirAmeliorerImage,
              ),
          ]),
        ),
      );
}

/// O4 : partage des apprentissages (activé par défaut seulement si le serveur a la capacité) et gestion.
class ApprentissagesReglages extends StatefulWidget {
  const ApprentissagesReglages({super.key});

  @override
  State<ApprentissagesReglages> createState() => _ApprentissagesReglagesState();
}

class _ApprentissagesReglagesState extends State<ApprentissagesReglages> {
  @override
  void initState() {
    super.initState();
    final p = PartageO4.instance;
    p.charger().then((_) async {
      await p.verifierCapacite();
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = PartageO4.instance;
    return ValueListenableBuilder<bool?>(
      valueListenable: p.choix,
      builder: (context, _, __) => ValueListenableBuilder<bool?>(
        valueListenable: p.capacite,
        builder: (context, cap, __) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SwitchCard(
            key: const Key('appr_partage_switch'),
            title: 'Partager les apprentissages avec les autres terminaux',
            subtitle: cap == false
                ? 'Le serveur ne gère pas le partage : apprentissage sur cet appareil seulement.'
                : 'Seul le nom du médicament lu et le produit validé sont envoyés (jamais l\'ordonnance).',
            value: p.actif,
            onChanged: cap == false ? null : (v) => p.definirPartage(v).then((_) => mounted ? setState(() {}) : null),
          ),
          LinkCard(
            key: const Key('apprentissages_ordonnances'),
            icon: Icons.school_outlined,
            title: 'Apprentissages des ordonnances',
            subtitle: 'Produits validés retenus : liste, recherche, oublier',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ApprentissagesScreen())),
          ),
        ]),
      ),
    );
  }
}

/// O5 : lecture avancée en ligne — désactivée par défaut, activée seulement après l'écran de consentement.
class LectureAvanceeReglages extends StatefulWidget {
  const LectureAvanceeReglages({super.key});

  @override
  State<LectureAvanceeReglages> createState() => _LectureAvanceeReglagesState();
}

class _LectureAvanceeReglagesState extends State<LectureAvanceeReglages> {
  @override
  void initState() {
    super.initState();
    final la = LectureAvancee.instance;
    la.charger().then((_) async {
      await la.verifierCapacite();
      if (mounted) setState(() {});
    });
  }

  Future<void> _changer(bool v) async {
    final la = LectureAvancee.instance;
    if (v && !await demanderConsentementO5(context)) return;
    await la.definir(v);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final la = LectureAvancee.instance;
    return ValueListenableBuilder<bool>(
      valueListenable: la.active,
      builder: (context, active, _) => ValueListenableBuilder<bool?>(
        valueListenable: la.capacite,
        builder: (context, cap, __) => SwitchCard(
          key: const Key('o5_reglage'),
          title: 'Lecture avancée en ligne (avec consentement)',
          subtitle: cap == false
              ? 'Le serveur ne la propose pas (non configurée) : le bouton n\'apparaît pas.'
              : active
                  ? 'Activée${la.consentementLe == null ? '' : ' (consentement du ${DateFormat('dd/MM/yyyy').format(la.consentementLe!)})'} : '
                      'zone des médicaments masquée, envoyée au service externe par le serveur.'
                  : 'Désactivée. Données de santé envoyées à un service externe, coût par lecture : consentement demandé.',
          value: active,
          onChanged: _changer,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Stock & contrôles
// ---------------------------------------------------------------------------

class StockPage extends StatefulWidget {
  const StockPage({super.key});

  @override
  State<StockPage> createState() => _StockPageState();
}

class _StockPageState extends State<StockPage> {
  ReceptionSettings? _reception;

  @override
  void initState() {
    super.initState();
    ReceptionSettings.load().then((r) {
      if (mounted) setState(() => _reception = r);
    });
    // 5.7.0 (demande 75) : réglages communs du contrôle des BL relus (paramètre du serveur, droits du profil).
    ControleBlServeur.instance.relire().then((_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _saveReception(ReceptionSettings r) async {
    setState(() => _reception = r);
    try {
      await r.save();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Réglage de réception non enregistré.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SettingsProvider>();
    final r = _reception;
    return RubriquePage(
      title: Rubrique.stock.title,
      subtitle: _verified,
      children: [
        const SectionLabel('Droits'),
        // 5.7.0 (demande 75) : droits du profil et paramètre commun quand le serveur les donne (lecture seule).
        SwitchCard(
          key: const Key('bl_modifier_controle_livraison'),
          title: 'Modifier le contrôle livraison',
          subtitle: s.controleLivraisonServeur ? '${ControleBlServeur.definiSurServeur} (droit du profil)' : null,
          value: s.canEditDeliveryControl,
          onChanged: s.controleLivraisonServeur ? null : s.setCanEditDeliveryControl,
        ),
        SwitchCard(
          key: const Key('bl_modifier_pointage'),
          title: 'Modifier le pointage BL',
          subtitle: s.pointageBlServeur ? '${ControleBlServeur.definiSurServeur} (droit du profil)' : null,
          value: s.canEditBlControl,
          onChanged: s.pointageBlServeur ? null : s.setCanEditBlControl,
        ),
        const SectionLabel('Comparaison stock BL'),
        IgnorePointer(
          key: const Key('bl_comparaison'),
          ignoring: s.comparaisonBlServeur,
          child: Opacity(
            opacity: s.comparaisonBlServeur ? 0.7 : 1,
            child: Segmented<String>(
              options: const [('theorique', 'Théorique'), ('machine', 'Machine')],
              value: s.blStockComparisonMode,
              onChanged: s.setBlStockComparisonMode,
            ),
          ),
        ),
        if (s.comparaisonBlServeur)
          const Padding(
            key: Key('bl_comparaison_serveur'),
            padding: EdgeInsets.fromLTRB(4, 6, 4, 0),
            child: Text('${ControleBlServeur.definiSurServeur} : paramètre commun à tous les terminaux.', style: TextStyle(color: Pal.muted, fontSize: 13)),
          ),
        const SectionLabel('Réception BL (cet appareil)'),
        if (r == null)
          const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator()))
        else ...[
          SettingCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SettingText('Péremption courte en dessous de'),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final m in const [3, 6, 9, 12])
                  ChoiceChip(
                    label: Text('$m mois'),
                    selected: r.shortExpiryMonths == m,
                    onSelected: (_) => _saveReception(r.copyWith(shortExpiryMonths: m)),
                  ),
              ]),
            ]),
          ),
          SwitchCard(
            title: 'Valider l\'entrée en stock sur ce terminal',
            subtitle: 'Le droit « Entrée en stock » de l\'utilisateur est aussi vérifié par Prestige.',
            value: r.terminalValidation,
            onChanged: (v) => _saveReception(r.copyWith(terminalValidation: v)),
          ),
        ],
        ResetDefaultsButton(
          rubrique: 'Stock & contrôles',
          detail: 'contrôles modifiables, comparaison théorique, péremption courte à 6 mois, validation sur le terminal désactivée.',
          onReset: () async {
            await s.setCanEditDeliveryControl(true);
            await s.setCanEditBlControl(true);
            await s.setBlStockComparisonMode('theorique');
            await _saveReception(const ReceptionSettings());
          },
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Apparence
// ---------------------------------------------------------------------------

class ApparencePage extends StatefulWidget {
  final ListPresentation initial;
  final Future<void> Function(BuildContext) openOrganiser;

  /// Choix de la présentation (thème) : compte administrateur seulement ; sinon la présentation
  /// en place est seulement indiquée.
  final bool choixPresentation;

  /// Code administrateur de la taille de l'écran (Réglages : code déjà vérifié gardé ; défaut :
  /// PinCodeDialog.show).
  final Future<bool> Function(BuildContext)? adminCheck;
  const ApparencePage({super.key, required this.initial, required this.openOrganiser, this.choixPresentation = true, this.adminCheck});

  @override
  State<ApparencePage> createState() => _ApparencePageState();
}

class _ApparencePageState extends State<ApparencePage> {
  late ListPresentation _p = widget.initial;

  static String _detail(ListPresentation p) => switch (p) {
        ListPresentation.dashboard => 'Chiffres clés et cartes',
        ListPresentation.compact => 'Listes denses',
        ListPresentation.guided => 'Étapes, bouton ambre',
      };

  Future<void> _choose(ListPresentation p) async {
    setState(() => _p = p);
    await PresentationPrefs.save(p);
  }

  @override
  Widget build(BuildContext context) => RubriquePage(
        title: Rubrique.apparence.title,
        children: [
          const SectionLabel('Présentation de tous les menus'),
          if (!widget.choixPresentation)
            SettingCard(
              key: const Key('presentation_reservee'),
              child: SettingText('Présentation : ${_p.label}', subtitle: 'Choix réservé au compte administrateur.'),
            ),
          for (final p in ListPresentation.values)
            if (widget.choixPresentation)
            SettingCard(
              padding: EdgeInsets.zero,
              child: RadioListTile<ListPresentation>(
                key: Key('presentation_${p.name}'),
                activeColor: Pal.navy,
                value: p,
                groupValue: _p,
                onChanged: (v) {
                  if (v != null) _choose(v);
                },
                title: Text(p.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(_detail(p)),
              ),
            ),
          if (widget.choixPresentation)
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 0, 4, 4),
            child: Text('Chaque menu peut toujours changer de présentation avec son bouton « Présentation ».',
                style: TextStyle(fontSize: 12.5, color: Pal.muted)),
          ),
          const SectionLabel('Accueil'),
          LinkCard(
            icon: Icons.dashboard_customize,
            title: 'Organiser l\'accueil',
            subtitle: 'Ordre, favoris et menus masqués',
            locked: true,
            onTap: () => widget.openOrganiser(context),
          ),
          // 5.2.0 : présentation de l'accueil (Actuelle / Metro mosaïque / Metro bandes), administrateur comme ci-dessus.
          PresentationAccueilSetting(choix: widget.choixPresentation),
          const SettingCard(padding: EdgeInsets.symmetric(vertical: 4), child: InterfaceVersionTile()),
          const SectionLabel('Recherche'),
          const SearchModeSetting(),
          // Taille de l'écran (4.0.1) : code administrateur, appliquée au prochain lancement.
          const SectionLabel('Affichage'),
          SettingCard(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: TailleEcranSetting(verifierPin: widget.adminCheck, couleurAide: Pal.muted),
          ),
        ],
      );
}

/// 5.2.0 — Présentation de l'accueil : « Actuelle » (par défaut), « Metro mosaïque », « Metro bandes ».
/// Enregistrée sur l'appareil ([PresentationPrefs.saveAccueil]) et appliquée immédiatement ; chaque choix montre un
/// petit aperçu et une description. Choix réservé au compte administrateur (comme la présentation des menus) ;
/// sinon la présentation en place est seulement indiquée.
class PresentationAccueilSetting extends StatelessWidget {
  final bool choix;
  const PresentationAccueilSetting({super.key, this.choix = true});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<AccueilPresentation>(
        valueListenable: PresentationPrefs.accueil,
        builder: (context, p, _) {
          if (!choix) {
            return SettingCard(
              key: const Key('presentation_accueil_reservee'),
              child: SettingText('Présentation de l\'accueil : ${p.label}', subtitle: 'Modifiable par le compte administrateur.'),
            );
          }
          return SettingCard(
            key: const Key('presentation_accueil'),
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 6, 16, 2),
                child: SettingText('Présentation de l\'accueil', subtitle: 'Enregistrée sur cet appareil, appliquée tout de suite.'),
              ),
              for (final v in AccueilPresentation.values)
                RadioListTile<AccueilPresentation>(
                  key: Key('presentation_accueil_${v.name}'),
                  activeColor: Pal.navy,
                  value: v,
                  groupValue: p,
                  onChanged: (x) {
                    if (x != null) PresentationPrefs.saveAccueil(x);
                  },
                  title: Text(v.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(v.description),
                  secondary: ApercuAccueil(v),
                ),
            ]),
          );
        },
      );
}

/// Petit aperçu (dessin) d'une présentation de l'accueil, pour l'écran de réglage.
class ApercuAccueil extends StatelessWidget {
  final AccueilPresentation presentation;
  const ApercuAccueil(this.presentation, {super.key});

  static const _couleurs = [Color(0xFF1976D2), Color(0xFFD32F2F), Color(0xFF2E7D32), Color(0xFF6D4C41), Color(0xFF8E24AA), Color(0xFF00796B)];

  @override
  Widget build(BuildContext context) {
    Widget bloc(Color c, {double r = 1.5}) => SizedBox.expand(child: DecoratedBox(decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(r))));
    const g = SizedBox(width: 2, height: 2);
    final Widget contenu = switch (presentation) {
      AccueilPresentation.actuelle => Column(children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) g,
            Expanded(
              child: Row(children: [
                for (var j = 0; j < 3; j++) ...[
                  if (j > 0) g,
                  Expanded(
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(2.5)),
                      child: Center(child: Container(width: 5, height: 5, decoration: BoxDecoration(color: _couleurs[(i * 3 + j) % 6], shape: BoxShape.circle))),
                    ),
                  ),
                ],
              ]),
            ),
          ],
        ]),
      AccueilPresentation.metroMosaique => Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(flex: 2, child: bloc(_couleurs[0])),
          g,
          Expanded(
            flex: 2,
            child: Column(children: [
              Expanded(child: Row(children: [Expanded(child: bloc(_couleurs[2])), g, Expanded(child: bloc(_couleurs[4]))])),
              g,
              Expanded(child: bloc(_couleurs[5])),
            ]),
          ),
        ]),
      AccueilPresentation.metroBandes => Column(children: [
          Expanded(child: Row(children: [Expanded(flex: 5, child: bloc(_couleurs[0])), g, Expanded(flex: 4, child: bloc(_couleurs[1]))])),
          g,
          Expanded(child: Row(children: [Expanded(flex: 3, child: bloc(_couleurs[2])), g, Expanded(flex: 6, child: bloc(_couleurs[5]))])),
          g,
          Expanded(child: bloc(_couleurs[4])),
        ]),
    };
    return Container(
      key: ValueKey('apercu_accueil_${presentation.name}'),
      width: 56,
      height: 44,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: switch (presentation) {
          AccueilPresentation.actuelle => Pal.page,
          AccueilPresentation.metroMosaique => MetroCharte.fondMosaique,
          AccueilPresentation.metroBandes => Colors.white,
        },
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Pal.line),
      ),
      child: contenu,
    );
  }
}

/// Recherche texte des produits, clients et tiers payants : « Commence par » / « Contient ».
class SearchModeSetting extends StatelessWidget {
  const SearchModeSetting({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<SearchMode>(
        valueListenable: SearchModePrefs.mode,
        builder: (context, mode, _) => SettingCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SettingText('Recherche des produits, clients et tiers payants',
                subtitle: 'Les codes scannés ou tapés (CIP, EAN) cherchent toujours le produit exact.'),
            const SizedBox(height: 10),
            Segmented<SearchMode>(
              key: const Key('recherche_mode'),
              options: [for (final m in SearchMode.values) (m, m.label)],
              value: mode,
              onChanged: SearchModePrefs.save,
            ),
            const SizedBox(height: 8),
            Text(
              mode == SearchMode.contient
                  ? 'Le nom contient le texte tapé, mots dans l\'ordre (dès 3 caractères) : « doli 1000 » trouve « DOLIPRANE 1000MG ».'
                  : 'Le nom commence par le texte tapé : « doli » trouve « DOLIPRANE… », « 1000 » ne le trouve pas.',
              style: const TextStyle(fontSize: 12.5, color: Pal.muted),
            ),
          ]),
        ),
      );
}

// ---------------------------------------------------------------------------
// Équipe & pointage
// ---------------------------------------------------------------------------

String pointageSummary(PointageSettings s) => switch (s.badgeMode) {
      BadgeMode.off => 'Empreinte / PIN selon l\'appareil',
      BadgeMode.only => 'Badge uniquement',
      BadgeMode.both => 'Badge ou empreinte / PIN',
    } +
    (s.badgeEnabled && s.pinAfterBadge ? ' · PIN après le badge' : '');

class EquipePage extends StatefulWidget {
  final PointageRepository repository;

  /// Photo de contrôle (tests) ; par défaut le service de l'application.
  final PhotoControle? photo;

  /// Coffre des empreintes (tests) ; par défaut celui du terminal de pointage.
  final CoffreEmpreintes? coffreEmpreintes;
  const EquipePage({super.key, required this.repository, this.photo, this.coffreEmpreintes});

  @override
  State<EquipePage> createState() => _EquipePageState();
}

class _EquipePageState extends State<EquipePage> {
  PointageSettings _settings = const PointageSettings();
  DeviceCapability? _capability;
  ReglagesPointageTerminal _terminal = const ReglagesPointageTerminal();

  late final PhotoControle _photo = widget.photo ?? PhotoControle.instance ?? PhotoControle();

  /// État du partage des empreintes et nombre d'employés enrôlés sur ce terminal (4.4.0).
  late final Future<(StatutPartageEmpreintes, int)> _etatEmpreintes = () async {
    final coffre = widget.coffreEmpreintes ?? PointageRh.instance.identification?.coffre ?? const CoffreEmpreintesSecurise();
    var n = 0;
    try {
      n = (await coffre.lire()).values.where((e) => e.modeles.isNotEmpty).length;
    } catch (_) {}
    return (await EmpreintesPartagees.lireStatut(), n);
  }();

  @override
  void initState() {
    super.initState();
    widget.repository.loadSettings().then((s) {
      if (mounted) setState(() => _settings = s);
    }).catchError((_) {});
    _photo.reglages().then((r) {
      if (mounted) setState(() => _terminal = r);
    }).catchError((_) {});
    _photo.registre.charger().catchError((_) {});
  }

  /// Réglages du terminal (photo de contrôle, simple bouton, conservation) : appliqués tout de suite.
  Future<void> _majTerminal(ReglagesPointageTerminal r) async {
    setState(() => _terminal = r);
    try {
      await r.enregistrer();
    } catch (_) {}
    // Durée raccourcie : les photos trop anciennes sont effacées aussitôt.
    await _photo.registre.purger();
  }

  /// Même dialogue que l'accueil du pointage (le code administrateur est déjà vérifié).
  Future<void> _editMethod() async {
    var draft = _settings;
    final saved = await showDialog<PointageSettings>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Méthode de pointage'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final m in BadgeMode.values)
                RadioListTile<BadgeMode>(
                  contentPadding: EdgeInsets.zero,
                  title: Text(m.label),
                  value: m,
                  groupValue: draft.badgeMode,
                  onChanged: (v) => setLocal(() => draft = draft.copyWith(badgeMode: v)),
                ),
              if (draft.badgeEnabled)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Code PIN après le badge'),
                  subtitle: const Text('Empêche de pointer avec le badge d\'un collègue.'),
                  value: draft.pinAfterBadge,
                  onChanged: (v) => setLocal(() => draft = draft.copyWith(pinAfterBadge: v ?? false)),
                ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Annuler')),
            ElevatedButton(onPressed: () => Navigator.of(ctx).pop(draft), child: const Text('Enregistrer')),
          ],
        ),
      ),
    );
    if (saved == null) return;
    await widget.repository.saveSettings(saved);
    if (mounted) setState(() => _settings = saved);
  }

  Future<void> _employees() async {
    _capability ??= await DeviceCapability.detect().catchError((_) => const DeviceCapability(mode: PointageMode.pinOrName));
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => EmployeesScreen(repository: widget.repository, capability: _capability),
    ));
  }

  SettingsProvider? _reglages(BuildContext context) {
    try {
      return Provider.of<SettingsProvider>(context);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final reglages = _reglages(context);
    return RubriquePage(
        title: Rubrique.equipe.title,
        subtitle: _verified,
        children: [
          // Le pointage présence (Prestige) se fait par Accueil › Équipe › Pointage présence. Ce qui suit concerne le
          // pointage LOCAL : rien n'est envoyé à Prestige ; ses données restent sur l'appareil (rapport, export).
          const SectionLabel('Pointage local (non envoyé à Prestige)'),
          const InfoBanner.warning(
              'Le pointage local (empreinte / PIN) garde les pointages sur cet appareil : ils n\'apparaissent pas dans '
              'Prestige. Pour pointer dans Prestige : Accueil › Équipe › Pointage présence.'),
          if (reglages != null)
            SwitchCard(
              key: const Key('pointage_local_visible'),
              title: 'Afficher le menu « Pointage local » à l\'accueil',
              subtitle: 'Masqué par défaut. Les pointages déjà faits restent consultables ici (Rapport et analyse, export).',
              value: reglages.pointageLocalVisible,
              onChanged: (v) => reglages.setPointageLocalVisible(v),
            ),
          LinkCard(icon: Icons.tune, title: 'Méthode de pointage', subtitle: pointageSummary(_settings), onTap: _editMethod),
          LinkCard(
            icon: Icons.people,
            title: 'Employés',
            subtitle: 'Ajouter, horaires, code PIN, badge (code-barres, QR, NFC), empreinte',
            onTap: _employees,
          ),
          LinkCard(
            icon: Icons.insights,
            title: 'Rapport et analyse',
            subtitle: 'Présence, retards, heures, comportement',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PointageReportScreen(repository: widget.repository))),
          ),
          LinkCard(
            icon: Icons.fingerprint,
            title: 'Diagnostic du lecteur',
            subtitle: 'Vérifier le lecteur de cet appareil',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FingerprintDiagnosticScreen())),
          ),
          // Anti-fraude (pointage pour un collègue) : Pointage présence ET pointage local de CE terminal.
          const SectionLabel('Pointage sur ce terminal (contrôle)'),
          SwitchCard(
            key: const Key('rh_reglage_photo'),
            title: 'Photo de contrôle au pointage badge',
            subtitle: 'Après la lecture du badge (scanner, caméra, NFC), la caméra avant photographie l\'employé (aperçu et '
                'compte à rebours). Sans caméra, le pointage se fait quand même, marqué « sans photo ». L\'empreinte ne change pas.',
            value: _terminal.photoBadge,
            onChanged: (v) => _majTerminal(_terminal.copie(photoBadge: v)),
          ),
          SwitchCard(
            key: const Key('rh_reglage_simple_bouton'),
            title: 'Autoriser le pointage par simple bouton sur ce terminal',
            subtitle: '« Mon pointage » (boutons Arrivée / Départ) et, dans le pointage local, le choix du nom sans PIN ni '
                'empreinte. À désactiver sur un terminal partagé : seuls le badge (avec photo) et l\'empreinte restent possibles.',
            value: _terminal.simpleBouton,
            onChanged: (v) => _majTerminal(_terminal.copie(simpleBouton: v)),
          ),
          // 5.3.0 : confirmation par une empreinte Android après le badge / code (désactivée par défaut).
          SwitchCard(
            key: const Key('rh_reglage_confirmation_empreinte'),
            title: titreReglageConfirmationEmpreinte,
            subtitle: texteReglageConfirmationEmpreinte,
            value: _terminal.confirmationEmpreinte,
            onChanged: (v) => _majTerminal(_terminal.copie(confirmationEmpreinte: v)),
          ),
          SettingCard(
            child: Row(children: [
              const Expanded(
                child: SettingText('Conservation des photos',
                    subtitle: 'Sur ce terminal uniquement ; effacées automatiquement ensuite.'),
              ),
              const SizedBox(width: 8),
              DropdownButton<int>(
                key: const Key('rh_reglage_retention'),
                value: ReglagesPointageTerminal.retentionsProposees.contains(_terminal.retentionJours) ? _terminal.retentionJours : null,
                hint: Text('${_terminal.retentionJours} jours'),
                items: [
                  for (final j in ReglagesPointageTerminal.retentionsProposees) DropdownMenuItem(value: j, child: Text('$j jours')),
                ],
                onChanged: (j) => j == null ? null : _majTerminal(_terminal.copie(retentionJours: j)),
              ),
            ]),
          ),
          ListenableBuilder(
            listenable: _photo.registre,
            builder: (context, _) {
              final n = _photo.registre.anomaliesNonTraitees;
              return LinkCard(
                key: const Key('rh_reglage_photos'),
                icon: Icons.photo_camera_front,
                title: 'Photos de contrôle',
                subtitle: n > 0
                    ? '$n pointage(s) par badge sans photo à vérifier'
                    : '${_photo.registre.photos.length} pointage(s) par badge gardé(s) sur ce terminal',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => PhotosPointageScreen(registre: _photo.registre, retentionJours: _terminal.retentionJours))),
              );
            },
          ),
          // 4.4.0 (demande 43) : état des empreintes partagées entre terminaux.
          FutureBuilder<(StatutPartageEmpreintes, int)>(
            future: _etatEmpreintes,
            builder: (context, snap) {
              final d = snap.data;
              return SettingCard(
                key: const Key('rh_reglage_empreintes'),
                child: Row(children: [
                  Icon(d?.$1.actif == true ? Icons.cloud_done_outlined : Icons.fingerprint, color: Pal.navy),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SettingText(
                      'Empreintes des employés',
                      subtitle: d == null ? 'Lecture…' : texteStatutEmpreintes(d.$1, d.$2),
                    ),
                  ),
                ]),
              );
            },
          ),
          LinkCard(
            key: const Key('rh_reglage_camera'),
            icon: Icons.no_photography_outlined,
            title: 'Autoriser et tester la caméra avant',
            subtitle: 'Explication puis demande d\'autorisation Android (une seule fois)',
            onTap: () => expliquerEtAutoriserCamera(context, _photo),
          ),
        ],
      );
  }
}

// ---------------------------------------------------------------------------
// Sécurité
// ---------------------------------------------------------------------------

class SecuritePage extends StatelessWidget {
  const SecuritePage({super.key});

  @override
  Widget build(BuildContext context) => RubriquePage(
        title: Rubrique.securite.title,
        subtitle: _verified,
        children: [
          LinkCard(
            icon: Icons.lock_reset,
            title: 'Modifier le code PIN administrateur',
            subtitle: 'Code demandé pour les menus et réglages sensibles',
            onTap: () => PinCodeDialog.changePin(context),
          ),
          const InfoBanner('Le code (4 chiffres) est propre à cet appareil. Notez-le : il est demandé pour les rubriques '
              'marquées d\'un cadenas et pour les menus protégés.'),
          // Écran de connexion (nouvelle interface) : connexion rapide, terminal partagé, PIN personnels, assistance.
          const ReglagesEcranConnexion(),
        ],
      );
}

// ---------------------------------------------------------------------------
// Licence & appareil
// ---------------------------------------------------------------------------

class LicencePage extends StatefulWidget {
  final Future<Map<String, Object?>> Function() hardwareInfo;
  const LicencePage({super.key, required this.hardwareInfo});

  @override
  State<LicencePage> createState() => _LicencePageState();
}

class _LicencePageState extends State<LicencePage> {
  Map<String, Object?>? _hw;
  bool _hwFailed = false;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    widget.hardwareInfo().then((m) {
      if (mounted) setState(() => _hw = m);
    }).catchError((_) {
      if (mounted) setState(() => _hwFailed = true);
    });
  }

  Future<void> _check() async {
    if (_checking) return;
    setState(() => _checking = true);
    await context.read<LicenceProvider>().checkLicence();
    if (!mounted) return;
    setState(() => _checking = false);
  }

  static String _date(String raw) {
    final d = DateTime.tryParse(raw);
    return d == null ? (raw.isEmpty ? '—' : raw) : DateFormat('dd/MM/yyyy').format(d);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LicenceProvider>();
    final s = context.watch<SettingsProvider>();
    final lic = l.licence;
    final days = l.remainingDays;
    final (badge, fg, bg) = switch (l.status) {
      LicenceStatus.valid => (
          '$days jour${days > 1 ? 's' : ''}',
          days < 7 ? const Color(0xFF991B1B) : (days < 30 ? const Color(0xFF9A3412) : const Color(0xFF166534)),
          days < 7 ? const Color(0xFFFDECEC) : (days < 30 ? const Color(0xFFFFF4E0) : const Color(0xFFE6F4EA)),
        ),
      LicenceStatus.expired => ('Expirée', const Color(0xFF991B1B), const Color(0xFFFDECEC)),
      LicenceStatus.none => ('Absente', const Color(0xFF991B1B), const Color(0xFFFDECEC)),
      LicenceStatus.error => ('Non vérifiée', const Color(0xFF9A3412), const Color(0xFFFFF4E0)),
      LicenceStatus.loading => ('…', Pal.muted, const Color(0xFFE6EBF2)),
    };
    final hw = _hw;
    String hwText;
    if (_hwFailed) {
      hwText = 'Informations de l\'appareil indisponibles.';
    } else if (hw == null) {
      hwText = 'Lecture…';
    } else {
      final model = '${hw['manufacturer'] ?? ''} ${hw['model'] ?? ''}'.trim();
      final android = '${hw['android'] ?? ''}';
      hwText = [
        model.isEmpty ? 'Modèle : —' : 'Modèle : $model',
        if (android.isNotEmpty) 'Android $android${hw['sdk'] != null ? ' (API ${hw['sdk']})' : ''}',
        if ('${hw['device'] ?? ''}'.isNotEmpty) 'Appareil : ${hw['device']}',
      ].join('\n');
    }
    return RubriquePage(
      title: Rubrique.licence.title,
      children: [
        SettingCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: SettingText('Licence',
                    subtitle: lic == null
                        ? ParametresSummary.licence(l)
                        : 'Expire le ${_date(lic.dateEnd)}${lic.typeLicence.isEmpty ? '' : ' · ${lic.typeLicence}'}'),
              ),
              StatusBadge(badge, fg: fg, bg: bg),
            ]),
            if (lic != null && lic.id.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('Identifiant de licence : ${lic.id}', style: const TextStyle(fontSize: 12.5, color: Pal.muted)),
            ],
            if (l.status == LicenceStatus.error && l.errorMessage.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(l.errorMessage, style: const TextStyle(fontSize: 12.5, color: Color(0xFF7F1D1D))),
            ],
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
                onPressed: !s.isConfigured || _checking ? null : _check,
                icon: _checking
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.refresh),
                label: const Text('Vérifier la licence'),
              ),
            ),
          ]),
        ),
        SettingCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SettingText('Appareil'),
            const SizedBox(height: 4),
            Text(hwText, style: const TextStyle(fontSize: 13, color: Pal.ink, height: 1.5)),
          ]),
        ),
        // 4.7.0 : nom envoyé à Prestige (en-tête X-Poste), affiché dans « Ventes terminées ».
        const SettingCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SettingText('Nom de cet appareil',
                subtitle: 'Affiché dans Prestige (« Ventes terminées ») pour les ventes saisies et encaissées ici. '
                    'Distingue deux terminaux du même modèle.'),
            SizedBox(height: 10),
            ChampNomAppareil(),
          ]),
        ),
        SettingCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SettingText('Serveur utilisé'),
            const SizedBox(height: 4),
            Text(s.baseUrl, style: const TextStyle(fontSize: 13, color: Pal.ink)),
          ]),
        ),
      ],
    );
  }
}
