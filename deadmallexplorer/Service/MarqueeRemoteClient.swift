import Dispatch
import Foundation

private enum MarqueeHTTPFault: Error {
    case rateLimited
    case badResponse
}

nonisolated struct MarqueeRemoteClient: Sendable {
    struct Response: Sendable {
        let body: Data
        let url: URL
    }

    func get(_ url: URL, timeout: TimeInterval = 16) async throws -> Data {
        try await getResponse(url, timeout: timeout).body
    }

    @concurrent
    func getResponse(_ url: URL, timeout: TimeInterval = 16) async throws -> Response {
        let deadline = DispatchTime.now() + timeout
        var current = url
        var visited = Set<URL>()

        for _ in 0..<8 {
            try Task.checkCancellation()
            guard visited.insert(current).inserted else { throw URLError(.httpTooManyRedirects) }
            guard let endpoint = Endpoint(current) else { throw URLError(.unsupportedURL) }
            let response = try await MarqueeWireLink.execute(
                host: endpoint.host,
                port: endpoint.port,
                useTLS: endpoint.useTLS,
                request: endpoint.request,
                deadline: deadline
            )
            try Task.checkCancellation()

            switch response.statusCode {
            case 301, 302, 303, 307, 308:
                guard let location = response.headers["location"], !location.isEmpty,
                      let next = URL(string: location, relativeTo: current)?.absoluteURL else {
                    throw MarqueeHTTPFault.badResponse
                }
                current = next
            case 200..<300:
                if response.statusCode == 204 || response.statusCode == 205 {
                    return Response(body: Data(), url: current)
                }
                let body = try MarqueePayloadInflate.decode(response.body, encoding: response.headers["content-encoding"])
                return Response(body: body, url: current)
            case 429:
                throw MarqueeHTTPFault.rateLimited
            default:
                throw MarqueeHTTPFault.badResponse
            }
        }
        throw URLError(.httpTooManyRedirects)
    }

    static func isHTTPURL(_ url: URL) -> Bool { Endpoint(url) != nil }

    static func marqueeHTTPSURL(from url: URL) -> URL {
        guard url.scheme?.lowercased() == "http",
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return url
        }
        components.scheme = "https"
        if components.port == 80 {
            components.port = nil
        }
        return components.url ?? url
    }

    private struct Endpoint {
        let host: String
        let port: UInt16
        let useTLS: Bool
        let request: Data

        init?(_ url: URL) {
            guard let components = URLComponents(url: url, resolvingAgainstBaseURL: true),
                  let scheme = components.scheme?.lowercased(),
                  scheme == "http" || scheme == "https",
                  let encodedHost = components.encodedHost, !encodedHost.isEmpty,
                  components.user == nil, components.password == nil,
                  components.rangeOfPort == nil || components.port != nil else { return nil }
            host = encodedHost.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
            useTLS = scheme == "https"
            guard let port = UInt16(exactly: components.port ?? (useTLS ? 443 : 80)), port != 0 else { return nil }
            self.port = port

            var authority = host.contains(":") ? "[\(host)]" : host
            if let explicitPort = components.port { authority += ":\(explicitPort)" }
            var target = components.percentEncodedPath.isEmpty ? "/" : components.percentEncodedPath
            if let query = components.percentEncodedQuery { target += "?\(query)" }

            request = Data([
                "GET \(target) HTTP/1.1",
                "Host: \(authority)",
                "User-Agent: Afterlot/1.0 (iOS study app)",
                "Accept: */*",
                "Accept-Encoding: gzip, deflate",
                "Connection: close",
                "", ""
            ].joined(separator: "\r\n").utf8)
        }
    }
}
