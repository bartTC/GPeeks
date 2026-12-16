import AppKit
import MapKit
import Testing

@testable import GPeeks

extension AllTests {
    /// The map shows the same part of the world whatever size its window gives it: made larger,
    /// it shows the track larger; made smaller, it zooms out until all of that part is still in
    /// view. The part is the one the user last chose, so that the map comes back to it.
    @MainActor @Suite struct MapSizeTests {
        private let container = MapContainer()
        /// Tells the container when the part shown has come to rest, as in the app.
        private let delegate = TrackMapView.Coordinator()
        /// The map points per point and the middle when the map is 600 × 400 points.
        private let scale: Double
        private let center: MKMapPoint

        init() {
            _ = NSApplication.shared
            container.frame = NSRect(x: 0, y: 0, width: 600, height: 400)
            container.layoutSubtreeIfNeeded()
            container.map.delegate = delegate
            // A part 6,000 × 4,000 map points: 10 map points per point.
            let middle = MKMapPoint(CLLocationCoordinate2D(latitude: 47, longitude: 11))
            container.map.setVisibleMapRect(
                MKMapRect(x: middle.x - 3000, y: middle.y - 2000, width: 6000, height: 4000), animated: false)
            scale = Self.scale(of: container)
            center = MKMapPoint(container.map.centerCoordinate)
        }

        /// The map points per point of what can be seen: how far apart in the world the map
        /// says the left and the right edge of its container are, by the width of the container.
        /// Not by the width of the map view, which with a margin is wider than what can be seen.
        private static func scale(of container: MapContainer) -> Double {
            let bounds = container.bounds
            func place(_ x: CGFloat) -> MKMapPoint {
                MKMapPoint(container.map.convert(CGPoint(x: x, y: bounds.midY), toCoordinateFrom: container))
            }
            return (place(bounds.maxX).x - place(bounds.minX).x) / Double(bounds.width)
        }

        private func resize(_ width: CGFloat, _ height: CGFloat) {
            container.setFrameSize(NSSize(width: width, height: height))
            container.layoutSubtreeIfNeeded()
        }

        private var nowScale: Double { Self.scale(of: container) }

        /// Whether the middle is where it was, to within a point.
        private var sameMiddle: Bool { MKMapPoint(container.map.centerCoordinate).distance(to: center) < scale }

        private func near(_ value: Double, _ expected: Double) -> Bool { abs(value - expected) < expected * 0.01 }

        @Test func twiceAsLargeShowsTheSamePartTwiceAsLarge() {
            resize(1200, 800)
            #expect(near(nowScale, scale / 2))
            #expect(sameMiddle)
        }

        /// Only wider: the height already held all of it, nothing gets larger.
        @Test func onlyWiderKeepsTheScale() {
            resize(1200, 400)
            #expect(near(nowScale, scale))
            #expect(sameMiddle)
        }

        /// Half as wide: zoomed out to half, so that the whole width is still in view.
        @Test func narrowerZoomsOutUntilAllOfItIsInView() {
            resize(300, 400)
            #expect(near(nowScale, scale * 2))
            #expect(sameMiddle)
        }

        /// Narrower, then taller, then as before: the map is as it was, not zoomed out from
        /// one size to the next.
        @Test func backToTheSizeItHadBackToWhatItShowed() {
            resize(300, 400)
            resize(300, 800)
            #expect(near(nowScale, scale * 2))
            resize(600, 400)
            #expect(near(nowScale, scale))
            #expect(sameMiddle)
        }

        /// What the user chose at the large size is what the map keeps from then on.
        @Test func aZoomInBetweenIsKept() {
            resize(1200, 800)
            let map = container.map
            let chosen = MKMapPoint(CLLocationCoordinate2D(latitude: 47.01, longitude: 11.01))
            // 2.5 map points per point at 1200 × 800.
            map.setVisibleMapRect(
                MKMapRect(x: chosen.x - 1500, y: chosen.y - 1000, width: 3000, height: 2000), animated: false)
            #expect(near(nowScale, 2.5))
            resize(600, 400)
            #expect(near(nowScale, 5))
            #expect(MKMapPoint(map.centerCoordinate).distance(to: chosen) < 5)
        }

