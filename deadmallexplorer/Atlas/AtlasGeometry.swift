import Foundation

/// A verified site location. The catalog uses (0,0) as a missing-coordinate sentinel.
nonisolated struct AtlasPin: Identifiable, Hashable {
    let site: LotSite
    var id: String { site.id }

    init?(_ site: LotSite) {
        guard site.hasCoordinates(), (-90...90).contains(site.latitude),
              (-180...180).contains(site.longitude) else { return nil }
        self.site = site
    }

    var point: AtlasPoint { AtlasPoint(latitude: site.latitude, longitude: site.longitude) }

    func comesBefore(_ other: Self) -> Bool {
        let comparison = site.name.localizedStandardCompare(other.site.name)
        return comparison == .orderedSame ? id < other.id : comparison == .orderedAscending
    }

    func cityLabel() -> String {
        let name = site.place().trimmed()
        return name.isEmpty ? "Unknown city" : name
    }

    func regionLabel() -> String {
        let region = site.state.trimmed()
        return region.isEmpty ? "Unspecified region" : region
    }

    func locationText(_ style: AtlasCoordinateStyle) -> String {
        [site.name, cityLabel(), style.format(point)].joined(separator: "\n")
    }

    func supportsMapTiles() -> Bool {
        abs(site.latitude) <= 85.05112878
    }
}

nonisolated struct AtlasPoint: Equatable {
    let latitude: Double
    let longitude: Double

    // Distances use the mean spherical Earth radius. All bearings are relative to true north.
    private static let radius = 6_371_008.8
    private var phi: Double { latitude * .pi / 180 }
    private var lambda: Double { longitude * .pi / 180 }

    func distance(to target: Self) -> Double {
        if latitude == target.latitude && (abs(latitude) == 90 || abs(longitude - target.longitude) == 360) {
            return 0
        }
        let lat = sin((target.phi - phi) / 2)
        let lon = sin((target.lambda - lambda) / 2)
        let chord = lat * lat + cos(phi) * cos(target.phi) * lon * lon
        let bounded = min(1.0, max(0.0, chord))
        return 2 * Self.radius * atan2(sqrt(bounded), sqrt(1 - bounded))
    }

    /// The initial bearing is ambiguous at a pole or for coincident or antipodal points.
    func bearing(to target: Self) -> Double? {
        let delta = target.lambda - lambda
        let east = sin(delta) * cos(target.phi)
        let north = cos(phi) * sin(target.phi) - sin(phi) * cos(target.phi) * cos(delta)
        guard abs(latitude) < 90, hypot(north, east) > 1e-12 else { return nil }
        return Self.clockwise(atan2(east, north) * 180 / .pi)
    }

    func midpoint(to other: Self) -> Self? {
        let x = cos(phi) * cos(lambda) + cos(other.phi) * cos(other.lambda)
        let y = cos(phi) * sin(lambda) + cos(other.phi) * sin(other.lambda)
        let z = sin(phi) + sin(other.phi)
        guard hypot(hypot(x, y), z) > 1e-12 else { return nil }
        return Self(latitude: atan2(z, hypot(x, y)) * 180 / .pi,
                    longitude: atan2(y, x) * 180 / .pi)
    }

    static func clockwise(_ degrees: Double) -> Double {
        let remainder = degrees.truncatingRemainder(dividingBy: 360)
        return remainder < 0 ? remainder + 360 : remainder
    }

    static func signedLongitude(_ degrees: Double) -> Double {
        clockwise(degrees + 180) - 180
    }
}

nonisolated enum AtlasDirection: String, CaseIterable, Identifiable {
    case north = "N", northEast = "NE", east = "E", southEast = "SE"
    case south = "S", southWest = "SW", west = "W", northWest = "NW"
    var id: String { rawValue }

    static func sector(_ degrees: Double) -> Self {
        let index = Int(AtlasPoint.clockwise(degrees + 22.5) / 45)
        return allCases[index % allCases.count]
    }

    func spoken() -> String {
        switch self {
        case .north: "North"
        case .northEast: "Northeast"
        case .east: "East"
        case .southEast: "Southeast"
        case .south: "South"
        case .southWest: "Southwest"
        case .west: "West"
        case .northWest: "Northwest"
        }
    }

    static func label(_ bearing: Double?) -> String {
        guard let bearing else { return "No bearing" }
        return "\(sector(bearing).rawValue) \(Int(bearing.rounded()) % 360)°"
    }
}

