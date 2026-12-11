import SwiftUI

/// What the time estimate is calculated from: the sport, and what its model needs. Shown in
/// the panel on the map.
struct SpeedPanel: View {
    /// The settings are those of the open file, not of the app.
    @EnvironmentObject private var model: ViewerModel
    /// Read so that the panel is drawn anew when the units change.
    @AppStorage(Units.key) private var unitsName = ""

    /// A speed of the settings, which is kept in km/h, shown in the units chosen.
    private func shown(_ speed: WritableKeyPath<FileSettings, Double>) -> Binding<Double> {
        let perUnit = Units.current.distance / 1000
        return Binding(
            get: { (model.fileSettings[keyPath: speed] / perUnit * 10).rounded() / 10 },
            set: { model.fileSettings[keyPath: speed] = $0 * perUnit })
    }

    /// The speed on the flat, which is kept in km/h, as the seconds a kilometre or a mile
    /// takes: a runner knows a pace. The speed is kept to a thousandth, so that a pace typed
    /// reads the same when the file is opened again.
    private var shownPace: Binding<Double> {
        let metres = Units.current.distance
        return Binding(
            get: { (metres / (model.fileSettings.pace.flatSpeed)).rounded() },
            set: { model.fileSettings.foot.pace = (metres / max(1, $0) * 3.6 * 1000).rounded() / 1000 })
    }

    /// The height gained in an hour is kept in metres and shown in metres or feet, to the ten.
    private var shownClimbRate: Binding<Double> {
        let perUnit = Units.current.height
        return Binding(
            get: { (model.fileSettings.foot.climbRate / perUnit / 10).rounded() * 10 },
            set: { model.fileSettings.foot.climbRate = ($0 * perUnit).rounded() })
    }

    var body: some View {
        let sport = model.fileSettings.sport
        VStack(alignment: .leading, spacing: 6) {
            row("Sport") {
                Picker("Sport", selection: $model.fileSettings.sport) {
                    ForEach(Sport.allCases) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .fixedSize()
                // Ends where the number fields end; the column of the units stays free.
                Color.clear.frame(width: 32, height: 1)
            }
            Divider()
            if sport.onFoot {
                if sport == .running {
                    row("Pace on the flat") {
                        StepField(value: shownPace, minimum: 60, step: 5, pace: true)
                            .frame(width: 54)
                            .accessibilityLabel(Text("Pace on the flat"))
                        Text("/" + Units.current.distanceName).foregroundStyle(Self.text)
                            .frame(width: 32, alignment: .leading)
                    }
                } else {
                    number("Speed on flat ground", value: shown(\.foot.pace), unit: Units.current.speedName)
                }
                row("Max ascent per hour") {
                    StepField(value: shownClimbRate, minimum: 0, step: 50)
                        .frame(width: 54)
                        .accessibilityLabel(Text("Max ascent per hour"))
                    Text(Units.current.heightName + "/h").foregroundStyle(Self.text)
                        .frame(width: 32, alignment: .leading)
                }
                number("Stopped time per hour", value: $model.fileSettings.foot.pauseMinutes, unit: "min")
                number("Speed loss per hour", value: $model.fileSettings.foot.fatigue, unit: "%")
                number("Speed offset", value: shown(\.foot.offset), unit: Units.current.speedName, minimum: -30)
                Divider()
                // What was not typed: the pace for a hiker's speed, the speed for a runner's pace.
                if sport == .running {
                    row("Speed on the flat") { Text(flatSpeed).fontWeight(.medium).monospacedDigit() }
                } else {
                    row("Pace on the flat") { Text(flatPace).fontWeight(.medium).monospacedDigit() }
                }
            } else {
                number("Average power", value: $model.fileSettings.ride.power, unit: "W")
                number("System weight", value: $model.fileSettings.ride.mass, unit: "kg")
                row("Bike") {
                    Picker("Bike", selection: $model.fileSettings.ride.bike) {
                        ForEach(BikeKind.allCases) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                    Color.clear.frame(width: 32, height: 1)
                }
                number("Max speed downhill", value: shown(\.ride.maxSpeed), unit: Units.current.speedName)
                number("Stopped time per hour", value: $model.fileSettings.ride.pauseMinutes, unit: "min")
                number("Power loss per hour", value: $model.fileSettings.ride.fatigue, unit: "%")
                number("Speed offset", value: shown(\.ride.offset), unit: Units.current.speedName, minimum: -30)
                Divider()
                row("Speed on the flat") {
                    Text(flatSpeed).fontWeight(.medium).monospacedDigit()
                }
            }
        }
        .controlSize(.small)
        .help(sport.onFoot ? Self.footHelp : Self.bikeHelp)
    }

    private static var bikeHelp: String {
        L(
            "Riding time is calculated for every 100 m stretch from power, grade, rolling resistance and drag. System weight is rider, bike and luggage together. Power drops by the power loss, down to no less than 60 % of the starting value. Rougher ground rolls harder, by a factor for each surface. Wind is not taken into account. The speed offset is added to the speed on every stretch: your own correction, faster or slower."
        )
    }

    private static var footHelp: String {
        L(
            "The time is calculated for every 100 m stretch from your speed on flat ground and the grade: fastest slightly downhill, slower the steeper it gets, up or down. Uphill you gain no more height in an hour than the max ascent per hour. Speed drops by the speed loss, down to no less than 60 % of the starting value. Gravel and dirt are a little slower. The speed offset is added to the speed on every stretch: your own correction, faster or slower."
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
        return Format.speed(TimeEstimate.speed(grade: 0, settings: model.fileSettings.pace))
    }

    private var flatPace: String {
        _ = unitsName
        return Format.pace(TimeEstimate.speed(grade: 0, settings: model.fileSettings.pace))
    }
}
