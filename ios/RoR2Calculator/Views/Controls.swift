import SwiftUI

/// A level from 1 to 99, by slider or one at a time.
struct LevelRow: View {
    let title: LocalizedStringKey
    let id: String
    let path: WritableKeyPath<Build, Int>
    @Environment(Store.self) private var store

    var body: some View {
        let level = store.build[keyPath: path]
        VStack(spacing: 6) {
            HStack {
                Text(title)
                Spacer()
                Text(level, format: .number).display(.title3).monospacedDigit().contentTransition(.numericText())
            }
            .accessibilityHidden(true)
            Slider(value: Binding(get: { Double(level) }, set: { value in store.edit(slider: id) { $0[keyPath: path] = Int(value.rounded()) } }), in: 1...99) { Text(title) }
                .accessibilityValue(Text(level, format: .number))
        }
    }
}

/// A stack of controls described by the engine, in one card.
struct ControlsPanel: View {
    let controls: [Report.Control]
    let path: WritableKeyPath<Build, [String: Setting]>

    var body: some View {
        VStack(spacing: 14) {
            ForEach(controls) { control in
                HStack(spacing: 12) {
                    if let icon = control.icon { RowIcon(path: icon, id: control.id) }
                    ControlRow(control: control, path: path)
                }
                if control.id != controls.last?.id { Divider() }
            }
        }
        .panel()
    }
}

/// A switch, slider or picker described by the engine.
private struct ControlRow: View {
    let control: Report.Control
    let path: WritableKeyPath<Build, [String: Setting]>
    @Environment(Store.self) private var store

    var body: some View {
        switch control.kind {
        case .toggle:
            Toggle(control.label, isOn: Binding(get: { if case .on(let v)? = stored { v } else { control.on ?? false } }, set: { set(.on($0)) }))
        case .choice:
            HStack {
                Text(control.label).accessibilityHidden(true)
                Spacer()
                Picker(control.label, selection: Binding(get: { if case .text(let v)? = stored { v } else { control.text ?? "" } }, set: { set(.text($0)) })) {
                    ForEach(control.choices ?? []) { Text($0.name).tag($0.id) }
                }
            }
        case .slider:
            let low = control.min ?? 0, high = max(control.max ?? 1, low + 1)
            VStack(spacing: 4) {
                HStack {
                    Text(control.label)
                    Spacer()
                    Text(number, format: .number).display(.headline).monospacedDigit()
                }
                .accessibilityHidden(true)
                Slider(value: Binding(get: { min(max(number, low), high) }, set: { value in
                    // "max" keeps an effect fully stacked as more copies are picked up.
                    set(path == \.conditions && value == high ? .text("max") : .number(value), slider: control.id)
                }), in: low...high, step: control.step ?? 1) { Text(control.label) }
                    .accessibilityValue(Text(number, format: .number))
            }
        }
    }

    private var stored: Setting? { store.build[keyPath: path][control.id] }
    private var number: Double {
        switch stored {
        case .number(let v): min(v, control.max ?? v)
        case .text: control.max ?? 0
        default: control.number ?? 0
        }
    }
    private func set(_ value: Setting, slider: String? = nil) { store.edit(slider: slider) { $0[keyPath: path][control.id] = value } }
}