nonisolated enum AtlasUnits: String, CaseIterable, Identifiable {
    case miles = "Miles", kilometers = "Kilometers"
    var id: String { rawValue }
    var symbol: String { self == .miles ? "mi" : "km" }

    func meters(_ distance: Double) -> Double {
        distance * (self == .miles ? 1_609.344 : 1_000)
    }

    func displayValue(_ meters: Double) -> Double {
        meters / self.meters(1)
    }

    func label(_ meters: Double) -> String {
        let length = displayValue(meters)
        if length > 0, length < 0.1 {
            let small = self == .miles ? meters / 0.3048 : meters
            return "\(max(1, Int(small.rounded()))) \(self == .miles ? "ft" : "m")"
        }
        let digits = length < 100 ? 1 : 0
        return length.formatted(.number.precision(.fractionLength(0...digits))) + " " + symbol
    }
}

nonisolated enum AtlasCoordinateStyle: String, CaseIterable, Identifiable {
    case decimal = "Decimal degrees", compass = "Hemispheres", dms = "Degrees, minutes, seconds"
    var id: String { rawValue }

    func format(_ point: AtlasPoint) -> String {
        let lat = axis(point.latitude, negative: "S", positive: "N")
        let lon = axis(point.longitude, negative: "W", positive: "E")
        return [lat, lon].joined(separator: ", ")
    }

    private func axis(_ value: Double, negative: String, positive: String) -> String {
        let suffix = value < 0 ? negative : positive
        switch self {
        case .decimal: return String(format: "%.6f", value)
        case .compass: return String(format: "%.5f°", abs(value)) + " " + suffix
        case .dms: return sexagesimal(abs(value)) + " " + suffix
        }
    }

    private func sexagesimal(_ degrees: Double) -> String {
        // Round once, then divide so a carry never prints 60 minutes or seconds.
        let seconds = Int((degrees * 3600).rounded())
        return "\(seconds / 3600)° \(seconds / 60 % 60)′ \(seconds % 60)″"
    }
}

/// Smallest continuous longitude interval. A group straddling the date line stays together.
nonisolated struct AtlasBounds {
    let south: Double
    let north: Double
    let west: Double
    let width: Double
    var height: Double { north - south }
    var center: AtlasPoint {
        AtlasPoint(latitude: (south + north) / 2, longitude: AtlasPoint.signedLongitude(west + width / 2))
    }

    init?(_ points: [AtlasPoint]) {
        let latitudes = points.map(\.latitude)
        guard let south = latitudes.min(), let north = latitudes.max() else { return nil }
        self.south = south
        self.north = north
        let longitudes = points.map { AtlasPoint.clockwise($0.longitude) }.sorted()
        let gap = Self.largestGap(longitudes)
        west = AtlasPoint.signedLongitude(gap.end)
        width = max(0, 360 - gap.length)
    }

    private static func largestGap(_ sorted: [Double]) -> (end: Double, length: Double) {
        var largest = (end: sorted[0], length: sorted[0] + 360 - sorted[sorted.count - 1])
        for (start, end) in zip(sorted, sorted.dropFirst()) where end - start > largest.length {
            largest = (end, end - start)
        }
        return largest
    }

    func longitudeOffset(_ point: AtlasPoint) -> Double {
        let offset = AtlasPoint.clockwise(point.longitude - west)
        return offset > 360 - 1e-8 ? 0 : offset
    }

    /// Relative offsets on a local equirectangular plot, preserving scale at its center.
    func projected(_ point: AtlasPoint) -> (east: Double, south: Double) {
        let compression = max(cos(center.latitude * .pi / 180), 1e-6)
        return ((longitudeOffset(point) - width / 2) * compression, center.latitude - point.latitude)
    }

    func plotScale(width: Double, height: Double) -> Double {
        let horizontal = self.width * max(cos(center.latitude * .pi / 180), 1e-6)
        return min(width / max(0.00001, horizontal), height / max(0.00001, self.height))
    }
}
