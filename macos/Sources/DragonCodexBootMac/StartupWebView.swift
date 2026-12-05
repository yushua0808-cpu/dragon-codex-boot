import AppKit
@preconcurrency import WebKit

@MainActor
final class StartupWebView: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
    let view: WKWebView
    private let entry: URL
    private let onReveal: () -> Void
    private let onFinish: (String?) -> Void
    private var loadTimeout: Timer?
    private var stopped = false

    init(directory: URL, volume: Double, onReveal: @escaping () -> Void = {}, onFinish: @escaping (String?) -> Void) {
        entry = directory.appendingPathComponent("index.html").standardizedFileURL
        self.onFinish = onFinish
        self.onReveal = onReveal
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        configuration.mediaTypesRequiringUserActionForPlayback = []
        // Use the launcher volume for local narration and synthesized effects.
        let audio = WKUserScript(
            source: "window.startupHostVolume = \(volume);",
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        )
        configuration.userContentController.addUserScript(audio)
        view = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        view.underPageBackgroundColor = .clear
        view.navigationDelegate = self
        configuration.userContentController.add(self, name: "startup")
    }

    func start() {
        guard FileManager.default.isReadableFile(atPath: entry.path) else {
            finish("Startup HTML is missing.")
            return
        }
        let timer = Timer(timeInterval: 10, repeats: false) { [weak self] _ in
            Task { @MainActor [weak self] in self?.finish("Startup page did not initialize.") }
        }
        loadTimeout = timer
        RunLoop.main.add(timer, forMode: .common)
        view.loadFileURL(entry, allowingReadAccessTo: entry.deletingLastPathComponent())
    }

    func stop() {
        guard !stopped else { return }
        stopped = true
        loadTimeout?.invalidate()
        loadTimeout = nil
        view.navigationDelegate = nil
        view.configuration.userContentController.removeScriptMessageHandler(forName: "startup")
        view.pauseAllMediaPlayback(completionHandler: nil)
        view.stopLoading()
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let allowed = action.targetFrame?.isMainFrame == true && isEntry(action.request.url)
        decisionHandler(allowed ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        finish(error.localizedDescription)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        finish(error.localizedDescription)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        finish("Startup WebView content process terminated.")
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, isEntry(message.frameInfo.request.url) else { return }
        switch message.body as? String {
        case "ready":
            loadTimeout?.invalidate()
            loadTimeout = nil
        case "done":
            finish(nil)
        case "reveal":
            onReveal()
        case "failed":
            finish("Startup animation script or resource failed.")
        default:
            break
        }
    }

    private func isEntry(_ url: URL?) -> Bool {
        guard let url, url.isFileURL else { return false }
        return url.standardizedFileURL == entry
    }

    private func finish(_ failure: String?) {
        guard !stopped else { return }
        stop()
        onFinish(failure)
    }
}
