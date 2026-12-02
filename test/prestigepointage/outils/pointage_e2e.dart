// Prestige Pointage — outils des tests de bout en bout : application ENTIÈRE (PrestigePointageApp, initialisation de
// lib/main_pointage.dart) contre le faux serveur Prestige en mémoire, bornes de la demande 57 comprises
// (test/outils/faux_serveur_borne.dart : file d'une ANCIENNE borne envoyée par la migration de 1.4.2). Données
// FICTIVES seulement.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/horsligne/local_store.dart';
import 'package:prestige_vente_app/main_pointage.dart';
import 'package:prestige_vente_app/prestigepointage/employe/telephone_employe.dart';
import 'package:prestige_vente_app/prestigepointage/identite_borne.dart';
import 'package:prestige_vente_app/prestigepointage/mode_pointage.dart';
import 'package:prestige_vente_app/prestigepointage/pointage_app.dart';
import 'package:prestige_vente_app/rh/photo_controle.dart';
import 'package:prestige_vente_app/rh/rh_models.dart';
import 'package:prestige_vente_app/rh/rh_store.dart';
import 'package:prestige_vente_app/serveur/nom_appareil.dart';
import 'package:prestige_vente_app/serveur/nom_appareil_serveur.dart';
import 'package:prestige_vente_app/ui/taille_ecran.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../outils/faux_serveur_borne.dart';
import '../../outils/faux_serveur_prestige.dart';

export '../../outils/faux_serveur_borne.dart';
export '../../outils/faux_serveur_prestige.dart';

/// Empreinte FICTIVE de l'appareil (demande 56).
final empreinteE2E = 'c0ffee12' * 8;

class _SansCamera implements CameraControle {
  @override
  Future<SessionCamera> ouvrir() async => throw const CameraIndisponible(MotifSansPhoto.cameraAbsente);
}

/// Pointage FICTIF resté dans la file d'une ancienne borne (lu il y a [il] ; employé fictif E1 ou E3).
PointageBadge pointageAncienneBorne(String id, {Duration il = const Duration(minutes: 30), String employe = 'E1', SensPointage sens = SensPointage.entree}) {
  final t = DateTime.now().subtract(il);
  return PointageBadge(
    id: id,
    employeId: employe,
    employeNom: employe == 'E3' ? 'KONE Mariam' : 'Employé fictif',
    lu: DateTime(t.year, t.month, t.day, t.hour, t.minute),
    sens: sens,
    motif: 'Badge terminal Borne entrée',
    horsLigne: true,
  );
}

class PointageE2E {
  final serveur = FauxServeurPrestige();
  late final FauxBornes bornes;
  final coffre = CoffreBorneMemoire();

  /// File des pointages de l'appareil (SQLite en vrai) : celle d'une ancienne borne.
  final rhStore = MemoryRhStore();
  int codesAdmin = 0;

  /// Identité de l'ancienne borne écrite par 1.0.0 à 1.4.1 (null : jamais enrôlé).
  IdentiteBorne? identiteBorne;

  /// Prépare l'appareil : adresse du serveur NON configurée (premier lancement) sauf [configure] ; nom de l'appareil
  /// déjà enregistré sauf [sansNom] ; photo de contrôle coupée sauf [photo].
  /// 1.3.0 à 1.4.1 : [borne] : usage « borne » choisi par l'administrateur (défaut : non, installation neuve).
  /// 1.4.3 : [stockageSecurise] (modèles d'empreinte fictifs) et [employesBorne] (copie des employés de la borne).
  /// 1.4.2 : [ancienneBorne] : appareil enrôlé comme borne par une version précédente (identité dans le stockage
  /// sécurisé, borne connue du serveur sauf [borneInconnue]) avec [fileBorne] dans sa file ; les deux sont lus par la
  /// migration au lancement (initialiserPrestigePointage).
  /// 1.4.0 : réseau du téléphone (simulé) et appels « écran protégé » / « luminosité » reçus.
  TypeReseau reseau = TypeReseau.inconnu;
  List<String> adressesTelephone = const [];
  final List<String> ecran = [];

