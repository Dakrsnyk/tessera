import SwiftUI
import WidgetKit
import XCTest
@testable import Ardane

/// Les 15 styles de la bibliothèque offerts en gratuit (PDG, 2026-12-29) : un modèle entier et fermé, dans ses couleurs ou
/// dans une des 8 couleurs gratuites. Aucun mélange ne passe, ni à l'enregistrement ni sur l'écran d'accueil.
@MainActor
final class FreeStylesTests: XCTestCase {
    /// Free kinds only: a Premium widget needs Premium whatever its style.
    private let kinds: [WidgetKind] = [.budgetLeft, .savingsGoal, .clock, .calendar]

    private func plain(_ kind: WidgetKind = .budgetLeft) -> WidgetDesign { WidgetDesign(kind: kind) }

    func testTheFifteenStylesExistAndEveryStyleKeepsAColorOfItsOwn() {
        XCTAssertEqual(StyleCatalog.closedFreeIDs.count, 15)
        XCTAssertEqual(StyleCatalog.closedFree.map(\.id), StyleCatalog.closedFreeIDs)
        XCTAssertTrue(StyleCatalog.closedFree.allSatisfy(\.isClosed))
        XCTAssertFalse(StyleCatalog.originals.contains(where: \.isClosed))
        XCTAssertEqual(StyleCatalog.closedVariants.count, 15 * (Palette.freeAccents.count + 1))
    }

    func testAClosedStyleIsFreeWholeAndInEveryFreeColor() {
        for look in StyleCatalog.closedFree {
            for kind in kinds {
                let worn = look.applied(to: plain(kind))
                XCTAssertFalse(worn.usesPremiumFeatures, "\(look.id) : \(worn.premiumFeatures)")
                XCTAssertEqual(worn.downgradedForFree(), worn, look.id)
                XCTAssertEqual(worn.freeLook?.id, look.id)
                XCTAssertNil(worn.freeTint)
                for swatch in Palette.freeAccents {
                    let tinted = look.tinted(swatch.hex).applied(to: plain(kind))
                    XCTAssertFalse(tinted.usesPremiumFeatures, "\(look.id) en \(swatch.name)")
                    XCTAssertEqual(tinted.downgradedForFree(), tinted)
                    XCTAssertEqual(tinted.freeLook?.id, look.id)
                    XCTAssertEqual(tinted.freeTint, swatch.hex)
                    XCTAssertEqual(tinted.background, worn.background, "La couleur ne touche pas le fond")
                    XCTAssertEqual(tinted.style.gradient, worn.style.gradient)
                    XCTAssertEqual(tinted.style.textHex, worn.style.textHex)
                    XCTAssertEqual(StyleCatalog.current(for: tinted)?.id, look.id)
                }
            }
        }
    }

    /// Le contenu reste à la personne : lignes masquées, nom, titre, taille.
    func testTheContentStaysOpen() {
        for look in StyleCatalog.closedFree {
            var design = look.applied(to: plain(.caloriesLeft))
            design.name = "À moi"
            design.showsTitle = false
            design.showsDetails = false
            design.style.hidden = ["caption", "row:lunch"]
            design.format = .large
            XCTAssertFalse(design.usesPremiumFeatures, look.id)
            XCTAssertEqual(design.downgradedForFree(), design)
        }
    }

