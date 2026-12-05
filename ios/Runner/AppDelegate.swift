// ios/Runner/AppDelegate.swift — Prestige Pointage sur iPhone : équivalents iOS des canaux natifs Android utilisés par
// Prestige Pointage (android/app/src/main/kotlin/…/SunmiFingerprintBridge.kt, EcranBridge.kt, MainActivity.kt).
// Tout autre appel répond « non implémenté » : le code Dart a toujours un repli (MissingPluginException rattrapée),
// rien ne plante. Le comportement Android n'est pas concerné par ce fichier.
//
//  - « prestige/fingerprint » :
//      empreinteAppareil : SHA-256(identifierForVendor + ":" + bundle ID) en hexadécimal minuscule (64 caractères), la
//        même forme que l'empreinte Android (SHA-256(ANDROID_ID + ":" + paquet)) ; calculée une fois puis gardée dans
//        le trousseau (Keychain, cet appareil seulement) pour rester la même après une réinstallation (iOS change
//        identifierForVendor quand toutes les applications de l'éditeur sont supprimées). identifierForVendor ne sort
//        jamais d'ici ; rien n'est journalisé.
//      hardwareInfo : fabricant « Apple » et modèle (ex. iPhone15,2), nom par défaut de l'appareil.
//      Lecteur d'empreinte Sunmi : absent sur iPhone (non implémenté).
//  - « prestige/ecran » (écran du badge) :
//      proteger {actif} : iOS ne permet PAS d'interdire la capture d'écran (pas d'équivalent de FLAG_SECURE). Pendant
//        l'affichage du badge, le contenu est recouvert d'un voile quand l'application devient inactive (sélecteur
//        d'applications, arrière-plan, centre de contrôle : l'aperçu ne montre pas le badge) et pendant un
//        enregistrement ou une recopie de l'écran (UIScreen.isCaptured). Le badge n'est ni lu ni gardé ici.
//      luminosite {valeur} : luminosité de l'écran (0..1 ; -1 = celle d'avant), rendue dès que l'application devient
//        inactive (sur iOS, le réglage s'applique à tout le téléphone).
//      reseau : type du réseau actif (NWPathMonitor) : « wifi », « cellulaire », « ethernet », « aucun », « inconnu ».
//  - « prestige/pointage » (Prestige Mobile : ouvrir Prestige Pointage) : impossible sur iOS, répond « non installée ».
import CryptoKit
import Flutter
import Network
import Security
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  private var ecran: EcranPrestige?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    if let registrar = self.registrar(forPlugin: "PontsPrestige") {
      let messenger = registrar.messenger()
      AppareilPrestige.enregistrer(messenger: messenger)
      ecran = EcranPrestige(messenger: messenger, fenetre: { [weak self] in self?.window })
      FlutterMethodChannel(name: "prestige/pointage", binaryMessenger: messenger).setMethodCallHandler { call, result in
        switch call.method {
        case "estInstallee", "ouvrir":
          result(false)
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}

// MARK: - Identifiant de l'appareil (X-Appareil, v1/appareil/nom)

enum AppareilPrestige {
  static func enregistrer(messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "prestige/fingerprint", binaryMessenger: messenger).setMethodCallHandler { call, result in
      switch call.method {
      case "empreinteAppareil":
        result(AppareilPrestige.empreinte())
      case "hardwareInfo":
        result([
          "manufacturer": "Apple",
          "model": AppareilPrestige.modele(),
          "device": UIDevice.current.model,
          "ios": UIDevice.current.systemVersion,
        ])
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  /// Empreinte gardée dans le trousseau, sinon calculée puis gardée ; nil si iOS ne la donne pas encore (téléphone
  /// pas encore déverrouillé depuis le démarrage) : le Dart garde alors son identifiant de repli.
  static func empreinte() -> String? {
    let lue = CoffreAppareil.lire()
    if let e = lue.valeur, e.range(of: "^[0-9a-f]{64}$", options: .regularExpression) != nil {
      return e
    }
    // Trousseau momentanément illisible (verrouillé) : ne rien remplacer.
    if lue.statut == errSecInteractionNotAllowed {
      return nil
    }
    guard let id = UIDevice.current.identifierForVendor?.uuidString, let paquet = Bundle.main.bundleIdentifier else {
      return nil
    }
    let h = SHA256.hash(data: Data("\(id):\(paquet)".utf8)).map { String(format: "%02x", $0) }.joined()
    CoffreAppareil.ecrire(h)
    return h
  }

  /// Identifiant du modèle (ex. « iPhone15,2 »).
  static func modele() -> String {
    var u = utsname()
    _ = uname(&u)
    let taille = MemoryLayout.size(ofValue: u.machine)
    let m = withUnsafePointer(to: &u.machine) {
      $0.withMemoryRebound(to: CChar.self, capacity: taille) { String(cString: $0) }
    }
    return m.isEmpty ? UIDevice.current.model : m
  }
}

/// Trousseau iOS : une seule entrée (l'empreinte), sur cet appareil seulement (pas de sauvegarde vers un autre).
enum CoffreAppareil {
  private static var requete: [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: (Bundle.main.bundleIdentifier ?? "prestige") + ".appareil",
      kSecAttrAccount as String: "empreinte",
    ]
  }

  static func lire() -> (statut: OSStatus, valeur: String?) {
    var q = requete
    q[kSecReturnData as String] = true
    q[kSecMatchLimit as String] = kSecMatchLimitOne
    var res: CFTypeRef?
    let statut = SecItemCopyMatching(q as CFDictionary, &res)
    guard statut == errSecSuccess, let d = res as? Data else {
      return (statut, nil)
    }
    return (statut, String(data: d, encoding: .utf8))
  }

  static func ecrire(_ valeur: String) {
    _ = SecItemDelete(requete as CFDictionary)
    var a = requete
    a[kSecValueData as String] = Data(valeur.utf8)
    a[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    _ = SecItemAdd(a as CFDictionary, nil)
  }
}

// MARK: - Écran du badge, luminosité, réseau

final class EcranPrestige: NSObject {
  private let fenetre: () -> UIWindow?
  private var protege = false
  private var inactif = false
  private var voile: UIView?
  private var luminositeOrigine: CGFloat?
  private var luminositeDemandee: CGFloat?
  private let moniteur = NWPathMonitor()
  private var chemin: NWPath?

  init(messenger: FlutterBinaryMessenger, fenetre: @escaping () -> UIWindow?) {
    self.fenetre = fenetre
    super.init()
    let nc = NotificationCenter.default
    nc.addObserver(self, selector: #selector(devientInactive), name: UIApplication.willResignActiveNotification, object: nil)
    nc.addObserver(self, selector: #selector(devientInactive), name: UIApplication.didEnterBackgroundNotification, object: nil)
    nc.addObserver(self, selector: #selector(devientActive), name: UIApplication.didBecomeActiveNotification, object: nil)
    nc.addObserver(self, selector: #selector(captureChangee), name: UIScreen.capturedDidChangeNotification, object: nil)
    moniteur.pathUpdateHandler = { [weak self] p in
      DispatchQueue.main.async { self?.chemin = p }
    }
    moniteur.start(queue: DispatchQueue(label: "prestige.reseau"))
    FlutterMethodChannel(name: "prestige/ecran", binaryMessenger: messenger).setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(false)
        return
      }
      let args = call.arguments as? [String: Any] ?? [:]
      switch call.method {
      case "proteger":
        self.proteger((args["actif"] as? Bool) ?? false)
        result(true)
      case "luminosite":
        self.luminosite((args["valeur"] as? NSNumber)?.doubleValue ?? -1)
        result(true)
      case "reseau":
        result(self.reseau())
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private var ecranPrincipal: UIScreen {
    fenetre()?.windowScene?.screen ?? UIScreen.main
  }

  // --- badge ---

  private func proteger(_ actif: Bool) {
    protege = actif
    actualiserVoile()
  }

  @objc private func devientInactive() {
    inactif = true
    actualiserVoile()
    // Luminosité du téléphone rendue tant que l'application n'est pas au premier plan.
    if let o = luminositeOrigine {
      ecranPrincipal.brightness = o
    }
  }

  @objc private func devientActive() {
    inactif = false
    actualiserVoile()
    if let x = luminositeDemandee {
      ecranPrincipal.brightness = x
    }
  }

  @objc private func captureChangee() {
    actualiserVoile()
  }

  private func actualiserVoile() {
    let capture = ecranPrincipal.isCaptured
    guard protege && (inactif || capture) else {
      voile?.removeFromSuperview()
      voile = nil
      return
    }
    let texte = capture && !inactif
      ? "Badge masqué pendant l'enregistrement ou la recopie de l'écran."
      : "Badge masqué."
    afficherVoile(texte)
  }

  private func afficherVoile(_ texte: String) {
    guard let f = fenetre() else { return }
    if let v = voile, let l = v.viewWithTag(1) as? UILabel {
      l.text = texte
      f.bringSubviewToFront(v)
      return
    }
    let v = UIView(frame: f.bounds)
    v.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    v.backgroundColor = UIColor(red: 15 / 255, green: 118 / 255, blue: 110 / 255, alpha: 1)
    let l = UILabel()
    l.tag = 1
    l.text = texte
    l.textColor = .white
    l.font = .boldSystemFont(ofSize: 20)
    l.numberOfLines = 0
    l.textAlignment = .center
    l.translatesAutoresizingMaskIntoConstraints = false
    v.addSubview(l)
    NSLayoutConstraint.activate([
      l.centerXAnchor.constraint(equalTo: v.centerXAnchor),
      l.centerYAnchor.constraint(equalTo: v.centerYAnchor),
      l.leadingAnchor.constraint(greaterThanOrEqualTo: v.leadingAnchor, constant: 24),
      l.trailingAnchor.constraint(lessThanOrEqualTo: v.trailingAnchor, constant: -24),
    ])
    f.addSubview(v)
    voile = v
  }

  // --- luminosité ---

  private func luminosite(_ valeur: Double) {
    if valeur < 0 {
      luminositeDemandee = nil
      if let o = luminositeOrigine {
        ecranPrincipal.brightness = o
        luminositeOrigine = nil
      }
      return
    }
    if luminositeOrigine == nil {
      luminositeOrigine = ecranPrincipal.brightness
    }
    let x = CGFloat(min(max(valeur, 0.01), 1))
    luminositeDemandee = x
    ecranPrincipal.brightness = x
  }

  // --- réseau ---

  private func reseau() -> String {
    guard let p = chemin else { return "inconnu" }
    guard p.status == .satisfied else { return "aucun" }
    if p.usesInterfaceType(.wifi) { return "wifi" }
    if p.usesInterfaceType(.cellular) { return "cellulaire" }
    if p.usesInterfaceType(.wiredEthernet) { return "ethernet" }
    return "inconnu"
  }
}
