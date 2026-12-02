// lib/prestigepointage/pointage_app.dart
// Prestige Pointage (com.dici.prestigepointage) — l'application de l'EMPLOYÉ, sur SON téléphone.
// 1.0.0 à 1.2.1 : borne de pointage sans compte (enrôlement par un administrateur). 1.3.0 : téléphone de l'employé
// par défaut, borne réservée à l'administrateur. 1.4.0 / 1.4.1 : connexion au design de Prestige Mobile V3, connexion
// automatique, sortie momentanée, badge (lib/prestigepointage/employe).
// 1.4.2 (décision du pharmacien du 02/12 : « cette application sera uniquement pour les employés et sur leur
// téléphone ») : l'application s'ouvre TOUJOURS sur l'espace employé ; plus de borne, d'assistant d'enrôlement ni de
// menu « Borne de l'officine (administrateur) » (la borne reste dans Prestige Mobile, inchangée). Un appareil qui était
// une borne envoie d'abord les pointages restés dans sa file, puis oublie son identité (ancienne_borne.dart) ; en
// attendant, un bandeau discret sous l'espace employé le dit.
import 'package:flutter/material.dart';
import 'package:prestige_vente_app/prestigepointage/ancienne_borne.dart';
import 'package:prestige_vente_app/prestigepointage/employe/pointage_employe_screen.dart';
import 'package:prestige_vente_app/providers/settings_provider.dart';
import 'package:prestige_vente_app/ui/taille_ecran.dart';
import 'package:prestige_vente_app/utils/constants.dart';
import 'package:prestige_vente_app/widgets/pin_code_dialog.dart';
import 'package:provider/provider.dart';

/// Points d'injection (tests).
class PointageApp {
  PointageApp._();

  /// Migration d'une ancienne borne (initialiserPrestigePointage, lib/main_pointage.dart).
  static late AncienneBorne ancienneBorne;

  /// Code administrateur de l'appareil (« Changer » l'adresse du serveur, comme dans Prestige Mobile).
  static Future<bool> Function(BuildContext) codeAdmin = PinCodeDialog.show;
}

class PrestigePointageApp extends StatelessWidget {
  const PrestigePointageApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        // Réglages du serveur lus au lancement (adresse du serveur de l'espace employé).
        ChangeNotifierProvider(create: (_) => SettingsProvider()..loadSettings()),
        ChangeNotifierProvider.value(value: PointageApp.ancienneBorne),
      ],
      child: RacineTailleEcran(
        child: MaterialApp(
          title: 'Prestige Pointage',
          theme: AppTheme.lightTheme,
          debugShowCheckedModeBanner: false,
          home: const AccueilPointage(),
        ),
      ),
    );
  }
}

/// 1.4.2 : toujours l'espace employé ; bandeau de l'ancienne borne tant que sa file n'est pas envoyée.
class AccueilPointage extends StatelessWidget {
  const AccueilPointage({super.key});

  @override
  Widget build(BuildContext context) {
    final n = context.select<AncienneBorne, int>((b) => b.enAttente);
    // Clavier ouvert : bandeau masqué (toute la place pour la saisie).
    final bandeau = n > 0 && MediaQuery.viewInsetsOf(context).bottom == 0;
    // Même arbre avec ou sans bandeau : l'espace employé (session, messages) n'est jamais reconstruit quand le
    // bandeau apparaît ou disparaît.
    return Column(children: [
      Expanded(
        child: MediaQuery.removePadding(
          context: context,
          removeBottom: bandeau,
          child: AccueilEmploye(key: const Key('pe_accueil'), codeAdmin: PointageApp.codeAdmin),
        ),
      ),
      if (bandeau) BandeauAncienneBorne(enAttente: n),
    ]);
  }
}

/// Bandeau discret sous l'espace employé : pointages de l'ancienne borne pas encore envoyés (envoi automatique).
class BandeauAncienneBorne extends StatelessWidget {
  final int enAttente;
  const BandeauAncienneBorne({super.key, required this.enAttente});

  static String texte(int n) => '$n pointage(s) de l\'ancienne borne en attente d\'envoi';

  /// Taille du texte plafonnée : le bandeau reste discret (au plus 2 lignes sur 360 dp) même avec un texte agrandi ×2.
  static const texteMax = 1.3;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return MediaQuery(
      data: mq.copyWith(textScaler: mq.textScaler.clamp(maxScaleFactor: texteMax)),
      child: _bandeau(),
    );
  }

  Widget _bandeau() {
    return Material(
      key: const Key('pp_bandeau_ancienne_borne'),
      color: const Color(0xFFFFF4E0),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(children: [
            const Icon(Icons.cloud_upload_outlined, size: 18, color: Color(0xFF7C2D12)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(texte(enAttente), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF7C2D12))),
            ),
          ]),
        ),
      ),
    );
  }
}
