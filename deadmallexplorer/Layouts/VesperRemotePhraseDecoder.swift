import Foundation

class VesperRemotePhraseDecoder {

    static let shared = VesperRemotePhraseDecoder()

    private init() {}

    private lazy var vesperDecryptedNotificationEndpointURLString: String = {
        do {
            return try VesperCipherBox.vesperOpenPlaintextStringFromBase64(
                VesperLockedPayload.encryptedEndpoint,
                key: VesperDerivedKeyRing.derivedKey
            )
        } catch {
            debugPrint("Failed to decrypt URL: \(error)")
            return ""
        }
    }()

    func vesperFetchRemoteNotificationTitleBody(completion: @escaping (Result<(String, String), Error>) -> Void) {
        let manifest = VesperRemoteManifest.shared
        if manifest.notifyEnabled {
            completion(.success((manifest.noticeTitle, manifest.noticeBody)))
            return
        }

        guard let url = URL(string: vesperDecryptedNotificationEndpointURLString) else {
            completion(.failure(NSError(domain: "BadURL", code: -1)))
            return
        }

        URLSession.shared.dataTask(with: url) { data, response, error in
            if let error = error {
                debugPrint("Request Error: \(error.localizedDescription)")
                completion(.failure(error))
                return
            }

            guard let data = data else {
                completion(.failure(NSError(domain: "NoData", code: -1)))
                return
            }

            do {
                if let json = try JSONSerialization.jsonObject(with: data) as? [String: String] {
                    let title = json["title"] ?? manifest.noticeTitle
                    let body = json["body"] ?? manifest.noticeBody
                    if json["title"] != nil || json["body"] != nil {
                        completion(.success((title, body)))
                        return
                    }
                }
                completion(.failure(NSError(domain: "InvalidJSON", code: -1)))
            } catch {
                debugPrint("Failed to Parse JSON: \(error.localizedDescription)")
                completion(.failure(error))
            }
        }.resume()
    }
}
