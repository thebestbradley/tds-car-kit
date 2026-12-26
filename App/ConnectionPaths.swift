import Foundation

/// The ways CarPlay can reach the iPad. Each can be turned on or off in Setup.
/// Wi-Fi paths carry the iPhone's own CarPlay (this app's accessory); the Pi
/// bridge carries CarPlay from a hardware adapter; the USB cable path is the
/// direct-cable experiment, which iOS currently refuses (see docs/CONNECTION-PATHS.md).
enum ConnectionPath: String, CaseIterable {
    case homeWiFi, travelRouter, ipadHotspot, piBridge, usbCable

    var key: String { "path." + rawValue }
    var isBeta: Bool { self == .piBridge || self == .usbCable }
    var defaultOn: Bool { !isBeta }
    var title: String {
        switch self {
        case .homeWiFi: return "Home Wi-Fi"
        case .travelRouter: return "Travel router in the car"
        case .ipadHotspot: return "iPad's Personal Hotspot"
        case .piBridge: return "Raspberry Pi bridge (beta)"
        case .usbCable: return "USB cable, iPhone to iPad (beta)"
        }
    }
    var detail: String {
        switch self {
        case .homeWiFi: return "Both devices on the same Wi-Fi network, such as at home."
        case .travelRouter: return "A small Wi-Fi router powered in the car. It needs no internet; the iPhone keeps using cellular data."
        case .ipadHotspot: return "A cellular iPad shares its Personal Hotspot and this iPhone joins it. Needs a data plan on the iPad that allows hotspot; the iPhone keeps its own cellular data."
        case .piBridge: return "A CarPlay adapter on a Raspberry Pi sends the picture to this iPad. Needs the Pi bridge software (Tools/pi-bridge)."
        case .usbCable: return "Experimental. iOS currently refuses CarPlay over a direct cable, so this will not show a picture."
        }
    }
    var isOn: Bool {
        get { UserDefaults.standard.object(forKey: key) as? Bool ?? defaultOn }
        nonmutating set { UserDefaults.standard.set(newValue, forKey: key) }
    }
    /// Beta paths only show once the Beta section is unlocked.
    static var betaUnlocked: Bool {
        get { UserDefaults.standard.bool(forKey: "betaUnlocked") }
        set { UserDefaults.standard.set(newValue, forKey: "betaUnlocked") }
    }
    static func migrate() {
        // The old single "wiredMode" switch becomes the USB cable path (beta).
        let d = UserDefaults.standard
        if d.object(forKey: "wiredMode") != nil {
            if d.bool(forKey: "wiredMode") { ConnectionPath.usbCable.isOn = true; betaUnlocked = true }
            d.removeObject(forKey: "wiredMode")
        }
    }
}

/// The travel router's saved network. Its password lives in the Keychain like the home network's.
enum TravelRouter {
    static var ssid: String {
        get { UserDefaults.standard.string(forKey: "routerSSID") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "routerSSID") }
    }
}

/// The iPad's Personal Hotspot network (usually the iPad's name). Its password lives in the Keychain.
enum IPadHotspot {
    static var ssid: String {
        get { UserDefaults.standard.string(forKey: "ipadHotspotSSID") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "ipadHotspotSSID") }
    }
}

/// Raspberry Pi bridge address (host name or IP); the Pi software listens on port 7020.
enum PiBridgeSettings {
    static let port: UInt16 = 7020
    static var host: String {
        get { UserDefaults.standard.string(forKey: "piBridgeHost") ?? "carkit-pi.local" }
        set { UserDefaults.standard.set(newValue, forKey: "piBridgeHost") }
    }
}
