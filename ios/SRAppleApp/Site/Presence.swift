import CryptoKit
import Foundation
import LocalAuthentication
import Security

/// Saying yes with Face ID, in a way the site can check.
///
/// The site credential proves this iPhone is paired. It does not prove who is
/// holding it, so until this existed anything that leaves the site, cannot be
/// undone or spends money was approved on the website only. Now the phone keeps
/// a key in its Secure Enclave that signs nothing until Face ID (or the
/// passcode) says yes, the site holds the public half, and each approval goes
/// out with a signature over exactly what was approved (`PresenceStatement`).
///
/// ## The key
///
/// Made once, on this phone, and never able to leave it: what is stored in the
/// Keychain is a blob only this Secure Enclave can open. `.userPresence` rather
/// than `.biometryCurrentSet`, so re-enrolling a face does not quietly end
/// approvals, and the passcode works when Face ID cannot see.
///
/// ## Registering it
///
/// Silently, for the owner's own phone, the first time this build opens and
/// again after pairing. The site writes a key once per pairing and never
/// replaces it, so a phone whose key was lost has to be paired again, and says
/// so (`Standing.pairAgain`).
///
/// Saying NO never comes here. Stopping something is always safe.
@MainActor
final class Presence: ObservableObject {
    static let shared = Presence()

    /// Whether a yes from this phone would be believed.
    enum Standing: Equatable {
        /// Not asked yet, or the site could not be reached.
        case unknown
        case ready
        /// The site holds a key this phone no longer has.
        case pairAgain
        /// No passcode on this iPhone, so there is nothing to check against.
        case noPasscode

        var sentence: String {
            switch self {
            case .unknown: return "Not set up yet. It happens on its own the next time the app reaches the site."
            case .ready: return "On. This iPhone can approve what jkai asks, with Face ID each time."
            case .pairAgain: return "This iPhone's approval key was lost. Pair it again to turn approvals back on."
            case .noPasscode: return "Set a passcode on this iPhone to approve things from it."
            }
        }
    }

    enum Failure: LocalizedError, Equatable {
        /// Backed out of the prompt. Nothing to say: they know.
        case cancelled
        case message(String)

        var errorDescription: String? {
            switch self {
            case .cancelled: return nil
            case .message(let words): return words
            }
        }
    }

    @Published private(set) var standing: Standing = .unknown

    private static let account = "presence-key"
    private static let registeredKey = "presence-registered"
    private var registering: Task<Void, Error>?

    // MARK: - Saying yes

    /// Ask for Face ID, then sign. `reason` is the line under the prompt, so it
    /// names the thing being approved.
    ///
    /// Fresh every time: a new context each call, so one glance is one yes.
    func prove(_ action: String, _ subject: String, reason: String) async throws -> PresenceProof {
        // A demo sends nothing and has no key: the card behaves, no prompt.
        if SRDemo.isOn { return PresenceProof(at: PresenceStatement.milliseconds(Date()), sig: "demo") }
        try await register()
        guard let blob = Self.storedKey(), let access = Self.access() else {
            throw Failure.message(Standing.pairAgain.sentence)
        }

        let context = LAContext()
        do {
            guard try await context.evaluateAccessControl(access, operation: .useKeySign, localizedReason: reason) else {
                throw Failure.cancelled
            }
        } catch let error as Failure {
            throw error
        } catch {
            throw Self.failure(error)
        }

        // The clock is read AFTER the prompt: a phone left on it for ten
        // minutes would otherwise sign a time the site calls stale.
        let at = PresenceStatement.milliseconds(Date())
        guard let words = PresenceStatement.text(action: action, subject: subject, at: at) else {
            throw Failure.message("This cannot be approved from the phone. Answer it on the website.")
        }
        return try await Task.detached(priority: .userInitiated) {
            // Off the main thread: if the enclave wants to ask again itself, it
            // blocks the thread it was called on while the prompt is up.
            do {
                let key = try SecureEnclave.P256.Signing.PrivateKey(dataRepresentation: blob, authenticationContext: context)
                let signature = try key.signature(for: Data(words.utf8))
                return PresenceProof(at: at, sig: signature.rawRepresentation.base64URL)
            } catch {
                throw Self.failure(error)
            }
        }.value
    }