    /// Chaque réglage changé un par un sur un style gratuit demande Premium et ne s'affiche pas sur l'écran d'accueil.
    func testEverySingleChangeNeedsPremium() {
        let changes: [(String, (inout WidgetDesign) -> Void)] = [
            ("accent", { $0.accentHex = "123456" }),
            ("couleur gratuite posée à la main", { $0.accentHex = $0.accentHex == "3366FF" ? "FF6B57" : "3366FF" }),
            ("fond", { $0.background = .color("123456") }),
            ("photo", { $0.background = .photo("x.jpg") }),
            ("verre", { $0.background = .glass }),
            ("fond du thème", { $0.background = .theme }),
            ("thème", { $0.themeID = $0.themeID == .minimal ? .dark : .minimal }),
            ("police du thème", { $0.font = $0.font == .mono ? .serif : .mono }),
            ("texte", { $0.style.textHex = "123456" }),
            ("texte secondaire", { $0.style.secondaryHex = "123456" }),
            ("chiffres", { $0.style.numberHex = "123456" }),
            ("icône", { $0.style.iconHex = "123456" }),
            ("graphique", { $0.style.chartHex = "123456" }),
            ("cartes", { $0.style.panelHex = "123456" }),
            ("positif", { $0.style.positiveHex = "123456" }),
            ("négatif", { $0.style.negativeHex = "123456" }),
            ("lignes", { $0.style.rowColors = ["a": "123456"] }),
            ("palette", { $0.style.seriesHexes = ["123456"] }),
            ("dégradé", { $0.style.gradient = GradientSpec(startHex: "123456", endHex: "654321") }),
            ("recolorer", { $0.style.recolor = true }),
            ("texture", { $0.style.texture = $0.style.texture == .grain ? .dots : .grain }),
            ("intensité", { $0.style.textureOpacity += 0.1 }),
            ("voile", { $0.style.veil = 0.6 }),
            ("bordure", { $0.style.border = $0.style.border == .dashed ? .dotted : .dashed }),
            ("couleur de bordure", { $0.style.borderHex = "123456" }),
            ("épaisseur", { $0.style.borderWidth += 1 }),
            ("profondeur", { $0.style.depth = $0.style.depth == .floating ? .glow : .floating }),
            ("ombre", { $0.style.shadowRadius += 1 }),
            ("forme", { $0.style.shape = $0.style.shape == .capsule ? .square : .capsule }),
            ("taille des chiffres", { $0.style.valueScale += 0.1 }),
            ("casse", { $0.style.titleCase = $0.style.titleCase == .lower ? .upper : .lower }),
            ("police", { $0.style.fontName = "Georgia" }),
            ("style d'icône", { $0.style.iconStyle = $0.style.iconStyle == .circle ? .square : .circle }),
            ("taille d'icône", { $0.style.iconScale += 0.1 }),
            ("disposition", { $0.style.layout = $0.style.layout == .cards ? .list : .cards }),
            ("graphique choisi", { $0.style.chart = $0.style.chart == .dots ? .bars : .dots }),
            ("épaisseur du graphique", { $0.style.chartThickness += 0.1 }),
            ("densité", { $0.style.density = $0.style.density == .dense ? .compact : .dense }),
            ("icône choisie", { $0.options.iconSymbol = "heart.fill" }),
        ]
        for look in StyleCatalog.closedFree {
            for start in [look.applied(to: plain()), look.tinted("3366FF").applied(to: plain())] {
                for (name, change) in changes {
                    var mixed = start
                    change(&mixed)
                    XCTAssertTrue(mixed.usesPremiumFeatures, "\(look.id) : « \(name) » passe sans Premium")
                    let shown = mixed.downgradedForFree()
                    XCTAssertFalse(shown.usesPremiumFeatures, "\(look.id) : « \(name) » s'affiche sans Premium")
                    if shown.freeLook == nil {
                        XCTAssertEqual(shown.style.texture, .none)
                        XCTAssertEqual(shown.style.border, .none)
                        XCTAssertNil(shown.style.fontName)
                    }
                }
            }
        }
    }

    /// Deux styles gratuits ne se mélangent pas.
    func testTwoFreeStylesDontMix() {
        for (a, b) in zip(StyleCatalog.closedFree, StyleCatalog.closedFree.dropFirst()) {
            var mixed = a.applied(to: plain())
            mixed.style = b.style
            XCTAssertTrue(mixed.usesPremiumFeatures, "\(a.id) + \(b.id)")
            var tint = a.tinted("3366FF").applied(to: plain())
            tint.style.borderHex = b.tinted("FF6B57").style.borderHex
            tint.style.chartHex = b.tinted("FF6B57").style.chartHex
            XCTAssertTrue(tint.usesPremiumFeatures, "\(a.id) aux couleurs de \(b.id)")
        }
    }

    /// Un widget Premium reste Premium dans un style gratuit, et l'icône choisie aussi dans les styles d'origine.
    func testPremiumWidgetsAndIconsStayPremium() throws {
        let kind = try XCTUnwrap(WidgetKind.offered.first(where: \.isPremium))
        XCTAssertTrue(StyleCatalog.closedFree[0].applied(to: plain(kind)).usesPremiumFeatures)
        var design = plain()
        design.options.iconSymbol = "heart.fill"
        XCTAssertTrue(design.usesPremiumFeatures)
        XCTAssertNil(design.downgradedForFree().options.iconSymbol)
    }

    /// Réunis, deux widgets du même style gratuit restent dans ce style ; une icône choisie suit son widget.
    func testMergedWidgetsKeepTheFreeStyle() throws {
        let look = StyleCatalog.closedFree[0]
        let small = [WidgetKind.budgetLeft, .savingsGoal].map { look.applied(to: WidgetDesign(kind: $0, format: .small)) }
        let merged = try XCTUnwrap(Fusion.merge(small))
        XCTAssertEqual(merged.freeLook?.id, look.id)
        XCTAssertFalse(merged.usesPremiumFeatures, "\(merged.premiumFeatures)")
        var combo = merged
        combo.options.parts[0].options.iconSymbol = "heart.fill"
        XCTAssertTrue(combo.usesPremiumFeatures)
        combo.options.parts[0].options.iconSymbol = nil
        combo.options.iconSymbol = "heart.fill"
        XCTAssertFalse(combo.usesPremiumFeatures, "L'icône du widget seul ne compte plus une fois réuni")
    }

