import SwiftUI

// Where the parts of a widget are drawn, so that the Studio opens the right tool when one is touched on the preview
// (PDG, 2026-12-29). The widget says it only when asked (`marksWidgetElements`): on the Home Screen, in the Store and in
// the lists nothing is measured.

/// A part of a widget that has its own tool in the Studio.
enum WidgetElement: String, CaseIterable {
    case icon, text, chart
    /// A card or a button of the widget: not touched on the preview, but its color is offered only when there is one.
    case surface
    /// Something else in the color of the icons or of the charts: a line's icon, a line's bar. Only its color is offered.
    case iconColor, chartColor
}

struct WidgetElementMark {
    let element: WidgetElement
    let bounds: Anchor<CGRect>
}

struct WidgetElementKey: PreferenceKey {
    static let defaultValue: [WidgetElementMark] = []

    static func reduce(value: inout [WidgetElementMark], nextValue: () -> [WidgetElementMark]) {
        value += nextValue()
    }
}

private struct MarksWidgetElementsKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True on the Studio's large preview only.
    var marksWidgetElements: Bool {
        get { self[MarksWidgetElementsKey.self] }
        set { self[MarksWidgetElementsKey.self] = newValue }
    }
}

/// Behind the part: nothing is drawn. A view of its own, so that it adds a single level to the types of the layouts.
private struct WidgetElementMarker: View {
    let element: WidgetElement
    @Environment(\.marksWidgetElements) private var isAsked

    var body: some View {
        if isAsked {
            Color.clear.anchorPreference(key: WidgetElementKey.self, value: .bounds) { [WidgetElementMark(element: element, bounds: $0)] }
        }
    }
}

extension View {
    /// Tells the Studio where this part of the widget is.
    func marksElement(_ element: WidgetElement) -> some View {
        background { WidgetElementMarker(element: element) }
    }
}
