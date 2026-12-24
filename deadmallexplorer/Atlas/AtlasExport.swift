import SwiftUI
import UniformTypeIdentifiers

nonisolated enum AtlasFileFormat: String, CaseIterable, Identifiable {
    case text = "Text", geoJSON = "GeoJSON", gpx = "GPX"
    var id: String { rawValue }

    func type() -> UTType {
        switch self {
        case .text: .plainText
        case .geoJSON: UTType(filenameExtension: "geojson", conformingTo: .json) ?? .json
        case .gpx: UTType(filenameExtension: "gpx", conformingTo: .xml) ?? .xml
        }
    }

    func description() -> String {
        switch self {
        case .text: "A reading copy with stop names, cities, distances and bearings."
        case .geoJSON: "Point and line features with coordinates, stop order and distances in meters."
        case .gpx: "Ordered route points with names and coordinates. Contains no recorded track."
        }
    }

    func data(_ route: AtlasItinerary, units: AtlasUnits) throws -> Data {
        guard !route.stops.isEmpty else { throw CocoaError(.fileWriteUnknown) }
        switch self {
        case .text: return Data(route.share(units).utf8)
        case .geoJSON: return try AtlasGeoJSON(route: route).encode()
        case .gpx: return Data(AtlasGPX(route: route).xml().utf8)
        }
    }
}

nonisolated struct AtlasDocument: FileDocument {
    static let readableContentTypes = AtlasFileFormat.allCases.map { $0.type() }
    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

nonisolated struct AtlasGeoJSON {
    let route: AtlasItinerary

    func encode() throws -> Data {
        let collection: [String: Any] = [
            "type": "FeatureCollection",
            "features": route.stops.enumerated().map { point($0.element, order: $0.offset + 1) } + route.legs.map(leg)
        ]
        return try JSONSerialization.data(withJSONObject: collection, options: [.prettyPrinted, .sortedKeys])
    }

    private func point(_ pin: AtlasPin, order: Int) -> [String: Any] {
        let properties: [String: Any] = [
            "stop": order, "name": pin.site.name, "city": pin.site.city, "region": pin.site.state,
            "opened": pin.site.opened, "closed": pin.site.closed
        ]
        return feature(properties: properties, geometry: ["type": "Point", "coordinates": position(pin.point)])
    }

    private func leg(_ leg: AtlasLeg) -> [String: Any] {
        var properties: [String: Any] = [
            "leg": leg.number, "from": leg.start.site.name, "to": leg.end.site.name,
            "meters": leg.measurement.meters, "totalMeters": leg.cumulative
        ]
        if let degrees = leg.measurement.bearing { properties["bearing"] = degrees }
        return feature(properties: properties, geometry: line(from: leg.start.point, to: leg.end.point))
    }

    private func feature(properties: [String: Any], geometry: [String: Any]) -> [String: Any] {
        ["type": "Feature", "properties": properties, "geometry": geometry]
    }

    private func position(_ point: AtlasPoint) -> [Double] {
        [point.longitude, point.latitude]
    }

    /// Cut a line at the date line instead of drawing across the entire world.
    private func line(from a: AtlasPoint, to b: AtlasPoint) -> [String: Any] {
        let delta = b.longitude - a.longitude
        if abs(delta) <= 180 {
            return ["type": "LineString", "coordinates": [position(a), position(b)]]
        }
        let edge = delta > 0 ? -180.0 : 180.0
        let travel = delta + 2 * edge
        if travel == 0 || a.longitude == edge {
            return ["type": "LineString", "coordinates": [[-edge, a.latitude], position(b)]]
        }
        if b.longitude == -edge {
            return ["type": "LineString", "coordinates": [position(a), [edge, b.latitude]]]
        }
        let crossing = a.latitude + (b.latitude - a.latitude) * (edge - a.longitude) / travel
        let first = [position(a), [edge, crossing]]
        let second = [[-edge, crossing], position(b)]
        return ["type": "MultiLineString", "coordinates": [first, second]]
    }
}

nonisolated struct AtlasGPX {
    let route: AtlasItinerary

    func xml() -> String {
        let header = [
            #"<?xml version="1.0" encoding="UTF-8"?>"#,
            #"<gpx version="1.1" creator="Afterlot" xmlns="http://www.topografix.com/GPX/1/1">"#,
            "<rte>", element("name", route.title()),
            element("desc", "Straight-line comparison of archive locations.")
        ]
        let ordered = route.stops + (route.roundTrip ? Array(route.stops.prefix(1)) : [])
        return (header + ordered.map(point) + ["</rte>", "</gpx>"]).joined(separator: "\n")
    }

    private func point(_ pin: AtlasPin) -> String {
        // GPX 1.1 uses [-180, 180) for longitude.
        let longitude = pin.site.longitude == 180 ? -180.0 : pin.site.longitude
        let start = "<rtept lat=\"\(decimal(pin.site.latitude))\" lon=\"\(decimal(longitude))\">"
        return start + element("name", pin.site.name) + element("desc", pin.cityLabel()) + "</rtept>"
    }

    private func decimal(_ value: Double) -> String {
        String(format: "%.8f", locale: Locale(identifier: "en_US_POSIX"), value)
    }

    private func element(_ tag: String, _ text: String) -> String {
        let body = String(text.unicodeScalars.filter { xmlScalar($0.value) })
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
        return "<\(tag)>" + body + "</\(tag)>"
    }

    private func xmlScalar(_ value: UInt32) -> Bool {
        switch value {
        case 9, 10, 13, 0x20...0xD7FF, 0xE000...0xFFFD, 0x10000...0x10FFFF: true
        default: false
        }
    }
}