  Future<void> preparer({bool configure = false, bool sansNom = false, bool photo = false, Map<String, Object> prefs = const {}, bool borne = false,
      bool ancienneBorne = false, bool borneInconnue = false, bool serveurCoupe = false, List<PointageBadge> fileBorne = const [],
      Map<String, String> stockageSecurise = const {}, List<EmployeRh> employesBorne = const [],
      Duration intervalleAncienneBorne = const Duration(minutes: 1)}) async {
    SharedPreferences.setMockInitialValues({
      if (configure) ...{'local_ip': FauxServeurPrestige.hoteMemoire, 'port': FauxServeurPrestige.portMemoire, 'app_name': 'prestige'},
      if (!sansNom) NomAppareil.prefNom: 'Borne entrée',
      ReglagesPointageTerminal.prefPhoto: photo,
      PhotoControle.prefPermissionExpliquee: true,
      if (borne) ModePointage.cle: ModePointage.borne,
      ...prefs,
    });
    // 1.4.3 : données d'une ancienne borne (modèles d'empreinte FICTIFS dans le stockage sécurisé).
    FlutterSecureStorage.setMockInitialValues(Map.of(stockageSecurise));
    serveur.installerEnMemoire();
    // 1.4.2 : serveur injoignable dès le lancement (migration d'une ancienne borne : envoi impossible).
    if (serveurCoupe) await serveur.couper();
    bornes = FauxBornes(serveur);
    serveur.employesRh = [
      ...serveur.employesRh,
      {'id': 'E3', 'matricule': '03', 'nom': 'KONE', 'prenoms': 'Mariam', 'badge': '04A1B2C3', 'statut': 'ACTIF', 'poste': 'Préparatrice', 'telephone': '0000'},
    ];
    NomAppareilServeur.instance.empreinte = () async => empreinteE2E;
    NomAppareil.reinitialiser();
    NomAppareil.instance.modele = () => 'SUNMI V2s';
    final codeAvant = PointageApp.codeAdmin;
    PointageApp.codeAdmin = (_) async {
      codesAdmin++;
      return true;
    };
    // 1.4.0 : réseau du téléphone simulé (aucun canal natif, aucune lecture des interfaces de la machine de test) ;
    // écran protégé / luminosité notés.
    ReseauTelephone.type = () async => reseau;
    ReseauTelephone.adresses = () async => adressesTelephone;
    EcranTelephone.envoyer = (m, a) async => ecran.add('$m:${a.values.join(',')}');
    await DioClient.cookieJar.deleteAll();
    if (ancienneBorne) {
      final secret = List<int>.generate(32, (i) => 200 - i);
      const id = 'BORNE-E2E';
      if (!borneInconnue) bornes.bornes[id] = BorneServeur(id, 'Borne entrée', empreinteE2E, secret, DonneesFictives.admin);
      await coffre.ecrire(identiteBorne = IdentiteBorne(borneId: id, secret: secret, empreinte: empreinteE2E, nom: 'Borne entrée', serveur: serveur.base));
    }
    for (final p in fileBorne) {
      await rhStore.enregistrer(p);
    }
    if (employesBorne.isNotEmpty) await rhStore.remplacerEmployes(employesBorne, DateTime.now());
    await initialiserPrestigePointage(
      store: MemoryLocalStore(),
      rhStore: rhStore,
      coffre: coffre,
      photos: PhotoControle(camera: _SansCamera(), registre: RegistrePhotosPointage(stockage: StockagePhotosMemoire())),
      intervalleAncienneBorne: intervalleAncienneBorne,
    );
    addTearDown(() async {
      liberer();
      TailleEcranReglage.reinitialiser();
      PointageApp.codeAdmin = codeAvant;
      ReseauTelephone.reinitialiser();
      EcranTelephone.reinitialiser();
      serveur.desinstaller();
      await DioClient.cookieJar.deleteAll();
    });
  }

  final List<Object?> modesSysteme = [];
  bool _libere = false;

  /// Arrête les minuteries de la migration (avant la fin du test : aucune minuterie ne doit rester).
  void liberer() {
    if (_libere) return;
    _libere = true;
    PointageApp.ancienneBorne.dispose();
  }

  /// Tout ce que l'application a écrit par debugPrint pendant le test (rendu à la fermeture).
  final List<String> journaux = [];
  void Function(String? message, {int? wrapWidth})? _printAvant;

  Future<void> lancer(WidgetTester t) async {
    _printAvant ??= debugPrint;
    debugPrint = (m, {wrapWidth}) => journaux.add(m ?? '');
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemChrome.setEnabledSystemUIMode') modesSysteme.add(call.arguments);
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await t.pumpWidget(const PrestigePointageApp());
    await t.pump();
  }

  Future<void> attendre(WidgetTester t, [Duration duree = const Duration(seconds: 2)]) async {
    const pas = Duration(milliseconds: 100);
    var e = Duration.zero;
    while (e < duree) {
      await t.pump(pas);
      e += pas;
    }
  }

  Future<bool> attendreQue(WidgetTester t, Finder f, {Duration max = const Duration(seconds: 15)}) async {
    const pas = Duration(milliseconds: 100);
    var e = Duration.zero;
    while (e < max) {
      if (f.evaluate().isNotEmpty) return true;
      await t.pump(pas);
      e += pas;
    }
    return f.evaluate().isNotEmpty;
  }

  /// Attend [f] en laissant passer le temps simulé (le transport en mémoire a besoin des images).
  Future<T> fini<T>(WidgetTester t, Future<T> f, {Duration max = const Duration(seconds: 30)}) async {
    var fait = false;
    late T v;
    Object? err;
    f.then((x) {
      v = x;
      fait = true;
    }, onError: (Object e) {
      err = e;
      fait = true;
    });
    const pas = Duration(milliseconds: 50);
    var e = Duration.zero;
    while (!fait && e < max) {
      await t.pump(pas);
      e += pas;
    }
    if (err != null) throw err!;
    if (!fait) throw StateError('délai dépassé');
    return v;
  }

  Future<void> fermer(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    liberer();
    if (_printAvant != null) debugPrint = _printAvant!;
    await t.pump(const Duration(seconds: 31));
  }
}