    /// The site refused a signature: it holds no key for this pairing, or
    /// another. Ask again next time rather than trust what was remembered.
    func refused() {
        UserDefaults.standard.removeObject(forKey: Self.registeredKey)
        standing = .unknown
        Task { await sync() }
    }

    // MARK: - The key and the site

    /// On every foreground and after pairing. Silent: a phone that cannot
    /// register yet is exactly as able as it was, and the next one asks again.
    func sync() async {
        guard !SRDemo.isOn, SiteClient.shared.isPaired, AccessStore.shared.isRealOwner else { return }
        try? await register()
    }

    /// Make sure the site holds this phone's key for this pairing. One at a
    /// time: a card approved as the app opens waits for the launch's own ask.
    func register() async throws {
        if let running = registering { return try await running.value }
        let work = Task { try await self.registerNow() }
        registering = work
        defer { registering = nil }
        try await work.value
    }

    private func registerNow() async throws {
        guard let token = SiteClient.shared.token else { throw SiteError.unpaired }
        let pairing = Self.mark(token)
        if UserDefaults.standard.string(forKey: Self.registeredKey) == pairing, Self.storedKey() != nil {
            standing = .ready
            return
        }
        var problem: NSError?
        guard LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: &problem) else {
            standing = .noPasscode
            throw Failure.message(Standing.noPasscode.sentence)
        }
        struct Reply: Decodable { let registered: Bool }
        do {
            let body = try JSONEncoder().encode(["key": try Self.publicKey()])
            let _: Reply = try await SiteClient.shared.send("api/native/presence", method: "POST", body: body, asSelf: true)
        } catch SiteError.status(409, let words) {
            standing = .pairAgain
            throw Failure.message(words)
        }
        UserDefaults.standard.set(pairing, forKey: Self.registeredKey)
        standing = .ready
    }

    /// The public half as the site stores it, making the key if there is none.
    private static func publicKey() throws -> String {
        if let blob = storedKey(), let key = try? SecureEnclave.P256.Signing.PrivateKey(dataRepresentation: blob) {
            return key.publicKey.x963Representation.base64URL
        }
        guard SecureEnclave.isAvailable, let access = access() else {
            throw Failure.message("This iPhone cannot hold an approval key. Answer on the website.")
        }
        let key = try SecureEnclave.P256.Signing.PrivateKey(accessControl: access)
        try store(key.dataRepresentation)
        return key.publicKey.x963Representation.base64URL
    }

    private static func access() -> SecAccessControl? {
        SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, [.privateKeyUsage, .userPresence], nil)
    }

    /// Which pairing the key was handed to, without keeping the credential
    /// anywhere but the Keychain.
    private static func mark(_ token: String) -> String {
        SHA256.hash(data: Data(token.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
    }

    private static var query: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: SiteKeychain.service,
            kSecAttrAccount as String: account,
        ]
    }

    private static func storedKey() -> Data? {
        var ask = query
        ask[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(ask as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }

    private static func store(_ blob: Data) throws {
        SecItemDelete(query as CFDictionary)
        var item = query
        item[kSecValueData as String] = blob
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else {
            throw Failure.message("Could not save this iPhone's approval key.")
        }
    }

    /// Apple's reasons, in this app's words.
    nonisolated private static func failure(_ error: Error) -> Failure {
        guard let code = (error as? LAError)?.code else {
            return .message("Face ID did not finish. Try again.")
        }
        switch code {
        case .userCancel, .appCancel, .systemCancel: return .cancelled
        case .passcodeNotSet: return .message(Standing.noPasscode.sentence)
        case .authenticationFailed, .biometryLockout: return .message("Face ID did not recognise you, so nothing was approved.")
        default: return .message("Face ID did not finish. Try again.")
        }
    }
}
