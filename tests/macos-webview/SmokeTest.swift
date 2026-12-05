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

    private var playsFullSequence: Bool { scenario == "run" || scenario == "voice" }
    private var escapesDuringNarration: Bool { scenario == "voice-escape" }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let volume = playsFullSequence || escapesDuringNarration ? 0.03 : 0.0
        let startup = StartupWebView(directory: directory, volume: volume, onReveal: { [weak self] in
            self?.revealed = true
        }) { [weak self] failure in
            guard let self else { return }
            switch self.scenario {
            case "run" where failure == nil && self.phase == 2 && self.revealed:
                self.finish("Both confirmations and the full animation completed.")
            case "voice" where failure == nil && self.phase == 2 && self.revealed:
                self.verifyNarration()
            case "skip" where failure == nil && self.phase == 1:
                self.finish("The page's skip control reached the native handoff.")
            case "escape" where failure == nil && self.phase == 1:
                self.finish("The page's Escape handler reached the native handoff.")
            case "voice-escape" where failure == nil && self.phase == 1:
                self.finish("Escape stopped an active voice clip and reached the native handoff.")
            case "fail" where failure != nil:
                self.finish("The WebView reported a missing animation resource.")
            default:
                self.fail(failure ?? "Unexpected completion after \(self.phase) interactions.")
            }
        }
        self.startup = startup
        if scenario == "voice" {
            let observer = WKUserScript(
                source: """
                window.completedClips = [];
                document.addEventListener('ended', (event) => {
                  window.completedClips.push(event.target.currentSrc.split('/').pop());
                }, true);
                """,
                injectionTime: .atDocumentStart,
                forMainFrameOnly: true
            )
            startup.view.configuration.userContentController.addUserScript(observer)
        }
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
        let selector = playsFullSequence ? ".dsu-action.dsu-in .dsu-btn" : ".dsu-skip"
        let confirmation = ["开启协作", "确认代号"]
        guard phase < (playsFullSequence ? confirmation.count : 1) else { return }
        let expected = playsFullSequence ? confirmation[phase] : ""
        let voiceReady = escapesDuringNarration
            ? " && document.querySelector('audio').currentTime > 0 && !document.querySelector('audio').paused"
            : ""
        startup.view.evaluateJavaScript("""
        (() => {
          const control = document.querySelector('\(selector)');
          return !!(control && !control.hidden && control.textContent.includes('\(expected)')\(voiceReady));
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
                let interaction = (self.scenario == "escape" || self.escapesDuringNarration)
                    ? """
                    (() => {
                      const audio = document.querySelector('audio');
                      const wasPlaying = !audio.paused;
                      document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape' }));
                      return wasPlaying && audio.paused;
                    })()
                    """
                    : "document.querySelector('\(selector)').click(); true"
                self.phase += 1
                do {
                    let result = try await startup.view.evaluateJavaScript(interaction)
                    if self.escapesDuringNarration && result as? Bool != true {
                        self.fail("Escape did not stop an active voice clip.")
                    }
                    self.pollForControl()
                } catch {
                    self.fail(error.localizedDescription)
                }
            }
        }
    }

    private func verifyNarration() {
        startup?.view.evaluateJavaScript("window.completedClips") { [weak self] result, error in
            guard let self else { return }
            let clips = result as? [String] ?? []
            let expected = (1...6).map { "line-\($0).mp3" }
            guard error == nil, clips == expected else {
                self.fail("Expected six clips to complete in order. Completed: \(clips)")
                return
            }
            self.finish("Both confirmations, all six voice clips in order, and the full animation completed.")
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
