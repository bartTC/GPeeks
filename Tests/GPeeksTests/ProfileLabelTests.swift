import Foundation
import Testing

@testable import GPeeks

extension AllTests {
    /// The symbols of the waypoints in the elevation profile, and the labels in the row above
    /// the plot: a symbol never lies on a label. The plot here is 600 points wide and 200 high,
    /// from 40 points in; a symbol is 22 points across, and so is the row of the labels.
    @Suite struct ProfileLabelTests {
        private let plot = CGRect(x: 40, y: 30, width: 600, height: 200)

        private func symbols(
            _ places: [(id: Int, x: CGFloat, y: CGFloat)], labels: [ElevationPanel.RowLabel] = [],
            finish: ElevationPanel.RowLabel? = nil
        ) -> ElevationPanel.SymbolPlaces {
            ElevationPanel.symbols(at: places, in: plot, stretch: 1, labels: labels, finish: finish)
        }

        /// The finish's cut-off, 60 points wide, at the right end of the row: from 580 to 640.
        private var finish: ElevationPanel.RowLabel { .init(left: 580, width: 60) }

        /// The route ends at its highest point and a hotel is there: its symbol reaches into the
        /// row above the plot, at the right end, where the finish's cut-off stands. The symbol lay
        /// on the cut-off. The cut-off moves up a row, as that of a waypoint does.
        @Test func aSymbolAtTheTopOfTheFinishMovesTheFinishCutOffUp() {
            // At the finish, 5 points below the top of the plot: the symbol is from −11 to 11
            // around a middle that is no higher than the row, 11 − 22 = −11.
            let placed = symbols([(id: 1, x: 600, y: 5)], finish: finish)
            #expect(placed.symbols.count == 1)
            #expect(placed.symbols.first?.center == 629)  // 640 less half a symbol
            #expect(placed.symbols.first?.y == -11)
            #expect(placed.finishLifted)
        }

        /// Low on the profile, the symbol at the finish stays within the plot: nothing moves.
        @Test func aSymbolLowAtTheFinishMovesNothing() {
            // 150 points down: its middle is at 150 − 22 − 8 = 120.
            let placed = symbols([(id: 1, x: 600, y: 150)], finish: finish)
            #expect(placed.symbols.first?.y == 120)
            #expect(!placed.finishLifted)
        }

        /// A symbol at the top of the plot, but elsewhere along the route, is not in the way of
        /// the finish's cut-off; the label of a waypoint that it is in the way of moves up.
        @Test func aSymbolElsewhereMovesOnlyTheLabelsItIsInTheWayOf() {
            let labels = [ElevationPanel.RowLabel(left: 300, width: 50), .init(left: 400, width: 50)]
            // In the middle of the first label: 40 + 280 = 320.
            let placed = symbols([(id: 1, x: 280, y: 5)], labels: labels, finish: finish)
            #expect(placed.lifted == [0])
            #expect(!placed.finishLifted)
        }

        /// A route without a cut-off at its finish has nothing there to move.
        @Test func withoutAFinishCutOffNothingIsMovedThere() {
            #expect(!symbols([(id: 1, x: 600, y: 5)]).finishLifted)
        }
    }
}
