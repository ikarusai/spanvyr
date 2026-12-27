import SwiftUI

extension Color {
    init(hex: UInt32) { self.init(.sRGB, red: Double((hex >> 16) & 255)/255, green: Double((hex >> 8) & 255)/255, blue: Double(hex & 255)/255, opacity: 1) }
    init(rgb: F3) { self.init(.sRGB, red: Double(rgb.x), green: Double(rgb.y), blue: Double(rgb.z), opacity: 1) }
}

struct Ink {
    let dark: Bool
    init(_ mode: ColorScheme) { dark = mode == .dark }
    func pair(_ d: UInt32, _ l: UInt32) -> Color { Color(hex: dark ? d : l) }
    var base: Color { pair(0x181A1D,0xF7F7F5) }
    var panel: Color { pair(0x202327,0xFFFFFF) }
    var bar: Color { pair(0x25282C,0xFFFFFF) }
    var field: Color { pair(0x30343A,0xF3F5F7) }
    var edge: Color { pair(0x3D434A,0xDCDFE1) }
    var label: Color { pair(0xF1F4FA,0x1D1E20) }
    var muted: Color { pair(0xABB6CA,0x4F6075) }
    var quiet: Color { pair(0x94A2B7,0x5C6C82) }
    var accent: Color { pair(0x91C4E6,0x285B80) }
    var selected: Color { pair(0x234359,0xE5EFF5) }
    var green: Color { pair(0x5AD9B0,0x06745C) }
    var orange: Color { pair(0xFFBC63,0x995009) }
    var red: Color { pair(0xFF8E8C,0xBB3338) }
    var blue: Color { Color(hex: 0x295A7C) }
}

private struct StudioScale: EnvironmentKey {
    static let defaultValue: Double = 1
}
extension EnvironmentValues {
    var studioScale: Double {
        get { self[StudioScale.self] }
        set { self[StudioScale.self] = newValue }
    }
}
private struct StudioType: ViewModifier {
    @Environment(\.studioScale) var scale
    let size: Double
    let weight: Font.Weight
    let mono: Bool
    func body(content: Content) -> some View {
        content.font(.system(size: size*scale, weight: weight, design: mono ? .monospaced : .default))
    }
}
extension View {
    func fontUI(_ size: Double = 13, _ weight: Font.Weight = .regular, mono: Bool = false) -> some View {
        modifier(StudioType(size: size, weight: weight, mono: mono))
    }
    func lowKeyMenu() -> some View {
        menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
    }
}

struct Rule: View {
    @Environment(\.colorScheme) private var scheme
    var vertical = false
    var body: some View {
        Rectangle().fill(Ink(scheme).edge).frame(width: vertical ? 1 : nil, height: vertical ? nil : 1).accessibilityHidden(true)
    }
}

struct QuietStyle: ButtonStyle {
    @Environment(\.colorScheme) var scheme
    @Environment(\.isEnabled) var enabled
    @State private var hovered = false
    var active = false
    var primary = false

    func makeBody(configuration c: Configuration) -> some View {
        let i = Ink(scheme)
        c.label
            .foregroundStyle(primary ? .white : active ? i.accent : i.label)
            .background(primary ? i.blue : (active ? i.selected : hovered || c.isPressed ? i.field : Color.clear),
                        in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).fill(i.label.opacity(c.isPressed ? 0.12 : 0)))
            .opacity(enabled ? 1 : 0.42)
            .onHover { hovered = $0 }
    }
}

struct Tool: View {
    let label: String
    let icon: String
    var active: Bool
    var words: Bool
    var primary: Bool
    var help: String
    let action: () -> Void

    init(_ label: String, _ icon: String, active: Bool = false, words: Bool = false, primary: Bool = false, help: String? = nil,
         action: @escaping () -> Void) {
        self.label = label
        self.icon = icon
        self.active = active
        self.words = words
        self.primary = primary
        self.help = help ?? label
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon).fontUI(14,.medium).frame(width: 17)
                if words { Text(label).fontUI(12.5,.medium).fixedSize() }
            }
            .padding(.horizontal, words ? 10 : 6)
            .frame(minWidth: 30, minHeight: 30)
            .contentShape(Rectangle())
        }
        .buttonStyle(QuietStyle(active: active, primary: primary))
        .help(help)
        .accessibilityLabel(label)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

struct PanelTitle: View {
    @Environment(\.colorScheme) private var scheme
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased()).tracking(1.05).fontUI(11,.semibold).lineLimit(1).minimumScaleFactor(0.80).foregroundStyle(Ink(scheme).muted)
            .accessibilityAddTraits(.isHeader)
    }
}

struct PanelGroup<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    let title: String
    @State var expanded: Bool
    let content: Content
    init(_ title: String, open: Bool = true, @ViewBuilder content: () -> Content) {
        self.title = title
        self.expanded = open
        self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Rule()
            Button { expanded.toggle() } label: {
                HStack {
                    PanelTitle(title)
                    Spacer()
                    Image(systemName: expanded ? "chevron.down" : "chevron.right").fontUI(10,.bold).foregroundStyle(Ink(scheme).muted)
                }.padding(.horizontal, 14).frame(minHeight: 38).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityValue(expanded ? "Expanded" : "Collapsed")
            if expanded {
                VStack(alignment: .leading, spacing: 8) { content }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14).padding(.bottom, 15)
            }
        }
    }
}

struct KeyValue: View {
    @Environment(\.colorScheme) private var scheme
    let key, value: String
    init(_ key: String, _ value: String) { self.key = key; self.value = value }
    var body: some View {
        HStack(spacing: 8) {
            Text(key).foregroundStyle(Ink(scheme).muted)
            Spacer(minLength: 0)
            Text(value).monospacedDigit().multilineTextAlignment(.trailing)
        }.fontUI(12.5).fixedSize(horizontal: false, vertical: true).accessibilityElement(children: .combine)
    }
}

struct Hint: View {
    @Environment(\.colorScheme) private var scheme
    var text: String
    var warning = false
    init(_ text: String, warning: Bool = false) { self.text = text; self.warning = warning }
    var body: some View {
        Text(text).fontUI(12).foregroundStyle(warning ? Ink(scheme).orange : Ink(scheme).muted)
            .lineSpacing(2).fixedSize(horizontal: false, vertical: true)
    }
}

struct EmptyPanel: View {
    @Environment(\.colorScheme) private var scheme
    let icon, title, text: String
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 28, weight: .light)).foregroundStyle(Ink(scheme).muted)
            Text(title).fontUI(15,.semibold)
            Hint(text)
        }.multilineTextAlignment(.center).padding(24).frame(maxWidth: .infinity)
    }
}
struct BrandMark: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.scaleBy(x: size.width / 40, y: size.height / 40)
            func face(_ hex: UInt32, _ coordinates: [(Double, Double)]) {
                var path = Path()
                path.addLines(coordinates.map { CGPoint(x: $0.0, y: $0.1) })
                path.closeSubpath()
                ctx.fill(path, with: .color(Color(hex: hex)))
            }
            // Two sloping members and a separate deck with a single support.
            face(0x467B9B, [(0,5),(9,5),(20,26),(31,5),(40,5),(24,36),(16,36)])
            face(0x93405A, [(13,5),(27,5),(23,13),(17,13)])
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
