import Foundation
import os
import Security

struct HueEventBatch: Decodable {
    var type: String
    var data: [HueResource]
}

struct HueResource: Decodable {
    var id: String
    var type: String
    var metadata: Metadata?
    var children: [ResourceRef]?
    var services: [ResourceRef]?
    var owner: ResourceRef?
    var on: OnState?
    var dimming: Dimming?
    var color: ColorState?
    var colorTemperature: ColorTemperature?
    var group: ResourceRef?
    var actions: [SceneAction]?
    var status: SceneStatus?

    struct Metadata: Decodable {
        var name: String?
        var archetype: String?
    }

    struct ResourceRef: Decodable {
        var rid: String
        var rtype: String
    }

    struct OnState: Decodable {
        var on: Bool
    }

    struct Dimming: Decodable {
        var brightness: Double?
    }

    struct XY: Decodable {
        var x: Double
        var y: Double
    }

    struct ColorState: Decodable {
        var xy: XY?
    }

    struct ColorTemperature: Decodable {
        var mirek: Int?
        var mirekValid: Bool?
        var mirekSchema: MirekSchema?

        struct MirekSchema: Decodable {
            var mirekMinimum: Int?
            var mirekMaximum: Int?
        }

        enum CodingKeys: String, CodingKey {
            case mirek
            case mirekValid = "mirek_valid"
            case mirekSchema = "mirek_schema"
        }
    }

    struct SceneAction: Decodable {
        var target: ResourceRef?
        var action: ActionBody?

        struct ActionBody: Decodable {
            var on: OnState?
            var dimming: Dimming?
            var color: ColorState?
            var colorTemperature: ColorTemperature?

            enum CodingKeys: String, CodingKey {
                case on, dimming, color
                case colorTemperature = "color_temperature"
            }
        }
    }

    struct SceneStatus: Decodable {
        var active: String?

        init(from decoder: Decoder) throws {
            // Scenes use { "active": "..." }. Connectivity resources use a plain string.
            if (try? decoder.singleValueContainer().decode(String.self)) != nil {
                active = nil
                return
            }
            let container = try decoder.container(keyedBy: CodingKeys.self)
            active = try container.decodeIfPresent(String.self, forKey: .active)
        }

        private enum CodingKeys: String, CodingKey {
            case active
        }
    }

    enum CodingKeys: String, CodingKey {
        case id, type, metadata, children, services, owner, on, dimming, color, group, actions, status
        case colorTemperature = "color_temperature"
    }
}

private struct ResourceEnvelope: Decodable {
    var errors: [APIError]
    var data: [HueResource]

    struct APIError: Decodable {
        var description: String
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        errors = try container.decodeIfPresent([APIError].self, forKey: .errors) ?? []
        data = try container.decodeIfPresent([HueResource].self, forKey: .data) ?? []
    }

    enum CodingKeys: String, CodingKey {
        case errors, data
    }
}

private struct PairResult: Decodable {
    var success: Success?
    var error: Failure?

    struct Success: Decodable {
        var username: String
        var clientkey: String?
    }

    struct Failure: Decodable {
        var type: Int
        var description: String
    }
}

enum HueClientError: LocalizedError {
    case linkButtonNotPressed
    case unauthorized
    case badStatus(Int, String)
    case message(String)

    var errorDescription: String? {
        switch self {
        case .linkButtonNotPressed:
            return "Press the button on your Hue Bridge."
        case .unauthorized:
            return "This Mac is no longer linked to the bridge."
        case .badStatus(let code, let body):
            return "The bridge returned \(code). \(body)"
        case .message(let text):
            return text
        }
    }
}

