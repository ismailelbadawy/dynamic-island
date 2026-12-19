import AppKit
import Application
import Domain
import Foundation
import Infrastructure
import SwiftUI
import UI
import os

/// The only place where concrete adapters are wired to use cases and views.
@MainActor
final class CompositionRoot {
    private static let logger = Logger(subsystem: "com.ismailelbadawy.dynamic", category: "app")

    let islandViewModel: IslandViewModel

    private let store = SessionBoardStore()
    private let mediaStore = MediaStore()
    private let watchNowPlaying: WatchNowPlaying
    private let announceNewQuestions: AnnounceNewQuestions
    private let handleHookEvent: HandleHookEvent
    private let endpoint = HookEndpoint()
    private var hookServer: LocalHookServer?

    init() {
        let scheduler = TaskDelayScheduler()
        let pendingPermissions = PendingPermissions(scheduler: scheduler)
        handleHookEvent = HandleHookEvent(store: store, pendingPermissions: pendingPermissions)
        announceNewQuestions = AnnounceNewQuestions(store: store, scheduler: scheduler)
        watchNowPlaying = WatchNowPlaying(source: PlayerNotificationNowPlayingSource(), store: mediaStore)
        let openTerminal = OpenTerminal(store: store, navigator: HostTerminalNavigator())
        islandViewModel = IslandViewModel(
            store: store,
            announceNewQuestions: announceNewQuestions,
            snoozeTicket: SnoozeTicket(store: store, scheduler: scheduler),
            openTerminal: openTerminal,
            answerPermission: AnswerPermission(store: store, pendingPermissions: pendingPermissions),
            mediaStore: mediaStore,
            controlMedia: ControlMedia(store: mediaStore, controller: AppleScriptMediaPlayerController()),
            keepMacAwake: KeepMacAwake(
                preventer: IOKitSleepPreventer(),
                monitor: IOKitPowerAssertionMonitor(),
                scheduler: scheduler
            ),
            openSessionFromStatus: OpenSessionFromStatus(store: store, openTerminal: openTerminal),
            scheduler: scheduler
        )
    }

    func makeIslandView() -> some View {
        IslandView(viewModel: islandViewModel)
    }

    /// Starts following the media players and listening for hooks, then offers once to install them if Claude Code's settings lack them.
    func start() {
        watchNowPlaying.start()
        guard let credentials = loadCredentials() else { return }
        startHookServer(token: credentials.token)
        hookInstallation(credentials: credentials).offerInstallationAtLaunch()
    }

    var hooksAreInstalled: Bool {
        guard let credentials = try? HookCredentials.loadOrCreate(in: Self.applicationSupportDirectory) else {
            return false
        }
        return hookInstallation(credentials: credentials).hooksAreInstalled
    }

    func installHooks() {
        guard let credentials = loadCredentials() else { return }
        hookInstallation(credentials: credentials).installOnRequest()
    }

    func removeHooks() {
        guard let credentials = loadCredentials() else { return }
        hookInstallation(credentials: credentials).removeInstallation()
    }

    private func startHookServer(token: String) {
        let handleHookEvent = handleHookEvent
        let server = LocalHookServer(
            port: endpoint.port,
            token: token,
            handler: HookRequestHandler.make { event in await handleHookEvent.handle(event) }
        )
        hookServer = server
        Task {
            do {
                try await server.start()
            } catch {
                Self.logger.error(
                    "Could not listen for Claude Code hooks: \(error.localizedDescription, privacy: .public)"
                )
                AlertInstallationConsent().report(
                    InstallationFailure(
                        message: "DynamicIsland could not listen on port \(self.endpoint.port), so it will not hear "
                            + "from Claude Code. Another app may be using that port.\n\n\(error.localizedDescription)"
                    )
                )
            }
        }
    }

    private func hookInstallation(credentials: HookCredentials) -> ManageHookInstallation {
        let installer = ClaudeSettingsHookInstaller(
            settingsFileURL: ClaudeSettingsHookInstaller.userSettingsFileURL(),
            definitions: ClaudeHookDefinitions(endpoint: endpoint, credentials: credentials)
        )
        return ManageHookInstallation(
            installer: installer,
            consent: AlertInstallationConsent(),
            preferences: UserDefaultsInstallationPreferences()
        )
    }

    private func loadCredentials() -> HookCredentials? {
        do {
            return try HookCredentials.loadOrCreate(in: Self.applicationSupportDirectory)
        } catch {
            AlertInstallationConsent().report(
                InstallationFailure(
                    message: "DynamicIsland could not create its hook token: \(error.localizedDescription)"
                )
            )
            return nil
        }
    }

    private static var applicationSupportDirectory: URL {
        let base =
            FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("DynamicIsland", isDirectory: true)
    }
}
