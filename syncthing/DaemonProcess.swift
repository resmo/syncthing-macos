//
//  DaemonProcess.swift
//  syncthing
//
//  Created by Jakob Borg on 2018-07-29.
//  Copyright © 2018 The syncthing-macos Authors. All rights reserved.
//

import Foundation
import os

private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "syncthing-macos", category: "Daemon")

/// Runs the `syncthing` binary as a child process and keeps it running.
///
/// When Syncthing exits on its own, it is started again: right away after a
/// clean exit or a restart request (exit code 3), and after `restartDelay`
/// for errors, so a broken setup does not restart in a tight loop.
/// `terminate()` stops it until `launch()` is called again.
///
/// Environment, proxy and priority are read from `UserDefaults` at every
/// launch, so `restart()` applies changed settings.
///
/// - Note: `@unchecked Sendable` is safe here because all mutable state is
///   only touched on the private serial `queue`. `Process` reports its
///   termination on an arbitrary thread, and the queue puts that in order.
final class DaemonProcess: @unchecked Sendable {
    /// Wait before restarting after a crash.
    private static let restartDelay: TimeInterval = 10

    private let executable: URL
    private let extraArguments: String?
    private let onRunningChanged: @MainActor (Bool) -> Void
    private let queue = DispatchQueue(label: "DaemonProcess")

    // Only accessed on `queue`.
    private var process: Process?
    private var shouldTerminate = false

    /// - Parameters:
    ///   - executable: The `syncthing` binary.
    ///   - extraArguments: Additional command line arguments, separated by spaces.
    ///   - onRunningChanged: Called on the main actor whenever the process
    ///     starts or exits.
    init(executable: URL, extraArguments: String?, onRunningChanged: @escaping @MainActor (Bool) -> Void) {
        self.executable = executable
        self.extraArguments = extraArguments
        self.onRunningChanged = onRunningChanged
    }

    /// Starts the daemon unless it is already running.
    func launch() {
        queue.async { [self] in
            shouldTerminate = false
            if process == nil {
                start()
            }
        }
    }

    /// Stops the daemon and keeps it stopped.
    ///
    /// Synchronous, so the signal is sent before the app quits; safe to call
    /// from the main thread because `queue` never waits for the main thread.
    func terminate() {
        queue.sync { [self] in
            shouldTerminate = true
            process?.terminate()
        }
    }

    /// Restarts the daemon, for example to apply changed settings.
    func restart() {
        queue.async { [self] in
            // Syncthing exits cleanly on SIGINT; `didExit` then starts it again.
            process?.interrupt()
        }
    }

    // MARK: - On `queue`

    private func start() {
        let defaults = UserDefaults.standard
        let process = Process()
        process.executableURL = executable
        process.arguments = DaemonLaunchOptions.arguments(extra: extraArguments)
        process.environment = DaemonLaunchOptions.environment(
            base: ProcessInfo.processInfo.environment,
            useProxy: defaults.object(forKey: DefaultsKey.useProxy) as? Bool,
            proxyURL: defaults.string(forKey: DefaultsKey.proxyURL)
        )
        process.qualityOfService = DaemonPriority(storedValue: defaults.string(forKey: DefaultsKey.daemonPriority)).qualityOfService
        // Keep the daemon away from our stdin. stdout and stderr are inherited,
        // so its output shows up wherever the app's output goes.
        process.standardInput = Pipe()
        process.terminationHandler = { [self] exited in
            let status = exited.terminationStatus
            queue.async { self.didExit(status: status) }
        }

        logger.info("Launching Syncthing daemon: \(self.executable.path, privacy: .public)")
        do {
            try process.run()
        } catch {
            logger.error("Could not launch Syncthing daemon: \(error.localizedDescription, privacy: .public)")
            return
        }
        self.process = process
        report(running: true)
    }

    private func didExit(status: Int32) {
        logger.info("Syncthing daemon exited with status \(status)")
        process = nil
        report(running: false)

        guard !shouldTerminate else { return }

        // 0: clean exit (for example after `restart()`), 3: Syncthing asks to
        // be restarted. Anything else is an error: wait before trying again.
        let delay = (status == 0 || status == 3) ? 0 : Self.restartDelay
        if delay > 0 {
            logger.info("Restarting Syncthing daemon in \(delay) s")
        }
        queue.asyncAfter(deadline: .now() + delay) { [self] in
            // The user may have stopped or started it in the meantime.
            if process == nil && !shouldTerminate {
                start()
            }
        }
    }

    private func report(running: Bool) {
        DispatchQueue.main.async { [onRunningChanged] in
            onRunningChanged(running)
        }
    }
}
