// lib/main_pointage.dart
// Point d'entrée de Prestige Pointage (saveur Android `pointage`, com.dici.prestigepointage, demande 57) :
//   flutter run --flavor pointage -t lib/main_pointage.dart
//   flutter build apk --release --flavor pointage -t lib/main_pointage.dart
// Prestige Mobile garde son point d'entrée lib/main.dart (saveur `mobile`, par défaut), inchangé.
// 1.4.2 : l'application de l'employé seulement. Charge : journal du terminal, nom de l'appareil (X-Poste), et la
// migration d'une ancienne borne (identité dans le stockage sécurisé, file des pointages en SQLite, photos de contrôle)
// qui envoie ce qui reste de sa file puis l'oublie (lib/prestigepointage/ancienne_borne.dart).
// 1.5.0 : empreinte de l'appareil lue au lancement (en-tête X-Appareil, lib/prestigepointage/employe/session_employe.dart).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:prestige_vente_app/horsligne/journal/journal_terminal.dart';
import 'package:prestige_vente_app/horsligne/local_store.dart';
import 'package:prestige_vente_app/prestigepointage/ancienne_borne.dart';
import 'package:prestige_vente_app/prestigepointage/employe/session_employe.dart';
import 'package:prestige_vente_app/prestigepointage/identite_borne.dart';
import 'package:prestige_vente_app/prestigepointage/pointage_app.dart';
import 'package:prestige_vente_app/rh/photo_controle.dart';
import 'package:prestige_vente_app/rh/rh_store.dart';
import 'package:prestige_vente_app/serveur/nom_appareil.dart';
import 'package:prestige_vente_app/services/fingerprint_service.dart';
import 'package:prestige_vente_app/ui/taille_ecran.dart';
import 'package:prestige_vente_app/version_app.dart';

/// Initialisation commune (application et tests e2e).
Future<void> initialiserPrestigePointage(
    {LocalStore? store, RhStore? rhStore, CoffreBorne? coffre, PhotoControle? photos, Duration? intervalleAncienneBorne}) async {
  await initializeDateFormatting('fr_FR', null);
  await TailleEcranReglage.charger();
  final local = store ?? SqfliteLocalStore();
  JournalTerminal.instance = local is SqfliteLocalStore ? JournalTerminal.app(local) : JournalTerminal();
  await NomAppareil.instance.charger();
  final ph = photos ?? (PhotoControle.instance ??= PhotoControle());
  PointageApp.ancienneBorne = AncienneBorne(
    coffre: coffre ?? const CoffreBorneSecurise(),
    store: rhStore ?? (local is SqfliteLocalStore ? SqfliteRhStore(local) : MemoryRhStore()),
    photos: ph,
    intervalle: intervalleAncienneBorne ?? const Duration(minutes: 1),
  );
  unawaited(ph.registre.charger().catchError((_) {}));
  // 1.4.2 : ancienne borne (1.0.0 à 1.4.1) ou usage « borne » : file envoyée puis identité oubliée, sans rien perdre.
  await PointageApp.ancienneBorne.charger();
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await VersionApp.charger();
  await initialiserPrestigePointage();
  // 1.5.0 : empreinte de l'appareil (X-Appareil des appels v1/rh/moi*), la même que pour v1/appareil/nom.
  await SessionEmploye.chargerEmpreinte();
  // Marque et modèle (nom par défaut de l'appareil), par le canal natif existant.
  await JournalTerminal.instance.chargerIdentite(materiel: FingerprintService.hardwareInfo);
  unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky));
  runApp(const PrestigePointageApp());
}
