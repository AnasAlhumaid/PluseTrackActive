import Foundation
import Security

struct CompanionConfiguration {
    let apiBaseURL: URL?
    let wearStoreURL: URL?

    var isVisible: Bool {
        #if DEBUG
        return true
        #else
        return apiBaseURL != nil
        #endif
    }

    static let current: CompanionConfiguration = {
        guard let path = Bundle.main.url(forResource: "CompanionConfiguration", withExtension: "plist"),
              let data = try? Data(contentsOf: path),
              let values = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String] else {
            return CompanionConfiguration(apiBaseURL: nil, wearStoreURL: nil)
        }
        return CompanionConfiguration(apiBaseURL: secureURL(values["APIBaseURL"]), wearStoreURL: storeURL(values["WearStoreURL"]))
    }()

    static func secureURL(_ text: String?) -> URL? {
        guard let text, let url = URL(string: text), url.scheme == "https", url.host != nil,
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil else { return nil }
        return url
    }

    static func storeURL(_ text: String?) -> URL? {
        guard let text, let url = URL(string: text), url.scheme == "https", url.host == "play.google.com",
              url.path == "/store/apps/details", url.user == nil, url.password == nil,
              URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.contains(where: { $0.name == "id" && $0.value?.isEmpty == false }) == true else { return nil }
        return url
    }
}

struct CompanionSession: Codable {
    let sessionId: String
    let pairingCode: String
    let readToken: String
    let pairingExpiresAt: Date
    let expiresAt: Date
}

struct CompanionHeartRate: Codable, Equatable {
    let id: String
    let metric: String
    let unit: String
    let value: Double
    let measuredAt: Date

    var isValid: Bool { metric == "heartRate" && unit == "bpm" && value.isFinite && (20...250).contains(value) }
}

struct CompanionSnapshot: Codable {
    let sessionId: String
    let paired: Bool
    let device: String?
    let latestHeartRate: CompanionHeartRate?
    let lastUploadAt: Date?
    let expiresAt: Date
    let serverTime: Date
}

enum CompanionError: Error, LocalizedError {
    case notConfigured, invalidResponse, expired, connection, storage

    var errorDescription: String? {
        switch self {
        case .notConfigured: return L10n.string("companion.error.configuration")
        case .invalidResponse: return L10n.string("companion.error.response")
        case .expired: return L10n.string("companion.error.expired")
        case .connection: return L10n.string("companion.error.connection")
        case .storage: return L10n.string("companion.error.storage")
        }
    }
}

struct CompanionAPI {
    let baseURL: URL
    var transport: URLSession = .shared

    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = formatter.date(from: text) { return date }
            formatter.formatOptions = [.withInternetDateTime]
            guard let date = formatter.date(from: text) else { throw CompanionError.invalidResponse }
            return date
        }
        return decoder
    }

    func createSession() async throws -> CompanionSession {
        let data = try await request("sessions", method: "POST")
        let session = try Self.decoder().decode(CompanionSession.self, from: data)
        guard session.sessionId.range(of: "^[a-f0-9]{32}$", options: .regularExpression) != nil,
              session.pairingCode.range(of: "^[A-HJ-NP-Z2-9]{10}$", options: .regularExpression) != nil,
              session.readToken.count >= 32, session.expiresAt > Date() else { throw CompanionError.invalidResponse }
        return session
    }

    func snapshot(_ session: CompanionSession) async throws -> CompanionSnapshot {
        let data = try await request("sessions/\(session.sessionId)", method: "GET", token: session.readToken)
        let snapshot = try Self.decoder().decode(CompanionSnapshot.self, from: data)
        guard snapshot.sessionId == session.sessionId,
              snapshot.latestHeartRate?.isValid != false else { throw CompanionError.invalidResponse }
        return snapshot
    }

    func disconnect(_ session: CompanionSession) async throws {
        _ = try await request("sessions/\(session.sessionId)", method: "DELETE", token: session.readToken)
    }

    private func request(_ path: String, method: String, token: String? = nil) async throws -> Data {
        var request = URLRequest(url: baseURL.appendingPathComponent(path))
        request.httpMethod = method
        request.timeoutInterval = 20
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        let (data, response) = try await transport.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw CompanionError.invalidResponse }
        if response.statusCode == 401 || response.statusCode == 410 { throw CompanionError.expired }
        guard (200..<300).contains(response.statusCode) else { throw CompanionError.connection }
        return data
    }
}