    /// Un style gratuit gardé dans « Mes styles », enregistré puis relu, reste gratuit.
    func testSavedAndReadAgain() throws {
        for look in StyleCatalog.closedFree {
            let worn = look.tinted("F2A33A").applied(to: plain())
            let read = try JSONDecoder().decode(WidgetDesign.self, from: JSONEncoder().encode(worn))
            XCTAssertEqual(read.freeLook?.id, look.id)
            XCTAssertEqual(read.freeTint, "F2A33A")
            XCTAssertFalse(SavedStyle(name: "x", design: worn).applied(to: plain(.clock)).usesPremiumFeatures)
            XCTAssertFalse(plain(.clock).withLook(of: worn).usesPremiumFeatures)
        }
    }

    /// Les 8 couleurs se lisent sur chaque style : contraste de 4,5, ou celui du style quand il est plus bas.
    func testTheFreeColorsStayReadable() {
        func light(_ hex: String) -> Double {
            let (r, g, b) = ColorMath.rgb(hex)
            return ColorMath.relativeLuminance(r, g, b)
        }
        for look in StyleCatalog.closedFree {
            var surfaces: [String] = []
            if case let .color(hex) = look.background { surfaces = [hex] }
            if let gradient = look.style.gradient { surfaces = [gradient.startHex, gradient.endHex] }
            XCTAssertFalse(surfaces.isEmpty, look.id)
            func worst(_ hex: String) -> Double { surfaces.map { ColorMath.contrast(light(hex), light($0)) }.min() ?? 0 }
            for swatch in Palette.freeAccents {
                let tinted = look.tinted(swatch.hex)
                for (own, new) in [(look.style.numberHex, tinted.style.numberHex), (look.style.chartHex, tinted.style.chartHex)] {
                    guard let own, let new else { continue }
                    XCTAssertGreaterThanOrEqual(worst(new), min(4.5, worst(own)) - 0.15, "\(look.id) en \(swatch.name)")
                }
            }
        }
    }

    /// Images « style-gratuit-<id> » dans report/tests/ : quatre widgets moyens et deux petits au plus petit iPhone, dans
    /// les couleurs du style, puis en Cobalt et en Ambre.
    func testCapturesTheFreeStyles() throws {
        let medium: [WidgetKind] = [.savingsGoal, .spendingByCategory, .macros, .caloriesLeft]
        for look in StyleCatalog.closedFree {
            let sheet = VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) { ForEach(medium.prefix(2), id: \.self) { self.widget(look, $0, .systemMedium) } }
                HStack(spacing: 10) { ForEach(medium.suffix(2), id: \.self) { self.widget(look, $0, .systemMedium) } }
                HStack(spacing: 10) {
                    widget(look, .budgetLeft, .systemSmall)
                    widget(look.tinted("3366FF"), .budgetLeft, .systemSmall)
                    widget(look.tinted("3366FF"), .savingsGoal, .systemMedium)
                }
                HStack(spacing: 10) {
                    widget(look.tinted("F2A33A"), .habitStreak, .systemSmall)
                    widget(look.tinted("6B7280"), .habitStreak, .systemSmall)
                    widget(look.tinted("F2A33A"), .weeklyVolume, .systemMedium)
                }
            }
            .padding(12)
            .background(Color(white: 0.55))
            let renderer = ImageRenderer(content: sheet)
            renderer.scale = 2
            let attachment = XCTAttachment(image: try XCTUnwrap(renderer.uiImage))
            attachment.name = "style-gratuit-\(look.id)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    /// Images « moyen-<n> » : les widgets moyens des autres styles verticaux et « progress » corrigés le 2026-12-29.
    func testCapturesTheOtherMediumWidgets() throws {
        let looks = StyleCatalog.all.filter { [.vertical, .progress].contains($0.style.layout) && !$0.isFree }
        XCTAssertGreaterThan(looks.count, 60)
        for page in 0..<((looks.count + 9) / 10) {
            let shown = Array(looks.dropFirst(page * 10).prefix(10))
            let sheet = VStack(alignment: .leading, spacing: 8) {
                ForEach(shown) { look in
                    HStack(spacing: 8) {
                        ForEach([WidgetKind.savingsGoal, .spendingByCategory, .macros], id: \.self) { self.widget(look, $0, .systemMedium) }
                        Text(look.id).font(.caption).frame(width: 110, alignment: .leading)
                    }
                }
            }
            .padding(10)
            .background(Color(white: 0.6))
            let renderer = ImageRenderer(content: sheet)
            renderer.scale = 1.5
            let attachment = XCTAttachment(image: try XCTUnwrap(renderer.uiImage))
            attachment.name = "moyen-\(page + 1)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    private func widget(_ look: StyleLook, _ kind: WidgetKind, _ family: WidgetFamily) -> some View {
        let design = look.applied(to: WidgetDesign(kind: kind))
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return WidgetCanvas(design: design, family: family, date: Date(), payload: SamplePayload.make(for: design),
                            isPremium: true, isInteractive: false)
            .frame(width: family == .systemSmall ? 148 : 321, height: 148)
            .containerShape(shape)
            .background(DesignBackground(design: design))
            .clipShape(shape)
    }
}
