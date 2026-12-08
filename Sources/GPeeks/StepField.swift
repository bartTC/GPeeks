import AppKit
import SwiftUI

/// A number field in which the up and down arrow keys raise and lower the value by one.
struct StepField: NSViewRepresentable {
    @Binding var value: Double
    var minimum = 0.0

    private static let formatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 1
        formatter.usesGroupingSeparator = false
        return formatter
    }()

    private static func text(_ value: Double) -> String {
        formatter.string(from: NSNumber(value: value)) ?? ""
    }

    private static func number(_ text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        return formatter.number(from: trimmed)?.doubleValue
            ?? Double(trimmed.replacingOccurrences(of: ",", with: "."))
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField(string: Self.text(value))
        field.controlSize = .small
        field.font = .systemFont(ofSize: NSFont.systemFontSize(for: .small))
        field.bezelStyle = .roundedBezel
        field.alignment = .right
        field.delegate = context.coordinator
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.parent = self
        // Leave the text alone while it is being typed, unless it stands for another number.
        if field.currentEditor() == nil || Self.number(field.stringValue) != value {
            let text = Self.text(value)
            if field.stringValue != text { field.stringValue = text }
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: StepField

        init(_ parent: StepField) { self.parent = parent }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            let step: Double
            switch selector {
            case #selector(NSResponder.moveUp(_:)): step = 1
            case #selector(NSResponder.moveDown(_:)): step = -1
            default: return false
            }
            let current = StepField.number(textView.string) ?? parent.value
            let next = max(parent.minimum, current + step)
            parent.value = next
            textView.string = StepField.text(next)
            textView.selectAll(nil)
            return true
        }

        func controlTextDidEndEditing(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            if let typed = StepField.number(field.stringValue) {
                parent.value = max(parent.minimum, typed)
            }
            field.stringValue = StepField.text(parent.value)
        }
    }
}
