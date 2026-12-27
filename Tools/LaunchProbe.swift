import AppKit
import Foundation

/// Verify only a newly launched background instance. Do not affect an existing Studio session.
@main @MainActor struct LaunchProbe {
    struct Problem: LocalizedError {
        let message:String
        init(_ value:String) { message = value }
        var errorDescription:String? { message }
    }
    static func main() async {
        do { try await probe() }
        catch {
            print("Launch probe could not finish ·",error.localizedDescription)
            exit(1)
        }
    }

    static func probe() async throws {
        guard CommandLine.arguments.count == 2 else { throw Problem("Pass one Studio app path.") }
        let url = URL(fileURLWithPath:CommandLine.arguments[1]).resolvingSymlinksInPath()
        let id = "ai.ikarus.spanvyr"
        guard let bundle = Bundle(url:url),bundle.bundleIdentifier == id,
              bundle.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String == "0.5.0" else {
            throw Problem("Expected IKARUS SPANVYR research build 0.5.0.")
        }
        guard NSRunningApplication.runningApplications(withBundleIdentifier:id).isEmpty else {
            throw Problem("An existing Studio session is open. Leaving it untouched.")
        }
        let settings = NSWorkspace.OpenConfiguration()
        settings.activates = false
        settings.hides = true
        settings.addsToRecentItems = false
        settings.promptsUserIfNeeded = false
        settings.createsNewApplicationInstance = true
        let start = Date()
        let running = try await NSWorkspace.shared.openApplication(at:url,configuration:settings)
        guard running.bundleIdentifier == id, running.bundleURL?.resolvingSymlinksInPath().path == url.path,
              let launched = running.launchDate, launched.timeIntervalSince(start) > -2 else {
            throw Problem("Unexpected application identity. Leaving instance untouched.")
        }
        for _ in 0..<100 where !running.isFinishedLaunching && !running.isTerminated {
            try await Task.sleep(for:.milliseconds(100))
        }
        try await Task.sleep(for:.seconds(2))
        guard !running.isActive, !running.isTerminated, running.isFinishedLaunching else {
            throw Problem("Expected a background, fully launched instance.")
        }
        guard running.terminate() else { throw Problem("Background session declined to quit.") }
        for _ in 0..<40 where !running.isTerminated { try await Task.sleep(for:.milliseconds(100)) }
        guard running.isTerminated else { throw Problem("Background session did not exit normally.") }
        print("PASS · Launch Services opened the non-instrumented 0.5.0 app and the new background instance exited normally")
    }
}
