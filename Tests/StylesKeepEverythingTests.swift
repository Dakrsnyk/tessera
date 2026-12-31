import XCTest
import SwiftUI
import WidgetKit
@testable import Ardane

/// Un style change l'apparence, jamais les informations (PDG, 2026-12-30) : « Séance du jour » perdait ses exercices en
/// Océan et en Carte Noire, « Calories » ses repas. Chaque widget est dessiné tel quel, puis dans des styles de chaque
/// mise en page : tout ce que le premier montre doit être dans les autres, et tenir dans le plus petit iPhone.
@MainActor
final class StylesKeepEverythingTests: XCTestCase {
    private let now = Date()

    override func tearDown() {
        TileProbe.isOn = false
        super.tearDown()
    }

    func testSmallWidgets() throws { try check(.systemSmall) }
    func testMediumWidgets() throws { try check(.systemMedium) }
    func testLargeWidgets() throws { try check(.systemLarge) }

    private func check(_ family: WidgetFamily) throws {
        // Par mise en page : le style au plus grand chiffre, un aéré, un dense, un avec un anneau.
        var looks: [StyleLook] = []
        for layout in LayoutKind.allCases where layout != .auto {
            let all = StyleCatalog.all.filter { $0.style.layout == layout }
            let picks = [all.max { $0.style.valueScale < $1.style.valueScale },
                         all.first { $0.style.density == .compact },
                         all.first { $0.style.density == .dense },
                         all.first { $0.style.chart == .ring }].compactMap { $0 }
            for look in picks where !looks.contains(look) { looks.append(look) }
        }
        XCTAssertGreaterThan(looks.count, 20)
        var missing: [String] = []
        var tall: [String] = []
        var tight: [(over: CGFloat, kind: WidgetKind, look: StyleLook)] = []
        var checked = 0
        for kind in WidgetKind.allCases {
            let base = WidgetDesign(kind: kind)
            guard base.families.contains(family) else { continue }
            let payload = SamplePayload.make(for: base)
            let own = draw(base, payload, family)
            // Les widgets dessinés à part (horloge, photos…) ne changent pas de mise en page.
            guard !own.parts.isEmpty else { continue }
            checked += 1
            let limit = max(own.height, family == .systemLarge ? 332 : 148) + 4
            for look in looks {
                autoreleasepool {
                    let styled = draw(look.applied(to: base), payload, family)
                    let lost = own.parts.subtracting(styled.parts).sorted()
                    if !lost.isEmpty { missing.append("\(kind.rawValue) · \(look.id) (\(look.style.layout.rawValue)) : \(lost.joined(separator: ", "))") }
                    if styled.height > limit {
                        tall.append("\(kind.rawValue) · \(look.id) (\(look.style.layout.rawValue)) : \(Int(styled.height)) > \(Int(limit))")
                        tight.append((styled.height - limit, kind, look))
                    }
                }
            }
        }
        XCTAssertGreaterThan(checked, 30)
        // La liste complète dans report/tests/.
        let list = XCTAttachment(string: (missing.map { "PERDU \($0)" } + tall.map { "HAUT \($0)" }).joined(separator: "\n"))
        list.name = "infos-liste-\(family)"
        list.lifetime = .keepAlways
        add(list)
        // Les plus serrés, dessinés à la taille du plus petit iPhone : c'est l'image qui dit si un texte est coupé.
        let sorted = tight.sorted { $0.over > $1.over }
        let others = Array(sorted.dropFirst(30))
        let step = max(1, others.count / 30)
        let worst = Array(sorted.prefix(30))
        let spread = Array(others.indices.filter { $0 % step == 0 }.prefix(30)).map { others[$0] }
        for name in ["pires", "autres"] {
            let items = name == "pires" ? worst : spread
            guard !items.isEmpty else { continue }
            let size = CGSize(width: family == .systemSmall ? 148 : 321, height: family == .systemLarge ? 332 : 148)
            let pictures = try items.map { item -> UIImage in
                let base = WidgetDesign(kind: item.kind)
                return try picture(item.look.applied(to: base), SamplePayload.make(for: base), family, size)
            }
            let names = items.map { "\($0.kind.rawValue) · \($0.look.id) +\(Int($0.over))" }
            let columns = family == .systemSmall ? 6 : 4
            let sheet = VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(stride(from: 0, to: pictures.count, by: columns)), id: \.self) { start in
                    HStack(alignment: .top, spacing: 6) {
                        ForEach(Array(start..<min(start + columns, pictures.count)), id: \.self) { index in
                            VStack(alignment: .leading, spacing: 1) {
                                Image(uiImage: pictures[index]).resizable().frame(width: size.width, height: size.height)
                                Text(names[index]).font(.system(size: 8)).lineLimit(1).frame(width: size.width, alignment: .leading)
                            }
                        }
                    }
                }
            }
            .padding(6).background(Color.gray)
            let renderer = ImageRenderer(content: sheet)
            renderer.scale = 1.5
            let attachment = XCTAttachment(image: try XCTUnwrap(renderer.uiImage))
            attachment.name = "infos-serres-\(name)-\(family)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        XCTAssertTrue(missing.isEmpty, "\(missing.count) informations perdues, dont \(missing.prefix(8))")
        // Hauteur demandée sans rien réduire : les textes peuvent encore rapetisser (jusqu'à 0,7). Au-delà, ça déborde.
        // En petit, 76 vu entier à l'image le 2026-12-30 : « Château Saint-Georges » sur deux lignes, deux lignes de liste, textes réduits.
        let cut = sorted.filter { $0.over > (family == .systemSmall ? 80 : 55) }.map { "\($0.kind.rawValue) · \($0.look.id) +\(Int($0.over))" }
        XCTAssertTrue(cut.isEmpty, "\(cut.count) widgets bien plus hauts que leur place, dont \(cut.prefix(8))")
    }

    /// Ce que le widget dessine, et la hauteur que son contenu demande dans la largeur du plus petit iPhone.
    private func draw(_ design: WidgetDesign, _ payload: WidgetPayload, _ family: WidgetFamily) -> (parts: Set<String>, height: CGFloat) {
        TileProbe.parts = []
        TileProbe.isOn = true
        defer { TileProbe.isOn = false }
        let widget = WidgetCanvas(design: design, family: family, date: now, payload: payload, isPremium: true, isInteractive: false)
        let renderer = ImageRenderer(content: widget)
        renderer.scale = 1
        renderer.proposedSize = ProposedViewSize(width: family == .systemSmall ? 148 : 321, height: nil)
        let height = CGFloat(renderer.cgImage?.height ?? 0)
        return (TileProbe.parts, height)
    }

    /// Images « infos-… » dans report/tests/ : le widget de base, puis Océan, Carte Noire et un style de chaque mise en page.
    func testCapturesBeforeAndAfter() throws {
        let kinds: [WidgetKind] = [.todaysWorkout, .caloriesLeft, .macros, .savingsGoal, .investments, .nextSet]
        let ids = ["nat-ocean", "prime-carte-noire"] + LayoutKind.allCases.compactMap { layout in
            layout == .auto ? nil : StyleCatalog.all.last { $0.style.layout == layout }?.id
        }
        for (family, size, columns) in [(WidgetFamily.systemMedium, CGSize(width: 329, height: 155), 3),
                                        (.systemSmall, CGSize(width: 155, height: 155), 5),
                                        (.systemLarge, CGSize(width: 329, height: 345), 5)] {
            for kind in kinds {
                let base = WidgetDesign(kind: kind)
                let payload = SamplePayload.make(for: base)
                let designs = try [base] + ids.map { try XCTUnwrap(StyleCatalog.look($0), $0).applied(to: base) }
                let pictures = try designs.map { try picture($0, payload, family, size) }
                let lines = stride(from: 0, to: pictures.count, by: columns).map { Array(pictures[$0..<min($0 + columns, pictures.count)]) }
                let sheet = VStack(alignment: .leading, spacing: 8) {
                    ForEach(lines.indices, id: \.self) { line in
                        HStack(spacing: 8) {
                            ForEach(lines[line].indices, id: \.self) { index in
                                Image(uiImage: lines[line][index]).resizable().frame(width: size.width, height: size.height)
                            }
                        }
                    }
                }
                .padding(8).background(Color.gray)
                let renderer = ImageRenderer(content: sheet)
                renderer.scale = 1.5
                let attachment = XCTAttachment(image: try XCTUnwrap(renderer.uiImage))
                attachment.name = "infos-\(kind.rawValue)-\(family)"
                attachment.lifetime = .keepAlways
                add(attachment)
            }
        }
    }

    private func picture(_ design: WidgetDesign, _ payload: WidgetPayload, _ family: WidgetFamily, _ size: CGSize) throws -> UIImage {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        let renderer = ImageRenderer(content: WidgetCanvas(design: design, family: family, date: now, payload: payload, isPremium: true, isInteractive: false)
            .frame(width: size.width, height: size.height)
            .containerShape(shape)
            .background(DesignBackground(design: design))
            .clipShape(shape))
        renderer.scale = 2
        return try XCTUnwrap(renderer.uiImage)
    }
}
