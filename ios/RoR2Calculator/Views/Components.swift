import SwiftUI

// MARK: Surfaces

/// A dark ground lit by the chosen survivor.
struct Backdrop: View {
    enum Style: String, CaseIterable, Identifiable {
        case survivor, plain, black
        var id: Self { self }
        var name: LocalizedStringKey {
            switch self {
            case .survivor: "Survivor colour"
            case .plain: "Plain"
            case .black: "Black"
            }
        }
    }

    let survivor: String
    @AppStorage("background") private var style = Style.survivor

    var body: some View {
        ZStack(alignment: .top) {
            style == .black ? Color.black : Color.ground
            if style == .survivor {
                LinearGradient(colors: [.survivor(survivor).opacity(0.30), .survivor(survivor).opacity(0.07), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 520)
            }
        }
        .ignoresSafeArea()
        .animation(.smooth(duration: 0.5), value: survivor)
        .accessibilityHidden(true)
    }
}

extension View {
    /// The standard card.
    func panel(padding: Double = 16) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white.opacity(0.055), in: .rect(cornerRadius: 20))
            .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(.white.opacity(0.07)) }
    }

    /// Heavy condensed lettering for names and big numbers.
    func display(_ style: Font.TextStyle) -> some View { font(.system(style, weight: .heavy)).fontWidth(.condensed) }

    func screenBackground(_ survivor: String) -> some View {
        background { Backdrop(survivor: survivor) }.scrollContentBackground(.hidden)
    }
}

/// A titled group of content on a screen.
struct Block<Accessory: View, Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let accessory: Accessory
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title).display(.title3).accessibilityAddTraits(.isHeader)
                Spacer()
                accessory
            }
            .padding(.horizontal, 4)
            content
        }
    }
}

extension Block where Accessory == EmptyView {
    init(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.init(title: title, accessory: { EmptyView() }, content: content)
    }
}

struct Footnote: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 4) }
}

/// Squashes slightly while pressed.
struct TileButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.93 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

// MARK: Icons

/// A game icon that fills the size it's given.
struct GameArt: View {
    let path: String
    var body: some View {
        Color.clear
            .overlay { if let image = GameIcon.image(path) { Image(uiImage: image).resizable().interpolation(.high).scaledToFit() } }
            .accessibilityHidden(true)
    }
}

/// A survivor cut-out. Some are cropped at the left and top, so those edges fade.
struct Portrait: View {
    let survivor: String
    let size: Double

    var body: some View {
        GameArt(path: "portraits/\(survivor)")
            .frame(width: size, height: size)
            .mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.2)], startPoint: .leading, endPoint: .trailing) }
            .mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.12)], startPoint: .top, endPoint: .bottom) }
    }
}

/// An item on its tier's colour. Without the `icons` folder it falls back to the app's own symbols.
struct ItemArt: View {
    let id: String
    let name: String
    let color: Color
    var size = 44.0

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.24)
            .fill(LinearGradient(colors: [color.opacity(0.10), color.opacity(0.34)], startPoint: .top, endPoint: .bottom))
            .strokeBorder(color.opacity(0.5))
            .overlay {
                if let image = GameIcon.image("items/\(id)") {
                    Image(uiImage: image).resizable().interpolation(.high).scaledToFit().padding(size * 0.07)
                } else if let symbol = Glyphs.items[id] {
                    Image(systemName: symbol).font(.system(size: size * 0.44, weight: .semibold))
                } else {
                    Text(name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined())
                        .font(.system(size: size * 0.36, weight: .bold, design: .rounded))
                }
            }
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// The icon beside a row: an item, a skill, or a symbol for damage over time.
struct RowIcon: View {
    let path: String?
    let id: String
    @ScaledMetric(relativeTo: .body) private var size = 34.0

    var body: some View {
        Group {
            if let path {
                GameArt(path: path)
            } else {
                Image(systemName: id == "burn" ? "flame.fill" : id == "poison" || id == "blight" ? "allergens.fill" : "drop.fill")
                    .font(.system(size: size * 0.5)).foregroundStyle(.tint)
            }
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: 8))
        .accessibilityHidden(true)
    }
}

struct CountBadge: View {
    let count: Int
    let color: Color
    var body: some View {
        Text(count, format: .number)
            .font(.caption.weight(.heavy)).monospacedDigit().foregroundStyle(.black)
            .padding(.horizontal, 6).padding(.vertical, 1)
            .background(color, in: .capsule)
            .contentTransition(.numericText())
    }
}

// MARK: Numbers

struct Bar: View {
    let fraction: Double
    var body: some View {
        Capsule().fill(.white.opacity(0.09)).frame(height: 6)
            .overlay(alignment: .leading) {
                GeometryReader { Capsule().fill(.tint).frame(width: max(6, $0.size.width * min(1, max(0, fraction)))) }
            }
            .animation(.smooth, value: fraction)
            .accessibilityHidden(true)
    }
}

struct Stat: View {
    let name: LocalizedStringKey
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).display(.title3).monospacedDigit().contentTransition(.numericText())
            Text(name).font(.caption).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Minus, number, plus.
struct CountControl: View {
    let name: String
    let count: Int
    var range = 0...999
    let change: (Int) -> Void

    var body: some View {
        HStack(spacing: 2) {
            button("Remove one \(name)", "minus", -1).disabled(count <= range.lowerBound)
            Text(count, format: .number).display(.title3).monospacedDigit().frame(minWidth: 34).contentTransition(.numericText())
                .accessibilityLabel("\(count) \(name)")
            button("Add one \(name)", "plus", 1).disabled(count >= range.upperBound)
        }
        .animation(.snappy, value: count)
        .sensoryFeedback(.selection, trigger: count)
    }

    private func button(_ label: LocalizedStringKey, _ symbol: String, _ delta: Int) -> some View {
        Button { change(delta) } label: {
            Image(systemName: symbol).font(.body.bold()).frame(width: 40, height: 40).background(.white.opacity(0.09), in: .circle).frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(TileButtonStyle())
        .accessibilityLabel(Text(label))
    }
}
