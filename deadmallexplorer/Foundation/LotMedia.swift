import SwiftUI
import ImageIO
import UniformTypeIdentifiers

nonisolated enum LotMedia {
    static func folder() -> URL {
        URL.applicationSupportDirectory.appending(path: LotDefaults.testing ? "AfterlotTests" : "Afterlot", directoryHint: .isDirectory)
    }
    static func localFile(_ file: String) -> URL { folder().appendingPathComponent(file) }

    static func isValidName(_ file: String) -> Bool {
        guard file.count <= 120, !file.contains(".."),
              ["jpg", "jpeg", "png"].contains((file as NSString).pathExtension.lowercased()) else { return false }
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.")
        return file.unicodeScalars.allSatisfy(allowed.contains)
    }

    static func url(_ file: String) -> URL? {
        guard isValidName(file) else { return nil }
        return file.hasPrefix("user-") ? localFile(file) : Bundle.main.url(forResource: file, withExtension: nil)
    }


    static func source(_ url: URL) -> CGImageSource? {
        CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)
    }

    static func downsample(_ source: CGImageSource, pixels: Int) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: pixels
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    static func prepare(_ data: Data) throws -> Data {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = downsample(source, pixels: 2200) else { throw MediaFailure.unreadable }
        let bytes = NSMutableData()
        guard let output = CGImageDestinationCreateWithData(bytes, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw MediaFailure.unreadable }
        CGImageDestinationAddImage(output, image, [kCGImageDestinationLossyCompressionQuality: 0.87] as CFDictionary)
        guard CGImageDestinationFinalize(output) else { throw MediaFailure.unreadable }
        return bytes as Data
    }

    static func save(_ data: Data, file: String) throws {
        guard isValidName(file), file.hasPrefix("user-") else { throw MediaFailure.unreadable }
        try FileManager.default.createDirectory(at: folder(), withIntermediateDirectories: true)
        try data.write(to: localFile(file), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    static func discard(_ files: Set<String>) {
        for file in files where file.hasPrefix("user-") && isValidName(file) {
            try? FileManager.default.removeItem(at: localFile(file))
        }
    }

    static func purgeOrphans(keeping files: Set<String>) {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder().path) else { return }
        discard(Set(names).subtracting(files))
    }
}

nonisolated enum MediaFailure: LocalizedError {
    case unreadable
    var errorDescription: String? { "This image could not be opened. Try a different photo." }
}

nonisolated private final class LotBitmapCache: @unchecked Sendable {
    static let shared = LotBitmapCache()
    private let cache = NSCache<NSString, CGImage>()

    private init() {
        cache.totalCostLimit = 72 * 1024 * 1024
        cache.countLimit = 64
    }

    func image(_ file: String, pixels: Int) -> CGImage? {
        if let native = cache.object(forKey: file as NSString),
           max(native.width, native.height) <= pixels + pixels / 3 { return native }
        return cache.object(forKey: "\(file)/\(pixels)" as NSString)
    }

    func preview(_ file: String, pixels: Int) -> CGImage? {
        if let ready = image(file, pixels: pixels) { return ready }
        guard pixels >= 960 else { return nil }
        for size in [1600, 1280, 960, 640, 420, 240] where size < pixels {
            if let smaller = cache.object(forKey: "\(file)/\(size)" as NSString) { return smaller }
        }
        return nil
    }

    func insert(_ image: CGImage, file: String, pixels: Int, source: CGImageSource) {
        let edge = max(image.width, image.height)
        let original: Bool
        if edge < pixels {
            original = true
        } else {
            let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
            original = edge == max(info?[kCGImagePropertyPixelWidth] as? Int ?? 0,
                                   info?[kCGImagePropertyPixelHeight] as? Int ?? 0)
        }
        let key = (original ? file : "\(file)/\(pixels)") as NSString
        cache.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
    }

    func clear() { cache.removeAllObjects() }
}

actor LotDecoder {
    static let shared = LotDecoder()
    private let cache = LotBitmapCache.shared

    func image(_ file: String, pixels: Int) -> CGImage? {
        if let cached = cache.image(file, pixels: pixels) { return cached }
        guard !Task.isCancelled, let url = LotMedia.url(file), let source = LotMedia.source(url),
              let image = LotMedia.downsample(source, pixels: pixels), !Task.isCancelled else { return nil }
        cache.insert(image, file: file, pixels: pixels, source: source)
        return image
    }

    func clear() { cache.clear() }
}

struct LotImage: View {
    let file: String
    var pixels: Int = 960
    var fit = false
    var imageSize: ((CGSize) -> Void)?
    @State private var bitmap: CGImage?
    @State private var loaded = ""
    var body: some View {
        GeometryReader { proxy in
            ZStack {
                if let image = loaded == file ? bitmap : LotBitmapCache.shared.preview(file, pixels: pixels) {
                    Image(decorative: image, scale: 1)
                        .resizable().aspectRatio(contentMode: fit ? .fit : .fill)
                } else if loaded == file || file.isEmpty {
                    LotSilhouette()
                } else {
                    Ink.panel
                    ProgressView().tint(Ink.muted)
                }
            }.frame(width: proxy.size.width, height: proxy.size.height).clipped()
        }.task(id: "\(file)#\(pixels)", priority: pixels >= 960 ? .userInitiated : .medium, load)
            .onDisappear(perform: releaseBitmap)
            .accessibilityHidden(true)
    }

    private func load() async {
        guard !file.isEmpty else { releaseBitmap(); return }
        let result: CGImage?
        if let cached = LotBitmapCache.shared.image(file, pixels: pixels) {
            result = cached
        } else {
            result = await LotDecoder.shared.image(file, pixels: pixels)
        }
        guard !Task.isCancelled else { return }
        bitmap = result
        loaded = file
        if let result {
            imageSize?(CGSize(width: result.width, height: result.height))
        }
    }

    private func releaseBitmap() {
        bitmap = nil
        loaded = ""
    }
}

struct LotSilhouette: View {
    var body: some View {
        ZStack {
            Ink.raised
            SurveyGrid(step: 18).foregroundStyle(Ink.blue.opacity(0.22))
            Image(systemName: "building.2.crop.circle").font(ArchiveType.display).foregroundStyle(Ink.muted)
        }
    }
}