        /// A tile map renders beyond the visible part on every side; it is the visible part that
        /// counts: twice as large it shows the same part twice as large, half as wide it zooms
        /// out to half, and back at its size it is as it was.
        @Test func withAMarginForTiles() {
            container.margin = 512
            container.layoutSubtreeIfNeeded()
            let scale = nowScale
            resize(1200, 800)
            #expect(near(nowScale, scale / 2))
            #expect(sameMiddle)
            resize(300, 400)
            #expect(near(nowScale, scale * 2))
            resize(600, 400)
            #expect(near(nowScale, scale))
            #expect(sameMiddle)
        }

        /// A map of tiles keeps to whole zoom levels, where the map points per point are a power
        /// of two: the next one that still shows all of the part. Twice as large the part needs
        /// 5 and gets 8, half as wide it needs 20 and gets 32, and at its size again 10 and 16.
        @Test func wholeLevelsAtEverySize() {
            container.wholeLevels = true
            resize(1200, 800)
            #expect(near(nowScale, 8))
            #expect(sameMiddle)
            resize(300, 400)
            #expect(near(nowScale, 32))
            resize(600, 400)
            #expect(near(nowScale, 16))
            #expect(sameMiddle)
        }

        /// A part that is at a whole level stays there: 4,800 × 3,200 map points in 600 × 400
        /// are 8 map points per point, and 4 twice as large; not the level after it.
        @Test func aWholeLevelIsKept() {
            container.wholeLevels = true
            let middle = MKMapPoint(CLLocationCoordinate2D(latitude: 47, longitude: 11))
            container.map.setVisibleMapRect(
                MKMapRect(x: middle.x - 2400, y: middle.y - 1600, width: 4800, height: 3200), animated: false)
            #expect(near(nowScale, 8))
            resize(1200, 800)
            #expect(near(nowScale, 4))
            resize(600, 400)
            #expect(near(nowScale, 8))
        }

        /// A track fitted in: 6,000 × 4,000 map points have 500 × 265 points of the 600 × 400,
        /// after the room kept free at the edges (50 left and right, 85 above, 50 below). The
        /// height needs 15.1 map points per point, and the next whole level is 16.
        @Test func aTrackIsFittedInAtAWholeLevel() {
            container.wholeLevels = true
            let middle = MKMapPoint(CLLocationCoordinate2D(latitude: 47, longitude: 11))
            container.fit(MKMapRect(x: middle.x - 3000, y: middle.y - 2000, width: 6000, height: 4000))
            #expect(near(nowScale, 16))
        }

        /// Without whole levels the same track fills what room there is.
        @Test func aTrackIsFittedInAsLargeAsItGoes() {
            let middle = MKMapPoint(CLLocationCoordinate2D(latitude: 47, longitude: 11))
            container.fit(MKMapRect(x: middle.x - 3000, y: middle.y - 2000, width: 6000, height: 4000))
            #expect(near(nowScale, 4000.0 / 265))
        }

        /// The tiles are those that are 256 points wide. At level 16 a point is 2⁻⁴ map points,
        /// and MapKit asks for 2⁻⁴ on a screen of one pixel to a point and for 2⁻³ on one of
        /// two: level 16 both times. Between two levels the nearer one, and none there is not.
        @Test func theLevelOfTheTiles() {
            #expect(TileSource.level(zoomScale: pow(2, -4), pixelsPerPoint: 1, maximum: 19) == 16)
            #expect(TileSource.level(zoomScale: pow(2, -3), pixelsPerPoint: 2, maximum: 19) == 16)
            #expect(TileSource.level(zoomScale: pow(2, -3.4), pixelsPerPoint: 2, maximum: 19) == 16)
            #expect(TileSource.level(zoomScale: pow(2, -3.6), pixelsPerPoint: 2, maximum: 19) == 15)
            #expect(TileSource.level(zoomScale: 1, pixelsPerPoint: 1, maximum: 19) == 19)
            #expect(TileSource.level(zoomScale: pow(2, -25), pixelsPerPoint: 2, maximum: 19) == 0)
        }

        @Test func theWholeLevelThatShowsNoLess() {
            #expect(MapContainer.wholeLevel(showing: 5) == 8)
            #expect(MapContainer.wholeLevel(showing: 8) == 8)
            #expect(MapContainer.wholeLevel(showing: 8.001) == 8)
            #expect(MapContainer.wholeLevel(showing: 8.1) == 16)
            #expect(MapContainer.wholeLevel(showing: 0.3) == 0.5)
        }
    }
}
