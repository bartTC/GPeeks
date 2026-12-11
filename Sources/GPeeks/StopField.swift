import AppKit
import SwiftUI

/// How long a planned stop is: a menu of the usual lengths whose field also takes any other,
/// typed as hours and minutes ("12:00") or as minutes ("120").
struct StopField: NSViewRepresentable {
    /// Seconds; 0 for no stop.
    @Binding var value: Double
    let choices: [Double]

    /// The usual lengths, in seconds: those of the field's menu and of the list's.
    static let choices: [Double] = [0, 5, 10, 15, 20, 30, 45, 60, 90, 120, 180, 240, 300, 360, 420, 480].map { $0 * 60 }

    /// The usual lengths, and among them a length typed into the field that is none of them,
    /// so that a menu can show it as the one chosen.
    static func choices(with value: Double) -> [Double] {
        value <= 0 || choices.contains(value) ? choices : (choices + [value]).sorted()
    }

    static func text(_ seconds: Double) -> String { seconds > 0 ? Format.stop(seconds) : L("none") }

    /// What a typed text means in seconds: "12:00" is hours and minutes, a number alone is
    /// minutes, and what the field itself shows ("45 min", "2:30 h", "none") is read back as that.
    /// Nil for anything else.
    static func seconds(_ typed: String) -> Double? {
        var text = typed.trimmingCharacters(in: .whitespaces).lowercased()
        if text.isEmpty || text == L("none").lowercased() { return 0 }
        var hours = false
        for (unit, isHours) in [("min", false), ("std", true), ("h", true), ("m", false)] where text.hasSuffix(unit) {
            text = String(text.dropLast(unit.count)).trimmingCharacters(in: .whitespaces)
            hours = isHours
            break
        }
        let parts = text.split(separator: ":", omittingEmptySubsequences: false)
        if parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]), h >= 0, (0..<60).contains(m) {
            return Double(h * 3600 + m * 60)
        }
        guard parts.count == 1, let number = Int(text), number >= 0 else { return nil }
        return Double(number) * (hours ? 3600 : 60)
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSComboBox {
        let box = NSComboBox()
        box.controlSize = .small
        box.font = .systemFont(ofSize: NSFont.systemFontSize(for: .small))
        box.usesDataSource = false
        box.completes = false
        box.numberOfVisibleItems = choices.count
        box.addItems(withObjectValues: choices.map(Self.text))
        box.stringValue = Self.text(value)
        box.delegate = context.coordinator
        // Return takes the typed text without leaving the field.
        box.target = context.coordinator
        box.action = #selector(Coordinator.entered(_:))
        return box
    }

    func updateNSView(_ box: NSComboBox, context: Context) {
        context.coordinator.parent = self
        // Leave the text alone while it is being typed.
        if box.currentEditor() == nil {
            let text = Self.text(value)
            if box.stringValue != text { box.stringValue = text }
        }
    }

    final class Coordinator: NSObject, NSComboBoxDelegate {
        var parent: StopField

        init(_ parent: StopField) { self.parent = parent }

        /// Takes what the field says; a text that says nothing goes back to the value.
        private func take(_ box: NSComboBox) {
            if let seconds = StopField.seconds(box.stringValue), seconds != parent.value { parent.value = seconds }
            box.stringValue = StopField.text(StopField.seconds(box.stringValue) ?? parent.value)
        }

        @objc func entered(_ box: NSComboBox) { take(box) }

        func controlTextDidEndEditing(_ notification: Notification) {
            if let box = notification.object as? NSComboBox { take(box) }
        }

        func comboBoxSelectionDidChange(_ notification: Notification) {
            // The field's text is not yet that of the chosen row.
            guard let box = notification.object as? NSComboBox, parent.choices.indices.contains(box.indexOfSelectedItem)
            else { return }
            let seconds = parent.choices[box.indexOfSelectedItem]
            if seconds != parent.value { parent.value = seconds }
        }
    }
}
