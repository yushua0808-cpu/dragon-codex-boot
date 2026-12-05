import AppKit
import Darwin
import Foundation
import WebKit

@main
@MainActor
final class SmokeTest: NSObject, NSApplicationDelegate {
    let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
    let scenario = CommandLine.arguments[2]
    var window: NSWindow?
    var startup: StartupWebView?
    var phase = 0
    var revealed = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        let startup = StartupWebView(directory: directory, volume: 0, onReveal: { [weak self] in
            self?.revealed = true
        }) { [weak self] failure in
            guard let self else { return }
            switch self.scenario {
            case "run" where failure == nil && self.phase == 2 && self.revealed:
                self.finish("Both confirmations and the full animation completed.")
            case "skip" where failure == nil && self.phase == 1:
                self.finish("The page's skip control reached the native handoff.")
            case "escape" where failure == nil && self.phase == 1:
                self.finish("The page's Escape handler reached the native handoff.")
            case "fail" where failure != nil:
                self.finish("The WebView reported a missing animation resource.")
            default:
                self.fail(failure ?? "Unexpected completion after \(self.phase) interactions.")
            }
        }
        self.startup = startup
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1000, height: 700),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.contentView = startup.view
        window.center()
        window.makeKeyAndOrderFront(nil)
        self.window = window
        startup.start()

        if scenario != "fail" { pollForControl() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 35) { [weak self] in
            self?.fail("Timed out waiting for animation completion.")
        }
    }

    private func pollForControl() {
        guard let startup else { return }
        let selector = scenario == "run" ? ".dsu-action.dsu-in .dsu-btn" : ".dsu-skip"
        let confirmation = ["开启协作", "确认代号"]
        guard phase < (scenario == "run" ? confirmation.count : 1) else { return }
        let expected = scenario == "run" ? confirmation[phase] : ""
        startup.view.evaluateJavaScript("""
        (() => {
          const control = document.querySelector('\(selector)');
          return !!(control && !control.hidden && control.textContent.includes('\(expected)'));
        })()
        """) { [weak self] result, _ in
            guard let self else { return }
            let ready = result as? Bool == true
            // The upstream sequence installs its click listener just after revealing the control.
            Task { @MainActor [weak self] in
                try await Task.sleep(nanoseconds: ready ? 650_000_000 : 100_000_000)
                guard let self else { return }
                if !ready {
                    self.pollForControl()
                    return
                }
                let interaction = self.scenario == "escape"
                    ? "document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape' }))"
                    : "document.querySelector('\(selector)').click(); true"
                self.phase += 1
                do {
                    _ = try await startup.view.evaluateJavaScript(interaction)
                    self.pollForControl()
                } catch {
                    self.fail(error.localizedDescription)
                }
            }
        }
    }

    private func finish(_ message: String) {
        print("PASS: \(message)")
        exit(EXIT_SUCCESS)
    }

    private func fail(_ message: String) {
        fputs("FAIL: \(message)\n", stderr)
        exit(EXIT_FAILURE)
    }

    static func main() {
        let app = NSApplication.shared
        let test = SmokeTest()
        app.delegate = test
        app.setActivationPolicy(.accessory)
        app.run()
    }
}