final class HueClient: NSObject, URLSessionDelegate, URLSessionTaskDelegate {
    let host: String
    let bridgeID: String?
    private let appKey: String?
    private let log = Logger(subsystem: "com.joshzandman.Hue", category: "bridge")
    private let lock = NSLock()
    private var discoveredBridgeID: String?
    private lazy var session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 8
        config.timeoutIntervalForResource = 60
        config.waitsForConnectivity = false
        return URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }()

    init(host: String, appKey: String?, bridgeID: String?) {
        self.host = host
        self.appKey = appKey
        self.bridgeID = bridgeID?.uppercased()
        super.init()
    }

    func register(deviceName: String) async throws -> (username: String, clientKey: String?) {
        let body: [String: Any] = [
            "devicetype": String("hue#\(deviceName)".prefix(40)),
            "generateclientkey": true
        ]
        let data = try await send("/api", method: "POST", body: body, authorize: false)
        let items = try JSONDecoder().decode([PairResult].self, from: data)
        if let success = items.first?.success {
            return (success.username, success.clientkey)
        }
        if items.first?.error?.type == 101 {
            throw HueClientError.linkButtonNotPressed
        }
        let description = items.first?.error?.description ?? "The bridge did not link."
        throw HueClientError.message(description)
    }

    func resources() async throws -> [HueResource] {
        let data = try await send("/clip/v2/resource", method: "GET", body: nil, authorize: true)
        let envelope = try JSONDecoder().decode(ResourceEnvelope.self, from: data)
        if envelope.data.isEmpty, let message = envelope.errors.first?.description {
            if message.localizedCaseInsensitiveContains("unauthorized") {
                throw HueClientError.unauthorized
            }
            throw HueClientError.message(message)
        }
        return envelope.data
    }

    func put(_ path: String, body: [String: Any]) async throws {
        _ = try await send(path, method: "PUT", body: body, authorize: true)
    }

    func delete(_ path: String) async throws {
        _ = try await send(path, method: "DELETE", body: nil, authorize: true)
    }

    func events() -> AsyncThrowingStream<HueEventBatch, Error> {
        AsyncThrowingStream { continuation in
            let task = Task { [weak self] in
                guard let self else {
                    continuation.finish()
                    return
                }
                do {
                    var request = try self.makeRequest("/eventstream/clip/v2", method: "GET", body: nil, authorize: true)
                    request.timeoutInterval = 60 * 60 * 8
                    request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
                    let (bytes, response) = try await self.session.bytes(for: request)
                    try self.validate(response, Data())
                    for try await line in bytes.lines {
                        if Task.isCancelled { break }
                        guard line.hasPrefix("data:") else { continue }
                        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                        guard let raw = payload.data(using: .utf8), !payload.isEmpty else { continue }
                        if let batches = try? JSONDecoder().decode([HueEventBatch].self, from: raw) {
                            for batch in batches {
                                continuation.yield(batch)
                            }
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    private func send(_ path: String, method: String, body: [String: Any]?, authorize: Bool) async throws -> Data {
        let request = try makeRequest(path, method: method, body: body, authorize: authorize)
        let (data, response) = try await session.data(for: request)
        try validate(response, data)
        return data
    }

    private func makeRequest(_ path: String, method: String, body: [String: Any]?, authorize: Bool) throws -> URLRequest {
        guard let url = URL(string: "https://\(host)\(path)") else {
            throw HueClientError.message("The bridge address is not valid.")
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if authorize, let appKey {
            request.setValue(appKey, forHTTPHeaderField: "hue-application-key")
        }
        if let body {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        return request
    }

    private func validate(_ response: URLResponse, _ data: Data) throws {
        guard let http = response as? HTTPURLResponse else { return }
        if http.statusCode == 401 || http.statusCode == 403 {
            throw HueClientError.unauthorized
        }
        guard (200...299).contains(http.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw HueClientError.badStatus(http.statusCode, body)
        }
    }

    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge
    ) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        handle(challenge)
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didReceive challenge: URLAuthenticationChallenge
    ) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        handle(challenge)
    }

    /// The bridge uses a self-signed certificate whose common name is the bridge id.
    private func handle(_ challenge: URLAuthenticationChallenge) -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let trust = challenge.protectionSpace.serverTrust else {
            return (.performDefaultHandling, nil)
        }
        let commonName = certificateName(trust)?.uppercased()
        if let commonName {
            lock.lock()
            discoveredBridgeID = commonName
            lock.unlock()
        }
        if let pinned = bridgeID {
            if certificateMatches(commonName, pinned: pinned) {
                return (.useCredential, URLCredential(trust: trust))
            }
            log.error("Rejected bridge certificate \(commonName ?? "none", privacy: .public) for \(pinned, privacy: .public)")
            return (.cancelAuthenticationChallenge, nil)
        }
        return (.useCredential, URLCredential(trust: trust))
    }

    private func certificateMatches(_ commonName: String?, pinned: String) -> Bool {
        guard let commonName, !commonName.isEmpty else { return false }
        if commonName == pinned { return true }
        return commonName.hasSuffix(String(pinned.suffix(6))) || pinned.hasSuffix(String(commonName.suffix(6)))
    }

    private func certificateName(_ trust: SecTrust) -> String? {
        guard let chain = SecTrustCopyCertificateChain(trust) as? [SecCertificate],
              let certificate = chain.first else { return nil }
        var name: CFString?
        SecCertificateCopyCommonName(certificate, &name)
        return name as String?
    }
}
