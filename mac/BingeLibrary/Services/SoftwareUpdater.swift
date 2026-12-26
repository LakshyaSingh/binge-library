import AppKit
import Combine
import Sparkle

/// Keeps the app itself up to date, using Sparkle (https://sparkle-project.org).
///
/// The feed address, the public key that every update must be signed with, and the defaults (check
/// daily, install by itself) are in Info.plist; make-dmg.sh writes the signed feed for each release.
/// Not related to the Updates page, which is about shows.
@MainActor
@Observable
final class SoftwareUpdater: NSObject {
    static let shared = SoftwareUpdater()

    /// False while a check is already running, and in builds that don't update themselves.
    private(set) var canCheck = false
    /// Debug builds and copies built without a public key never update themselves.
    let isAvailable: Bool

    /// Check once a day.
    var checksAutomatically = false {
        didSet {
            guard isAvailable, updater.automaticallyChecksForUpdates != checksAutomatically else { return }
            updater.automaticallyChecksForUpdates = checksAutomatically
        }
    }
    /// Download new versions quietly and install them when the app quits.
    var installsAutomatically = false {
        didSet {
            guard isAvailable, updater.automaticallyDownloadsUpdates != installsAutomatically else { return }
            updater.automaticallyDownloadsUpdates = installsAutomatically
        }
    }

    @ObservationIgnored private var controller: SPUStandardUpdaterController!
    @ObservationIgnored private var subscriptions: Set<AnyCancellable> = []
    /// An update will be installed as soon as the app quits.
    @ObservationIgnored private var installsOnQuit = false
    private var updater: SPUUpdater { controller.updater }

    private override init() {
        #if DEBUG
        isAvailable = false
        #else
        isAvailable = !((Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String) ?? "").isEmpty
        #endif
        super.init()
        guard isAvailable else { return }
        controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: self, userDriverDelegate: nil)
        // Sparkle's own windows can change these too, so follow it rather than keeping a second copy.
        updater.publisher(for: \.canCheckForUpdates).sink { [weak self] in self?.canCheck = $0 }.store(in: &subscriptions)
        updater.publisher(for: \.automaticallyChecksForUpdates).sink { [weak self] in self?.checksAutomatically = $0 }.store(in: &subscriptions)
        updater.publisher(for: \.automaticallyDownloadsUpdates).sink { [weak self] in self?.installsAutomatically = $0 }.store(in: &subscriptions)
    }

    /// Starts the daily check. Called once, when the app has launched.
    func start() {
        guard isAvailable else { return }
        controller.startUpdater()
    }

    func checkNow() {
        guard isAvailable else { return }
        controller.checkForUpdates(nil)
    }

    /// Called as the app quits: if an update is about to replace it, pass the keys on to the new version.
    func appWillQuit() {
        guard installsOnQuit else { return }
        let model = AppModel.shared
        Keychain.handOver(["tmdb": model.tmdbKey, "gemini": model.geminiKey, "omdb": model.omdbKey, "mcp": MCPServer.shared.token])
    }
}

extension SoftwareUpdater: SPUUpdaterDelegate {
    nonisolated func updater(_ updater: SPUUpdater, willInstallUpdate item: SUAppcastItem) {
        MainActor.assumeIsolated { installsOnQuit = true }
    }

    nonisolated func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
                             immediateInstallationBlock immediateInstallHandler: @escaping () -> Void) -> Bool {
        MainActor.assumeIsolated { installsOnQuit = true }
        return false
    }
}
