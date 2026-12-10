import XCTest
import SwiftUI
import StoreKit
import StoreKitTest
@testable import Ardane

/// Captures of the two purchase screens, the Premium page (`PaywallView`) and the offer at the end of the first launch
/// (`OnboardingOffer`), with the plans of Config/Ardane.storekit and its 7-day trial, as a new Apple account sees them.
/// Made for the App Review 3.1.2(c) refusal of 2026-12-08 (before / after): the screenshots of the simulator taken by
/// `simctl` show no plans, a StoreKit test session only exists in the tests. The PNGs are attachments
/// « paywall-… », copied by the CI into report/tests/.
@MainActor
final class PaywallCaptureTests: XCTestCase {
    private var session: SKTestSession!
    private var directory: URL!

    override func setUp() async throws {
        try await super.setUp()
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Config/Ardane.storekit")
        guard FileManager.default.isReadableFile(atPath: url.path) else {
            throw XCTSkip("Config/Ardane.storekit is not readable from here")
        }
        session = try SKTestSession(contentsOf: url)
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    }

    override func tearDown() async throws {
        session?.resetToDefaultState()
        session?.clearTransactions()
        session = nil
        if let directory { try? FileManager.default.removeItem(at: directory) }
        try await super.tearDown()
    }

    func testCapturesThePurchaseScreensWithTheTrial() async throws {
        #if DEBUG
        // Without the Debug unlock: with it, the Premium page shows « Tu profites de Premium » instead of the plans.
        let previous = DebugPremium.isUnlocked
        DebugPremium.setUnlocked(false)
        defer { DebugPremium.setUnlocked(previous) }
        #endif
        let model = AppModel(store: SharedStore(directory: directory))
        let store = PremiumStore()
        store.start(model: model)
        for _ in 0..<200 where store.loadState != .loaded {
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        XCTAssertEqual(store.loadState, .loaded, "The products of Ardane.storekit did not load")
        // The trial's eligibility is read after the products: the captures must show what a new account sees.
        for _ in 0..<50 where !store.isIntroEligible {
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        XCTAssertTrue(store.isIntroEligible, "A new Apple account can claim the 7-day trial")

        for scheme in [ColorScheme.light, .dark] {
            let look = scheme == .dark ? "dark" : "light"
            let paywall = PaywallView(context: nil).environment(model).environment(store)
            try await capture(paywall, name: "paywall-premium-\(look)", scheme: scheme)
            // The whole page, as far as the plans and the advantages, above the bar that stays at the bottom.
            try await capture(paywall, name: "paywall-premium-\(look)-long", scheme: scheme, height: 1500)
            let offer = OnboardingOffer(onDone: {}).environment(model).environment(store)
            try await capture(offer, name: "paywall-onboarding-\(look)", scheme: scheme)
            // The whole page, as for the Premium page.
            try await capture(offer, name: "paywall-onboarding-\(look)-long", scheme: scheme, height: 1500)
            // The PDG's iPhone 11 Pro (375 × 812 points): the whole offer on one screen, the plans above the bar
            // (layout of 2026-12-09), and the four links on one line (« Code promo » added on 2026-12-10).
            try await capture(offer, name: "paywall-onboarding-\(look)-375", scheme: scheme, width: 375, height: 812)
        }
        // Big text (the largest size that is not an accessibility one, then the second accessibility size): the plan's
        // name must stay whole and the amount billed must stay the biggest price (review of 2026-12-08).
        for (size, label) in [(DynamicTypeSize.xxxLarge, "xxxl"), (.accessibility2, "ax2")] {
            let paywall = PaywallView(context: nil).environment(model).environment(store).environment(\.dynamicTypeSize, size)
            try await capture(paywall, name: "paywall-premium-light-\(label)", scheme: .light, height: 1500)
            let offer = OnboardingOffer(onDone: {}).environment(model).environment(store).environment(\.dynamicTypeSize, size)
            try await capture(offer, name: "paywall-onboarding-light-\(label)", scheme: .light, height: 1500)
        }
    }

    /// The review screenshot of each subscription in App Store Connect (« Review Information »), asked by Apple after
    /// the refusal of 2026-12-08: the offer of the first launch scrolled to its bottom (on one screen since 2026-12-09), yearly then monthly chosen,
    /// at the prices of App Store Connect (44,99 $ and 4,99 $, the same in Config/Ardane.storekit).
    func testReviewScreenshotsOfTheTwoSubscriptions() async throws {
        #if DEBUG
        let previous = DebugPremium.isUnlocked
        DebugPremium.setUnlocked(false)
        defer { DebugPremium.setUnlocked(previous) }
        #endif
        let defaults = UserDefaults.standard
        defaults.set("bottom", forKey: "screenshotScroll")
        defer {
            defaults.removeObject(forKey: "screenshotScroll")
            defaults.removeObject(forKey: "screenshotPlan")
        }
        let model = AppModel(store: SharedStore(directory: directory))
        let store = PremiumStore()
        store.start(model: model)
        for _ in 0..<200 where store.loadState != .loaded {
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        XCTAssertEqual(store.loadState, .loaded, "The products of Ardane.storekit did not load")
        for _ in 0..<50 where !store.isIntroEligible {
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        for plan in ["yearly", "monthly"] {
            defaults.set(plan, forKey: "screenshotPlan")
            for scheme in [ColorScheme.dark, .light] {
                let offer = OnboardingOffer(onDone: {}).environment(model).environment(store)
                try await capture(offer, name: "review-\(plan)-\(scheme == .dark ? "dark" : "light")", scheme: scheme)
            }
        }
    }

    /// Shows `view` alone in a window of an iPhone's size (393 × 852 points by default), waits for its products and its
    /// animations, then keeps a PNG of it as an attachment named `name`.
    private func capture<V: View>(_ view: V, name: String, scheme: ColorScheme, width: CGFloat = 393,
                                  height: CGFloat = 852) async throws {
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else {
            throw XCTSkip("No window scene in the test host")
        }
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: width, height: height)
        window.overrideUserInterfaceStyle = scheme == .dark ? .dark : .light
        window.rootViewController = UIHostingController(rootView: view)
        window.isHidden = false
        defer { window.isHidden = true }
        try await Task.sleep(nanoseconds: 2_500_000_000)
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            _ = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let attachment = XCTAttachment(image: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
