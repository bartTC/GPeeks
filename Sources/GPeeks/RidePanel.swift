import SwiftUI

/// What the time estimate is calculated from: rider, bike, breaks and fatigue. Shown in the
/// panel on the map.
struct RidePanel: View {
    @AppStorage(RideSettings.powerKey) private var power = RideSettings.defaultPower
    @AppStorage(RideSettings.massKey) private var mass = RideSettings.defaultMass
    @AppStorage(RideSettings.bikeKey) private var bike = RideSettings.defaultBike
    @AppStorage(RideSettings.maxSpeedKey) private var maxSpeed = RideSettings.defaultMaxSpeed
    @AppStorage(RideSettings.pauseKey) private var pauseMinutes = RideSettings.defaultPause
    @AppStorage(RideSettings.fatigueKey) private var fatigue = RideSettings.defaultFatigue
    /// Read so that the panel is drawn anew when the units change.
    @AppStorage(Units.key) private var unitsName = ""

    /// The limit downhill is kept in km/h and shown in the units chosen.
    private var shownMaxSpeed: Binding<Double> {
        let perUnit = Units.current.distance / 1000
        return Binding(get: { (maxSpeed / perUnit * 10).rounded() / 10 }, set: { maxSpeed = $0 * perUnit })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            number("Average power", value: $power, unit: "W")
            number("System weight", value: $mass, unit: "kg")
            row("Bike") {
                Picker("Bike", selection: $bike) {
                    ForEach(BikeKind.allCases) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .fixedSize()
                // Ends where the number fields end; the column of the units stays free.
                Color.clear.frame(width: 32, height: 1)
            }
            number("Max speed downhill", value: shownMaxSpeed, unit: Units.current.speedName)
            number("Stopped time per hour", value: $pauseMinutes, unit: "min")
            number("Power loss per hour", value: $fatigue, unit: "%")
            Divider()
            row("Speed on the flat") {
                Text(flatSpeed).fontWeight(.medium).monospacedDigit()
            }
        }
        .controlSize(.small)
        .help("Riding time is calculated for every 100 m stretch from power, grade, rolling resistance and drag. System weight is rider, bike and luggage together. Power drops by the power loss, down to no less than 60 % of the starting value. Wind and surface are not taken into account.")
    }

    private static let text = Color(nsColor: NSColor(name: nil) {
        $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? .white : .black
    })

    private func row<Content: View>(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 6) {
            // Pure white in dark mode: the system's text colour is only 85 % white, which looks
            // grey on the panel's material.
            Text(title).foregroundStyle(Self.text)
            Spacer(minLength: 4)
            content()
        }
    }

    private func number(_ title: LocalizedStringKey, value: Binding<Double>, unit: String) -> some View {
        row(title) {
            StepField(value: value)
                .frame(width: 54)
                .accessibilityLabel(Text(title))
            Text(unit).foregroundStyle(Self.text).frame(width: 32, alignment: .leading)
        }
    }

    private var flatSpeed: String {
        // Reading the stored values makes the view update when one of them changes.
        _ = (power, mass, bike, maxSpeed, unitsName)
        return Format.speed(TimeEstimate.speed(grade: 0, settings: RideSettings.current))
    }
}
