import SwiftUI
import UIKit

/// The icons Ardane can take on the Home Screen: « Ardoise » (the logo since 2026-12-02: slate A on light grey,
/// drawn by ~/ardane-tools/film/src/store/logos.tsx; « Turquoise » from 2026-11-05, now an alternate, « Saphir » before) by default,
/// the only free one; the others picked in
/// « Icône de l'app » (Profil, or a long press on the icon, then « Changer d'icône »), with Premium.
/// Each one is an icon set of the asset catalog, built as an alternate icon, with its picture
/// `IconPreview-<asset>`. They stay light in Dark Mode. They are drawn by scripts/app_icons.js
/// (the glass ones keep the colors of the former Tessera icons).
struct AppIconChoice: Identifiable, Hashable {
    /// The icon set; « ArdaneIcon » is the main icon (« AppIcon… » until build 176). iOS 18.1+ keeps the
    /// icon of an app's notifications by bundle identifier, even across a reinstall: hence the identifier
    /// com.dakrsnyk.ardane (2026-10-12), which no iPhone ever saw with the Tessera logo.
    let asset: String
    let title: String

    var id: String { asset }
    /// What `setAlternateIconName` takes: nil for the main icon.
    var alternateName: String? { asset == Self.main ? nil : asset }
    var preview: String { "IconPreview-\(asset)" }

    /// Changing the icon is Premium. Without it, the main icon stays free and the icon already on the Home
    /// Screen is kept (never changed for the person): only picking another one is locked.
    func isLocked(current: String, isPremium: Bool) -> Bool {
        !isPremium && asset != current && asset != Self.main
    }

    static let main = "ArdaneIcon"

    static let all: [AppIconChoice] = [
        AppIconChoice(asset: main, title: tr("Ardoise")),
        AppIconChoice(asset: "ArdaneIcon-Turquoise", title: tr("Turquoise")),
        AppIconChoice(asset: "ArdaneIcon-Corail", title: tr("Corail")),
        AppIconChoice(asset: "ArdaneIcon-Classic", title: tr("Classique")),
        AppIconChoice(asset: "ArdaneIcon-GlassBlack", title: tr("Verre classique")),
        AppIconChoice(asset: "ArdaneIcon-RedGlass", title: tr("Verre rouge")),
        AppIconChoice(asset: "ArdaneIcon-Jade", title: tr("Verre jade")),
        AppIconChoice(asset: "ArdaneIcon-Night", title: tr("Verre nuit")),
        AppIconChoice(asset: "ArdaneIcon-Blue", title: tr("Verre bleu")),
        AppIconChoice(asset: "ArdaneIcon-Ocean", title: tr("Verre océan")),
        AppIconChoice(asset: "ArdaneIcon-Coral", title: tr("Verre corail")),
        AppIconChoice(asset: "ArdaneIcon-Emerald", title: tr("Verre émeraude")),
        AppIconChoice(asset: "ArdaneIcon-Amethyst", title: tr("Verre améthyste")),
        AppIconChoice(asset: "ArdaneIcon-Amber", title: tr("Verre ambre")),
        AppIconChoice(asset: "ArdaneIcon-Lagoon", title: tr("Verre lagon")),
        AppIconChoice(asset: "ArdaneIcon-Raspberry", title: tr("Verre framboise")),
        AppIconChoice(asset: "ArdaneIcon-Midnight", title: tr("Verre minuit")),
        AppIconChoice(asset: "ArdaneIcon-Aurora", title: tr("Aurore boréale")),
        AppIconChoice(asset: "ArdaneIcon-Sakura", title: tr("Verre sakura")),
        AppIconChoice(asset: "ArdaneIcon-Forest", title: tr("Verre forêt")),
        AppIconChoice(asset: "ArdaneIcon-Graphite", title: tr("Verre graphite")),
    ]
}

@MainActor
enum AppIconSwitcher {
    /// The icon set on the Home Screen now.
    static var current: String { UIApplication.shared.alternateIconName ?? AppIconChoice.main }

    /// Puts the icon on the Home Screen (iOS confirms it with its own message). False if it failed.
    static func apply(_ choice: AppIconChoice) async -> Bool {
        let app = UIApplication.shared
        guard app.supportsAlternateIcons else { return false }
        guard app.alternateIconName != choice.alternateName else { return true }
        do {
            try await app.setAlternateIconName(choice.alternateName)
            return true
        } catch {
            return false
        }
    }
}

/// The menu shown by a long press on Ardane's icon: « Changer d'icône ».
@MainActor
@Observable
final class QuickActions {
    static let shared = QuickActions()
    static let changeIcon = "com.dakrsnyk.tessera.change-icon"

    /// The action picked from the menu, waiting for the app to show it.
    var pending: String?

    /// Puts the actions in the menu (iOS keeps them until the next call).
    static func install() {
        UIApplication.shared.shortcutItems = [
            UIApplicationShortcutItem(
                type: changeIcon,
                localizedTitle: tr("Changer d'icône"),
                localizedSubtitle: nil,
                icon: UIApplicationShortcutIcon(systemImageName: "app.badge"),
                userInfo: nil
            ),
        ]
    }
}

/// Receives the menu's action when it launches the app…
@MainActor
final class ArdaneAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if let item = options.shortcutItem {
            QuickActions.shared.pending = item.type
        }
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        configuration.delegateClass = ArdaneSceneDelegate.self
        return configuration
    }
}

/// …and when the app was already open in the background.
@MainActor
final class ArdaneSceneDelegate: NSObject, UIWindowSceneDelegate {
    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem, completionHandler: @escaping (Bool) -> Void) {
        QuickActions.shared.pending = shortcutItem.type
        completionHandler(true)
    }
}
