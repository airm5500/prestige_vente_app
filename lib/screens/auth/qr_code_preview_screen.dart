// lib/screens/auth/qr_code_preview_screen.dart
// 30/10/2025 01:30
// 5.7.0 — retour du pharmacien du 30/11 (« aucun mode n'a son QR ») : liste relue à l'ouverture (le serveur du 26/11
// donne l'adresse de l'image, lue à part : lib/api/qr_images_modes.dart) et suivie (image arrivée après coup
// affichée) ; QR annoncé mais image non lue (réseau) : message et « Réessayer », jamais « Pas de QR Code ».
import 'package:flutter/material.dart';
import 'package:prestige_vente_app/providers/sale_provider.dart';
import 'package:prestige_vente_app/providers/settings_provider.dart'; // MODIFICATION
import 'package:prestige_vente_app/utils/constants.dart';
import 'package:provider/provider.dart';

class QrCodePreviewScreen extends StatefulWidget {
  const QrCodePreviewScreen({super.key});

  @override
  State<QrCodePreviewScreen> createState() => _QrCodePreviewScreenState();
}

class _QrCodePreviewScreenState extends State<QrCodePreviewScreen> {
  bool _lecture = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _relire());
  }

  Future<void> _relire() async {
    if (!mounted || _lecture) return;
    setState(() => _lecture = true);
    try {
      await context.read<SaleProvider>().fetchPaymentMethodsWithQr();
    } catch (_) {}
    if (mounted) setState(() => _lecture = false);
  }

  @override
  Widget build(BuildContext context) {
    final allPaymentMethods = context.watch<SaleProvider>().paymentMethodsWithQr;
    final enabledIds = Provider.of<SettingsProvider>(context).enabledPaymentMethodIds;
    final filteredMethods = allPaymentMethods.where((method) => enabledIds.contains(method.id)).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text("Aperçu des QR Codes"),
        actions: [
          IconButton(key: const ValueKey('qr-apercu-relire'), tooltip: 'Relire', onPressed: _lecture ? null : _relire, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: Column(children: [
        if (_lecture) const LinearProgressIndicator(minHeight: 3),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(8.0),
            itemCount: filteredMethods.length,
            itemBuilder: (context, index) {
              final method = filteredMethods[index];
              return Card(
                key: ValueKey('qr-apercu-${method.id}'),
                child: Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: Column(
                    children: [
                      Text(method.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 16),
                      if (method.qrCode != null && method.qrCode!.isNotEmpty)
                        SizedBox(
                          key: ValueKey('qr-apercu-image-${method.id}'),
                          width: 200,
                          height: 200,
                          child: Image.memory(
                            method.qrCode!,
                            fit: BoxFit.contain,
                            errorBuilder: (context, error, stackTrace) => const Center(
                              child: Text("Erreur: Données QR invalides", style: TextStyle(color: AppColors.error)),
                            ),
                          ),
                        )
                      else
                        Container(
                          height: 200,
                          width: 200,
                          color: Colors.grey.shade200,
                          padding: const EdgeInsets.all(8),
                          child: Center(
                            child: Text(
                              method.imageALire ? 'QR configuré : image non lue (réseau). Touchez Relire.' : "Pas de QR Code",
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ]),
    );
  }
}