private enum CompanionKeychain {
    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "AnasAlhumaid.PulseTrack.wearable-companion",
         kSecAttrAccount as String: "read-session"]
    }

    private struct Saved: Codable { let endpoint: URL; let session: CompanionSession }

    static func load(endpoint: URL?) -> CompanionSession? {
        var search = query
        search[kSecReturnData as String] = true
        search[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(search as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data, let saved = try? JSONDecoder().decode(Saved.self, from: data),
              saved.endpoint == endpoint else { return nil }
        return saved.session
    }

    static func save(_ session: CompanionSession, endpoint: URL) throws {
        let data = try JSONEncoder().encode(Saved(endpoint: endpoint, session: session))
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var insert = query
            insert[kSecValueData as String] = data
            insert[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            guard SecItemAdd(insert as CFDictionary, nil) == errSecSuccess else { throw CompanionError.storage }
        } else if status != errSecSuccess { throw CompanionError.storage }
    }

    static func clear() { SecItemDelete(query as CFDictionary) }
}

@MainActor
final class WearableCompanionStore: ObservableObject {
    static let shared = WearableCompanionStore()
    @Published private(set) var session: CompanionSession?
    @Published private(set) var snapshot: CompanionSnapshot?
    @Published private(set) var isBusy = false
    @Published private(set) var errorMessage: String?
    let configuration: CompanionConfiguration

    init(configuration: CompanionConfiguration = .current) {
        self.configuration = configuration
        session = CompanionKeychain.load(endpoint: configuration.apiBaseURL)
        if let session, let data = UserDefaults.standard.data(forKey: "companion.latestSnapshot"),
           let saved = try? JSONDecoder().decode(CompanionSnapshot.self, from: data), saved.sessionId == session.sessionId {
            snapshot = saved
        }
    }

    func connect() async {
        guard !isBusy else { return }
        if session != nil {
            // Revoke a prior pending session before replacing its one-time code.
            await disconnect()
            guard self.session == nil else { return }
        }
        await perform {
            guard let endpoint = configuration.apiBaseURL else { throw CompanionError.notConfigured }
            let created = try await CompanionAPI(baseURL: endpoint).createSession()
            do { try CompanionKeychain.save(created, endpoint: endpoint) }
            catch {
                try? await CompanionAPI(baseURL: endpoint).disconnect(created)
                throw error
            }
            session = created
            snapshot = nil
            UserDefaults.standard.removeObject(forKey: "companion.latestSnapshot")
        }
    }

    func refresh() async {
        guard !isBusy, let session, let endpoint = configuration.apiBaseURL else { return }
        await perform {
            let received = try await CompanionAPI(baseURL: endpoint).snapshot(session)
            snapshot = received
            if let data = try? JSONEncoder().encode(received) { UserDefaults.standard.set(data, forKey: "companion.latestSnapshot") }
        }
    }

    func disconnect() async {
        guard !isBusy, let session else { return }
        await perform {
            guard let endpoint = configuration.apiBaseURL else { throw CompanionError.notConfigured }
            do { try await CompanionAPI(baseURL: endpoint).disconnect(session) }
            catch CompanionError.expired { /* Already inaccessible on the server. */ }
            CompanionKeychain.clear()
            self.session = nil
            snapshot = nil
            UserDefaults.standard.removeObject(forKey: "companion.latestSnapshot")
        }
    }

    private func perform(_ work: () async throws -> Void) async {
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do { try await work() }
        catch is CancellationError { }
        catch { errorMessage = (error as? CompanionError)?.localizedDescription ?? L10n.string("companion.error.connection") }
    }
}
