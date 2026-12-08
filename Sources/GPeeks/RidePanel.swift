import SwiftUI

/// What the time estimate is calculated from: rider, bike, breaks and fatigue. Shown in the
/// panel on the map.
struct RidePanel: View {
    /// The settings are those of the open file, not of the app.
    @EnvironmentObject private var model: ViewerModel
    /// Read so that the panel is drawn anew when the units change.
    @AppStorage(Units.key) private var unitsName = ""

    /// The limit downhill is kept in km/h and shown in the units chosen.
    private var shownMaxSpeed: Binding<Double> {
        let perUnit = Units.current.distance / 1000
        return Binding(
            get: { (model.fileSettings.ride.maxSpeed / perUnit * 10).rounded() / 10 },
            set: { model.fileSettings.ride.maxSpeed = $0 * perUnit })
    }

    /// The correction is kept in km/h too.
    private var shownOffset: Binding<Double> {
        let perUnit = Units.current.distance / 1000
        return Binding(
            get: { (model.fileSettings.ride.offset / perUnit * 10).rounded() / 10 },
            set: { model.fileSettings.ride.offset = $0 * perUnit })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            number("Average power", value: $model.fileSettings.ride.power, unit: "W")
            number("System weight", value: $model.fileSettings.ride.mass, unit: "kg")
            row("Bike") {
                Picker("Bike", selection: $model.fileSettings.ride.bike) {
                    ForEach(BikeKind.allCases) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .fixedSize()
                // Ends where the number fields end; the column of the units stays free.
                Color.clear.frame(width: 32, height: 1)
            }
            number("Max speed downhill", value: shownMaxSpeed, unit: Units.current.speedName)
            number("Stopped time per hour", value: $model.fileSettings.ride.pauseMinutes, unit: "min")
            number("Power loss per hour", value: $model.fileSettings.ride.fatigue, unit: "%")
            number("Speed offset", value: shownOffset, unit: Units.current.speedName, minimum: -30)
            Divider()
            row("Speed on the flat") {
                Text(flatSpeed).fontWeight(.medium).monospacedDigit()
            }
        }
        .controlSize(.small)
        .help(
            "Riding time is calculated for every 100 m stretch from power, grade, rolling resistance and drag. System weight is rider, bike and luggage together. Power drops by the power loss, down to no less than 60 % of the starting value. Rougher ground rolls harder, by a factor for each surface. Wind is not taken into account. The speed offset is added to the speed on every stretch: your own correction, faster or slower."
        )
    }

    private static let text = Color(
        nsColor: NSColor(name: nil) {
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

    private func number(_ title: LocalizedStringKey, value: Binding<Double>, unit: String, minimum: Double = 0)
        -> some View
    {
        row(title) {
            StepField(value: value, minimum: minimum)
                .frame(width: 54)
                .accessibilityLabel(Text(title))
            Text(unit).foregroundStyle(Self.text).frame(width: 32, alignment: .leading)
        }
    }

    private var flatSpeed: String {
        // Reading the units makes the view update when they change.
        _ = unitsName
        return Format.speed(TimeEstimate.speed(grade: 0, settings: model.fileSettings.ride.checked))
    }
}
